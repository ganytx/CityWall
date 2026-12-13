extends RefCounted
## 管理基地工业设施（子弹工厂、砖厂）的限速生产、停电自动暂停与闪电标志、地面避障横平竖直蓝色电线，
## 以及防御设施（机枪塔，弹容量 10、可旋转炮头、自动装填与对外射击接口）。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const TerritorySystem = preload("res://scenes/chunk_world/territory_system.gd")
const PowerSystem = preload("res://scenes/chunk_world/power_system.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")
const StructureCatalog = preload("res://scenes/chunk_world/structure_catalog.gd")

signal state_changed

const SID_STONE_WALL: int = StructureCatalog.Id.STONE_WALL
const SID_BULLET_FACTORY: int = StructureCatalog.Id.BULLET_FACTORY
const SID_BRICK_FACTORY: int = StructureCatalog.Id.BRICK_FACTORY
const SID_MACHINE_GUN: int = StructureCatalog.Id.MACHINE_GUN

const CELL_SIZE: float = float(Generator.CELL_SIZE)
const WIRE_SEARCH_MARGIN := 3
const PULSE_DURATION: float = 0.36
const REPAIR_LINK_TTL: float = 1.4
const LINE_SEGMENTS: int = 6

class FactoryState:
	var root: Vector2i
	var kind: int
	var buffer: int = 0
	var produce_timer: float = 0.0
	var supply_timer: float = 0.0
	var rr_index: int = 0
	var paused: bool = false
	var last_visual_paused: int = -1


class TurretState:
	var cell: Vector2i
	var ammo: int = 0
	var aim_angle: float = 0.0
	var sweep_phase: float = 0.0
	var fire_cooldown: float = 0.0
	var engaged: bool = false
	# 覆盖是从基地清单派生的状态，不写存档。建造、读档和领土变动时更新。
	var in_territory: bool = true


class RepairLink:
	var factory_root: Vector2i
	var wall_cell: Vector2i
	var ttl: float = 0.0


class SupplyPulse:
	var from_cell: Vector2i
	var from_offset: Vector2
	var to_cell: Vector2i
	var to_offset: Vector2
	var path_cells: Array[Vector2i] = []
	var progress: float = 0.0
	var duration: float = PULSE_DURATION
	var is_repair: bool = false


## ChunkWorld 传入缩放后的画布高度，单位为透视前的逻辑像素。
var factory_height_px: float
## 工厂蓝线覆盖范围边长（单位：区块，默认 2×2 区块 = 32×32 格），由 ChunkWorld Inspector 同步。
var factory_supply_chunks_side: int = 2
var bullet_produce_interval: float = 2.0
var bullet_copper_cost: int = 1
var bullet_batch_output: int = 5
var bullet_buffer_max: int = 30
var bullet_supply_interval: float = 0.4

var brick_produce_interval: float = 2.5
var brick_stone_cost: int = 1
var brick_batch_output: int = 1
var brick_buffer_max: int = 20
var brick_repair_interval: float = 0.8
var brick_heal_amount: float = 10.0

var machine_gun_max_ammo: int = 10
var turret_sweep_speed: float = 0.65
var turret_range_cells: float = 10.0
var turret_fire_interval: float = 0.40
var turret_bullet_damage: float = 12.0

var _lines_node: Node2D
var _ground_wires_node: Node2D
var _projection: WorldProjection
var _power_system: PowerSystem
var _territory_system: TerritorySystem
var _base_inventory: Inventory
var _local_ground_fn: Callable
var _get_damaged_walls_fn: Callable
var _repair_wall_fn: Callable
var _sync_turret_visual_fn: Callable
var _sync_factory_visual_fn: Callable
var _is_cell_active_fn: Callable
var _is_obstacle_fn: Callable

var _factories: Dictionary[Vector2i, FactoryState] = {}
var _turrets: Dictionary[Vector2i, TurretState] = {}
var _active_stone_walls: Dictionary[Vector2i, bool] = {}
var _unprotected_walls: Dictionary[Vector2i, bool] = {}
var _repair_links: Dictionary[Vector2i, RepairLink] = {}
var _pulses: Array[SupplyPulse] = []
var _wire_paths: Dictionary[String, Array] = {}
var _brick_wall_anchors: Dictionary[Vector2i, Array] = {}
var _wire_paths_dirty: bool = true
var _fx_time: float = 0.0
var _lines_dirty: bool = false
var _save_dirty: bool = false


func configure(
	lines_node: Node2D,
	projection: WorldProjection,
	power_system: PowerSystem,
	base_inventory: Inventory,
	local_ground_fn: Callable,
	get_damaged_walls_fn: Callable,
	repair_wall_fn: Callable,
	sync_turret_visual_fn: Callable,
	territory_system: TerritorySystem,
	sync_factory_visual_fn: Callable = Callable(),
	is_cell_active_fn: Callable = Callable()
) -> void:
	_lines_node = lines_node
	_projection = projection
	_power_system = power_system
	_territory_system = territory_system
	_base_inventory = base_inventory
	_local_ground_fn = local_ground_fn
	_get_damaged_walls_fn = get_damaged_walls_fn
	_repair_wall_fn = repair_wall_fn
	_sync_turret_visual_fn = sync_turret_visual_fn
	_sync_factory_visual_fn = sync_factory_visual_fn
	_is_cell_active_fn = is_cell_active_fn


## 绑定地面铺设层画布与纯内存占地判定回调，供横平竖直蓝色电线避障布线与脉冲绘制。
func set_ground_wires_layer(ground_wires_node: Node2D, is_obstacle_fn: Callable) -> void:
	_ground_wires_node = ground_wires_node
	_is_obstacle_fn = is_obstacle_fn
	invalidate_wire_paths()


## 远处预载不会改变本地线路。只在新数据可能改变某座工厂的寻路结果时使缓存失效。
## 跨界大树的根格可能在相邻区块，查询时额外覆盖一格。
func on_chunk_available(origin: Vector2i) -> void:
	if _wire_paths_dirty:
		return
	var area := Rect2i(origin, Vector2i.ONE * Generator.SIDE).grow(1)
	for root: Vector2i in _factories:
		if supply_rect_for_factory(root).grow(WIRE_SEARCH_MARGIN).intersects(area):
			invalidate_wire_paths()
			return


func invalidate_wire_paths() -> void:
	_wire_paths_dirty = true
	if _ground_wires_node != null:
		_ground_wires_node.queue_redraw()


## 领土变化只刷新派生状态。离屏机枪也保留弹药，重获覆盖后就能恢复索敌和供弹。
func on_territory_changed() -> void:
	for t: TurretState in _turrets.values():
		t.in_territory = _turret_has_territory(t.cell)
		if not t.in_territory:
			t.engaged = false
	invalidate_wire_paths()


func _turret_has_territory(cell: Vector2i) -> bool:
	return _territory_system == null or _territory_system.allows_device_operation(cell, SID_MACHINE_GUN)


func is_factory_powered(root: Vector2i) -> bool:
	return _power_system != null and _power_system.is_powered(root)


func is_factory_effectively_paused(root: Vector2i) -> bool:
	var f: FactoryState = _factories.get(root)
	return f == null or f.paused or not is_factory_powered(root)


func sync_all_factory_visuals() -> void:
	for f: FactoryState in _factories.values():
		_sync_single_factory_visual(f)
	_lines_dirty = true
	if _lines_node != null:
		_lines_node.queue_redraw()
	if _ground_wires_node != null:
		_ground_wires_node.queue_redraw()


func register_structure(root: Vector2i, structure_id: int) -> void:
	if structure_id == SID_BULLET_FACTORY or structure_id == SID_BRICK_FACTORY:
		if not _factories.has(root) or _factories[root].kind != structure_id:
			var f := FactoryState.new()
			f.root = root
			f.kind = structure_id
			_factories[root] = f
			_sync_single_factory_visual(f)
			_mark_topology_dirty(true)
		else:
			_sync_single_factory_visual(_factories[root])
			_lines_dirty = true
	elif structure_id == SID_MACHINE_GUN:
		if not _turrets.has(root):
			var t := TurretState.new()
			t.cell = root
			t.in_territory = _turret_has_territory(root)
			t.sweep_phase = float((root.x * 73 + root.y * 139) & 0xff) * 0.025
			t.aim_angle = 0.35 * sin(t.sweep_phase)
			_turrets[root] = t
			_sync_single_turret_visual(t)
			_mark_topology_dirty(true)
		else:
			_sync_single_turret_visual(_turrets[root])
			_lines_dirty = true
	elif StructureCatalog.is_wall_like(structure_id):
		register_active_wall(root)


func unregister_structure(root: Vector2i, structure_id: int) -> void:
	if structure_id == SID_BULLET_FACTORY or structure_id == SID_BRICK_FACTORY:
		if _factories.erase(root):
			_repair_links.erase(root)
			_mark_topology_dirty(true)
	elif structure_id == SID_MACHINE_GUN:
		if _turrets.erase(root):
			_mark_topology_dirty(true)
	elif StructureCatalog.is_wall_like(structure_id):
		_active_stone_walls.erase(root)
		if _unprotected_walls.erase(root):
			_mark_topology_dirty(true)
		else:
			_lines_dirty = true


func register_active_wall(cell: Vector2i) -> void:
	if not _active_stone_walls.has(cell):
		_active_stone_walls[cell] = true
		_lines_dirty = true
		invalidate_wire_paths()


func unregister_active_wall(cell: Vector2i) -> void:
	if _active_stone_walls.erase(cell):
		_lines_dirty = true
		invalidate_wire_paths()


func toggle_factory_paused(root: Vector2i) -> bool:
	var f: FactoryState = _factories.get(root)
	if f == null:
		return false
	f.paused = not f.paused
	_sync_single_factory_visual(f)
	_mark_topology_dirty(true)
	return true


func is_factory_paused(root: Vector2i) -> bool:
	var f: FactoryState = _factories.get(root)
	return f != null and f.paused


func toggle_wall_protection(cell: Vector2i) -> bool:
	if not _active_stone_walls.has(cell):
		return false
	if _unprotected_walls.has(cell):
		_unprotected_walls.erase(cell)
	else:
		_unprotected_walls[cell] = true
	_mark_topology_dirty(true)
	return true


func is_wall_unprotected(cell: Vector2i) -> bool:
	return _unprotected_walls.has(cell)


func is_wall_covered_by_brick_factory(cell: Vector2i) -> bool:
	for root: Vector2i in _factories:
		var f := _factories[root]
		if f.kind != SID_BRICK_FACTORY or f.paused:
			continue
		if _power_system == null or not _power_system.is_powered(root):
			continue
		if supply_rect_for_factory(root).has_point(cell):
			return true
	return false


func is_wall_protected(cell: Vector2i) -> bool:
	return not _unprotected_walls.has(cell) and is_wall_covered_by_brick_factory(cell)


## 返回指定 2×2 工厂的蓝线覆盖网格矩形（默认 2×2 区块 = 32×32 格，以工厂为中心）。
func supply_rect_for_factory(root: Vector2i) -> Rect2i:
	var side_cells := maxi(2, factory_supply_chunks_side) * Generator.SIDE
	@warning_ignore("integer_division")
	var half_pad := (side_cells - 2) / 2
	return Rect2i(root - Vector2i(half_pad, half_pad), Vector2i(side_cells, side_cells))


func get_bullet_factory_targets(factory_root: Vector2i) -> Array[Vector2i]:
	var rect := supply_rect_for_factory(factory_root)
	var result: Array[Vector2i] = []
	for cell: Vector2i in _turrets:
		if _turrets[cell].in_territory and rect.has_point(cell):
			result.append(cell)
	result.sort()
	return result


func advance(delta: float) -> void:
	_fx_time += delta
	var b_prod_interval := maxf(0.2, bullet_produce_interval)
	var b_sup_interval := maxf(0.1, bullet_supply_interval)
	var k_prod_interval := maxf(0.2, brick_produce_interval)
	var k_rep_interval := maxf(0.1, brick_repair_interval)
	var turret_cap := maxi(1, machine_gun_max_ammo)

	for root: Vector2i in _factories:
		var f: FactoryState = _factories[root]
		var powered_now := is_factory_powered(root)
		var visual_flag := 1 if (f.paused or not powered_now) else 0
		if f.last_visual_paused != visual_flag:
			_sync_single_factory_visual(f)
			_lines_dirty = true
			if _ground_wires_node != null:
				_ground_wires_node.queue_redraw()
		# 无电或手动停产时暂停消耗与产出，保留当前库存与计时；重新接电后可自动继续。
		if f.paused or not powered_now:
			continue
		if f.kind == SID_BULLET_FACTORY:
			if f.buffer + bullet_batch_output <= bullet_buffer_max:
				f.produce_timer += delta
				if f.produce_timer >= b_prod_interval:
					if _base_inventory != null and _base_inventory.try_consume(&"copper", bullet_copper_cost):
						f.produce_timer -= b_prod_interval
						f.buffer += bullet_batch_output
						_save_dirty = true
					else:
						f.produce_timer = b_prod_interval
			else:
				f.produce_timer = 0.0

			if f.buffer > 0:
				f.supply_timer += delta
				if f.supply_timer >= b_sup_interval:
					var targets := get_bullet_factory_targets(root)
					var fed := false
					if not targets.is_empty():
						var n := targets.size()
						for offset in range(n):
							var idx := (f.rr_index + offset) % n
							var t_cell := targets[idx]
							var turret: TurretState = _turrets.get(t_cell)
							if turret != null and turret.ammo < turret_cap:
								turret.ammo += 1
								f.buffer -= 1
								f.rr_index = (idx + 1) % n
								_spawn_pulse(root, Vector2(1.0, 1.0), t_cell, Vector2(0.5, 0.5), false)
								_sync_single_turret_visual(turret)
								_save_dirty = true
								fed = true
								break
					f.supply_timer = 0.0 if fed else minf(f.supply_timer, b_sup_interval)
			else:
				f.supply_timer = 0.0

		elif f.kind == SID_BRICK_FACTORY:
			if f.buffer + brick_batch_output <= brick_buffer_max:
				f.produce_timer += delta
				if f.produce_timer >= k_prod_interval:
					if _base_inventory != null and _base_inventory.try_consume(&"stone", brick_stone_cost):
						f.produce_timer -= k_prod_interval
						f.buffer += brick_batch_output
						_save_dirty = true
					else:
						f.produce_timer = k_prod_interval
			else:
				f.produce_timer = 0.0

			if f.buffer > 0 and _get_damaged_walls_fn.is_valid() and _repair_wall_fn.is_valid():
				f.supply_timer += delta
				if f.supply_timer >= k_rep_interval:
					var supply_rect := supply_rect_for_factory(root)
					var damaged_raw: Variant = _get_damaged_walls_fn.call()
					var target_wall := _pick_nearest_damaged_wall(root, supply_rect, damaged_raw)
					var repaired := false
					if target_wall != Vector2i(2147483647, 2147483647):
						if bool(_repair_wall_fn.call(target_wall, brick_heal_amount)):
							f.buffer -= 1
							var link: RepairLink = _repair_links.get(root)
							if link == null:
								link = RepairLink.new()
								link.factory_root = root
								_repair_links[root] = link
							link.wall_cell = target_wall
							link.ttl = REPAIR_LINK_TTL
							invalidate_wire_paths()
							_spawn_pulse(root, Vector2(1.0, 1.0), target_wall, Vector2(0.5, 0.5), true)
							_lines_dirty = true
							_save_dirty = true
							repaired = true
					f.supply_timer = 0.0 if repaired else minf(f.supply_timer, k_rep_interval)
			else:
				f.supply_timer = 0.0

	for cell: Vector2i in _turrets:
		var t: TurretState = _turrets[cell]
		# 机枪只看弹药，子弹厂仍需通电生产与补给。
		if t.in_territory and t.ammo > 0 and not t.engaged:
			t.sweep_phase = fmod(t.sweep_phase + delta * turret_sweep_speed, TAU)
			t.aim_angle = 0.48 * sin(t.sweep_phase)
		_sync_single_turret_visual(t)

	for factory_root: Vector2i in _repair_links.keys():
		var link := _repair_links[factory_root]
		link.ttl -= delta
		if link.ttl <= 0.0:
			_repair_links.erase(factory_root)
		_lines_dirty = true

	for i in range(_pulses.size() - 1, -1, -1):
		var pulse := _pulses[i]
		pulse.progress += delta
		_lines_dirty = true
		if pulse.progress >= pulse.duration:
			_pulses.remove_at(i)

	var has_visuals := (
		_lines_dirty
		or not _factories.is_empty()
		or not _pulses.is_empty()
		or not _repair_links.is_empty()
		or not _active_stone_walls.is_empty()
	)
	if has_visuals:
		_lines_dirty = false
		if _lines_node != null:
			_lines_node.queue_redraw()
		if _ground_wires_node != null:
			_ground_wires_node.queue_redraw()


## 推进机枪塔自动索敌与开火：有弹药时在逻辑世界坐标系下锁定射程内最近暗影并消耗 1 发子弹。
func advance_turret_combat(delta: float, find_target_fn: Callable, damage_enemy_fn: Callable, on_shot_fn: Callable = Callable()) -> void:
	if not find_target_fn.is_valid() or not damage_enemy_fn.is_valid():
		return
	var range_px := maxf(1.0, turret_range_cells) * CELL_SIZE
	var cooldown_step := maxf(0.08, turret_fire_interval)
	for cell: Vector2i in _turrets:
		var t: TurretState = _turrets[cell]
		if not t.in_territory:
			continue
		if t.fire_cooldown > 0.0:
			t.fire_cooldown = maxf(0.0, t.fire_cooldown - delta)
		if t.ammo <= 0:
			t.engaged = false
			continue
		var gun_world_ground := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE
		var target_v: Variant = find_target_fn.call(gun_world_ground, range_px)
		var target: Dictionary = target_v if target_v is Dictionary else {}
		if target.is_empty():
			t.engaged = false
			continue
		t.engaged = true
		var target_pos: Vector2 = target["ground_pos"]
		t.aim_angle = (target_pos - gun_world_ground).angle()
		if t.fire_cooldown <= 0.0:
			t.ammo -= 1
			t.fire_cooldown = cooldown_step
			damage_enemy_fn.call(int(target["id"]), turret_bullet_damage)
			if on_shot_fn.is_valid():
				on_shot_fn.call(gun_world_ground, target_pos)
			_save_dirty = true
		_sync_single_turret_visual(t)


## 为后续怪物战斗预留的机枪塔开火接口：有弹时转向目标逻辑像素并消耗 1 发子弹。
func try_fire_at(cell: Vector2i, target_ground: Vector2) -> bool:
	var t: TurretState = _turrets.get(cell)
	if t == null or not t.in_territory or t.ammo <= 0:
		return false
	var gun_ground: Vector2 = _local_ground_fn.call(cell) + Vector2(0.5, 0.5) * CELL_SIZE
	t.aim_angle = (target_ground - gun_ground).angle()
	t.ammo -= 1
	_sync_single_turret_visual(t)
	_save_dirty = true
	return true


func get_turret_ammo(cell: Vector2i) -> int:
	var t: TurretState = _turrets.get(cell)
	return t.ammo if t != null else 0


func get_debug_text(root: Vector2i) -> String:
	var f: FactoryState = _factories.get(root)
	if f != null:
		var powered_now := is_factory_powered(root)
		var state_note := "运行中"
		if _power_system != null and _power_system.is_outside_operating_area(root):
			state_note = "领土外 · 停机"
		elif not powered_now:
			state_note = "未通电 · 已停产" if f.paused else "未通电 · 已暂停"
		elif f.paused:
			state_note = "已停产"
		if f.kind == SID_BULLET_FACTORY:
			var linked := get_bullet_factory_targets(root).size()
			return "%s · 子弹 %d/%d · 机枪 %d" % [state_note, f.buffer, bullet_buffer_max, linked]
		return "%s · 砖块 %d/%d" % [state_note, f.buffer, brick_buffer_max]
	var t: TurretState = _turrets.get(root)
	if t != null:
		var ammo_note := "弹药 %d/%d" % [t.ammo, maxi(1, machine_gun_max_ammo)]
		return ammo_note if t.in_territory else "领土外 · 停机 · " + ammo_note
	if _active_stone_walls.has(root):
		if _unprotected_walls.has(root):
			return "未保护"
		if is_wall_covered_by_brick_factory(root):
			return "受砖厂保护"
		return "可受保护"
	return ""


## 绘制地面之上的工厂层反馈：4×4 地板预览、供电闪电符号、无电/手动停产特效与受保护石墙微粒；
## 工厂与设施之间的连接已改至地面层（draw_factory_ground_wires），此处不再绘制空中蓝线。
func draw_factory_lines(canvas: Node2D, pad_preview: Dictionary) -> void:
	var pad_root_v: Variant = pad_preview.get("root")
	if bool(pad_preview.get("visible", false)) and pad_root_v is Vector2i:
		var root: Vector2i = pad_root_v
		var pad_rect := Rect2i(root - Vector2i.ONE, Vector2i(4, 4))
		var valid_pad := bool(pad_preview.get("valid_pad", false))
		var pad_color := Color(0.42, 0.90, 0.58, 0.72) if valid_pad else Color(0.96, 0.52, 0.34, 0.72)
		_draw_projected_cell_rect(canvas, pad_rect, pad_color, 1.5)

	for root: Vector2i in _factories:
		var f: FactoryState = _factories[root]
		var root_active: bool = not _is_cell_active_fn.is_valid() or bool(_is_cell_active_fn.call(root))
		if not root_active:
			continue
		var powered_now := is_factory_powered(root)
		if not powered_now:
			# 无电自动进入暂停状态，显示暂停标记与提示徽标。
			_draw_factory_pause_fx(canvas, root)
		elif f.paused:
			# 通电但手动右键停产：保留暂停徽标并在右上方展示缩小闪电符号表示电力已接入。
			_draw_factory_pause_fx(canvas, root)
			_draw_factory_power_icon(canvas, root, true)
		else:
			# 供电运行中：上方绘制发光闪电符号。
			_draw_factory_power_icon(canvas, root, false)

	_draw_protected_wall_particles(canvas)


## 在地面铺设层绘制避开占地物体的横平竖直蓝色电线与地上行进的补给脉冲。
func draw_factory_ground_wires(canvas: Node2D) -> void:
	_rebuild_wire_paths_if_dirty()

	for root: Vector2i in _factories:
		var f: FactoryState = _factories[root]
		var root_active: bool = not _is_cell_active_fn.is_valid() or bool(_is_cell_active_fn.call(root))
		var active_wire: bool = not f.paused and is_factory_powered(root)
		var targets: Array = []
		if f.kind == SID_BULLET_FACTORY:
			targets = get_bullet_factory_targets(root)
		elif _brick_wall_anchors.has(root):
			targets = _brick_wall_anchors[root]

		for target_v: Variant in targets:
			if not target_v is Vector2i:
				continue
			var t_cell: Vector2i = target_v
			if not root_active and _is_cell_active_fn.is_valid() and not bool(_is_cell_active_fn.call(t_cell)):
				continue
			var path_v: Variant = _wire_paths.get(_wire_key(root, t_cell))
			if not path_v is Array:
				continue
			var path_cells := path_v as Array
			if path_cells.size() < 2:
				continue
			_draw_ground_wire_path(canvas, path_cells, active_wire, 0.0)

	for factory_root: Vector2i in _repair_links:
		var link := _repair_links[factory_root]
		if _is_cell_active_fn.is_valid() and not bool(_is_cell_active_fn.call(link.factory_root)) and not bool(_is_cell_active_fn.call(link.wall_cell)):
			continue
		var path_cells := _get_or_build_wire_path(link.factory_root, link.wall_cell)
		if path_cells.size() < 2:
			continue
		var alpha := clampf(link.ttl / REPAIR_LINK_TTL, 0.25, 1.0)
		_draw_ground_wire_path(canvas, path_cells, true, alpha)

	for pulse in _pulses:
		if _is_cell_active_fn.is_valid() and not bool(_is_cell_active_fn.call(pulse.from_cell)) and not bool(_is_cell_active_fn.call(pulse.to_cell)):
			continue
		_draw_ground_pulse(canvas, pulse)


func pop_save_dirty() -> bool:
	var was_dirty := _save_dirty
	_save_dirty = false
	return was_dirty


func serialize() -> Dictionary:
	var factory_entries: Array = []
	for root: Vector2i in _factories:
		var f: FactoryState = _factories[root]
		factory_entries.append({
			"cell": [root.x, root.y],
			"kind": f.kind,
			"buffer": f.buffer,
			"produce_timer": f.produce_timer,
			"paused": f.paused,
		})
	var turret_entries: Array = []
	for cell: Vector2i in _turrets:
		var t: TurretState = _turrets[cell]
		turret_entries.append({
			"cell": [cell.x, cell.y],
			"ammo": t.ammo,
			"aim_angle": t.aim_angle,
		})
	var wall_entries: Array = []
	for cell: Vector2i in _unprotected_walls:
		wall_entries.append([cell.x, cell.y])
	return {
		"factories": factory_entries,
		"turrets": turret_entries,
		"unprotected_walls": wall_entries,
	}


func deserialize(data: Dictionary) -> bool:
	_factories.clear()
	_turrets.clear()
	_unprotected_walls.clear()
	_repair_links.clear()
	_pulses.clear()
	var f_raw: Variant = data.get("factories", [])
	var t_raw: Variant = data.get("turrets", [])
	var w_raw: Variant = data.get("unprotected_walls", [])
	if not f_raw is Array or not t_raw is Array or not w_raw is Array:
		return false
	for entry_v: Variant in f_raw:
		if not entry_v is Dictionary:
			return false
		var entry := entry_v as Dictionary
		var cell_arr: Variant = entry.get("cell")
		var kind := int(entry.get("kind", 0))
		if not cell_arr is Array or cell_arr.size() != 2 or kind not in [SID_BULLET_FACTORY, SID_BRICK_FACTORY]:
			return false
		var f := FactoryState.new()
		f.root = Vector2i(int(cell_arr[0]), int(cell_arr[1]))
		f.kind = kind
		f.buffer = maxi(0, int(entry.get("buffer", 0)))
		f.produce_timer = maxf(0.0, float(entry.get("produce_timer", 0.0)))
		f.paused = bool(entry.get("paused", false))
		_factories[f.root] = f
		_sync_single_factory_visual(f)
	for entry_v: Variant in t_raw:
		if not entry_v is Dictionary:
			return false
		var entry := entry_v as Dictionary
		var cell_arr: Variant = entry.get("cell")
		if not cell_arr is Array or cell_arr.size() != 2:
			return false
		var t := TurretState.new()
		t.cell = Vector2i(int(cell_arr[0]), int(cell_arr[1]))
		t.ammo = clampi(int(entry.get("ammo", 0)), 0, maxi(1, machine_gun_max_ammo))
		t.aim_angle = float(entry.get("aim_angle", 0.0))
		t.sweep_phase = float((t.cell.x * 73 + t.cell.y * 139) & 0xff) * 0.025
		t.in_territory = _turret_has_territory(t.cell)
		_turrets[t.cell] = t
	for cell_v: Variant in w_raw:
		if not cell_v is Array or cell_v.size() != 2:
			return false
		_unprotected_walls[Vector2i(int(cell_v[0]), int(cell_v[1]))] = true
	_save_dirty = false
	_lines_dirty = true
	invalidate_wire_paths()
	return true


func _pick_nearest_damaged_wall(factory_root: Vector2i, supply_rect: Rect2i, damaged_raw: Variant) -> Vector2i:
	if not damaged_raw is Array:
		return Vector2i(2147483647, 2147483647)
	var f_center := Vector2(factory_root) + Vector2(1.0, 1.0)
	var best_cell := Vector2i(2147483647, 2147483647)
	var best_dist_sq := INF
	for c_v: Variant in damaged_raw:
		if not c_v is Vector2i:
			continue
		var wall_cell: Vector2i = c_v
		if _unprotected_walls.has(wall_cell) or not supply_rect.has_point(wall_cell):
			continue
		var d_sq := f_center.distance_squared_to(Vector2(wall_cell) + Vector2(0.5, 0.5))
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_cell = wall_cell
	return best_cell


func _spawn_pulse(from_cell: Vector2i, from_off: Vector2, to_cell: Vector2i, to_off: Vector2, is_repair: bool) -> void:
	if _pulses.size() >= 64:
		return
	var p := SupplyPulse.new()
	p.from_cell = from_cell
	p.from_offset = from_off
	p.to_cell = to_cell
	p.to_offset = to_off
	p.is_repair = is_repair
	var path_arr := _get_or_build_wire_path(from_cell, to_cell)
	for step_v: Variant in path_arr:
		if step_v is Vector2i:
			p.path_cells.append(step_v as Vector2i)
	_pulses.append(p)


func _sync_single_turret_visual(t: TurretState) -> void:
	if not _sync_turret_visual_fn.is_valid():
		return
	_sync_turret_visual_fn.call(t.cell, t.aim_angle, t.ammo, maxi(1, machine_gun_max_ammo))


func _sync_single_factory_visual(f: FactoryState) -> void:
	var eff_paused := f.paused or not is_factory_powered(f.root)
	f.last_visual_paused = 1 if eff_paused else 0
	if _sync_factory_visual_fn.is_valid():
		_sync_factory_visual_fn.call(f.root, eff_paused)


func _ground_view_pos(cell: Vector2i, cell_offset: Vector2) -> Vector2:
	var local_corner: Vector2 = _local_ground_fn.call(cell)
	return _projection.ground_to_view(local_corner + cell_offset * CELL_SIZE)


func _project_offset_point(view_pos: Vector2, tip_offset_y: float) -> Vector2:
	var weight := _projection.drawn_scale_at(view_pos.y)
	return _projection.project_drawn(view_pos) + Vector2(0.0, tip_offset_y * weight)


func _draw_projected_segment(
	canvas: Node2D,
	view_a: Vector2,
	tip_a: float,
	view_b: Vector2,
	tip_b: float,
	color: Color,
	width: float
) -> void:
	var points := PackedVector2Array()
	points.resize(LINE_SEGMENTS + 1)
	for i in range(LINE_SEGMENTS + 1):
		var t := float(i) / float(LINE_SEGMENTS)
		var vm := view_a.lerp(view_b, t)
		points[i] = _project_offset_point(vm, lerpf(tip_a, tip_b, t))
	var mid_scale := _projection.drawn_scale_at((view_a.y + view_b.y) * 0.5)
	canvas.draw_polyline(points, color, maxf(0.8, width * mid_scale), true)


## 两格深的厂房以南缘为底边。徽标相对画布顶部保留原来的偏移，图标本身不跟随厂房放大。
func _factory_top_offset() -> float:
	return CELL_SIZE * _projection.y_scale - factory_height_px


func _draw_factory_pause_fx(canvas: Node2D, root: Vector2i) -> void:
	var v_base := _ground_view_pos(root, Vector2(1.0, 1.0))
	var s := _projection.drawn_scale_at(v_base.y)
	var pulse := 0.72 + 0.28 * sin(_fx_time * 3.8)
	var center := _project_offset_point(v_base, _factory_top_offset() + 8.0 - 1.5 * sin(_fx_time * 2.4))
	var badge_size := Vector2(14.0, 14.0) * s
	var badge_rect := Rect2(center - badge_size * 0.5, badge_size)
	canvas.draw_rect(badge_rect, Color(0.14, 0.06, 0.06, 0.88))
	canvas.draw_rect(badge_rect, Color(0.95, 0.42, 0.28, 0.92 * pulse), false, maxf(1.0, 1.1 * s))
	var bar_w := 2.6 * s
	var bar_h := 7.4 * s
	var gap := 2.4 * s
	var bar_c := Color(1.0, 0.66, 0.36, 0.95)
	canvas.draw_rect(Rect2(center + Vector2(-gap * 0.5 - bar_w, -bar_h * 0.5), Vector2(bar_w, bar_h)), bar_c)
	canvas.draw_rect(Rect2(center + Vector2(gap * 0.5, -bar_h * 0.5), Vector2(bar_w, bar_h)), bar_c)
	for i in range(2):
		var phase := fmod(_fx_time * 0.75 + float(i) * 0.5, 1.0)
		var drift := Vector2((-4.5 + float(i) * 9.0) * s, -phase * 14.0 * s)
		var a := sin(phase * PI) * 0.75
		canvas.draw_circle(center + Vector2(0.0, -7.0 * s) + drift, 1.6 * s, Color(0.95, 0.58, 0.32, a))


func _draw_factory_power_icon(canvas: Node2D, root: Vector2i, compact: bool) -> void:
	var v_base := _ground_view_pos(root, Vector2(1.0, 1.0))
	var s := _projection.drawn_scale_at(v_base.y)
	var bob := sin(_fx_time * 3.2) * 1.4
	var center := _project_offset_point(v_base, _factory_top_offset() + 2.0 + bob)
	var icon_scale := s
	if compact:
		center += Vector2(11.0 * s, -3.0 * s)
		icon_scale *= 0.72
	var pulse := 0.76 + 0.24 * sin(_fx_time * 4.5)
	canvas.draw_circle(center, 7.2 * icon_scale, Color(0.18, 0.78, 1.0, 0.22 * pulse))
	canvas.draw_circle(center, 4.6 * icon_scale, Color(1.0, 0.90, 0.32, 0.24 * pulse))
	var bolt := PackedVector2Array([
		center + Vector2(1.6, -6.5) * icon_scale,
		center + Vector2(-3.8, 0.4) * icon_scale,
		center + Vector2(-0.3, 0.4) * icon_scale,
		center + Vector2(-1.8, 6.5) * icon_scale,
		center + Vector2(3.8, -0.5) * icon_scale,
		center + Vector2(0.3, -0.5) * icon_scale,
	])
	var outline := bolt.duplicate()
	outline.append(bolt[0])
	canvas.draw_colored_polygon(bolt, Color(1.0, 0.92, 0.30, 0.98))
	canvas.draw_polyline(outline, Color(0.10, 0.16, 0.24, 0.92), maxf(0.9, 1.1 * icon_scale), true)


func _wire_key(from_root: Vector2i, to_cell: Vector2i) -> String:
	return "%d,%d->%d,%d" % [from_root.x, from_root.y, to_cell.x, to_cell.y]


func _get_or_build_wire_path(from_root: Vector2i, to_cell: Vector2i) -> Array:
	_rebuild_wire_paths_if_dirty()
	var key := _wire_key(from_root, to_cell)
	if _wire_paths.has(key):
		return _wire_paths[key] as Array
	var single_target: Dictionary[Vector2i, bool] = {to_cell: true}
	var built := _route_orthogonal_wires(from_root, single_target)
	if built.has(to_cell):
		var path_arr: Array = built[to_cell]
		_wire_paths[key] = path_arr
		return path_arr
	return []


func _rebuild_wire_paths_if_dirty() -> void:
	if not _wire_paths_dirty:
		return
	_wire_paths_dirty = false
	_wire_paths.clear()
	_brick_wall_anchors.clear()
	for root: Vector2i in _factories:
		var f: FactoryState = _factories[root]
		var target_set: Dictionary[Vector2i, bool] = {}
		if f.kind == SID_BULLET_FACTORY:
			for t_cell in get_bullet_factory_targets(root):
				target_set[t_cell] = true
		else:
			var anchors := _compute_brick_wall_anchors(root)
			_brick_wall_anchors[root] = anchors
			for anchor in anchors:
				target_set[anchor] = true
			if _repair_links.has(root):
				target_set[_repair_links[root].wall_cell] = true
		if target_set.is_empty():
			continue
		var routed := _route_orthogonal_wires(root, target_set)
		for t_cell: Vector2i in routed:
			_wire_paths[_wire_key(root, t_cell)] = routed[t_cell]


## 按 8 邻域连通块合并砖厂覆盖圈内的受保护城墙，每段连续城墙只引出一条至最近墙体的地面电线，避免重复杂乱连线。
func _compute_brick_wall_anchors(factory_root: Vector2i) -> Array[Vector2i]:
	var supply_rect := supply_rect_for_factory(factory_root)
	var eligible: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in _active_stone_walls:
		if not _unprotected_walls.has(cell) and supply_rect.has_point(cell):
			eligible[cell] = true
	if eligible.is_empty():
		return []
	var f_center := Vector2(factory_root) + Vector2(1.0, 1.0)
	var seen: Dictionary[Vector2i, bool] = {}
	var anchors: Array[Vector2i] = []
	for start_cell: Vector2i in eligible:
		if seen.has(start_cell):
			continue
		var queue: Array[Vector2i] = [start_cell]
		seen[start_cell] = true
		var best_cell := start_cell
		var best_dist := INF
		var head := 0
		while head < queue.size():
			var cur := queue[head]
			head += 1
			var d_sq := f_center.distance_squared_to(Vector2(cur) + Vector2(0.5, 0.5))
			if d_sq < best_dist - 0.001 or (is_equal_approx(d_sq, best_dist) and cur < best_cell):
				best_dist = d_sq
				best_cell = cur
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nxt := cur + Vector2i(dx, dy)
					if eligible.has(nxt) and not seen.has(nxt):
						seen[nxt] = true
						queue.append(nxt)
		anchors.append(best_cell)
	anchors.sort()
	return anchors


func _route_orthogonal_wires(factory_root: Vector2i, target_set: Dictionary[Vector2i, bool]) -> Dictionary[Vector2i, Array]:
	var bounds := supply_rect_for_factory(factory_root).grow(WIRE_SEARCH_MARGIN)
	for t_cell: Vector2i in target_set:
		bounds = bounds.expand(t_cell)
	var result: Dictionary[Vector2i, Array] = _bfs_orthogonal_from_factory(factory_root, bounds, target_set, true)
	var remaining: Dictionary[Vector2i, bool] = {}
	for t_cell: Vector2i in target_set:
		if not result.has(t_cell):
			remaining[t_cell] = true
	if not remaining.is_empty():
		var fallback := _bfs_orthogonal_from_factory(factory_root, bounds, remaining, false)
		for t_cell: Vector2i in fallback:
			result[t_cell] = fallback[t_cell]
	return result


## 从 2×2 工厂四格同时出发的横平竖直最短路 BFS；在等距步长中优先保持进入方向直行，减少不必要的拐弯。
func _bfs_orthogonal_from_factory(
	factory_root: Vector2i,
	bounds: Rect2i,
	target_set: Dictionary[Vector2i, bool],
	avoid_obstacles: bool
) -> Dictionary[Vector2i, Array]:
	const CARDINALS: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	]
	var factory_rect := Rect2i(factory_root, Vector2i(2, 2))
	var queue: Array[Vector2i] = []
	var visited: Dictionary[Vector2i, bool] = {}
	var parent: Dictionary[Vector2i, Vector2i] = {}
	var enter_dir: Dictionary[Vector2i, Vector2i] = {}
	var found: Dictionary[Vector2i, Array] = {}

	for fy in range(factory_rect.position.y, factory_rect.end.y):
		for fx in range(factory_rect.position.x, factory_rect.end.x):
			var seed_cell := Vector2i(fx, fy)
			visited[seed_cell] = true
			enter_dir[seed_cell] = Vector2i.ZERO
			queue.append(seed_cell)

	var remaining_count := target_set.size()
	var head := 0
	while head < queue.size() and remaining_count > 0:
		var cur := queue[head]
		head += 1
		var prev_d: Vector2i = enter_dir.get(cur, Vector2i.ZERO)
		var dirs: Array[Vector2i] = []
		if prev_d != Vector2i.ZERO:
			dirs.append(prev_d)
		for d in CARDINALS:
			if d != prev_d:
				dirs.append(d)
		for d in dirs:
			var nxt := cur + d
			if not bounds.has_point(nxt) or visited.has(nxt):
				continue
			var is_target := target_set.has(nxt)
			if not is_target and avoid_obstacles and _is_obstacle_fn.is_valid() and bool(_is_obstacle_fn.call(nxt)):
				continue
			visited[nxt] = true
			parent[nxt] = cur
			enter_dir[nxt] = d
			if is_target:
				var reversed: Array[Vector2i] = []
				var trace := nxt
				while not factory_rect.has_point(trace):
					reversed.append(trace)
					trace = parent[trace]
				reversed.append(trace)
				reversed.reverse()
				found[nxt] = reversed
				remaining_count -= 1
			else:
				queue.append(nxt)
	return found


func _draw_ground_wire_path(canvas: Node2D, path_cells: Array, active: bool, highlight_alpha: float) -> void:
	var count := path_cells.size()
	if count < 2:
		return
	var view_pts := PackedVector2Array()
	var screen_pts := PackedVector2Array()
	view_pts.resize(count)
	screen_pts.resize(count)
	for i in range(count):
		var c := path_cells[i] as Vector2i
		var vp := _ground_view_pos(c, Vector2(0.5, 0.5))
		view_pts[i] = vp
		screen_pts[i] = _projection.project_drawn(vp)

	var mid_idx := count >> 1
	var mid_scale := _projection.drawn_scale_at(view_pts[mid_idx].y)
	var boost := clampf(highlight_alpha, 0.0, 1.0)
	var shadow_col := Color(0.05, 0.11, 0.18, 0.55 if active else 0.34)
	var outer_col := Color(0.14, 0.52, 0.96, 0.65 + 0.25 * boost) if active else Color(0.24, 0.34, 0.44, 0.42)
	var core_col := Color(0.52, 0.90, 1.0, 0.95) if active else Color(0.48, 0.60, 0.72, 0.58)
	if boost > 0.05:
		outer_col = Color(0.22, 0.72, 1.0, 0.85 * boost)
		core_col = Color(0.76, 0.97, 1.0, 0.98 * boost)

	canvas.draw_polyline(screen_pts, shadow_col, maxf(1.2, 3.6 * mid_scale), false)
	canvas.draw_polyline(screen_pts, outer_col, maxf(0.9, (2.2 + 0.6 * boost) * mid_scale), false)
	canvas.draw_polyline(screen_pts, core_col, maxf(0.6, 1.0 * mid_scale), false)

	var cap_r := maxf(0.9, 1.35 * mid_scale)
	for i in range(1, count - 1):
		var d_prev := (path_cells[i] as Vector2i) - (path_cells[i - 1] as Vector2i)
		var d_next := (path_cells[i + 1] as Vector2i) - (path_cells[i] as Vector2i)
		if d_prev != d_next:
			canvas.draw_circle(screen_pts[i], cap_r, outer_col)
	canvas.draw_circle(screen_pts[count - 1], maxf(1.2, 2.0 * mid_scale), core_col)


func _draw_ground_pulse(canvas: Node2D, pulse: SupplyPulse) -> void:
	var ratio := clampf(pulse.progress / maxf(0.05, pulse.duration), 0.0, 1.0)
	var vm := Vector2.ZERO
	if pulse.path_cells.size() >= 2:
		var seg_count := pulse.path_cells.size() - 1
		var scaled := ratio * float(seg_count)
		var idx := clampi(floori(scaled), 0, seg_count - 1)
		var local_t := clampf(scaled - float(idx), 0.0, 1.0)
		var va := _ground_view_pos(pulse.path_cells[idx], Vector2(0.5, 0.5))
		var vb := _ground_view_pos(pulse.path_cells[idx + 1], Vector2(0.5, 0.5))
		vm = va.lerp(vb, local_t)
	else:
		var v0 := _ground_view_pos(pulse.from_cell, pulse.from_offset)
		var v1 := _ground_view_pos(pulse.to_cell, pulse.to_offset)
		vm = v0.lerp(v1, ratio)
	var pos := _projection.project_drawn(vm)
	var pulse_scale := _projection.drawn_scale_at(vm.y)
	canvas.draw_circle(pos, 3.0 * pulse_scale, Color(0.28, 0.78, 1.0, 0.48))
	canvas.draw_circle(pos, 1.6 * pulse_scale, Color(0.86, 0.98, 1.0, 0.98))


func _draw_protected_wall_particles(canvas: Node2D) -> void:
	if _active_stone_walls.is_empty():
		return
	var has_brick_factory := false
	for root: Vector2i in _factories:
		var f := _factories[root]
		if f.kind == SID_BRICK_FACTORY and not f.paused and _power_system != null and _power_system.is_powered(root):
			has_brick_factory = true
			break
	if not has_brick_factory:
		return
	for cell: Vector2i in _active_stone_walls:
		if not is_wall_protected(cell):
			continue
		var v_base := _ground_view_pos(cell, Vector2(0.5, 0.5))
		var s := _projection.drawn_scale_at(v_base.y)
		var seed_hash := float(((cell.x * 73856093) ^ (cell.y * 19349663)) & 0xfff) / 4095.0
		for i in range(3):
			var phase := fmod(_fx_time * 0.65 + seed_hash + float(i) * 0.333, 1.0)
			var alpha := sin(phase * PI)
			if alpha <= 0.05:
				continue
			var x_off := (-7.5 + float(i) * 7.5 + sin(_fx_time * 2.2 + float(i) * 2.1 + seed_hash * 6.0) * 1.8) * s
			var y_off := (-10.0 - phase * 18.0) * s
			var pos := _projection.project_drawn(v_base) + Vector2(x_off, y_off)
			canvas.draw_circle(pos, 2.3 * s, Color(0.24, 0.92, 0.46, 0.36 * alpha))
			canvas.draw_circle(pos, 1.15 * s, Color(0.76, 1.0, 0.78, 0.94 * alpha))


func _draw_projected_cell_rect(canvas: Node2D, rect: Rect2i, color: Color, width: float) -> void:
	var start: Vector2 = _local_ground_fn.call(rect.position)
	var extent := Vector2(rect.size) * CELL_SIZE
	var v0 := _projection.ground_to_view(start)
	var v1 := _projection.ground_to_view(start + Vector2(extent.x, 0.0))
	var v2 := _projection.ground_to_view(start + extent)
	var v3 := _projection.ground_to_view(start + Vector2(0.0, extent.y))
	_draw_projected_segment(canvas, v0, 0.0, v1, 0.0, color, width)
	_draw_projected_segment(canvas, v1, 0.0, v2, 0.0, color, width)
	_draw_projected_segment(canvas, v2, 0.0, v3, 0.0, color, width)
	_draw_projected_segment(canvas, v3, 0.0, v0, 0.0, color, width)


func _mark_topology_dirty(emit_save: bool) -> void:
	_lines_dirty = true
	_wire_paths_dirty = true
	if _lines_node != null:
		_lines_node.queue_redraw()
	if _ground_wires_node != null:
		_ground_wires_node.queue_redraw()
	if emit_save:
		_save_dirty = true
		state_changed.emit()
