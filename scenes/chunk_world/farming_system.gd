extends RefCounted
## 管理玩家栽种的树种成长计时，以及 2×2 通电自动树场的播种、通电推进、自动砍伐产木与循环重种。

const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const PowerSystem = preload("res://scenes/chunk_world/power_system.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const WOOD_ITEM = preload("res://assets/items/wood.tres")

signal state_changed

const FOREST_SPEED := 2.0
enum FarmStage { EMPTY = 0, SAPLING = 1, GROWING = 2 }

class TreeFarmState:
	var root: Vector2i
	var seeded: bool = false
	var progress: float = 0.0
	# progress 保持旧档的标准生长秒数，生态只控制推进速度，不改变已完成百分比。
	var growth_speed := 0.0


## 单颗手种树苗变成可砍伐树木所需秒数（默认 10 分钟 = 600 s，可在 Inspector 调小测试）。
var sapling_grow_seconds: float = 600.0
## 2×2 通电自动树场每轮成长并自动砍伐产木所需秒数（默认 3 分钟 = 180 s）。
var tree_farm_grow_seconds: float = 180.0
## 自动树场每轮砍伐产出的木头件数。
var tree_farm_wood_output: int = 5

var _generator: Generator
var _drop_system: DropSystem
var _power_system: PowerSystem
var _promote_sapling_fn: Callable
var _update_farm_stage_fn: Callable
var _pick_drop_cell_fn: Callable

var _saplings: Dictionary[Vector2i, float] = {}
var _farms: Dictionary[Vector2i, TreeFarmState] = {}
var _dirty_for_save: bool = false


func configure(
	drop_system: DropSystem,
	power_system: PowerSystem,
	promote_sapling_fn: Callable,
	update_farm_stage_fn: Callable,
	pick_drop_cell_fn: Callable
) -> void:
	_drop_system = drop_system
	_power_system = power_system
	_promote_sapling_fn = promote_sapling_fn
	_update_farm_stage_fn = update_farm_stage_fn
	_pick_drop_cell_fn = pick_drop_cell_fn


## 主世界读取种子和生态参数后注入。按绝对世界格采样，跨区块、离屏和原点平移都不影响结果。
func set_generator(generator: Generator) -> void:
	_generator = generator


## 只在首次登记与读档时检查四格，不在每帧重新算噪声。任一格为雪地或沙漠即暂停。
func _growth_speed(root: Vector2i) -> float:
	var pure_forest := true
	for y in range(2):
		for x in range(2):
			match _generator.biome_id_at(root + Vector2i(x, y)):
				Generator.BiomeId.FOREST:
					continue
				Generator.BiomeId.PLAINS:
					pure_forest = false
				_:
					return 0.0
	return FOREST_SPEED if pure_forest else 1.0


func register_sapling(cell: Vector2i) -> void:
	if _saplings.has(cell):
		return
	_saplings[cell] = 0.0
	_mark_changed()


func unregister_sapling(cell: Vector2i) -> void:
	if _saplings.erase(cell):
		_mark_changed()


func register_tree_farm(root: Vector2i) -> void:
	if _farms.has(root):
		_sync_farm_stage_visual(_farms[root])
		return
	var farm := TreeFarmState.new()
	farm.root = root
	farm.growth_speed = _growth_speed(root)
	_farms[root] = farm
	_sync_farm_stage_visual(farm)
	_mark_changed()


## 拆除树场时返回是否原本已播入树种（供返还树种给玩家）。
func unregister_tree_farm(root: Vector2i) -> bool:
	var farm: TreeFarmState = _farms.get(root)
	if farm == null:
		return false
	var was_seeded := farm.seeded
	_farms.erase(root)
	_mark_changed()
	return was_seeded


func is_farm_seeded(root: Vector2i) -> bool:
	var farm: TreeFarmState = _farms.get(root)
	return farm != null and farm.seeded


func seed_tree_farm(root: Vector2i) -> bool:
	var farm: TreeFarmState = _farms.get(root)
	if farm == null or farm.seeded:
		return false
	farm.seeded = true
	farm.progress = 0.0
	_sync_farm_stage_visual(farm)
	_mark_changed()
	return true


func advance(delta: float) -> void:
	var grow_time := maxf(1.0, sapling_grow_seconds)
	var matured: Array[Vector2i] = []
	for cell: Vector2i in _saplings:
		_saplings[cell] += delta
		if _saplings[cell] >= grow_time:
			matured.append(cell)

	for cell in matured:
		if _promote_sapling_fn.is_valid() and _promote_sapling_fn.call(cell):
			_saplings.erase(cell)
			state_changed.emit()

	var farm_cycle := maxf(2.0, tree_farm_grow_seconds)
	for root: Vector2i in _farms:
		var farm: TreeFarmState = _farms[root]
		if not farm.seeded or farm.growth_speed <= 0.0:
			continue
		if _power_system == null or not _power_system.is_powered(root):
			continue
		var prev_stage := _compute_stage(farm, farm_cycle)
		farm.progress += delta * farm.growth_speed
		if farm.progress >= farm_cycle:
			farm.progress -= farm_cycle
			_dirty_for_save = true
			if _drop_system != null and tree_farm_wood_output > 0:
				var footprint := Rect2i(root, Vector2i(2, 2))
				var out_cell := root
				if _pick_drop_cell_fn.is_valid():
					out_cell = _pick_drop_cell_fn.call(footprint)
				_drop_system.spawn_production_drop(footprint, out_cell, WOOD_ITEM as ItemDefinition, tree_farm_wood_output)
		var next_stage := _compute_stage(farm, farm_cycle)
		if next_stage != prev_stage:
			_dirty_for_save = true
			_sync_farm_stage_visual(farm)


func get_sapling_debug_text(cell: Vector2i) -> String:
	if not _saplings.has(cell):
		return ""
	var total := maxf(1.0, sapling_grow_seconds)
	var remaining := maxf(0.0, total - _saplings[cell])
	return "成长中 · 剩余 %.0f 秒" % remaining


func get_farm_debug_text(root: Vector2i) -> String:
	var farm: TreeFarmState = _farms.get(root)
	if farm == null:
		return ""
	if _power_system != null and _power_system.is_outside_operating_area(root):
		return "领土外 · 停机"
	if farm.growth_speed <= 0.0:
		return "生态不适 · 仅平原或森林"
	var seconds := maxf(2.0, tree_farm_grow_seconds) / farm.growth_speed
	if not farm.seeded:
		return "未播种 · %.1f 秒/轮" % seconds
	var cycle := maxf(2.0, tree_farm_grow_seconds)
	var pct := clampi(roundi(farm.progress / cycle * 100.0), 0, 100)
	var power_note := "生长中" if (_power_system != null and _power_system.is_powered(root)) else "暂停(缺电)"
	return "%s · %d%% · %.1f 秒/轮" % [power_note, pct, seconds]


func get_farm_stage(root: Vector2i) -> int:
	var farm: TreeFarmState = _farms.get(root)
	if farm == null:
		return FarmStage.EMPTY
	return _compute_stage(farm, maxf(2.0, tree_farm_grow_seconds))


func pop_save_dirty() -> bool:
	var was_dirty := _dirty_for_save
	_dirty_for_save = false
	return was_dirty


func serialize() -> Dictionary:
	var sapling_entries: Array = []
	for cell: Vector2i in _saplings:
		sapling_entries.append({"cell": [cell.x, cell.y], "elapsed": _saplings[cell]})
	var farm_entries: Array = []
	for root: Vector2i in _farms:
		var farm: TreeFarmState = _farms[root]
		farm_entries.append({
			"cell": [root.x, root.y],
			"seeded": farm.seeded,
			"progress": farm.progress,
		})
	return {"saplings": sapling_entries, "farms": farm_entries}


func deserialize(data: Dictionary) -> bool:
	_saplings.clear()
	_farms.clear()
	var sap_raw: Variant = data.get("saplings", [])
	var farm_raw: Variant = data.get("farms", [])
	if not sap_raw is Array or not farm_raw is Array:
		return false
	for entry_v: Variant in sap_raw:
		if not entry_v is Dictionary:
			return false
		var entry := entry_v as Dictionary
		var cell_arr: Variant = entry.get("cell")
		if not cell_arr is Array or cell_arr.size() != 2:
			return false
		_saplings[Vector2i(int(cell_arr[0]), int(cell_arr[1]))] = maxf(0.0, float(entry.get("elapsed", 0.0)))
	for entry_v: Variant in farm_raw:
		if not entry_v is Dictionary:
			return false
		var entry := entry_v as Dictionary
		var cell_arr: Variant = entry.get("cell")
		if not cell_arr is Array or cell_arr.size() != 2:
			return false
		var farm := TreeFarmState.new()
		farm.root = Vector2i(int(cell_arr[0]), int(cell_arr[1]))
		farm.growth_speed = _growth_speed(farm.root)
		farm.seeded = bool(entry.get("seeded", false))
		farm.progress = maxf(0.0, float(entry.get("progress", 0.0)))
		_farms[farm.root] = farm
		_sync_farm_stage_visual(farm)
	_dirty_for_save = false
	return true


func _compute_stage(farm: TreeFarmState, cycle: float) -> int:
	if not farm.seeded:
		return FarmStage.EMPTY
	if farm.progress < cycle * 0.5:
		return FarmStage.SAPLING
	return FarmStage.GROWING


func _sync_farm_stage_visual(farm: TreeFarmState) -> void:
	if _update_farm_stage_fn.is_valid():
		_update_farm_stage_fn.call(farm.root, get_farm_stage(farm.root))


func _mark_changed() -> void:
	_dirty_for_save = true
	state_changed.emit()
