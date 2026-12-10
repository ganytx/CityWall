extends RefCounted
## 每个种子有独立存档。区块以绝对区块坐标命名，内存卸载或迁移相机原点不会移动文件。

const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const ROOT := "user://city_wall_worlds"
const VERSION: int = 1
const MAX_FILE_BYTES: int = 4 * 1024 * 1024
const MAX_CELL_PAYLOAD_BYTES: int = 8 * 1024
const PLACEMENT_FIELDS: int = 4
const CHECKSUM_BYTES: int = 32

var seed_value: int
var tree_density: float
var grass_density: float
var last_error: String = ""
var last_code: Error = OK
var _world_dir: String
var _chunks_dir: String


func open_world(requested_seed: int, default_seed: int, default_trees: float, default_grass: float) -> Error:
	# 0 打开首次记录的默认世界，非零种子直接定位它自己的目录。
	_clear_error()
	seed_value = requested_seed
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

	var world_dir := ROOT.path_join("seed_%d" % seed_value)
	_world_dir = world_dir
	_chunks_dir = world_dir.path_join("chunks")
	var metadata_path := world_dir.path_join("world.save")
	var metadata := _read_record(metadata_path)
	if last_code != OK:
		return last_code
	if metadata.is_empty():
		# 有区块却没有世界参数时，无法保证后续新块与旧档相容，保留文件并报告错误。
		if DirAccess.dir_exists_absolute(_absolute(_chunks_dir)) and not DirAccess.get_files_at(_absolute(_chunks_dir)).is_empty():
			return _fail(ERR_FILE_CORRUPT, metadata_path, "区块目录存在，但缺少世界存档")
		var error := _write_record(metadata_path, {
			"version": VERSION, "seed": seed_value,
			"tree_density": default_trees, "grass_density": default_grass,
		})
		if error != OK:
			return error
		tree_density = default_trees
		grass_density = default_grass
	else:
		if metadata.get("version") != VERSION or metadata.get("seed") != seed_value:
			return _fail(ERR_FILE_CORRUPT, metadata_path, "世界种子或存档版本不匹配")
		var saved_trees: Variant = metadata.get("tree_density")
		var saved_grass: Variant = metadata.get("grass_density")
		if not _valid_density(saved_trees) or not _valid_density(saved_grass):
			return _fail(ERR_FILE_CORRUPT, metadata_path, "世界生成参数无效")
		tree_density = saved_trees
		grass_density = saved_grass
	if requested_seed == 0 and not FileAccess.file_exists(default_path):
		return _write_record(default_path, {"version": VERSION, "seed": seed_value})
	return OK


## 手动切换并持久化默认世界种子；已有世界目录与区块存档保留在磁盘不被删除。
func save_default_seed(new_seed: int) -> Error:
	_clear_error()
	if new_seed <= 0:
		return _fail(ERR_INVALID_PARAMETER, ROOT.path_join("default_world.save"), "世界种子必须为正整数")
	return _write_record(ROOT.path_join("default_world.save"), {"version": VERSION, "seed": new_seed})


## 读取当前种子的玩家物品栏与基地仓库存档。返回空字典且 last_code == OK 代表新世界尚未建档；旧档缺 base_slots 时视为空仓库。
func read_player_state() -> Dictionary:
	_clear_error()
	var path := _world_dir.path_join("player.save")
	var record := _read_record(path)
	if record.is_empty():
		return {}
	var saved_slots: Variant = record.get("slots")
	var saved_selected: Variant = record.get("selected_index")
	var saved_base_slots: Variant = record.get("base_slots", [])
	if (record.get("version") != VERSION or record.get("seed") != seed_value
			or not saved_slots is Array or not saved_selected is int or not saved_base_slots is Array):
		_fail(ERR_FILE_CORRUPT, path, "玩家物品栏存档无效")
		return {}
	return {"slots": saved_slots, "selected_index": saved_selected, "base_slots": saved_base_slots}


## 保存当前种子的玩家物品栏、选中索引与基地仓库槽位，复用 SHA-256 与临时/备份文件原子写盘。
func write_player_state(slots_data: Array, selected_index: int, base_slots_data: Array = []) -> Error:
	_clear_error()
	if _world_dir.is_empty():
		return _fail(ERR_UNCONFIGURED, "player.save", "世界目录尚未打开")
	return _write_record(_world_dir.path_join("player.save"), {
		"version": VERSION,
		"seed": seed_value,
		"slots": slots_data,
		"selected_index": selected_index,
		"base_slots": base_slots_data,
	})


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


func write_chunk(coordinate: Vector2i, chunk: Generator.Chunk, payloads: Dictionary[int, PackedByteArray]) -> Error:
	# 树与石头记录均扁平化。石头的稠密占格索引由根格记录重建，无需重复保存。
	_clear_error()
	var record := {
		"version": VERSION, "seed": seed_value, "coordinate": coordinate,
		"moss": chunk.moss, "tree_index": chunk.tree_index, "grass": chunk.grass,
		"trees": _encode_placements(chunk.trees),
		"cell_payloads": payloads,
		"removed_nature": PackedInt32Array(chunk.removed_nature.keys()),
	}
	if chunk.rocks_initialized:
		record["rocks"] = _encode_placements(chunk.rocks)
	return _write_record(_chunk_path(coordinate), record)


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
	if not removed_nature is PackedInt32Array or removed_nature.size() > cell_count:
		return null

	var chunk := Generator.Chunk.new()
	chunk.origin = coordinate * Generator.SIDE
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


func _read_record(path: String) -> Dictionary:
	var source := path
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null and FileAccess.get_open_error() == ERR_FILE_NOT_FOUND:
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
