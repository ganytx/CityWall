extends RefCounted
## 暗影敌人系统：负责夜晚波次刷怪、按领地距离概率锁定目标、
## 穿越自然物但拆毁沿途设施/吞噬掉落物/遇石墙停下强攻、碰触秒杀玩家、
## 白天散去、哨塔告警分级判定，以及近场 2.5D 精灵/弹道/暗影消散特效渲染。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const WorldVisuals = preload("res://scenes/chunk_world/world_visuals.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const BuildSystem = preload("res://scenes/chunk_world/build_system.gd")
const MiningSystem = preload("res://scenes/chunk_world/mining_system.gd")
const PowerSystem = preload("res://scenes/chunk_world/power_system.gd")
const TerritorySystem = preload("res://scenes/chunk_world/territory_system.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const StructureCatalog = preload("res://scenes/chunk_world/structure_catalog.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const StatusMeter = preload("res://scenes/chunk_world/world_status_meter.gd")

const CELL_SIZE: float = float(Generator.CELL_SIZE)
const MAIN_BASE_HALF_PX: float = CELL_SIZE
const DISSIPATE_DURATION: float = 1.35
const HIT_FLASH_DURATION: float = 0.14
## 从信标亮起到命中的时间，短于 Inspector 可选的最小发射间隔，同一时刻至多一颗在途。
const BASE_PULSE_FLIGHT_SECONDS := 0.24
const ATTACKED_WALL_TTL: float = 3.5

const SHADOW_BACK_PATHS: Array[String] = [
	"res://assets/world/enemies/shadow_back_0.png",
	"res://assets/world/enemies/shadow_back_1.png",
	"res://assets/world/enemies/shadow_back_2.png",
]
const SHADOW_FRONT_PATHS: Array[String] = [
	"res://assets/world/enemies/shadow_front_0.png",
	"res://assets/world/enemies/shadow_front_1.png",
	"res://assets/world/enemies/shadow_front_2.png",
]

static var _shadow_back_frames: Array[Texture2D] = []
static var _shadow_front_frames: Array[Texture2D] = []


class ShadowEnemy:
	var id: int
	var ground_pos: Vector2
	var hp: float
	var max_hp: float
	var target_base_id: String
	var target_ground: Vector2
	var facing_back: bool = false
	var facing_left: bool = false
	var anim_time: float = 0.0
	var attack_cooldown: float = 0.0
	var hit_flash: float = 0.0
	var dissipating: bool = false
	var dissipate_progress: float = 0.0
	var view: Node2D
	var sprite: Sprite2D
	var contact_shadow: Polygon2D


class BulletTracer:
	var from_ground: Vector2
	var to_ground: Vector2
	var age: float = 0.0
	var duration: float = 0.14


class ShadowPuff:
	var ground_pos: Vector2
	var age: float = 0.0
	var duration: float = 0.42
	var base_radius: float = 14.0
	var tint: Color = Color(0.58, 0.24, 0.88, 0.90)


## 由 ChunkWorld → Base 和 Enemies 同步的可调机制参数。
var base_pulse_range_cells: float
var base_pulse_interval: float
var base_pulse_damage: float
## 由 ChunkWorld._sync_module_configs() 统一设置，首波判定与数量递增共用起始夜。
var enemy_start_night: int
var wave_first_delay_seconds: float = 8.0
var wave_interval_seconds: float = 65.0
## 难度序号也是倍率的指数。先叠加夜数，再一次性乘方、四舍五入，最后限制刷怪总数。
const ATTACK_MULTIPLIER := 1.5
const COUNT_MULTIPLIER := 1.25
var difficulty: int = 0
var wave_base_count: int = 4
var wave_count_per_night: int = 1
var wave_max_count: int = 20
var max_active_enemies: int = 50
var shadow_max_health: float = 35.0
var health_per_night := 0.0
var attack_per_night := 0.0
var shadow_chase_chunks_side: int
## ChunkWorld 在每次 advance 前统一传入本帧地面速度（逻辑像素/秒）。
var shadow_move_speed: float
var shadow_attack_damage: float = 10.0
var shadow_attack_interval: float = 1.0
var shadow_kill_player_radius: float = 18.0
var shadow_clear_drop_radius: float = 42.0
var watchtower_chunks_side: int = 2

var _objects_layer: Node2D
var _combat_fx_node: Node2D
var _visuals: WorldVisuals
var _projection: WorldProjection
var _drop_system: DropSystem
var _build_system: BuildSystem
var _mining_system: MiningSystem
var _power_system: PowerSystem
var _territory_system: TerritorySystem

var _local_origin_pixels_fn: Callable
var _is_cell_active_fn: Callable
var _cull_padding_fn: Callable
var _perspective_rate_fn: Callable
var _on_alert_fn: Callable
var _on_player_killed_fn: Callable
var _on_main_base_damaged_fn: Callable
var _on_enemy_killed_fn: Callable
var _is_game_over_fn: Callable

var _next_enemy_id: int = 1
var _enemies: Dictionary[int, ShadowEnemy] = {}
var _attacked_walls: Dictionary[Vector2i, float] = {}
var _tracers: Array[BulletTracer] = []
# 主基地只有一个，位置恒为绝对地面原点。这里不依赖信标节点，离屏时仍可守卫。
var _pulse_cooldown := 0.0
var _pulse_elapsed := 0.0
var _pulse_target: ShadowEnemy
var _puffs: Array[ShadowPuff] = []
var _active_night_index: int = 0
var _wave_timer: float = 0.0
## 按区块缓存全块建筑格索引；仅在 BuildSystem 通知对应区块发生建造/成长/拆除变更时定点失效，避免反复读盘。
var _chunk_structure_cache: Dictionary[Vector2i, Dictionary] = {}
var _sprite_material: ShaderMaterial
var _contact_circle: PackedVector2Array = PackedVector2Array()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	_contact_circle.resize(14)
	for i in range(14):
		var a := TAU * float(i) / 14.0
		_contact_circle[i] = Vector2(cos(a) * 11.0, sin(a) * 11.0)


func configure(
	objects_layer: Node2D,
	combat_fx_node: Node2D,
	visuals: WorldVisuals,
	projection: WorldProjection,
	drop_system: DropSystem,
	build_system: BuildSystem,
	mining_system: MiningSystem,
	power_system: PowerSystem,
	territory_system: TerritorySystem,
	callbacks: Dictionary
) -> void:
	_objects_layer = objects_layer
	_combat_fx_node = combat_fx_node
	_visuals = visuals
	_projection = projection
	_drop_system = drop_system
	_build_system = build_system
	_mining_system = mining_system
	_power_system = power_system
	_territory_system = territory_system

	_local_origin_pixels_fn = callbacks["local_origin_pixels"]
	_is_cell_active_fn = callbacks["is_cell_active"]
	_cull_padding_fn = callbacks["cull_padding"]
	_perspective_rate_fn = callbacks["perspective_rate"]
	_on_alert_fn = callbacks["on_alert"]
	_on_player_killed_fn = callbacks["on_player_killed"]
	_on_main_base_damaged_fn = callbacks["on_main_base_damaged"]
	_on_enemy_killed_fn = callbacks["on_enemy_killed"]
	_is_game_over_fn = callbacks.get("is_game_over", Callable())

	if _sprite_material == null:
		_sprite_material = ShaderMaterial.new()
		_sprite_material.shader = WorldVisuals.SPRITE_SHADER
		_sprite_material.set_shader_parameter("sprite_rect", Vector4(-18.0, -44.0, 36.0, 48.0))
		_sprite_material.set_shader_parameter("form_shading", 0.04)
		_visuals.register_sprite_material(_sprite_material, float(_perspective_rate_fn.call()))


## 根据昼夜天数与当前时刻返回所属夜晚序号：白天 (06:00~20:00) 返回 0，
## 第 D 天 20:00~次日 06:00 统一记为第 D 晚（是否刷怪由 enemy_start_night 决定，跨过零点不会提前一晚）。
static func get_night_index(day_count: int, time_hours: float) -> int:
	var h := fposmod(time_hours, 24.0)
	if h >= 6.0 and h < 20.0:
		return 0
	if h >= 20.0:
		return maxi(1, day_count)
	return maxi(0, day_count - 1)


## 按起点到各领地中心的欧氏距离平方倒数分配概率权重并抽取锁定目标索引。
static func pick_weighted_target_index(origin: Vector2, targets: Array[Vector2], roll_01: float) -> int:
	if targets.is_empty():
		return -1
	if targets.size() == 1:
		return 0
	var weights: Array[float] = []
	var total_w := 0.0
	for target_pos in targets:
		var w := 1.0 / maxf(256.0, origin.distance_squared_to(target_pos))
		weights.append(w)
		total_w += w
	if total_w <= 0.0:
		return 0
	var threshold := clampf(roll_01, 0.0, 0.999999) * total_w
	var accum := 0.0
	for i in range(weights.size()):
		accum += weights[i]
		if threshold <= accum:
			return i
	return weights.size() - 1


func invalidate_chunk_cache(coordinate: Vector2i) -> void:
	_chunk_structure_cache.erase(coordinate)


func clear_all() -> void:
	for enemy_id: int in _enemies.keys():
		var enemy := _enemies[enemy_id]
		_free_enemy_view(enemy)
	_enemies.clear()
	_attacked_walls.clear()
	_tracers.clear()
	_reset_base_pulse()
	_puffs.clear()
	_chunk_structure_cache.clear()
	_active_night_index = 0
	_wave_timer = 0.0
	if _combat_fx_node != null:
		_combat_fx_node.queue_redraw()


func get_enemy_count() -> int:
	var active := 0
	for enemy: ShadowEnemy in _enemies.values():
		if not enemy.dissipating:
			active += 1
	return active


## 返回当前受哨塔监控且近期正被暗影攻击的石墙格，供大地图绘制闪烁感叹号标记（仅大地图使用）。
func get_alerted_wall_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if _power_system == null:
		return result
	for wall_cell: Vector2i in _attacked_walls:
		if _power_system.is_cell_in_watchtower_range(wall_cell, watchtower_chunks_side):
			result.append(wall_cell)
	result.sort()
	return result


## 信标与机枪塔共用按世界地面欧氏距离查找的逻辑。忽略天亮时正在消散的暗影。
func _nearest_active_shadow(origin_ground: Vector2, range_px: float) -> ShadowEnemy:
	var max_sq := range_px * range_px
	var best_sq := max_sq + 0.001
	var best: ShadowEnemy = null
	for enemy: ShadowEnemy in _enemies.values():
		if enemy.dissipating:
			continue
		var d_sq := origin_ground.distance_squared_to(enemy.ground_pos)
		if d_sq <= max_sq and d_sq < best_sq:
			best_sq = d_sq
			best = enemy
	return best


## 对外维持原有快照接口，不把暗影对象交给工厂系统。
func find_nearest_enemy_for_turret(origin_ground: Vector2, range_px: float) -> Dictionary:
	var best := _nearest_active_shadow(origin_ground, range_px)
	if best == null:
		return {}
	return {
		"id": best.id,
		"ground_pos": best.ground_pos,
		"hp": best.hp,
	}


## 供鼠标悬停 0.5s 信息浮窗查询指针附近的暗影敌人状态。
func find_enemy_near_ground(world_ground: Vector2, radius_px: float = 24.0) -> Dictionary:
	var best := _nearest_active_shadow(world_ground, radius_px)
	if best == null:
		return {}
	return {
		"id": best.id,
		"hp": best.hp,
		"max_hp": best.max_hp,
	}


## 机枪塔与信标脉冲共用的命中入口，击杀后触发紫色暗影消散粒斑并计数。
func damage_enemy(enemy_id: int, damage_amount: float) -> bool:
	var enemy: ShadowEnemy = _enemies.get(enemy_id)
	if enemy == null or enemy.dissipating or damage_amount <= 0.0:
		return false
	enemy.hp -= damage_amount
	enemy.hit_flash = HIT_FLASH_DURATION
	if enemy.hp <= 0.0:
		_spawn_puff(enemy.ground_pos, 16.0, Color(0.72, 0.28, 1.0, 0.95))
		_free_enemy_view(enemy)
		_enemies.erase(enemy_id)
		if _on_enemy_killed_fn.is_valid():
			_on_enemy_killed_fn.call()
	return true


func _reset_base_pulse() -> void:
	_pulse_target = null
	_pulse_elapsed = 0.0
	_pulse_cooldown = 0.0


## 发射时锁定最近的一只暗影，飞行途中跟随它。目标提前消失时作废，不把伤害转移给别的暗影。
## 结算复用 damage_enemy 的受击、击杀统计与清理路径。空闲时不积攒可连发的次数。
func _advance_base_pulse(delta: float) -> void:
	# 仅保留本帧跨过发射时刻的余量，避免帧率波动使连续发射逐次变慢。
	if _pulse_cooldown > 0.0:
		_pulse_cooldown -= delta
		if is_zero_approx(_pulse_cooldown) or _pulse_cooldown <= -base_pulse_interval:
			_pulse_cooldown = 0.0
	if _pulse_target != null:
		_pulse_elapsed += delta
		if _pulse_target.dissipating or not _enemies.has(_pulse_target.id):
			_pulse_target = null
		elif _pulse_elapsed >= BASE_PULSE_FLIGHT_SECONDS:
			var target := _pulse_target
			_pulse_target = null
			if damage_enemy(target.id, base_pulse_damage):
				_spawn_puff(target.ground_pos, 8.0, Color(0.95, 0.99, 1.0, 0.88))
	if _pulse_cooldown > 0.0 or _pulse_target != null:
		return
	if not _enemies.is_empty():
		_pulse_target = _nearest_active_shadow(Vector2.ZERO, base_pulse_range_cells * CELL_SIZE)
	if _pulse_target == null:
		_pulse_cooldown = 0.0
		return
	_pulse_elapsed = 0.0
	_pulse_cooldown = maxf(BASE_PULSE_FLIGHT_SECONDS, base_pulse_interval + _pulse_cooldown)


func add_bullet_tracer(from_ground: Vector2, to_ground: Vector2) -> void:
	var tracer := BulletTracer.new()
	tracer.from_ground = from_ground
	tracer.to_ground = to_ground
	_tracers.append(tracer)
	_spawn_puff(to_ground, 7.0, Color(1.0, 0.86, 0.36, 0.90))
	if _combat_fx_node != null:
		_combat_fx_node.queue_redraw()


func advance(
	delta: float,
	day_count: int,
	time_hours: float,
	player_ground: Vector2,
	player_vulnerable: bool
) -> void:
	for wall_cell: Vector2i in _attacked_walls.keys():
		var rem := _attacked_walls[wall_cell] - delta
		if rem <= 0.0:
			_attacked_walls.erase(wall_cell)
		else:
			_attacked_walls[wall_cell] = rem

	for i in range(_tracers.size() - 1, -1, -1):
		_tracers[i].age += delta
		if _tracers[i].age >= _tracers[i].duration:
			_tracers.remove_at(i)

	for i in range(_puffs.size() - 1, -1, -1):
		_puffs[i].age += delta
		if _puffs[i].age >= _puffs[i].duration:
			_puffs.remove_at(i)

	var night_idx := get_night_index(day_count, time_hours)
	if night_idx == 0:
		if _active_night_index > 0:
			_active_night_index = 0
			_begin_daytime_dissipation()
	else:
		if night_idx != _active_night_index:
			_active_night_index = night_idx
			if night_idx >= enemy_start_night:
				_wave_timer = maxf(0.5, wave_first_delay_seconds)
				if _on_alert_fn.is_valid():
					_on_alert_fn.call(0, "第 %d 晚 · 暗影来袭" % night_idx)
		if night_idx >= enemy_start_night:
			_wave_timer -= delta
			if _wave_timer <= 0.0:
				_spawn_night_wave(night_idx)
				_wave_timer = maxf(8.0, wave_interval_seconds)

	# 先处理昼夜切换，再结算脉冲。命中可能删除暗影，必须放在遍历本帧敌人列表之前。
	if night_idx > 0:
		_advance_base_pulse(delta)
	var base_targets := _collect_base_targets()
	var kill_sq := shadow_kill_player_radius * shadow_kill_player_radius
	# 玩家与暗影的位置均为绝对地面像素。直接按两轴比较，跨区块、负坐标或切换视角均不跳变。
	var chase_half_px := shadow_chase_chunks_side * Generator.PIXELS * 0.5
	var player_available := player_vulnerable

	for enemy_id: int in _enemies.keys():
		# 主基地归零进入游戏结束状态后立刻中断同帧后续暗影行动，避免继续破坏并写盘。
		if _is_game_over_fn.is_valid() and bool(_is_game_over_fn.call()):
			return
		var enemy: ShadowEnemy = _enemies.get(enemy_id)
		if enemy == null:
			continue
		if enemy.hit_flash > 0.0:
			enemy.hit_flash = maxf(0.0, enemy.hit_flash - delta)
		if enemy.attack_cooldown > 0.0:
			enemy.attack_cooldown = maxf(0.0, enemy.attack_cooldown - delta)

		if enemy.dissipating:
			enemy.dissipate_progress += delta / DISSIPATE_DURATION
			if enemy.dissipate_progress >= 1.0 or not _is_ground_active(enemy.ground_pos):
				_free_enemy_view(enemy)
				_enemies.erase(enemy_id)
				continue
			_sync_enemy_view(enemy)
			continue

		enemy.anim_time += delta

		# 暗影经过时直接吞噬清除身边地面掉落物。
		if _drop_system != null:
			_drop_system.clear_drops_near_ground(enemy.ground_pos, shadow_clear_drop_radius)

		# 近身碰触玩家立即触发秒杀回调（复活无敌期或玩家已阵亡时跳过）。
		var player_delta := player_ground - enemy.ground_pos
		if player_available and player_delta.length_squared() <= kill_sq:
			if _on_player_killed_fn.is_valid():
				_on_player_killed_fn.call(enemy.ground_pos)
				# 回调同步进入死亡状态，剩余暗影本帧就应放弃玩家，避免继续追逐死亡点。
				player_available = false

		# 玩家是临时优先目标，基地 ID 不改写。超出任一轴、死亡或复活保护时恢复原目标。
		# 若原分基地在追逐期间消失，原有刷新逻辑会按剩余基地距离重新抽选。
		var chasing := player_available and absf(player_delta.x) <= chase_half_px and absf(player_delta.y) <= chase_half_px
		if chasing:
			enemy.target_ground = player_ground
		else:
			_refresh_enemy_target(enemy, base_targets)

		# 主基地 core 边界判定（2×2 原点核心，直接受攻触发三级警告）。
		var clamped_base := enemy.ground_pos.clamp(Vector2(-MAIN_BASE_HALF_PX, -MAIN_BASE_HALF_PX), Vector2(MAIN_BASE_HALF_PX, MAIN_BASE_HALF_PX))
		if not chasing and enemy.ground_pos.distance_squared_to(clamped_base) <= 18.0 * 18.0:
			_face_vector(enemy, Vector2.ZERO - enemy.ground_pos)
			if enemy.attack_cooldown <= 0.0:
				enemy.attack_cooldown = maxf(0.25, shadow_attack_interval)
				if _on_main_base_damaged_fn.is_valid():
					_on_main_base_damaged_fn.call(attack_now())
					if _is_game_over_fn.is_valid() and bool(_is_game_over_fn.call()):
						return
			_sync_enemy_view(enemy)
			continue

		var to_target := enemy.target_ground - enemy.ground_pos
		var dir := to_target.normalized() if to_target.length_squared() > 0.01 else Vector2.DOWN
		_face_vector(enemy, dir)

		var wall_cell := _find_blocking_wall(enemy.ground_pos, dir)
		if wall_cell != Vector2i(2147483647, 2147483647):
			# 遇到石墙必须停下持续敲墙，不穿透也不绕开，受哨塔管辖才标出地图感叹号。
			_attacked_walls[wall_cell] = ATTACKED_WALL_TTL
			if enemy.attack_cooldown <= 0.0:
				enemy.attack_cooldown = maxf(0.25, shadow_attack_interval)
				_hit_structure_as_enemy(wall_cell)
			_sync_enemy_view(enemy)
			continue

		# 追逐时只为挡路的墙和安全城门停步，不被旁边的普通设施或基地吸引。
		if chasing:
			enemy.ground_pos = enemy.ground_pos.move_toward(player_ground, shadow_move_speed * delta)
			_sync_enemy_view(enemy)
			continue

		var facility_cell := _find_nearby_facility(enemy.ground_pos, dir)
		if facility_cell != Vector2i(2147483647, 2147483647):
			# 沿途顺带摧毁一切人工设施（对分基地、电网、工厂、机枪塔、物流等停步破坏）。
			if enemy.attack_cooldown <= 0.0:
				enemy.attack_cooldown = maxf(0.25, shadow_attack_interval)
				_hit_structure_as_enemy(facility_cell)
			_sync_enemy_view(enemy)
			continue

		# 幽灵态直接穿过树木、岩石与草丛，向锁定领地稳步推进。
		enemy.ground_pos += dir * shadow_move_speed * delta
		_sync_enemy_view(enemy)

	if _combat_fx_node != null:
		_combat_fx_node.queue_redraw()


func reposition_all() -> void:
	for enemy: ShadowEnemy in _enemies.values():
		_sync_enemy_view(enemy)
	if _combat_fx_node != null:
		_combat_fx_node.queue_redraw()


func refresh_bounds() -> void:
	if _cull_padding_fn.is_valid():
		var padding: Vector2 = _cull_padding_fn.call()
		for enemy: ShadowEnemy in _enemies.values():
			if enemy.sprite != null:
				WorldProjection.set_visual_bounds(enemy.sprite, enemy.sprite.get_rect(), padding)


## 白色脉冲从信标的实际光口飞向暗影身体。每次重绘都用当前投影换算两端，
## 镜头移动、切换景深或迁移显示原点时不会沿用旧的屏幕坐标。
func draw_base_pulse(canvas: Node2D, emitter: Vector2) -> void:
	if _pulse_target == null:
		return
	var origin: Vector2 = _local_origin_pixels_fn.call()
	var root := _projection.ground_to_view(_pulse_target.ground_pos - origin)
	var weight := _projection.drawn_scale_at(root.y)
	var aim := _projection.project_drawn(root) - Vector2(0.0, 20.0 * weight)
	var t := clampf(_pulse_elapsed / BASE_PULSE_FLIGHT_SECONDS, 0.0, 1.0)
	var head := emitter.lerp(aim, t)
	var tail := emitter.lerp(aim, maxf(0.0, t - 0.20))
	# 短尾、白芯与扩散环区别于原有的金色曳光线。仅绘制图元，不为每发新建节点。
	var radius := (2.5 + sin(t * PI)) * weight
	canvas.draw_line(tail, head, Color(0.76, 0.91, 1.0, 0.48), radius * 1.35, true)
	canvas.draw_circle(head, radius * 1.85, Color(0.77, 0.93, 1.0, 0.28))
	canvas.draw_circle(head, radius, Color.WHITE)
	canvas.draw_arc(head, radius * (1.3 + t), 0.0, TAU, 18, Color(1.0, 1.0, 1.0, 0.78 - t * 0.53), 1.0, true)


## 在非受光浮层 CombatEffects 绘制机枪弹道、消散粒子以及受伤暗影头顶紧凑血条。
func draw_combat_effects(canvas: Node2D, main_base_hp: float, main_base_max_hp: float) -> void:
	var local_origin: Vector2 = _local_origin_pixels_fn.call()

	# 主基地受创血条（仅受损时显示在光柱底座上方，保持平实界面清爽）。
	if main_base_hp < main_base_max_hp and main_base_max_hp > 0.0 and _is_ground_active(Vector2.ZERO):
		var base_view := _projection.ground_to_view(-local_origin)
		var base_w := _projection.drawn_scale_at(base_view.y)
		var bar_pos := _projection.project_drawn(base_view) + Vector2(0.0, -58.0 * base_w)
		var bar_size := Vector2(44.0, 5.0) * base_w
		var ratio := clampf(main_base_hp / main_base_max_hp, 0.0, 1.0)
		var rect := Rect2(bar_pos - Vector2(bar_size.x * 0.5, 0.0), bar_size)
		StatusMeter.draw_meter(canvas, rect.grow(1.0), ratio, Color("#e75c59"))

	# 近场受伤暗影紧凑血条。
	for enemy: ShadowEnemy in _enemies.values():
		if enemy.dissipating or enemy.hp >= enemy.max_hp or not _is_ground_active(enemy.ground_pos):
			continue
		var enemy_view := _projection.ground_to_view(enemy.ground_pos - local_origin)
		var weight := _projection.drawn_scale_at(enemy_view.y)
		var head_pos := _projection.project_drawn(enemy_view) + Vector2(0.0, -49.0 * weight)
		var bar_w := 24.0 * weight
		var bar_h := maxf(2.2, 3.0 * weight)
		var frac := clampf(enemy.hp / maxf(1.0, enemy.max_hp), 0.0, 1.0)
		var bar_rect := Rect2(head_pos - Vector2(bar_w * 0.5, 0.0), Vector2(bar_w, bar_h))
		StatusMeter.draw_meter(canvas, bar_rect.grow(1.0), frac, Color("#b87de4"))

	# 机枪塔曳光弹道。
	for tracer in _tracers:
		var p0_g := tracer.from_ground - local_origin
		var p1_g := tracer.to_ground - local_origin
		var v0 := _projection.ground_to_view(p0_g)
		var v1 := _projection.ground_to_view(p1_g)
		var w0 := _projection.drawn_scale_at(v0.y)
		var w1 := _projection.drawn_scale_at(v1.y)
		var s0 := _projection.project_drawn(v0) + Vector2(0.0, -14.0 * w0)
		var s1 := _projection.project_drawn(v1) + Vector2(0.0, -20.0 * w1)
		var alpha := 1.0 - clampf(tracer.age / tracer.duration, 0.0, 1.0)
		canvas.draw_line(s0, s1, Color(1.0, 0.72, 0.24, 0.36 * alpha), 3.0 * w0, true)
		canvas.draw_line(s0, s1, Color(1.0, 0.96, 0.74, 0.96 * alpha), 1.2 * w0, true)

	# 命中火花与暗影击杀/消散紫烟。
	for puff in _puffs:
		if not _is_ground_active(puff.ground_pos):
			continue
		var v := _projection.ground_to_view(puff.ground_pos - local_origin)
		var w := _projection.drawn_scale_at(v.y)
		var t := clampf(puff.age / puff.duration, 0.0, 1.0)
		var pos := _projection.project_drawn(v) + Vector2(0.0, (-14.0 - 14.0 * t) * w)
		var radius := lerpf(3.0, puff.base_radius, t) * w
		var col := puff.tint
		col.a *= (1.0 - t)
		canvas.draw_circle(pos, radius, col)


func _begin_daytime_dissipation() -> void:
	_reset_base_pulse()
	if _enemies.is_empty():
		return
	for enemy: ShadowEnemy in _enemies.values():
		enemy.dissipating = true
		enemy.dissipate_progress = 0.0
	if _on_alert_fn.is_valid():
		_on_alert_fn.call(0, "天亮了，暗影散去")


## 以第一个可刷怪的夜晚为零点。午夜以后仍属于同一晚，暂停和读档不重复叠加。
func _night_growth() -> int:
	return maxi(0, _active_night_index - enemy_start_night)


func attack_now() -> float:
	var raw := shadow_attack_damage + _night_growth() * attack_per_night
	return roundf(raw * pow(ATTACK_MULTIPLIER, difficulty))


func _spawn_night_wave(night_idx: int) -> void:
	if get_enemy_count() >= max_active_enemies:
		return
	var base_targets := _collect_base_targets()
	if base_targets.is_empty():
		return
	var anchor: Dictionary = base_targets[_rng.randi_range(0, base_targets.size() - 1)]
	var anchor_ground: Vector2 = anchor["ground"]
	var territory_half := float(maxi(1, _territory_system.territory_chunks_side) * Generator.SIDE) * 0.5 if _territory_system != null else 24.0
	var zone_center := Vector2.ZERO
	var found_zone := false
	for _attempt in range(36):
		var angle := _rng.randf_range(0.0, TAU)
		var dist_cells := territory_half + _rng.randf_range(6.0, 22.0)
		var cand_ground := anchor_ground + Vector2(cos(angle), sin(angle)) * (dist_cells * CELL_SIZE)
		var cand_cell := _ground_to_cell(cand_ground)
		if _territory_system == null or not _territory_system.is_cell_in_any_territory(cand_cell):
			zone_center = (Vector2(cand_cell) + Vector2(0.5, 0.5)) * CELL_SIZE
			found_zone = true
			break
	if not found_zone:
		return

	var raw_count := wave_base_count + maxi(0, night_idx - enemy_start_night) * wave_count_per_night
	var scaled := roundi(raw_count * pow(COUNT_MULTIPLIER, difficulty))
	var spawn_count := mini(clampi(scaled, 1, maxi(1, wave_max_count)), maxi(0, max_active_enemies - get_enemy_count()))
	var target_points: Array[Vector2] = []
	for t: Dictionary in base_targets:
		target_points.append(t["ground"] as Vector2)

	for _i in range(spawn_count):
		var spawn_ground := zone_center
		for _j in range(8):
			var off := Vector2(_rng.randf_range(-3.0, 3.0), _rng.randf_range(-3.0, 3.0)) * CELL_SIZE
			var test_ground := zone_center + off
			var test_cell := _ground_to_cell(test_ground)
			if _territory_system == null or not _territory_system.is_cell_in_any_territory(test_cell):
				spawn_ground = test_ground
				break
		var picked_idx := pick_weighted_target_index(spawn_ground, target_points, _rng.randf())
		var picked_base: Dictionary = base_targets[picked_idx]
		var enemy := ShadowEnemy.new()
		enemy.id = _next_enemy_id
		_next_enemy_id += 1
		enemy.ground_pos = spawn_ground
		enemy.max_hp = maxf(1.0, shadow_max_health + _night_growth() * health_per_night)
		enemy.hp = enemy.max_hp
		enemy.target_base_id = String(picked_base["id"])
		enemy.target_ground = picked_base["ground"] as Vector2
		enemy.anim_time = _rng.randf_range(0.0, 1.0)
		_face_vector(enemy, enemy.target_ground - enemy.ground_pos)
		_enemies[enemy.id] = enemy
		_sync_enemy_view(enemy)


func _collect_base_targets() -> Array[Dictionary]:
	if _territory_system != null:
		var list: Array[Dictionary] = []
		for info: Dictionary in _territory_system.get_all_bases_info():
			var cell: Vector2i = info["cell"]
			var ground := Vector2.ZERO if bool(info["is_main"]) else (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE
			list.append({"id": String(info["id"]), "ground": ground})
		return list
	return [{"id": "main", "ground": Vector2.ZERO}]


func _refresh_enemy_target(enemy: ShadowEnemy, base_targets: Array[Dictionary]) -> void:
	for entry: Dictionary in base_targets:
		if String(entry["id"]) == enemy.target_base_id:
			enemy.target_ground = entry["ground"] as Vector2
			return
	if base_targets.is_empty():
		enemy.target_base_id = "main"
		enemy.target_ground = Vector2.ZERO
		return
	var target_points: Array[Vector2] = []
	for t: Dictionary in base_targets:
		target_points.append(t["ground"] as Vector2)
	var idx := pick_weighted_target_index(enemy.ground_pos, target_points, _rng.randf())
	var next_base := base_targets[idx]
	enemy.target_base_id = String(next_base["id"])
	enemy.target_ground = next_base["ground"] as Vector2


func _probe_cell(cell: Vector2i) -> Dictionary:
	var coord := Generator.cell_to_chunk(cell)
	if not _chunk_structure_cache.has(coord):
		_chunk_structure_cache[coord] = _build_system.get_chunk_structure_index(coord) if _build_system != null else {}
	var chunk_map: Dictionary = _chunk_structure_cache[coord]
	var hit: Variant = chunk_map.get(cell)
	return hit as Dictionary if hit is Dictionary else {}


func _find_blocking_wall(ground_pos: Vector2, dir: Vector2) -> Vector2i:
	var candidates: Array[Vector2i] = [
		_ground_to_cell(ground_pos + dir * 18.0),
		_ground_to_cell(ground_pos),
	]
	for cell in candidates:
		var info := _probe_cell(cell)
		if not info.is_empty() and StructureCatalog.is_wall_like(int(info["structure_id"])):
			return info["root"] as Vector2i
	return Vector2i(2147483647, 2147483647)


func _find_nearby_facility(ground_pos: Vector2, dir: Vector2) -> Vector2i:
	var probe_cells: Array[Vector2i] = [
		_ground_to_cell(ground_pos),
		_ground_to_cell(ground_pos + dir * 20.0),
	]
	var cur := probe_cells[0]
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx != 0 or dy != 0:
				probe_cells.append(cur + Vector2i(dx, dy))
	var max_dist_sq := 28.0 * 28.0
	for cell in probe_cells:
		var info := _probe_cell(cell)
		if info.is_empty():
			continue
		var sid := int(info["structure_id"])
		if sid == StructureCatalog.Id.NONE or StructureCatalog.is_wall_like(sid):
			continue
		if sid == StructureCatalog.Id.SAPLING or sid == StructureCatalog.Id.GROWN_TREE:
			continue
		var cell_center := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE
		if ground_pos.distance_squared_to(cell_center) <= max_dist_sq:
			return info["root"] as Vector2i
	return Vector2i(2147483647, 2147483647)


func _hit_structure_as_enemy(root: Vector2i) -> void:
	if _mining_system == null or (_is_game_over_fn.is_valid() and bool(_is_game_over_fn.call())):
		return
	# 必须在结算破坏前采样哨塔监控状态：若本击拆除了最后一座哨塔或切断其供电，摧毁告警仍应弹出。
	var was_monitored := _power_system != null and _power_system.is_cell_in_watchtower_range(root, watchtower_chunks_side)
	var result := _mining_system.apply_enemy_structure_damage(root, attack_now())
	if not bool(result.get("hit", false)):
		return
	var sid := int(result["structure_id"])
	var destroyed := bool(result.get("destroyed", false))
	if destroyed:
		_chunk_structure_cache.erase(Generator.cell_to_chunk(root))
	_emit_structure_alert(root, sid, destroyed, was_monitored)


## 根据目标类型、是否为主领地及命中前采样到的通电哨塔监控状态，发出三级告警。
func _emit_structure_alert(root: Vector2i, structure_id: int, destroyed: bool, was_monitored: bool) -> void:
	if not _on_alert_fn.is_valid():
		return
	if structure_id == StructureCatalog.Id.SUB_BASE:
		# 分基地属于基地相关设施：不受哨塔范围限制，受击或被毁直接触发二级告警。
		var msg := "分基地被毁" if destroyed else "分基地受袭"
		_on_alert_fn.call(2, "%s (%d, %d)" % [msg, root.x, root.y])
		return

	if not was_monitored:
		return

	if StructureCatalog.is_wall_like(structure_id):
		if not destroyed:
			return
		var in_main := _territory_system != null and _territory_system.is_cell_in_main_territory(root)
		if in_main:
			_on_alert_fn.call(2, "主领地城墙被毁 (%d, %d)" % [root.x, root.y])
		else:
			_on_alert_fn.call(1, "分领地城墙被毁 (%d, %d)" % [root.x, root.y])
		return

	var item_def := BuildSystem.item_for_structure_id(structure_id)
	var label := item_def.display_name if item_def != null else "设施"
	var action := "被毁" if destroyed else "受袭"
	_on_alert_fn.call(1, "%s%s (%d, %d)" % [label, action, root.x, root.y])


func _face_vector(enemy: ShadowEnemy, dir: Vector2) -> void:
	if dir.y < -0.08:
		enemy.facing_back = true
	elif dir.y > 0.08:
		enemy.facing_back = false
	if dir.x < -0.05:
		enemy.facing_left = true
	elif dir.x > 0.05:
		enemy.facing_left = false


func _is_ground_active(ground_pos: Vector2) -> bool:
	if not _is_cell_active_fn.is_valid():
		return false
	return bool(_is_cell_active_fn.call(_ground_to_cell(ground_pos)))


func _sync_enemy_view(enemy: ShadowEnemy) -> void:
	if not _is_ground_active(enemy.ground_pos):
		_free_enemy_view(enemy)
		return
	if enemy.view == null:
		_create_enemy_view(enemy)
	if enemy.view == null:
		return

	var local_origin: Vector2 = _local_origin_pixels_fn.call()
	var local_ground := enemy.ground_pos - local_origin
	var view_pos := _projection.ground_to_view(local_ground)
	if enemy.dissipating:
		enemy.view.position = view_pos + Vector2(0.0, -enemy.dissipate_progress * 18.0)
	else:
		enemy.view.position = view_pos
	enemy.view.reset_physics_interpolation()

	_ensure_shadow_frames()
	var frames := _shadow_back_frames if enemy.facing_back else _shadow_front_frames
	if not frames.is_empty():
		var frame_idx := int(floor(enemy.anim_time * 7.5)) % frames.size()
		enemy.sprite.texture = frames[frame_idx]
	enemy.sprite.flip_h = enemy.facing_left
	if enemy.contact_shadow != null:
		var squash := Vector2(1.0, _projection.y_scale)
		enemy.contact_shadow.scale = squash

	var mod := Color.WHITE
	if enemy.hit_flash > 0.0:
		mod = Color(1.55, 1.15, 1.75, 1.0)
	if enemy.dissipating:
		mod.a = clampf(1.0 - enemy.dissipate_progress, 0.0, 1.0)
	enemy.view.modulate = mod

	if _cull_padding_fn.is_valid():
		var padding: Vector2 = _cull_padding_fn.call()
		WorldProjection.set_visual_bounds(enemy.sprite, enemy.sprite.get_rect(), padding)


func _create_enemy_view(enemy: ShadowEnemy) -> void:
	if _objects_layer == null or enemy.view != null:
		return
	var root := Node2D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	var contact := Polygon2D.new()
	contact.polygon = _contact_circle
	contact.color = Color(0.08, 0.03, 0.14, 0.44)
	contact.z_index = -1
	root.add_child(contact)

	_ensure_shadow_frames()
	var sprite := Sprite2D.new()
	if not _shadow_front_frames.is_empty():
		sprite.texture = _shadow_front_frames[0]
	sprite.centered = false
	sprite.offset = Vector2(-18.0, -44.0)
	sprite.material = _sprite_material
	root.add_child(sprite)

	_objects_layer.add_child(root)
	enemy.view = root
	enemy.sprite = sprite
	enemy.contact_shadow = contact


func _free_enemy_view(enemy: ShadowEnemy) -> void:
	if enemy.view != null:
		if enemy.view.get_parent() == _objects_layer:
			_objects_layer.remove_child(enemy.view)
		enemy.view.queue_free()
		enemy.view = null
		enemy.sprite = null
		enemy.contact_shadow = null


func _spawn_puff(ground_pos: Vector2, radius: float, tint: Color) -> void:
	var puff := ShadowPuff.new()
	puff.ground_pos = ground_pos
	puff.base_radius = radius
	puff.tint = tint
	_puffs.append(puff)


static func _ensure_shadow_frames() -> void:
	if not _shadow_back_frames.is_empty() and not _shadow_front_frames.is_empty():
		return
	if _shadow_back_frames.is_empty():
		for path in SHADOW_BACK_PATHS:
			var tex := ItemDefinition.load_texture_from_res(path)
			if tex != null:
				_shadow_back_frames.append(tex)
	if _shadow_front_frames.is_empty():
		for path in SHADOW_FRONT_PATHS:
			var tex := ItemDefinition.load_texture_from_res(path)
			if tex != null:
				_shadow_front_frames.append(tex)


static func _ground_to_cell(ground_pos: Vector2) -> Vector2i:
	return Vector2i(floori(ground_pos.x / CELL_SIZE), floori(ground_pos.y / CELL_SIZE))
