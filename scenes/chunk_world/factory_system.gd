extends RefCounted
## 管理基地工业设施（子弹工厂、砖厂）的限速生产、32×32 格蓝线覆盖与补给逻辑，
## 以及防御设施（机枪塔，弹容量 10、可旋转炮头、自动装填与对外射击接口）。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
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


class TurretState:
	var cell: Vector2i
	var ammo: int = 0
	var aim_angle: float = 0.0
	var sweep_phase: float = 0.0


class RepairLink:
	var factory_root: Vector2i
	var wall_cell: Vector2i
	var ttl: float = 0.0


class SupplyPulse:
	var from_cell: Vector2i
	var from_offset: Vector2
	var to_cell: Vector2i
	var to_offset: Vector2
	var progress: float = 0.0
	var duration: float = PULSE_DURATION
	var is_repair: bool = false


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

var _lines_node: Node2D
var _projection: WorldProjection
var _power_system: PowerSystem
var _base_inventory: Inventory
var _local_ground_fn: Callable
var _get_damaged_walls_fn: Callable
var _repair_wall_fn: Callable
var _sync_turret_visual_fn: Callable
var _sync_factory_visual_fn: Callable
var _is_cell_active_fn: Callable

var _factories: Dictionary[Vector2i, FactoryState] = {}
var _turrets: Dictionary[Vector2i, TurretState] = {}
var _active_stone_walls: Dictionary[Vector2i, bool] = {}
var _unprotected_walls: Dictionary[Vector2i, bool] = {}
var _repair_links: Dictionary[Vector2i, RepairLink] = {}
var _pulses: Array[SupplyPulse] = []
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
	sync_factory_visual_fn: Callable = Callable(),
	is_cell_active_fn: Callable = Callable()
) -> void:
	_lines_node = lines_node
	_projection = projection
	_power_system = power_system
	_base_inventory = base_inventory
	_local_ground_fn = local_ground_fn
	_get_damaged_walls_fn = get_damaged_walls_fn
	_repair_wall_fn = repair_wall_fn
	_sync_turret_visual_fn = sync_turret_visual_fn
	_sync_factory_visual_fn = sync_factory_visual_fn
	_is_cell_active_fn = is_cell_active_fn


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
			t.sweep_phase = float((root.x * 73 + root.y * 139) & 0xff) * 0.025
			t.aim_angle = 0.35 * sin(t.sweep_phase)
			_turrets[root] = t
			_sync_single_turret_visual(t)
			_mark_topology_dirty(true)
		else:
			_sync_single_turret_visual(_turrets[root])
			_lines_dirty = true
	elif structure_id == SID_STONE_WALL:
		register_active_wall(root)


func unregister_structure(root: Vector2i, structure_id: int) -> void:
	if structure_id == SID_BULLET_FACTORY or structure_id == SID_BRICK_FACTORY:
		if _factories.erase(root):
			_repair_links.erase(root)
			_mark_topology_dirty(true)
	elif structure_id == SID_MACHINE_GUN:
		if _turrets.erase(root):
			_mark_topology_dirty(true)
	elif structure_id == SID_STONE_WALL:
		_active_stone_walls.erase(root)
		if _unprotected_walls.erase(root):
			_mark_topology_dirty(true)
		else:
			_lines_dirty = true


func register_active_wall(cell: Vector2i) -> void:
	if not _active_stone_walls.has(cell):
		_active_stone_walls[cell] = true
		_lines_dirty = true


func unregister_active_wall(cell: Vector2i) -> void:
	if _active_stone_walls.erase(cell):
		_lines_dirty = true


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
		if rect.has_point(cell):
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
		# 本体暂停色只在暂停切换或近场视图创建时更新，运行计时和供弹无需重复查找贴图。
		if f.paused or _power_system == null or not _power_system.is_powered(root):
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
							_spawn_pulse(root, Vector2(1.0, 1.0), target_wall, Vector2(0.5, 0.5), true)
							_lines_dirty = true
							_save_dirty = true
							repaired = true
					f.supply_timer = 0.0 if repaired else minf(f.supply_timer, k_rep_interval)
			else:
				f.supply_timer = 0.0

	for cell: Vector2i in _turrets:
		var t: TurretState = _turrets[cell]
		var powered := _power_system != null and _power_system.is_powered(cell)
		if powered and t.ammo > 0:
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

	if _lines_node != null:
		var has_visuals := (
			_lines_dirty
			or not _factories.is_empty()
			or not _pulses.is_empty()
			or not _repair_links.is_empty()
			or not _active_stone_walls.is_empty()
		)
		if has_visuals:
			_lines_dirty = false
			_lines_node.queue_redraw()


## 为后续怪物战斗预留的机枪塔开火接口：通电且有弹时转向目标逻辑像素并消耗 1 发子弹。
func try_fire_at(cell: Vector2i, target_ground: Vector2) -> bool:
	var t: TurretState = _turrets.get(cell)
	if t == null or t.ammo <= 0:
		return false
	if _power_system == null or not _power_system.is_powered(cell):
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
		var state_note := "已停产(右键恢复)" if f.paused else "运行中(右键暂停)"
		if f.kind == SID_BULLET_FACTORY:
			var linked := get_bullet_factory_targets(root).size()
			return "%s · 子弹库存 %d/%d · 连接机枪 %d · 蓝线范围 %d×%d格" % [
				state_note, f.buffer, bullet_buffer_max, linked,
				maxi(2, factory_supply_chunks_side) * Generator.SIDE,
				maxi(2, factory_supply_chunks_side) * Generator.SIDE,
			]
		return "%s · 砖块库存 %d/%d · 修复范围 %d×%d格" % [
			state_note, f.buffer, brick_buffer_max,
			maxi(2, factory_supply_chunks_side) * Generator.SIDE,
			maxi(2, factory_supply_chunks_side) * Generator.SIDE,
		]
	var t: TurretState = _turrets.get(root)
	if t != null:
		return "弹药 %d/%d" % [t.ammo, maxi(1, machine_gun_max_ammo)]
	if _active_stone_walls.has(root):
		if _unprotected_walls.has(root):
			return "未保护状态(砖厂不会修复 · 右键开启保护)"
		if is_wall_covered_by_brick_factory(root):
			return "受砖厂保护(自动修复 · 右键取消保护)"
		return "允许受保护(附近无通电运行砖厂 · 右键取消保护)"
	return ""


## 绘制分段透视投影的子弹工厂蓝线、砖厂修复蓝线、脉冲光点、暂停特效、石墙保护绿色微粒与 4×4 地板预览。
func draw_factory_lines(canvas: Node2D, pad_preview: Dictionary) -> void:
	var pad_root_v: Variant = pad_preview.get("root")
	if bool(pad_preview.get("visible", false)) and pad_root_v is Vector2i:
		var root: Vector2i = pad_root_v
		var pad_rect := Rect2i(root - Vector2i.ONE, Vector2i(4, 4))
		var valid_pad := bool(pad_preview.get("valid_pad", false))
		var pad_color := Color(0.42, 0.90, 0.58, 0.72) if valid_pad else Color(0.96, 0.52, 0.34, 0.72)
		_draw_projected_cell_rect(canvas, pad_rect, pad_color, 1.5)

	for root: Vector2i in _factories:
		var f := _factories[root]
		var root_active: bool = not _is_cell_active_fn.is_valid() or bool(_is_cell_active_fn.call(root))
		if f.kind == SID_BULLET_FACTORY:
			var targets := get_bullet_factory_targets(root)
			if not targets.is_empty():
				var v0 := _ground_view_pos(root, Vector2(1.0, 1.0))
				var outer_c := Color(0.28, 0.36, 0.46, 0.20) if f.paused else Color(0.16, 0.58, 1.0, 0.28)
				var inner_c := Color(0.45, 0.54, 0.66, 0.48) if f.paused else Color(0.45, 0.85, 1.0, 0.88)
				var p0 := _project_offset_point(v0, -16.0)
				for t_cell in targets:
					if not root_active and not _is_cell_active_fn.call(t_cell):
						continue
					var v1 := _ground_view_pos(t_cell, Vector2(0.5, 0.5))
					var p1 := _project_offset_point(v1, -12.0)
					_draw_projected_segment(canvas, v0, -16.0, v1, -12.0, outer_c, 3.0)
					_draw_projected_segment(canvas, v0, -16.0, v1, -12.0, inner_c, 1.2)
					canvas.draw_circle(p0, 2.0, inner_c)
					canvas.draw_circle(p1, 2.0, inner_c)
		if f.paused and root_active:
			_draw_factory_pause_fx(canvas, root)

	for factory_root: Vector2i in _repair_links:
		var link := _repair_links[factory_root]
		if _is_cell_active_fn.is_valid() and not _is_cell_active_fn.call(link.factory_root) and not _is_cell_active_fn.call(link.wall_cell):
			continue
		var alpha := clampf(link.ttl / REPAIR_LINK_TTL, 0.25, 1.0)
		var v0 := _ground_view_pos(link.factory_root, Vector2(1.0, 1.0))
		var v1 := _ground_view_pos(link.wall_cell, Vector2(0.5, 0.5))
		_draw_projected_segment(canvas, v0, -16.0, v1, -10.0, Color(0.18, 0.65, 1.0, 0.32 * alpha), 3.4)
		_draw_projected_segment(canvas, v0, -16.0, v1, -10.0, Color(0.58, 0.92, 1.0, 0.92 * alpha), 1.5)
		canvas.draw_circle(_project_offset_point(v1, -10.0), 2.4, Color(0.68, 0.96, 1.0, 0.92 * alpha))

	for pulse in _pulses:
		if _is_cell_active_fn.is_valid() and not _is_cell_active_fn.call(pulse.from_cell) and not _is_cell_active_fn.call(pulse.to_cell):
			continue
		var ratio := clampf(pulse.progress / maxf(0.05, pulse.duration), 0.0, 1.0)
		var v0 := _ground_view_pos(pulse.from_cell, pulse.from_offset)
		var v1 := _ground_view_pos(pulse.to_cell, pulse.to_offset)
		var vm := v0.lerp(v1, ratio)
		var tip := lerpf(-16.0, -11.0, ratio)
		var pos := _project_offset_point(vm, tip)
		var pulse_scale := _projection.drawn_scale_at(vm.y)
		canvas.draw_circle(pos, 3.0 * pulse_scale, Color(0.28, 0.78, 1.0, 0.45))
		canvas.draw_circle(pos, 1.7 * pulse_scale, Color(0.86, 0.98, 1.0, 0.98))

	_draw_protected_wall_particles(canvas)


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
		_turrets[t.cell] = t
	for cell_v: Variant in w_raw:
		if not cell_v is Array or cell_v.size() != 2:
			return false
		_unprotected_walls[Vector2i(int(cell_v[0]), int(cell_v[1]))] = true
	_save_dirty = false
	_lines_dirty = true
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
	_pulses.append(p)


func _sync_single_turret_visual(t: TurretState) -> void:
	if not _sync_turret_visual_fn.is_valid():
		return
	var powered := _power_system != null and _power_system.is_powered(t.cell)
	_sync_turret_visual_fn.call(t.cell, t.aim_angle, t.ammo, maxi(1, machine_gun_max_ammo), powered)


func _sync_single_factory_visual(f: FactoryState) -> void:
	if _sync_factory_visual_fn.is_valid():
		_sync_factory_visual_fn.call(f.root, f.paused)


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


func _draw_factory_pause_fx(canvas: Node2D, root: Vector2i) -> void:
	var v_base := _ground_view_pos(root, Vector2(1.0, 1.0))
	var s := _projection.drawn_scale_at(v_base.y)
	var pulse := 0.72 + 0.28 * sin(_fx_time * 3.8)
	var center := _project_offset_point(v_base, -26.0 - 1.5 * sin(_fx_time * 2.4))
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
	if _lines_node != null:
		_lines_node.queue_redraw()
	if emit_save:
		_save_dirty = true
		state_changed.emit()
