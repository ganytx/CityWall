extends RefCounted
## 每个种子有独立存档。区块以绝对区块坐标命名，内存卸载或迁移相机原点不会移动文件。

const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const TerritorySystem = preload("res://scenes/chunk_world/territory_system.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const ROOT := "user://city_wall_worlds"
const VERSION: int = 1
## 这三个数字存入 world.save，顺序固定。旧档缺少字段时取原倍率；新世界默认普通。
enum Difficulty { EASY = 0, NORMAL = 1, HARD = 2 }
const DIFFICULTY_NAMES := ["简单", "普通", "困难"]
const MAX_FILE_BYTES: int = 4 * 1024 * 1024
const MAX_CELL_PAYLOAD_BYTES: int = 8 * 1024
const PLACEMENT_FIELDS: int = 4
const CHECKSUM_BYTES: int = 32
const BUILD_TRANSACTION_FILE := "build_transaction.save"

## 一次铺设或拆除对单区块的候选变更。先复制可变字段，写盘失败时原内存数据仍能使用。
class BuildChunkChange:
	var data: Generator.Chunk
	var payloads: Dictionary[int, PackedByteArray]
	var removed_nature: Dictionary[int, bool]

	func _init(chunk: Generator.Chunk) -> void:
		data = chunk
		payloads = chunk.cell_payloads.duplicate()
		removed_nature = chunk.removed_nature.duplicate()

## 只在主线程实际改写区块文件前发出，避免同坐标的在途预读覆盖较新的建造或破坏。
signal chunk_will_write(coordinate: Vector2i)

var seed_value: int
var world_name: String = ""
var difficulty: int = Difficulty.EASY
## 随玩家快照记录领地边长，菜单可以结合分基地坐标复算存档时的面积。
var territory_chunks_side := TerritorySystem.DEFAULT_TERRITORY_CHUNKS_SIDE
var tree_density: float
var grass_density: float
var last_error: String = ""
var last_code: Error = OK
## 回滚中断时由世界主控冻结后续修改。只有恢复完成后才允许重新保存。
var build_recovery_pending: bool = false
var _world_dir: String
var _chunks_dir: String


## 为后台独立读取器绑定已打开世界的目录，不重复执行元数据更新、建造恢复或默认世界切换。
func configure_reader(world_seed: int) -> void:
	seed_value = world_seed
	_world_dir = ROOT.path_join("seed_%d" % seed_value)
	_chunks_dir = _world_dir.path_join("chunks")


static func valid_difficulty(value: Variant) -> bool:
	return value is int and int(value) >= 0 and int(value) < DIFFICULTY_NAMES.size()


func open_world(requested_seed: int, default_seed: int, default_trees: float, default_grass: float, requested_name: String = "", requested_difficulty: int = Difficulty.NORMAL) -> Error:
	# 0 打开首次记录的默认世界，非零种子直接定位它自己的目录。
	_clear_error()
	seed_value = requested_seed
	world_name = ""
	var default_path := ROOT.path_join("default_world.save")
	if requested_seed == 0:
		var selection := _read_record(default_path)
		if last_code != OK:
			return last_code
		if selection.is_empty():
			seed_value = default_seed
		else:
			var saved_seed: Variant = selection.get("seed")
			if selection.get("version") != VERSION or not saved_seed is int or saved_seed == 0:
				return _fail(ERR_FILE_CORRUPT, default_path, "默认世界存档无效")
			seed_value = saved_seed

	configure_reader(seed_value)
	var world_dir := _world_dir
	var metadata_path := world_dir.path_join("world.save")
	var metadata := _read_record(metadata_path)
	if last_code != OK:
		return last_code
	var now_unix := int(Time.get_unix_time_from_system())
	if metadata.is_empty():
		# 有区块却没有世界参数时，无法保证后续新块与旧档相容，保留文件并报告错误。
		if DirAccess.dir_exists_absolute(_absolute(_chunks_dir)) and not DirAccess.get_files_at(_absolute(_chunks_dir)).is_empty():
			return _fail(ERR_FILE_CORRUPT, metadata_path, "区块目录存在，但缺少世界存档")
		if not valid_difficulty(requested_difficulty):
			return _fail(ERR_INVALID_PARAMETER, metadata_path, "新世界难度无效")
		difficulty = requested_difficulty
		var clean_name := requested_name.strip_edges()
		world_name = clean_name if not clean_name.is_empty() else "世界 #%d" % seed_value
		var error := _write_record(metadata_path, {
			"version": VERSION, "seed": seed_value,
			"world_name": world_name,
			"difficulty": difficulty,
			"updated_unix": now_unix,
			"tree_density": default_trees, "grass_density": default_grass,
		})
		if error != OK:
			return error
		tree_density = default_trees
		grass_density = default_grass
	else:
		if metadata.get("version") != VERSION or metadata.get("seed") != seed_value:
			return _fail(ERR_FILE_CORRUPT, metadata_path, "世界种子或存档版本不匹配")
		var saved_difficulty: Variant = metadata.get("difficulty", Difficulty.EASY)
		if not valid_difficulty(saved_difficulty):
			return _fail(ERR_FILE_CORRUPT, metadata_path, "世界难度存档无效")
		difficulty = saved_difficulty
		var saved_trees: Variant = metadata.get("tree_density")
		var saved_grass: Variant = metadata.get("grass_density")
		if not _valid_density(saved_trees) or not _valid_density(saved_grass):
			return _fail(ERR_FILE_CORRUPT, metadata_path, "世界生成参数无效")
		tree_density = saved_trees
		grass_density = saved_grass
		var saved_name: Variant = metadata.get("world_name", "")
		var parsed_name := String(saved_name).strip_edges() if saved_name is String else ""
		if parsed_name.is_empty():
			var fallback_clean := requested_name.strip_edges()
			parsed_name = fallback_clean if not fallback_clean.is_empty() else "世界 #%d" % seed_value
		world_name = parsed_name
	var recovery_error := recover_build_transaction()
	if recovery_error != OK:
		return recovery_error
	if requested_seed == 0 and not FileAccess.file_exists(default_path):
		return _write_record(default_path, {"version": VERSION, "seed": seed_value})
	return OK


## 更新当前已打开世界的保存时间戳与世界名称到 world.save，供存档列表按最近保存时间排序。
func touch_world_metadata() -> Error:
	_clear_error()
	if _world_dir.is_empty() or seed_value <= 0:
		return _fail(ERR_UNCONFIGURED, "world.save", "世界目录尚未打开")
	var display_name := world_name.strip_edges()
	if display_name.is_empty():
		display_name = "世界 #%d" % seed_value
	return _write_record(_world_dir.path_join("world.save"), {
		"version": VERSION,
		"seed": seed_value,
		"world_name": display_name,
		"difficulty": difficulty,
		"updated_unix": int(Time.get_unix_time_from_system()),
		"tree_density": tree_density,
		"grass_density": grass_density,
	})


## 手动切换并持久化默认世界种子；已有世界目录与区块存档保留在磁盘不被删除。
func save_default_seed(new_seed: int) -> Error:
	_clear_error()
	if new_seed <= 0:
		return _fail(ERR_INVALID_PARAMETER, ROOT.path_join("default_world.save"), "世界种子必须为正整数")
	return _write_record(ROOT.path_join("default_world.save"), {"version": VERSION, "seed": new_seed})


## 读取当前种子的玩家物品栏、基地仓库、分基地与逻辑位置存档。返回空字典且 last_code == OK 代表新世界尚未建档；旧档缺可选字段时使用空默认。
func read_player_state() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("player.save")
	var record := _read_record(path)
	if record.is_empty():
		return {}
	var saved_slots: Variant = record.get("slots")
	var saved_selected: Variant = record.get("selected_index")
	var saved_base_slots: Variant = record.get("base_slots", [])
	# 等级和扣料后库存共用 player.save 的一次原子替换。旧档缺少此字段时按初始等级恢复。
	var progression: Variant = record.get("progression", {})
	var saved_sub_bases: Variant = record.get("sub_bases", [])
	var saved_pos: Variant = record.get("player_pos", null)
	if (record.get("version") != VERSION or record.get("seed") != seed_value
			or not saved_slots is Array or not saved_selected is int
			or not saved_base_slots is Array or not saved_sub_bases is Array or not progression is Dictionary):
		_fail(ERR_FILE_CORRUPT, path, "玩家物品栏存档无效")
		return {}
	var has_pos := false
	var parsed_pos := Vector2.ZERO
	if saved_pos is Vector2:
		var candidate_pos := saved_pos as Vector2
		if is_finite(candidate_pos.x) and is_finite(candidate_pos.y):
			has_pos = true
			parsed_pos = candidate_pos
	return {
		"slots": saved_slots,
		"selected_index": saved_selected,
		"base_slots": saved_base_slots,
		"progression": progression,
		"sub_bases": saved_sub_bases,
		"has_player_pos": has_pos,
		"player_pos": parsed_pos,
	}


## 保存当前种子的玩家物品栏、选中索引、基地仓库槽位、分基地清单与逻辑位置，复用 SHA-256 与临时/备份文件原子写盘。
func write_player_state(slots_data: Array, selected_index: int, base_slots_data: Array, sub_bases_data: Array, player_pos: Variant, progression: Dictionary) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "player.save", "世界目录尚未打开")
	var payload := {
		"version": VERSION,
		"seed": seed_value,
		"slots": slots_data,
		"selected_index": selected_index,
		"base_slots": base_slots_data,
		"progression": progression,
		"sub_bases": sub_bases_data,
		"territory_chunks_side": territory_chunks_side,
	}
	if player_pos is Vector2:
		var pos_vec := player_pos as Vector2
		if is_finite(pos_vec.x) and is_finite(pos_vec.y):
			payload["player_pos"] = pos_vec
	return _write_record(_world_dir.path_join("player.save"), payload)


## 读取当前种子的物流网络状态（节点、拓扑邻接与暂存/在途物）。无存档返回空字典且 last_code == OK。
func read_logistics_state() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("logistics.save")
	var record := _read_record(path)
	if record.is_empty():
		return {}
	var saved_nodes: Variant = record.get("nodes")
	var saved_next_order: Variant = record.get("next_order_id", 1)
	if (record.get("version") != VERSION or record.get("seed") != seed_value
			or not saved_nodes is Array or not saved_next_order is int or saved_next_order < 1):
		_fail(ERR_FILE_CORRUPT, path, "物流网络存档无效")
		return {}
	return {"nodes": saved_nodes, "next_order_id": saved_next_order}


## 保存当前种子的物流网络节点、邻接方案与暂存物品。
func write_logistics_state(nodes_data: Array, next_order_id: int) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "logistics.save", "世界目录尚未打开")
	return _write_record(_world_dir.path_join("logistics.save"), {
		"version": VERSION,
		"seed": seed_value,
		"nodes": nodes_data,
		"next_order_id": maxi(1, next_order_id),
	})


## 读取当前种子的树种成长与自动树场运行状态。无存档返回空字典且 last_code == OK。
func read_farming_state() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("farming.save")
	var record := _read_record(path)
	if record.is_empty():
		return {}
	var saved_saplings: Variant = record.get("saplings", [])
	var saved_farms: Variant = record.get("farms", [])
	if (record.get("version") != VERSION or record.get("seed") != seed_value
			or not saved_saplings is Array or not saved_farms is Array):
		_fail(ERR_FILE_CORRUPT, path, "农业生长存档无效")
		return {}
	return {"saplings": saved_saplings, "farms": saved_farms}


## 保存当前种子的树种与自动树场状态。
func write_farming_state(saplings_data: Array, farms_data: Array) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "farming.save", "世界目录尚未打开")
	return _write_record(_world_dir.path_join("farming.save"), {
		"version": VERSION,
		"seed": seed_value,
		"saplings": saplings_data,
		"farms": farms_data,
	})


## 读取当前种子的工厂、机枪塔与城墙保护取消清单。无存档返回空字典且 last_code == OK。
func read_factory_state() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("factories.save")
	var record := _read_record(path)
	if record.is_empty():
		return {}
	var saved_factories: Variant = record.get("factories", [])
	var saved_turrets: Variant = record.get("turrets", [])
	var saved_unprotected_walls: Variant = record.get("unprotected_walls", [])
	if (record.get("version") != VERSION or record.get("seed") != seed_value
			or not saved_factories is Array or not saved_turrets is Array or not saved_unprotected_walls is Array):
		_fail(ERR_FILE_CORRUPT, path, "工业与防御存档无效")
		return {}
	return {
		"factories": saved_factories,
		"turrets": saved_turrets,
		"unprotected_walls": saved_unprotected_walls,
	}


## 保存当前种子的工厂存量/暂停态、生产计时、机枪塔弹药及未受保护石墙清单。
func write_factory_state(factories_data: Array, turrets_data: Array, unprotected_walls_data: Array = []) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "factories.save", "世界目录尚未打开")
	return _write_record(_world_dir.path_join("factories.save"), {
		"version": VERSION,
		"seed": seed_value,
		"factories": factories_data,
		"turrets": turrets_data,
		"unprotected_walls": unprotected_walls_data,
	})


## 读取当前种子的已探索逐格位图清单（兼容旧档无 explored_masks 时视作空重新逐格探索）。无存档返回空字典且 last_code == OK。
func read_map_state() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("map.save")
	var record := _read_record(path)
	if record.is_empty():
		return {}
	var saved_masks: Variant = record.get("explored_masks", [])
	if record.get("version") != VERSION or record.get("seed") != seed_value or not saved_masks is Array:
		_fail(ERR_FILE_CORRUPT, path, "探索地图存档无效")
		return {}
	return {"explored_masks": saved_masks}


## 保存当前种子的逐格探索位图列表。
func write_map_state(explored_masks_data: Array) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "map.save", "世界目录尚未打开")
	return _write_record(_world_dir.path_join("map.save"), {
		"version": VERSION,
		"seed": seed_value,
		"explored_masks": explored_masks_data,
	})


## 读取当前种子的基地物资累计进入与消耗统计。无存档返回空字典且 last_code == OK。
func read_production_stats() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("stats.save")
	var record := _read_record(path)
	if record.is_empty():
		return {}
	var saved_in: Variant = record.get("totals_in", {})
	var saved_out: Variant = record.get("totals_out", {})
	if record.get("version") != VERSION or record.get("seed") != seed_value or not saved_in is Dictionary or not saved_out is Dictionary:
		_fail(ERR_FILE_CORRUPT, path, "基地产量统计存档无效")
		return {}
	return {
		"totals_in": saved_in,
		"totals_out": saved_out,
	}


## 保存当前种子的基地物资累计进入与消耗统计。
func write_production_stats(stats_data: Dictionary) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "stats.save", "世界目录尚未打开")
	return _write_record(_world_dir.path_join("stats.save"), {
		"version": VERSION,
		"seed": seed_value,
		"totals_in": stats_data.get("totals_in", {}),
		"totals_out": stats_data.get("totals_out", {}),
	})


## 读取当前种子的世界天数与昼夜时间（小时）。无存档返回空字典且 last_code == OK。
func read_time_state() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("time.save")
	var record := _read_record(path)
	if record.is_empty():
		return {}
	var saved_day: Variant = record.get("day_count")
	var saved_hour: Variant = record.get("time_hours")
	if (record.get("version") != VERSION or record.get("seed") != seed_value
			or not saved_day is int or int(saved_day) < 1
			or not (saved_hour is float or saved_hour is int)):
		_fail(ERR_FILE_CORRUPT, path, "世界时间存档无效")
		return {}
	var hr := float(saved_hour)
	if not is_finite(hr) or hr < 0.0 or hr >= 24.0:
		_fail(ERR_FILE_CORRUPT, path, "世界时间数值超出 0~24 小时范围")
		return {}
	return {
		"day_count": int(saved_day),
		"time_hours": hr,
	}


## 保存当前种子的世界天数与 24 小时制时间。
func write_time_state(day_count: int, time_hours: float) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "time.save", "世界目录尚未打开")
	return _write_record(_world_dir.path_join("time.save"), {
		"version": VERSION,
		"seed": seed_value,
		"day_count": maxi(1, day_count),
		"time_hours": fposmod(time_hours, 24.0),
	})


## 读取当前种子的战斗持久化状态（主基地剩余耐久、累计击杀与待复活状态）。无存档返回空字典且 last_code == OK。
func read_combat_state() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("combat.save")
	var record := _read_record(path)
	if record.is_empty():
		return {}
	var saved_hp: Variant = record.get("main_base_health")
	var saved_kills: Variant = record.get("enemies_killed", 0)
	var saved_pending: Variant = record.get("pending_respawn", false)
	var saved_respawn: Variant = record.get("respawn_remaining", 0.0)
	if (record.get("version") != VERSION or record.get("seed") != seed_value
			or not (saved_hp is float or saved_hp is int)
			or not saved_kills is int or int(saved_kills) < 0
			or not saved_pending is bool
			or not (saved_respawn is float or saved_respawn is int)):
		_fail(ERR_FILE_CORRUPT, path, "战斗与主基地耐久存档无效")
		return {}
	var hp_val := float(saved_hp)
	var respawn_val := float(saved_respawn)
	if not is_finite(hp_val) or hp_val <= 0.0 or not is_finite(respawn_val) or respawn_val < 0.0:
		_fail(ERR_FILE_CORRUPT, path, "战斗存档耐久或复活倒计时无效")
		return {}
	return {
		"main_base_health": hp_val,
		"enemies_killed": int(saved_kills),
		"pending_respawn": bool(saved_pending),
		"respawn_remaining": respawn_val,
	}


## 保存当前种子的主基地剩余耐久、击杀暗影总数与倒地待复活状态。
func write_combat_state(main_base_health: float, enemies_killed: int, pending_respawn: bool = false, respawn_remaining: float = 0.0) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "combat.save", "世界目录尚未打开")
	return _write_record(_world_dir.path_join("combat.save"), {
		"version": VERSION,
		"seed": seed_value,
		"main_base_health": maxf(1.0, main_base_health),
		"enemies_killed": maxi(0, enemies_killed),
		"pending_respawn": pending_respawn,
		"respawn_remaining": maxf(0.0, respawn_remaining),
	})


## 返回 null 且 last_code 为 OK 才代表从未存过。任何读取失败都不能让调用方退回重新生成。
func read_chunk(coordinate: Vector2i) -> Generator.Chunk:
	_clear_error()
	var path := _chunk_path(coordinate)
	var record := _read_record(path)
	if record.is_empty():
		return null
	var chunk := _decode_chunk(record, coordinate)
	if chunk == null:
		_fail(ERR_FILE_CORRUPT, path, "区块内容或版本无效")
	return chunk


## 电力快照只保存运行进度和优先级，实际有无设备仍由区块建筑数据决定。
func read_power_state() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("power.save")
	var record := _read_record(path)
	if not record.is_empty() and (record.get("version") != VERSION or record.get("seed") != seed_value):
		_fail(ERR_FILE_CORRUPT, path, "电力快照版本或世界种子无效")
		return {}
	return record


func write_power_state(state: Dictionary) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "power.save", "世界目录尚未打开")
	var record := state.duplicate()
	record["version"] = VERSION
	record["seed"] = seed_value
	return _write_record(_world_dir.path_join("power.save"), record)


## 先登记候选块，再提交其中的供电建筑。即使程序在两次写入之间中断，重启时也只认可区块里真正存在的根格。
## 候选记录无需随拆除删除；空候选只在下次打开世界时多一次区块检查，不会产生幽灵设施。
func note_power_chunk(coordinate: Vector2i) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "power_chunks", "世界目录尚未打开")
	var path := _world_dir.path_join("power_chunks").path_join("%d_%d.save" % [coordinate.x, coordinate.y])
	if FileAccess.file_exists(path):
		return OK
	return _write_record(path, {"version": VERSION, "seed": seed_value, "coordinate": coordinate})


## 只有未迁移的旧档查全部区块；之后只检查曾经建过供电建筑的候选区块，避免探索越远读档越慢。
func list_power_restore_chunks(legacy_scan: bool) -> Array[Vector2i]:
	_clear_error()
	var path := _chunks_dir if legacy_scan else _world_dir.path_join("power_chunks")
	var coordinates: Array[Vector2i] = []
	if not DirAccess.dir_exists_absolute(_absolute(path)):
		return coordinates
	var directory := DirAccess.open(path)
	if directory == null:
		_fail(DirAccess.get_open_error(), path, "无法枚举电网恢复区块")
		return coordinates
	var seen: Dictionary[Vector2i, bool] = {}
	for file_name: String in directory.get_files():
		var name := file_name.trim_suffix(".bak")
		if not name.ends_with(".save"):
			continue
		var fields := name.trim_suffix(".save").split("_")
		if fields.size() != 2 or not fields[0].is_valid_int() or not fields[1].is_valid_int():
			continue
		var coordinate := Vector2i(int(fields[0]), int(fields[1]))
		if not seen.has(coordinate):
			seen[coordinate] = true
			coordinates.append(coordinate)
	coordinates.sort()
	return coordinates


func write_chunk(coordinate: Vector2i, chunk: Generator.Chunk, payloads: Dictionary[int, PackedByteArray]) -> Error:
	_clear_error()
	if build_recovery_pending:
		return _fail(ERR_BUSY, _chunk_path(coordinate), "上次建造尚未恢复")
	chunk_will_write.emit(coordinate)
	return _write_record(_chunk_path(coordinate), _encode_chunk(coordinate, chunk, payloads, chunk.removed_nature))


func _encode_chunk(coordinate: Vector2i, chunk: Generator.Chunk, payloads: Dictionary[int, PackedByteArray], removed_nature: Dictionary[int, bool]) -> Dictionary:
	# 树与石头记录均扁平化。石头的稠密占格索引由根格记录重建，无需重复保存。
	var record := {
		"version": VERSION, "seed": seed_value, "coordinate": coordinate,
		"moss": chunk.moss, "tree_index": chunk.tree_index, "grass": chunk.grass,
		"trees": _encode_placements(chunk.trees),
		"cell_payloads": payloads,
		"removed_nature": PackedInt32Array(removed_nature.keys()),
		"extra_snow_crystals": chunk.extra_snow_crystals,
	}
	# 所有写入（包括跨块建造事务）都经过这里，不能让后续操作覆盖破碎记录。
	if not chunk.removed_crystals.is_empty():
		record["removed_crystals"] = PackedInt32Array(chunk.removed_crystals.keys())
	if chunk.rocks_initialized:
		record["rocks"] = _encode_placements(chunk.rocks)
	return record


## 把一个建筑的所有受影响区块与放置扣料/分基地仓容变更一起提交。日志先保存旧快照，删除日志才算提交。
## 程序在写入期间中断时，下次进世界会先恢复整笔修改，区块占格、清草、分基地领地与库存能严格对应。
func write_build_transaction(
	changes: Dictionary[Vector2i, BuildChunkChange],
	player_slots: Variant = null,
	player_pos: Variant = null,
	player_overrides: Dictionary = {}
) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, BUILD_TRANSACTION_FILE, "世界目录尚未打开")
	var journal_path := _world_dir.path_join(BUILD_TRANSACTION_FILE)
	if build_recovery_pending or FileAccess.file_exists(journal_path):
		build_recovery_pending = true
		return _fail(ERR_BUSY, journal_path, "上次建造尚未恢复")
	# 目前最大的 2×2 建筑落在两个区块边界的交点时，至多跨四个区块。
	if changes.is_empty() or changes.size() > 4:
		return _fail(ERR_INVALID_PARAMETER, journal_path, "建筑占用区块数量无效")

	var previous_chunks: Array[Dictionary] = []
	for coordinate: Vector2i in changes:
		chunk_will_write.emit(coordinate)
		var path := _chunk_path(coordinate)
		var previous := _read_record(path)
		if last_code != OK:
			return last_code
		if previous.is_empty():
			# 若启用了按需落盘、纯天然未改区块尚无文件，建造提交前先写入其初始基线以便回滚事务。
			var change := changes[coordinate]
			var init_record := _encode_chunk(coordinate, change.data, change.data.cell_payloads, change.data.removed_nature)
			var init_err := _write_record(path, init_record)
			if init_err != OK:
				return init_err
			previous = init_record
		if _decode_chunk(previous, coordinate) == null:
			return _fail(ERR_FILE_CORRUPT, path, "建造前的区块存档无效")
		previous_chunks.append(previous)
	var journal := {"version": VERSION, "seed": seed_value, "chunks": previous_chunks}
	var player_path := _world_dir.path_join("player.save")
	var updated_player: Dictionary = {}
	if player_slots != null or not player_overrides.is_empty():
		var previous_player := _read_record(player_path)
		if last_code != OK:
			return last_code
		if not _is_build_player_record(previous_player):
			return _fail(ERR_FILE_CORRUPT, player_path, "建造前的物品栏存档无效")
		journal["player_before"] = previous_player
		updated_player = previous_player.duplicate()
		updated_player["territory_chunks_side"] = territory_chunks_side
		if player_slots != null:
			updated_player["slots"] = player_slots
		if player_pos is Vector2:
			var pos_vec := player_pos as Vector2
			if is_finite(pos_vec.x) and is_finite(pos_vec.y):
				updated_player["player_pos"] = pos_vec
		for key: Variant in player_overrides:
			updated_player[key] = player_overrides[key]

	var error := _write_record(journal_path, journal)
	if error != OK:
		return error
	build_recovery_pending = true
	for coordinate: Vector2i in changes:
		var change := changes[coordinate]
		var record := _encode_chunk(coordinate, change.data, change.payloads, change.removed_nature)
		if _write_record(_chunk_path(coordinate), record) != OK:
			return _abort_build_write()
	if not updated_player.is_empty() and _write_record(player_path, updated_player) != OK:
		return _abort_build_write()
	if _finish_build_write(journal_path) != OK:
		return _abort_build_write()
	return OK


## 打开世界或重试保存时恢复未提交的建造。日志只写一次，不存在需要回退的 .bak 版本。
func recover_build_transaction() -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, BUILD_TRANSACTION_FILE, "世界目录尚未打开")
	var path := _world_dir.path_join(BUILD_TRANSACTION_FILE)
	var journal := _read_record(path, false)
	build_recovery_pending = not journal.is_empty() or last_code != OK
	if last_code != OK or not build_recovery_pending:
		return last_code
	var chunks: Variant = journal.get("chunks")
	if journal.get("version") != VERSION or journal.get("seed") != seed_value or not chunks is Array or chunks.is_empty() or chunks.size() > 4:
		return _fail(ERR_FILE_CORRUPT, path, "建造恢复日志无效")
	var seen: Dictionary[Vector2i, bool] = {}
	for raw: Variant in chunks:
		if not raw is Dictionary:
			return _fail(ERR_FILE_CORRUPT, path, "建造恢复日志中的区块无效")
		var coordinate: Variant = raw.get("coordinate")
		if not coordinate is Vector2i or seen.has(coordinate) or _decode_chunk(raw, coordinate) == null:
			return _fail(ERR_FILE_CORRUPT, path, "建造恢复日志中的区块无效")
		seen[coordinate] = true
	var player_before: Variant = journal.get("player_before")
	if journal.has("player_before") and not _is_build_player_record(player_before):
		return _fail(ERR_FILE_CORRUPT, path, "建造恢复日志中的物品栏无效")
	var chunk_list: Array = chunks
	for raw_record: Variant in chunk_list:
		var record: Dictionary = raw_record
		chunk_will_write.emit(record["coordinate"])
		if _restore_build_record(_chunk_path(record["coordinate"]), record) != OK:
			return last_code
	if player_before != null and _restore_build_record(_world_dir.path_join("player.save"), player_before) != OK:
		return last_code
	return _finish_build_write(path)


func _is_build_player_record(record: Variant) -> bool:
	return record is Dictionary and record.get("version") == VERSION and record.get("seed") == seed_value and record.get("slots") is Array


func _abort_build_write() -> Error:
	var original_code := last_code
	var original_error := last_error
	if recover_build_transaction() != OK:
		last_error = "%s。建造尚未恢复：%s" % [original_error, last_error]
		return last_code
	last_code = original_code
	last_error = original_error
	return last_code


func _restore_build_record(path: String, previous: Dictionary) -> Error:
	# 只有备份而没有主文件时也重建主文件，保证枚举区块和存档摘要看到一致的结果。
	var current := _read_record(path, false)
	if last_code == OK and current == previous:
		return OK
	_clear_error()
	# 日志还在，可安全清掉本次未提交的主文件。保留写入前的 .bak，防止半座建筑进入回退版本。
	var absolute := _absolute(path)
	if FileAccess.file_exists(absolute):
		var remove_error := DirAccess.remove_absolute(absolute)
		if remove_error != OK:
			return _fail(remove_error, path, "无法移除未提交的存档")
	return _write_record(path, previous)


func _finish_build_write(path: String) -> Error:
	var error := DirAccess.remove_absolute(_absolute(path))
	if error != OK:
		return _fail(error, path, "无法清除建造恢复日志")
	build_recovery_pending = false
	return OK


func _encode_placements(placements: Array[Layout.Placement]) -> PackedInt32Array:
	var entries := PackedInt32Array()
	for placement in placements:
		entries.append_array(PackedInt32Array([
			placement.cells.position.x, placement.cells.position.y, placement.kind, placement.variant]))
	return entries


func _decode_chunk(record: Dictionary, coordinate: Vector2i) -> Generator.Chunk:
	# 先确认版本、种子、坐标及数组尺寸。再由树的占地重建索引，验证存档内部一致。
	if record.get("version") != VERSION or record.get("seed") != seed_value or record.get("coordinate") != coordinate:
		return null
	var moss: Variant = record.get("moss")
	var tree_index: Variant = record.get("tree_index")
	var grass: Variant = record.get("grass")
	var trees: Variant = record.get("trees")
	var rocks: Variant = record.get("rocks", PackedInt32Array())
	var payloads: Variant = record.get("cell_payloads")
	# 原有区块没有这个可选字段，等价于该区块的自然物件从未被破坏。
	var removed_nature: Variant = record.get("removed_nature", PackedInt32Array())
	# 旧档没有此字段，原有蓝水晶全部保留。限制数量并校验索引，防止损坏记录冒充合法格。
	var removed_crystals: Variant = record.get("removed_crystals", PackedInt32Array())
	var cell_count := Generator.SIDE * Generator.SIDE
	if not moss is PackedByteArray or moss.size() != Generator.MASK_SIDE * Generator.MASK_SIDE:
		return null
	if not tree_index is PackedByteArray or tree_index.size() != cell_count:
		return null
	if not grass is PackedByteArray or grass.size() != cell_count:
		return null
	if not trees is PackedInt32Array or trees.size() % PLACEMENT_FIELDS != 0 or trees.size() > cell_count * PLACEMENT_FIELDS:
		return null
	if not rocks is PackedInt32Array or rocks.size() % PLACEMENT_FIELDS != 0 or rocks.size() > cell_count * PLACEMENT_FIELDS:
		return null
	if not payloads is Dictionary or payloads.size() > cell_count:
		return null
	if not removed_crystals is PackedInt32Array or removed_crystals.size() > cell_count:
		return null
	if not removed_nature is PackedInt32Array or removed_nature.size() > cell_count:
		return null

	var chunk := Generator.Chunk.new()
	chunk.origin = coordinate * Generator.SIDE
	# 本次更新前写出的区块继续只使用原水晶候选点，破碎记录也按原坐标保留。
	chunk.extra_snow_crystals = record.get("extra_snow_crystals", false) == true
	chunk.rocks_initialized = record.has("rocks")
	chunk.moss = moss
	chunk.tree_index = tree_index
	chunk.grass = grass
	var reconstructed := PackedByteArray()
	reconstructed.resize(cell_count)
	var area := Rect2i(chunk.origin, Vector2i.ONE * Generator.SIDE)
	for index in range(0, trees.size(), PLACEMENT_FIELDS):
		var kind_id: int = trees[index + 2]
		var variant: int = trees[index + 3]
		if kind_id not in [Layout.Kind.SMALL_TREE, Layout.Kind.LARGE_TREE] or variant < 0 or variant >= 4:
			return null
		var kind := Layout.Kind.LARGE_TREE if kind_id == Layout.Kind.LARGE_TREE else Layout.Kind.SMALL_TREE
		var cells := Rect2i(Vector2i(trees[index], trees[index + 1]), Layout.footprint_size(kind))
		if not cells.intersects(area) or chunk.trees.size() >= 255:
			return null
		chunk.trees.append(Layout.Placement.new(kind, cells, variant))
		var inside := cells.intersection(area)
		for y in range(inside.position.y, inside.end.y):
			for x in range(inside.position.x, inside.end.x):
				var i := (y - chunk.origin.y) * Generator.SIDE + x - chunk.origin.x
				if reconstructed[i] != 0:
					return null
				reconstructed[i] = chunk.trees.size()
	if reconstructed != chunk.tree_index:
		return null
	for index in range(cell_count):
		if chunk.grass[index] > 4 or (chunk.grass[index] != 0 and chunk.tree_index[index] != 0):
			return null
	# 先重建石头占格，再检查破坏记录；否则挖掉的石头在重访时找不到对应根格。
	for index in range(0, rocks.size(), PLACEMENT_FIELDS):
		var kind_id: int = rocks[index + 2]
		var variant: int = rocks[index + 3]
		if kind_id not in [Layout.Kind.SMALL_ROCK, Layout.Kind.LARGE_ROCK] or variant < 0 or variant >= 2:
			return null
		var kind := Layout.Kind.LARGE_ROCK if kind_id == Layout.Kind.LARGE_ROCK else Layout.Kind.SMALL_ROCK
		var cells := Rect2i(Vector2i(rocks[index], rocks[index + 1]), Layout.footprint_size(kind))
		if not chunk.try_add_rock(Layout.Placement.new(kind, cells, variant)):
			return null
	for index: Variant in payloads:
		var payload: Variant = payloads[index]
		if not index is int or index < 0 or index >= cell_count:
			return null
		if not payload is PackedByteArray or payload.is_empty() or payload.size() > MAX_CELL_PAYLOAD_BYTES:
			return null
		chunk.cell_payloads[index] = payload
	for index: int in removed_crystals:
		if index < 0 or index >= cell_count or chunk.removed_crystals.has(index):
			return null
		chunk.removed_crystals[index] = true
	for index: int in removed_nature:
		if index < 0 or index >= cell_count or chunk.removed_nature.has(index):
			return null
		@warning_ignore("integer_division")
		var local := Vector2i(index % Generator.SIDE, index / Generator.SIDE)
		var placement := chunk.natural_at(local)
		if placement == null or placement.cells.position != chunk.origin + local:
			return null
		chunk.removed_nature[index] = true
	return chunk


func _read_record(path: String, allow_backup: bool = true) -> Dictionary:
	var source := path
	var file := FileAccess.open(source, FileAccess.READ)
	if allow_backup and file == null and FileAccess.get_open_error() == ERR_FILE_NOT_FOUND:
		# 替换过程中若只留下上一版备份，从备份恢复。主文件仍存在却损坏时报告错误。
		source = path + ".bak"
		file = FileAccess.open(source, FileAccess.READ)
	if file == null:
		var error := FileAccess.get_open_error()
		if error != ERR_FILE_NOT_FOUND:
			_fail(error, source, "无法打开存档")
		return {}
	var length := file.get_length()
	if length <= CHECKSUM_BYTES or length > MAX_FILE_BYTES:
		_fail(ERR_FILE_CORRUPT, source, "存档长度无效")
		return {}
	var encoded := file.get_buffer(length)
	if encoded.size() != length:
		_fail(ERR_FILE_CANT_READ, source, "存档读取不完整")
		return {}
	var body := encoded.slice(CHECKSUM_BYTES)
	if encoded.slice(0, CHECKSUM_BYTES) != _checksum(body):
		_fail(ERR_FILE_CORRUPT, source, "存档校验失败")
		return {}
	var record: Variant = bytes_to_var(body)
	if not record is Dictionary or record.is_empty():
		_fail(ERR_FILE_CORRUPT, source, "存档无法解析")
		return {}
	return record


func _write_record(path: String, record: Dictionary) -> Error:
	var absolute := _absolute(path)
	var base_dir := absolute.get_base_dir()
	if not DirAccess.dir_exists_absolute(base_dir):
		var mkdir_error := DirAccess.make_dir_recursive_absolute(base_dir)
		if mkdir_error != OK:
			return _fail(mkdir_error, path, "无法建立存档目录")
	var body := var_to_bytes(record)
	if body.is_empty() or body.size() + CHECKSUM_BYTES > MAX_FILE_BYTES:
		return _fail(ERR_INVALID_DATA, path, "存档数据大小超出限制")
	var encoded := _checksum(body)
	encoded.append_array(body)
	# 先写临时文件并读回验证。Windows 对同名文件改名可能先删除目标，因此先把旧档移到备份位置。
	# 这样若程序在两次改名之间中断，至少还能找到上一版完整快照。
	var temporary := "%s.%d.tmp" % [absolute, OS.get_process_id()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return _fail(FileAccess.get_open_error(), path, "无法打开临时存档")
	var written := file.store_buffer(encoded)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if not written or write_error != OK or FileAccess.get_file_as_bytes(temporary) != encoded:
		DirAccess.remove_absolute(temporary)
		return _fail(ERR_FILE_CANT_WRITE, path, "临时存档写入不完整")
	if FileAccess.file_exists(absolute):
		var backup := absolute + ".bak"
		if FileAccess.file_exists(backup):
			var remove_error := DirAccess.remove_absolute(backup)
			if remove_error != OK:
				DirAccess.remove_absolute(temporary)
				return _fail(remove_error, path, "无法清理上一版备份")
		var backup_error := DirAccess.rename_absolute(absolute, backup)
		if backup_error != OK:
			DirAccess.remove_absolute(temporary)
			return _fail(backup_error, path, "无法保留上一版存档")
	var rename_error := DirAccess.rename_absolute(temporary, absolute)
	if rename_error != OK:
		DirAccess.remove_absolute(temporary)
		return _fail(rename_error, path, "无法提交临时存档")
	return OK


func _checksum(body: PackedByteArray) -> PackedByteArray:
	# 将校验值与数据一同写入，读档时能识别截断和意外改动。
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(body)
	return context.finish()


func _chunk_path(coordinate: Vector2i) -> String:
	return _chunks_dir.path_join("%d_%d.save" % [coordinate.x, coordinate.y])


func _absolute(path: String) -> String:
	return ProjectSettings.globalize_path(path)


func _valid_density(value: Variant) -> bool:
	return value is float and is_finite(value) and value >= 0.0 and value <= 1.0


func _clear_error() -> void:
	last_code = OK
	last_error = ""


func _fail(code: Error, path: String, reason: String) -> Error:
	last_code = code
	last_error = "%s（%s，%s）" % [reason, path, error_string(code)]
	return code


## 只读读取当前默认（上次游玩）世界种子；不存在或损坏时返回 0。
func read_default_seed() -> int:
	var res := _read_record_silent(ROOT.path_join("default_world.save"))
	if not bool(res.get("ok", false)):
		return 0
	var rec: Dictionary = res.get("record", {})
	if rec.is_empty():
		return 0
	var saved_seed: Variant = rec.get("seed")
	if rec.get("version") != VERSION or not saved_seed is int or int(saved_seed) <= 0:
		return 0
	return int(saved_seed)


## 判断指定正整数种子的世界目录是否已存在。
func world_exists(target_seed: int) -> bool:
	if target_seed <= 0:
		return false
	return DirAccess.dir_exists_absolute(_absolute(ROOT.path_join("seed_%d" % target_seed)))


## 抽取 1..2147483647 中尚未被任何存档目录占用的随机正整数种子。
func draw_unused_seed(exclude_seed: int = 0) -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var candidate := rng.randi_range(1, 2147483647)
	var guard := 0
	while (candidate == exclude_seed or world_exists(candidate)) and guard < 128:
		candidate = rng.randi_range(1, 2147483647)
		guard += 1
	return candidate


## 扫描全部已存世界并返回供开始界面展示的摘要清单（按最近保存时间降序排列）。
func list_worlds() -> Array[Dictionary]:
	var worlds: Array[Dictionary] = []
	var abs_root := _absolute(ROOT)
	if not DirAccess.dir_exists_absolute(abs_root):
		return worlds
	var default_seed := read_default_seed()
	var dirs := DirAccess.get_directories_at(abs_root)
	for dir_name: String in dirs:
		if not dir_name.begins_with("seed_"):
			continue
		var seed_str := dir_name.substr(5)
		if not seed_str.is_valid_int():
			continue
		var target_seed := int(seed_str)
		if target_seed <= 0:
			continue
		var world_dir := ROOT.path_join(dir_name)
		var abs_world_dir := _absolute(world_dir)
		var world_res := _read_record_silent(world_dir.path_join("world.save"))
		var world_ok := bool(world_res.get("ok", false))
		var world_rec: Dictionary = world_res.get("record", {})
		var corrupt := (not world_ok) or world_rec.is_empty()
		if not corrupt and (world_rec.get("version") != VERSION or world_rec.get("seed") != target_seed):
			corrupt = true
		var saved_difficulty: Variant = world_rec.get("difficulty", Difficulty.EASY)
		if not valid_difficulty(saved_difficulty):
			corrupt = true
		var display_name := "世界 #%d" % target_seed
		var updated_unix := 0
		if not corrupt:
			var raw_name: Variant = world_rec.get("world_name", "")
			if raw_name is String and not String(raw_name).strip_edges().is_empty():
				display_name = String(raw_name).strip_edges()
			var raw_ts: Variant = world_rec.get("updated_unix", 0)
			if raw_ts is int:
				updated_unix = int(raw_ts)
		if updated_unix <= 0:
			updated_unix = _max_world_mtime(abs_world_dir)

		var day_count := 1
		var time_hours := 8.0
		var time_res := _read_record_silent(world_dir.path_join("time.save"))
		if bool(time_res.get("ok", false)):
			var time_rec: Dictionary = time_res.get("record", {})
			if not time_rec.is_empty() and time_rec.get("version") == VERSION and time_rec.get("seed") == target_seed:
				var raw_day: Variant = time_rec.get("day_count", 1)
				var raw_hour: Variant = time_rec.get("time_hours", 8.0)
				if raw_day is int and int(raw_day) >= 1:
					day_count = int(raw_day)
				if raw_hour is float or raw_hour is int:
					var hr := float(raw_hour)
					if is_finite(hr) and hr >= 0.0 and hr < 24.0:
						time_hours = hr

		var sub_base_count := 0
		var territory_area := -1
		var player_res := _read_record_silent(world_dir.path_join("player.save"))
		if bool(player_res.get("ok", false)):
			var player_rec: Dictionary = player_res.get("record", {})
			if player_rec.is_empty():
				# 尚未开始游玩的世界只有主基地。读取损坏则保留未知状态。
				territory_area = TerritorySystem.new().get_territory_area()
			elif player_rec.get("version") == VERSION and player_rec.get("seed") == target_seed:
				var raw_subs: Variant = player_rec.get("sub_bases", [])
				if raw_subs is Array:
					var territory := TerritorySystem.new()
					var saved_side: Variant = player_rec.get("territory_chunks_side")
					if saved_side is int and saved_side >= 1:
						territory.territory_chunks_side = clampi(saved_side, 1, 8)
					if territory.deserialize_sub_bases(raw_subs):
						sub_base_count = territory.sub_base_count()
						territory_area = territory.get_territory_area()

		var explored_chunks := 0
		var map_res := _read_record_silent(world_dir.path_join("map.save"))
		if bool(map_res.get("ok", false)):
			var map_rec: Dictionary = map_res.get("record", {})
			if not map_rec.is_empty() and map_rec.get("version") == VERSION and map_rec.get("seed") == target_seed:
				var raw_masks: Variant = map_rec.get("explored_masks", [])
				if raw_masks is Array:
					explored_chunks = (raw_masks as Array).size()

		var chunk_count := _count_saved_chunks(abs_world_dir.path_join("chunks"))
		worlds.append({
			"seed": target_seed,
			"world_name": display_name,
			"difficulty": Difficulty.EASY if corrupt else int(saved_difficulty),
			"day_count": day_count,
			"time_hours": time_hours,
			"sub_base_count": sub_base_count,
			"territory_area": territory_area,
			"chunk_count": chunk_count,
			"explored_chunks": explored_chunks,
			"updated_unix": updated_unix,
			"is_last_played": target_seed == default_seed,
			"corrupt": corrupt,
		})

	worlds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := int(a["updated_unix"])
		var tb := int(b["updated_unix"])
		if ta != tb:
			return ta > tb
		var la := bool(a["is_last_played"])
		var lb := bool(b["is_last_played"])
		if la != lb:
			return la
		return int(a["seed"]) > int(b["seed"])
	)
	return worlds


## 删除指定种子的整个存档目录，并在删掉默认世界时自动切换或清理 default_world.save。
func delete_world(target_seed: int) -> Error:
	_clear_error()
	if target_seed <= 0:
		return _fail(ERR_INVALID_PARAMETER, ROOT, "删除世界时种子必须为正整数")
	var world_dir := ROOT.path_join("seed_%d" % target_seed)
	var abs_world := _absolute(world_dir)
	if DirAccess.dir_exists_absolute(abs_world):
		var err := _remove_dir_recursive(abs_world)
		if err != OK:
			return _fail(err, world_dir, "无法删除世界存档目录")

	if read_default_seed() == target_seed:
		var remaining := list_worlds()
		var replacement_seed := 0
		for entry: Dictionary in remaining:
			if not bool(entry["corrupt"]):
				replacement_seed = int(entry["seed"])
				break
		if replacement_seed > 0:
			return save_default_seed(replacement_seed)
		var default_abs := _absolute(ROOT.path_join("default_world.save"))
		if FileAccess.file_exists(default_abs):
			var rm_err := DirAccess.remove_absolute(default_abs)
			if rm_err != OK:
				return _fail(rm_err, "default_world.save", "无法清理默认世界记录")
		var bak_abs := default_abs + ".bak"
		if FileAccess.file_exists(bak_abs):
			DirAccess.remove_absolute(bak_abs)
	return OK


func _read_record_silent(path: String) -> Dictionary:
	var source := path
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null and FileAccess.get_open_error() == ERR_FILE_NOT_FOUND:
		source = path + ".bak"
		file = FileAccess.open(source, FileAccess.READ)
	if file == null:
		var err := FileAccess.get_open_error()
		return {"ok": err == ERR_FILE_NOT_FOUND, "record": {}}
	var length := file.get_length()
	if length <= CHECKSUM_BYTES or length > MAX_FILE_BYTES:
		return {"ok": false, "record": {}}
	var encoded := file.get_buffer(length)
	if encoded.size() != length:
		return {"ok": false, "record": {}}
	var body := encoded.slice(CHECKSUM_BYTES)
	if encoded.slice(0, CHECKSUM_BYTES) != _checksum(body):
		return {"ok": false, "record": {}}
	var record: Variant = bytes_to_var(body)
	if not record is Dictionary or record.is_empty():
		return {"ok": false, "record": {}}
	return {"ok": true, "record": record}


func _max_world_mtime(abs_world_dir: String) -> int:
	var latest := 0
	for file_name: String in ["world.save", "player.save", "time.save", "map.save", "factories.save", "logistics.save"]:
		var full := abs_world_dir.path_join(file_name)
		if FileAccess.file_exists(full):
			latest = maxi(latest, int(FileAccess.get_modified_time(full)))
	return latest


func _count_saved_chunks(abs_chunks_dir: String) -> int:
	if not DirAccess.dir_exists_absolute(abs_chunks_dir):
		return 0
	var count := 0
	for file_name: String in DirAccess.get_files_at(abs_chunks_dir):
		if file_name.ends_with(".save"):
			count += 1
	return count


func _remove_dir_recursive(abs_dir: String) -> Error:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return OK
	for sub_name: String in DirAccess.get_directories_at(abs_dir):
		if sub_name.is_empty() or sub_name == "." or sub_name == "..":
			continue
		var sub_err := _remove_dir_recursive(abs_dir.path_join(sub_name))
		if sub_err != OK:
			return sub_err
	for file_name: String in DirAccess.get_files_at(abs_dir):
		var rm_err := DirAccess.remove_absolute(abs_dir.path_join(file_name))
		if rm_err != OK:
			return rm_err
	return DirAccess.remove_absolute(abs_dir)
