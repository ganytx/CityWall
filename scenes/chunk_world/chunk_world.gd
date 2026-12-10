extends "res://scenes/forest_preview/forest_preview.gd"
## 管理区块分帧加载与近场显示。存档、内存数据和场景节点有各自的生命周期。

const ForestView = preload("res://scenes/forest_preview/forest_preview.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const ChunkSave = preload("res://scenes/chunk_world/chunk_save.gd")
const CHUNK_GROUND = preload("res://scenes/chunk_world/chunk_ground.gdshader")
const DIRT = preload("res://assets/world/forest/ground_dirt.png")
const MOSS = preload("res://assets/world/forest/ground_moss.png")
const DATA_RADIUS: int = 11
const DATA_SIDE: int = DATA_RADIUS * 2 + 1
const DATA_COUNT: int = DATA_SIDE * DATA_SIDE
## 出生区块和一圈邻块就绪后开放移动，内存窗口继续补齐。
const SPAWN_READY_RADIUS: int = 1
const VIEW_MARGIN_PX: float = 192.0

@export_group("Streaming")
@export_range(1, 16) var data_chunks_per_frame: int = 4
@export_range(1, 8) var view_chunks_per_frame: int = 2
## 读盘或生成按整区块分批，达到时间预算后把其余区块留给下一帧。
@export_range(500, 12000, 500) var data_budget_usec: int = 2500
@export_range(1, 5) var minimum_view_radius: int = 2
@export_range(1, 32) var rebase_distance_chunks: int = 8

@onready var chunk_ground: Node2D = $ChunkGround
@onready var world_camera: Camera2D = $WorldCamera
@onready var streaming_edges: CollisionShape2D = $StreamingBoundary/Edges

class ChunkView:
	var terrain: ColorRect
	var props: Array[ForestView.PropView] = []


var _generator: Generator
var _save := ChunkSave.new()
var _saved_loads: int = 0
var _new_chunks: int = 0
var _storage_error: String = ""
# _data 保存已读盘或已经成功写盘的数据，_active 只保存有画面和碰撞的区块。
var _data: Dictionary[Vector2i, Generator.Chunk] = {}
var _active: Dictionary[Vector2i, ChunkView] = {}
var _data_queue: Array[Vector2i] = []
var _view_queue: Array[Vector2i] = []
var _data_window := Rect2i()
var _view_window := Rect2i()
var _player_chunk := Vector2i.ZERO
var _origin_chunk := Vector2i.ZERO
var _camera_framing := Vector2.ZERO
var _camera_previous := Vector2.ZERO
var _camera_current := Vector2.ZERO
var _movement_ready: bool = false
var _boundary_dirty: bool = true
var _boundary_shape := ConcavePolygonShape2D.new()


func _ready() -> void:
	player.set_physics_process(false)
	# 玩家先在物理帧移动，世界相机随后取得脚底位置。相机的历史位置由本场景管理。
	process_physics_priority = player.process_physics_priority + 1
	_camera_framing = camera.position + camera.offset
	world_camera.zoom = camera.zoom
	camera.enabled = false
	camera = world_camera
	_setup_view_layers()
	player.position = view_at_world_cell(Generator.SPAWN_CELL)
	_apply_depth_mode()
	camera.enabled = true
	camera.make_current()
	_update_camera()
	_choose_seed()
	if _save.open_world(world_seed, seed_value, tree_density, grass_density) != OK:
		_stop_for_storage_error()
		return
	seed_value = _save.seed_value
	_generator = Generator.new(seed_value, _save.tree_density, _save.grass_density)
	_player_chunk = Generator.cell_to_chunk(world_cell_at_view(player.position))
	_refresh_data_window()
	_refresh_view_window()
	_update_hud()


## 把当前画面坐标转成绝对世界格。切换景深、迁移局部原点均不改变该格的编号。
func world_cell_at_view(view_position: Vector2) -> Vector2i:
	var ground_position := projection.view_to_ground(view_position) / float(Generator.CELL_SIZE)
	var cell := Vector2i(floori(ground_position.x), floori(ground_position.y))
	return _origin_chunk * Generator.SIDE + cell


## 将绝对格的中心投影到当前局部画面坐标。用中心而非格边，便于角色站位和命中测试。
func view_at_world_cell(world_cell: Vector2i) -> Vector2:
	var center := _local_ground(world_cell) + Vector2.ONE * Generator.CELL_SIZE * 0.5
	return projection.ground_to_view(center)


## 先查内存或存档中的天然地表。未探索处按种子临时采样，只做查询时不增加存档和场景节点。
func get_natural_cell(world_cell: Vector2i) -> Dictionary:
	if _generator == null:
		return {}
	var coordinate := Generator.cell_to_chunk(world_cell)
	var data := _cached_or_saved_chunk(coordinate)
	if data == null:
		if _save.last_code != OK:
			push_error(_save.last_error)
			return {}
		data = _generator.generate_chunk(coordinate)
	var local := world_cell - data.origin
	var occupant := data.natural_at(local)
	var result := {
		"biome": Generator.biome_at(world_cell),
		"moss": data.moss_at(local),
		"kind": &"empty",
		"solid": false,
	}
	if occupant != null:
		result["kind"] = [&"grass", &"small_tree", &"large_tree"][occupant.kind]
		result["solid"] = occupant.is_solid()
		result["footprint"] = occupant.cells
		result["variant"] = occupant.variant
	return result


## 读取建设系统留在绝对格上的字节数据。远处区块也可直接读档，空数据表示无记录。
func read_cell_payload(world_cell: Vector2i) -> PackedByteArray:
	if _generator == null:
		return PackedByteArray()
	var data := _cached_or_saved_chunk(Generator.cell_to_chunk(world_cell))
	if data == null:
		if _save.last_code != OK:
			push_error(_save.last_error)
		return PackedByteArray()
	var index := _local_index(world_cell - data.origin)
	return data.cell_payloads.get(index, PackedByteArray())


## 建设数据写盘成功后才更新内存副本。传入空字节数组表示移除这个格的记录。
func write_cell_payload(world_cell: Vector2i, payload: PackedByteArray) -> Error:
	if _generator == null:
		return ERR_UNCONFIGURED
	if payload.size() > ChunkSave.MAX_CELL_PAYLOAD_BYTES:
		return ERR_INVALID_PARAMETER
	var coordinate := Generator.cell_to_chunk(world_cell)
	var data := _cached_or_saved_chunk(coordinate)
	if data == null:
		if _save.last_code != OK:
			push_error(_save.last_error)
			return _save.last_code
		if payload.is_empty():
			return OK
		data = _generator.generate_chunk(coordinate)
	var index := _local_index(world_cell - data.origin)
	var updated: Dictionary[int, PackedByteArray] = data.cell_payloads.duplicate()
	if payload.is_empty():
		updated.erase(index)
	else:
		updated[index] = payload
	var error := _save.write_chunk(coordinate, data, updated)
	if error != OK:
		push_error(_save.last_error)
		return error
	data.cell_payloads = updated
	return OK


func _cached_or_saved_chunk(coordinate: Vector2i) -> Generator.Chunk:
	if _data.has(coordinate):
		return _data[coordinate]
	return _save.read_chunk(coordinate)


func _local_index(local_cell: Vector2i) -> int:
	return local_cell.y * Generator.SIDE + local_cell.x


func _local_ground(world_cell: Vector2i) -> Vector2:
	return Vector2(world_cell - _origin_chunk * Generator.SIDE) * Generator.CELL_SIZE


func _refresh_data_window() -> void:
	var padding := Vector2i.ONE * DATA_RADIUS
	_data_window = Rect2i(_player_chunk - padding, Vector2i.ONE * DATA_SIDE)
	# 玩家换区块时，只回收窗口外的内存副本。磁盘上的记录保留，用来重访和恢复建设数据。
	for coordinate in _data.keys():
		if not _data_window.has_point(coordinate):
			_data.erase(coordinate)
	_data_queue.clear()
	for coordinate in _farthest_first(_data_window):
		if not _data.has(coordinate):
			_data_queue.append(coordinate)


func _refresh_view_window() -> void:
	# 用视口半宽高和留边计算近场范围，让镜头边缘之外的树冠和阴影也能提前准备。
	var chunk_extent := projection.ground_to_view(Vector2.ONE * Generator.PIXELS)
	var half_view := get_viewport_rect().size / camera.zoom * 0.5
	var need := (half_view + Vector2.ONE * VIEW_MARGIN_PX) / chunk_extent
	var radius := Vector2i(
		clampi(ceili(need.x), minimum_view_radius, DATA_RADIUS),
		clampi(ceili(need.y), minimum_view_radius, DATA_RADIUS))
	var window := Rect2i(_player_chunk - radius, radius * 2 + Vector2i.ONE)
	if window == _view_window:
		return
	_view_window = window
	for coordinate in _active.keys():
		if not _view_window.has_point(coordinate):
			_remove_view(coordinate)
	_view_queue.clear()
	for coordinate in _farthest_first(_view_window):
		if not _active.has(coordinate):
			_view_queue.append(coordinate)


func _farthest_first(window: Rect2i) -> Array[Vector2i]:
	# 队列从尾部弹出，所以远处排在前、近处排在后。登录时出生周围一圈会优先加载。
	var result: Array[Vector2i] = []
	for y in range(window.position.y, window.end.y):
		for x in range(window.position.x, window.end.x):
			result.append(Vector2i(x, y))
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _ring(a - _player_chunk) > _ring(b - _player_chunk))
	return result


func _ring(delta: Vector2i) -> int:
	return maxi(absi(delta.x), absi(delta.y))


func _process(_delta: float) -> void:
	_update_camera()
	if not _storage_error.is_empty():
		_update_atmosphere()
		_update_hud()
		return
	# 调整窗口大小时只更新画面和碰撞的目标范围。数据窗口仍为 23×23。
	_refresh_view_window()
	var deadline := Time.get_ticks_usec() + data_budget_usec
	for i in range(data_chunks_per_frame):
		if _data_queue.is_empty() or (i > 0 and Time.get_ticks_usec() >= deadline):
			break
		var coordinate: Vector2i = _data_queue.pop_back()
		if not _load_streaming_chunk(coordinate):
			return
	for i in range(view_chunks_per_frame):
		if _view_queue.is_empty():
			break
		var coordinate: Vector2i = _view_queue.back()
		if not _data.has(coordinate):
			break
		_view_queue.pop_back()
		_add_view(coordinate, _data[coordinate])
	_update_streaming_boundary()
	if not _movement_ready and _spawn_area_ready():
		_movement_ready = true
		player.set_physics_process(true)
	_update_atmosphere()
	_sync_player_shadow()
	if grid_overlay.visible:
		grid_overlay.queue_redraw()
	_update_hud()


func _load_streaming_chunk(coordinate: Vector2i) -> bool:
	# 只有确认从未存过的区块才生成。首次落盘后才加入缓存，读档错误走暂停逻辑。
	var data := _save.read_chunk(coordinate)
	if _save.last_code != OK:
		_stop_for_storage_error()
		return false
	if data != null:
		_saved_loads += 1
	else:
		data = _generator.generate_chunk(coordinate)
		if _save.write_chunk(coordinate, data, data.cell_payloads) != OK:
			_stop_for_storage_error()
			return false
		_new_chunks += 1
	_data[coordinate] = data
	return true


func _stop_for_storage_error() -> void:
	_storage_error = _save.last_error
	push_error(_storage_error)
	player.set_physics_process(false)
	set_physics_process(false)
	_update_hud()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var coordinate := Generator.cell_to_chunk(world_cell_at_view(player.position))
	if coordinate != _player_chunk:
		_player_chunk = coordinate
		if _ring(coordinate - _origin_chunk) >= rebase_distance_chunks:
			_shift_origin(coordinate)
		_refresh_data_window()
		_refresh_view_window()
	# 物理帧里的景深切换、原点迁移和旧实例回收也会改变边界，须在下一次角色移动前更新。
	_update_streaming_boundary()
	_camera_previous = _camera_current
	var weight := 1.0 - exp(-player.camera_follow_speed * delta)
	_camera_current = _camera_current.lerp(player.position + _camera_framing, weight)


func _shift_origin(coordinate: Vector2i) -> void:
	# 同时平移玩家、镜头两帧位置和场景物件。插值两端都平移后，玩家在屏幕上的相对位置连续。
	var shift := projection.ground_to_view(Vector2(coordinate - _origin_chunk) * Generator.PIXELS)
	_origin_chunk = coordinate
	player.position -= shift
	player.reset_physics_interpolation()
	_camera_previous -= shift
	_camera_current -= shift
	_reposition_scene()


func _apply_depth_mode() -> void:
	var player_ground := projection.view_to_ground(player.position)
	_project_player(player_ground)
	_reposition_scene()
	_apply_depth_materials()
	_camera_current = player.position + _camera_framing
	_camera_previous = _camera_current
	_update_camera()


func _update_camera() -> void:
	# 渲染帧在相邻物理帧之间插值。WorldCamera 自带插值已关闭，避免同一位置补两次。
	var fraction := Engine.get_physics_interpolation_fraction()
	camera.position = _camera_previous.lerp(_camera_current, fraction)
	camera.force_update_scroll()


func _reposition_scene() -> void:
	for coordinate in _active:
		_project_ground(_active[coordinate].terrain, coordinate * Generator.SIDE)
	for view in _views:
		_project_prop(view, _local_ground(view.placement.cells.position))
	_boundary_dirty = true
	contacts.queue_redraw()
	grid_overlay.queue_redraw()


func _project_ground(rect: ColorRect, origin: Vector2i) -> void:
	rect.position = projection.ground_to_view(_local_ground(origin))
	rect.size = projection.ground_to_view(Vector2.ONE * Generator.PIXELS)
	rect.reset_physics_interpolation()


func _add_view(coordinate: Vector2i, data: Generator.Chunk) -> void:
	var view := ChunkView.new()
	view.terrain = _create_ground(data)
	var own_area := Rect2i(data.origin, Vector2i.ONE * Generator.SIDE)
	for tree in data.trees:
		if own_area.has_point(tree.cells.position):
			_add_prop(view, tree)
	for y in range(Generator.SIDE):
		for x in range(Generator.SIDE):
			if data.grass[y * Generator.SIDE + x] > 0:
				_add_prop(view, data.natural_at(Vector2i(x, y)))
	# 地面和碰撞都已放入场景，现在才发布该区块可用。
	_active[coordinate] = view
	_boundary_dirty = true
	contacts.queue_redraw()


func _spawn_area_ready() -> bool:
	# 起步前只检查出生点周围一圈，覆盖默认初始视野并确保出生区块的树碰撞到齐。
	for y in range(-SPAWN_READY_RADIUS, SPAWN_READY_RADIUS + 1):
		for x in range(-SPAWN_READY_RADIUS, SPAWN_READY_RADIUS + 1):
			if not _active.has(_player_chunk + Vector2i(x, y)):
				return false
	return true


func _update_streaming_boundary() -> void:
	if not _boundary_dirty:
		return
	_boundary_dirty = false
	var walkable: Dictionary[Vector2i, bool] = {}
	for coordinate in _active:
		# 大树由占地左上角的区块创建，可能从北边、西边或西北角跨进来。
		# 这三处的场景都就绪时，本区块才有完整的实际碰撞。
		if (_active.has(coordinate + Vector2i.UP)
				and _active.has(coordinate + Vector2i.LEFT)
				and _active.has(coordinate - Vector2i.ONE)):
			walkable[coordinate] = true
	var segments := PackedVector2Array()
	for coordinate in walkable:
		var top_left := projection.ground_to_view(_local_ground(coordinate * Generator.SIDE))
		var bottom_right := top_left + projection.ground_to_view(Vector2.ONE * Generator.PIXELS)
		var top_right := Vector2(bottom_right.x, top_left.y)
		var bottom_left := Vector2(top_left.x, bottom_right.y)
		# 只给可走区域的外缘加线段，两侧均可走的区块边界保持畅通。
		if not walkable.has(coordinate + Vector2i.UP):
			segments.append(top_left)
			segments.append(top_right)
		if not walkable.has(coordinate + Vector2i.RIGHT):
			segments.append(top_right)
			segments.append(bottom_right)
		if not walkable.has(coordinate + Vector2i.DOWN):
			segments.append(bottom_right)
			segments.append(bottom_left)
		if not walkable.has(coordinate + Vector2i.LEFT):
			segments.append(bottom_left)
			segments.append(top_left)
	if segments.is_empty():
		streaming_edges.shape = null
	else:
		_boundary_shape.segments = segments
		streaming_edges.shape = _boundary_shape


func _add_prop(view: ChunkView, placement: Layout.Placement) -> void:
	var prop := _add_placement(placement)
	view.props.append(prop)
	_project_prop(prop, _local_ground(placement.cells.position))


func _create_ground(data: Generator.Chunk) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = CHUNK_GROUND
	material.set_shader_parameter("dirt_texture", DIRT)
	material.set_shader_parameter("moss_texture", MOSS)
	var image := Image.create_from_data(Generator.MASK_SIDE, Generator.MASK_SIDE, false, Image.FORMAT_R8, data.moss)
	material.set_shader_parameter("terrain_mask", ImageTexture.create_from_image(image))
	material.set_shader_parameter("chunk_pixels", float(Generator.PIXELS))
	material.set_shader_parameter("mask_inner_side", float(Generator.SIDE))
	var origin_x := int(data.origin.x) * Generator.CELL_SIZE
	var origin_y := int(data.origin.y) * Generator.CELL_SIZE
	# 贴图和林下明暗按绝对坐标对齐；只传入重复周期内的偏移，走远后也不会出现接缝漂移。
	material.set_shader_parameter("texture_phase", Vector2(
		posmod(origin_x, 2 * DIRT.get_width()), posmod(origin_y, 2 * DIRT.get_height())))
	material.set_shader_parameter("grain_phase", Vector2(posmod(origin_x, 1024), posmod(origin_y, 1024)))
	material.set_shader_parameter("canopy_phase", fposmod(origin_x * 0.031 + origin_y * 0.019, TAU))
	material.set_shader_parameter("woodland_shade", woodland_shade)
	_set_depth_uniforms(material)
	_depth_materials.append(material)
	rect.material = material
	chunk_ground.add_child(rect)
	_project_ground(rect, data.origin)
	return rect


func _remove_view(coordinate: Vector2i) -> void:
	var view := _active[coordinate]
	_active.erase(coordinate)
	_boundary_dirty = true
	_depth_materials.erase(view.terrain.material as ShaderMaterial)
	chunk_ground.remove_child(view.terrain)
	view.terrain.queue_free()
	for prop in view.props:
		_views.erase(prop)
		objects.remove_child(prop.node)
		prop.node.queue_free()
		if prop.shadow != null:
			shadows.remove_child(prop.shadow)
			prop.shadow.queue_free()
	contacts.queue_redraw()


func _update_hud() -> void:
	var text := "种子 %d   ·   丛林   ·   F3 区块   ·   F4 景深" % seed_value
	if not _storage_error.is_empty():
		text += "\n区块存档错误。加载暂停，详见 Output。"
	elif not _movement_ready:
		text += "\n准备出生区域 · 区块 %d/%d" % [_data.size(), DATA_COUNT]
	elif not _data_queue.is_empty() or not _view_queue.is_empty():
		text += "\n可移动 · 加载区块 %d/%d" % [_data.size(), DATA_COUNT]
	if grid_overlay.visible:
		var cell := world_cell_at_view(player.position)
		text += "\n格 %s   区块 %s   数据 %d/%d   场景 %d" % [
			cell, _player_chunk, _data.size(), DATA_COUNT, _active.size()]
		text += "   显示原点 %s" % _origin_chunk
		text += "\n读档 %d   新建 %d" % [_saved_loads, _new_chunks]
	if seed_label.text != text:
		seed_label.text = text


func _draw_grid() -> void:
	var half_view := get_viewport_rect().size / camera.zoom * 0.5
	var center := camera.get_screen_center_position()
	var first := world_cell_at_view(center - half_view)
	var last := world_cell_at_view(center + half_view) + Vector2i.ONE
	var area := Rect2i(first, last - first)
	var top_left := projection.ground_to_view(_local_ground(first))
	var bottom_right := projection.ground_to_view(_local_ground(last))
	var grid_color := Color(0.87, 0.92, 0.75, 0.19)
	var chunk_color := Color(0.95, 0.79, 0.32, 0.78)
	for x in range(first.x, last.x + 1):
		var px := _local_ground(Vector2i(x, first.y)).x
		var border := posmod(x, Generator.SIDE) == 0
		grid_overlay.draw_line(Vector2(px, top_left.y), Vector2(px, bottom_right.y),
			chunk_color if border else grid_color, 2.0 if border else 1.0)
	for y in range(first.y, last.y + 1):
		var py := projection.ground_to_view(_local_ground(Vector2i(first.x, y))).y
		var border := posmod(y, Generator.SIDE) == 0
		grid_overlay.draw_line(Vector2(top_left.x, py), Vector2(bottom_right.x, py),
			chunk_color if border else grid_color, 2.0 if border else 1.0)
	for view in _views:
		if not area.intersects(view.placement.cells):
			continue
		var color := Color(1.0, 0.62, 0.32, 0.78) if view.placement.is_solid() else Color(0.38, 0.87, 0.46, 0.45)
		_draw_cell_rect(view.placement.cells, color)
	_draw_cell_rect(Rect2i(world_cell_at_view(player.position), Vector2i.ONE), Color(0.42, 0.80, 1.0, 0.85))
	if streaming_edges.shape != null:
		# 红线标记暂时挡住未就绪区域的物理边缘，便于用低加载预算复验。
		grid_overlay.draw_multiline(_boundary_shape.segments, Color(0.96, 0.33, 0.31, 0.85), 2.0)


func _draw_cell_rect(cells: Rect2i, color: Color) -> void:
	var rect := projection.rect_to_view(Rect2(_local_ground(cells.position), Vector2(cells.size) * Generator.CELL_SIZE))
	grid_overlay.draw_rect(rect.grow(-1.0), color, false, 2.0)
