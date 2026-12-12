extends Control
## 可复用的世界小地图 / 探索大地图交互画布：
## - is_full_map = false 时作为右上角小地图锁定跟随玩家，点击弹出大地图；
## - is_full_map = true 时支持滚轮缩放、左键拖拽浏览已探索区域，并在基地传送区内点击基地传送。

const WorldMapSystem = preload("res://scenes/chunk_world/world_map_system.gd")
const TerritorySystem = preload("res://scenes/chunk_world/territory_system.gd")
const PowerSystem = preload("res://scenes/chunk_world/power_system.gd")
const LogisticsSystem = preload("res://scenes/chunk_world/logistics_system.gd")
const EnemySystem = preload("res://scenes/chunk_world/enemy_system.gd")
const StructureCatalog = preload("res://scenes/chunk_world/structure_catalog.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")

signal open_full_map_requested
signal teleport_requested(base_info: Dictionary)
signal hover_status_changed(text: String)

@export var is_full_map: bool = false
## 鼠标在大地图有意义像素上停留多久（秒）后弹出信息详情，与主世界悬停延迟一致。
@export_range(0.1, 2.0, 0.05) var hover_delay: float = 0.5

var _map_system: WorldMapSystem
var _territory_system: TerritorySystem
var _power_system: PowerSystem
var _logistics_system: LogisticsSystem
var _enemy_system: EnemySystem
var _watchtower_chunks_side: int = 2
var _player_cell_pos := Vector2.ZERO
var _view_center_cell := Vector2.ZERO
var _zoom: float = 1.25
var _current_base_info: Dictionary = {"valid": false}
var _hovered_base: Dictionary = {}
var _hovered_pixel: Dictionary = {}
var _hover_mouse := Vector2(-9999.0, -9999.0)
var _hover_anchor_mouse := Vector2(-9999.0, -9999.0)
var _hover_pixel_key: String = ""
var _hover_elapsed: float = 0.0
var _hover_pixel_ready: bool = false
var _dragging: bool = false
var _drag_moved: bool = false
var _drag_start_mouse := Vector2.ZERO
var _pulse_time: float = 0.0


func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	_zoom = 2.0 if is_full_map else 1.25
	if is_full_map:
		mouse_exited.connect(_clear_hover)


func configure(
	map_system: WorldMapSystem,
	territory_system: TerritorySystem,
	power_system: PowerSystem = null,
	logistics_system: LogisticsSystem = null,
	enemy_system: EnemySystem = null,
	watchtower_chunks_side: int = 2
) -> void:
	_map_system = map_system
	_territory_system = territory_system
	_power_system = power_system
	_logistics_system = logistics_system
	_enemy_system = enemy_system
	_watchtower_chunks_side = maxi(1, watchtower_chunks_side)
	if _map_system != null and not _map_system.map_updated.is_connected(queue_redraw):
		_map_system.map_updated.connect(queue_redraw)


func set_runtime_state(delta: float, player_cell_float: Vector2, current_base_info: Dictionary) -> void:
	_pulse_time += delta
	_player_cell_pos = player_cell_float
	_current_base_info = current_base_info
	if not is_full_map:
		_view_center_cell = player_cell_float
	elif is_visible_in_tree() and not _drag_moved and not _hovered_pixel.is_empty() and not _hover_pixel_ready:
		_hover_elapsed += delta
		if _hover_elapsed >= hover_delay:
			_hover_pixel_ready = true
			if _hovered_base.is_empty():
				hover_status_changed.emit(_format_pixel_status(_hovered_pixel))
			queue_redraw()
	if is_visible_in_tree():
		queue_redraw()


func center_on_player() -> void:
	_view_center_cell = _player_cell_pos
	_hovered_base = {}
	_hovered_pixel = {}
	_hover_mouse = Vector2(-9999.0, -9999.0)
	_hover_anchor_mouse = Vector2(-9999.0, -9999.0)
	_hover_pixel_key = ""
	_hover_elapsed = 0.0
	_hover_pixel_ready = false
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not is_full_map:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			open_full_map_requested.emit()
			accept_event()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at_mouse(mb.position, 1.18)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at_mouse(mb.position, 1.0 / 1.18)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_moved = false
				_drag_start_mouse = mb.position
				accept_event()
			else:
				if _dragging and not _drag_moved:
					_handle_full_map_click(mb.position)
				_dragging = false
				_drag_moved = false
				_update_hover_target(mb.position)
				accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			if not _drag_moved and mm.position.distance_squared_to(_drag_start_mouse) > 16.0:
				_drag_moved = true
				_hovered_pixel = {}
				_hovered_base = {}
				_hover_pixel_key = ""
				_hover_elapsed = 0.0
				_hover_pixel_ready = false
			if _drag_moved:
				_view_center_cell -= mm.relative / maxf(0.25, _zoom)
				queue_redraw()
		if not _drag_moved:
			_update_hover_target(mm.position)


func _zoom_at_mouse(mouse_pos: Vector2, factor: float) -> void:
	var new_zoom := clampf(_zoom * factor, 0.5, 6.0)
	if is_equal_approx(new_zoom, _zoom):
		return
	var cell_before := _screen_to_cell(mouse_pos)
	_zoom = new_zoom
	var half := size * 0.5
	_view_center_cell = cell_before - (mouse_pos - half) / _zoom
	_update_hover_target(mouse_pos)
	queue_redraw()


func _handle_full_map_click(mouse_pos: Vector2) -> void:
	_update_hover_target(mouse_pos)
	if _hovered_base.is_empty():
		return
	if not bool(_current_base_info.get("valid", false)):
		return
	if String(_hovered_base.get("id", "")) == String(_current_base_info.get("id", "")):
		return
	teleport_requested.emit(_hovered_base)


func _clear_hover() -> void:
	if _hovered_base.is_empty() and _hovered_pixel.is_empty() and not _hover_pixel_ready:
		return
	_hovered_base = {}
	_hovered_pixel = {}
	_hover_mouse = Vector2(-9999.0, -9999.0)
	_hover_anchor_mouse = Vector2(-9999.0, -9999.0)
	_hover_pixel_key = ""
	_hover_elapsed = 0.0
	_hover_pixel_ready = false
	hover_status_changed.emit("")
	queue_redraw()


func _update_hover_target(mouse_pos: Vector2) -> void:
	_hover_mouse = mouse_pos
	var best_base: Dictionary = {}
	if _territory_system != null:
		var best_dist_sq := 14.0 * 14.0
		for base_info in _territory_system.get_all_bases_info():
			var base_cell := Vector2(base_info["cell"] as Vector2i)
			if bool(base_info["is_main"]):
				base_cell = Vector2.ZERO
			else:
				base_cell += Vector2(0.5, 0.5)
			var p := _cell_to_screen(base_cell)
			var d_sq := p.distance_squared_to(mouse_pos)
			if d_sq <= best_dist_sq:
				best_dist_sq = d_sq
				best_base = base_info
	_hovered_base = best_base
	_hovered_pixel = _map_system.describe_explored_near(_screen_to_cell(mouse_pos), _zoom) if _map_system != null else {}

	var new_key := ""
	if not _hovered_pixel.is_empty():
		var hc: Vector2i = _hovered_pixel["cell"]
		new_key = "%d:%d:%s" % [hc.x, hc.y, String(_hovered_pixel["name"])]
	if new_key.is_empty():
		_hover_pixel_key = ""
		_hover_elapsed = 0.0
		_hover_pixel_ready = false
		_hover_anchor_mouse = Vector2(-9999.0, -9999.0)
	elif new_key != _hover_pixel_key or mouse_pos.distance_squared_to(_hover_anchor_mouse) > 36.0:
		_hover_pixel_key = new_key
		_hover_elapsed = 0.0
		_hover_pixel_ready = false
		_hover_anchor_mouse = mouse_pos

	if not _hovered_base.is_empty():
		var name_str := String(_hovered_base["name"])
		if not bool(_current_base_info.get("valid", false)):
			hover_status_changed.emit("%s · 需在主基地柱内或分基地 3 格内方可传送" % name_str)
		elif String(_hovered_base["id"]) == String(_current_base_info.get("id", "")):
			hover_status_changed.emit("%s · 当前所在基地" % name_str)
		else:
			hover_status_changed.emit("%s · 左键点击传送至此基地" % name_str)
	elif _hover_pixel_ready and not _hovered_pixel.is_empty():
		hover_status_changed.emit(_format_pixel_status(_hovered_pixel))
	else:
		hover_status_changed.emit("")
	queue_redraw()


static func _format_pixel_status(info: Dictionary) -> String:
	return "[%s] %s · %s" % [String(info["category"]), String(info["name"]), String(info["hint"])]


func _cell_to_screen(cell_pos: Vector2) -> Vector2:
	return size * 0.5 + (cell_pos - _view_center_cell) * _zoom


func _screen_to_cell(local_pos: Vector2) -> Vector2:
	return _view_center_cell + (local_pos - size * 0.5) / maxf(0.25, _zoom)


func _draw() -> void:
	# 地图数据层继续按世界格绘制，界面角标与提示框复用外层 HUD 的像素主题。
	var chip_style := get_theme_stylebox(&"map_chip", &"CityWallSkin")
	# 1. 未探索战争迷雾底色与微弱区块网格。
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0e181e"))
	if _map_system == null:
		return

	var top_left_cell := _screen_to_cell(Vector2.ZERO)
	var bottom_right_cell := _screen_to_cell(size)
	var min_chunk := Vector2i(floori(top_left_cell.x / Generator.SIDE), floori(top_left_cell.y / Generator.SIDE))
	var max_chunk := Vector2i(floori(bottom_right_cell.x / Generator.SIDE), floori(bottom_right_cell.y / Generator.SIDE))
	var chunk_px := float(Generator.SIDE) * _zoom

	for cy in range(min_chunk.y, max_chunk.y + 1):
		for cx in range(min_chunk.x, max_chunk.x + 1):
			var coord := Vector2i(cx, cy)
			var screen_tl := _cell_to_screen(Vector2(coord * Generator.SIDE))
			var rect := Rect2(screen_tl, Vector2(chunk_px, chunk_px))
			if is_full_map:
				# 大地图底层先铺微弱区块迷雾网纹，使部分探索区块的未探索格自然融入战争迷雾。
				draw_rect(rect, Color(0.068, 0.095, 0.112, 0.85), false, 1.0)
			if _map_system.is_explored(coord):
				var tex := _map_system.get_chunk_texture(coord)
				if tex != null:
					draw_texture_rect(tex, rect, false)

	# 2. 绘制领地（与大地图额外显示工厂区）范围边框。
	if _territory_system != null:
		for t_rect: Rect2i in _territory_system.get_all_territory_rects():
			var tl := _cell_to_screen(Vector2(t_rect.position))
			var sz := Vector2(t_rect.size) * _zoom
			draw_rect(Rect2(tl, sz), Color(0.24, 0.86, 0.94, 0.48 if is_full_map else 0.42), false, 1.2)
		if is_full_map:
			for f_rect: Rect2i in _territory_system.get_all_factory_rects():
				var tl := _cell_to_screen(Vector2(f_rect.position))
				var sz := Vector2(f_rect.size) * _zoom
				draw_rect(Rect2(tl, sz), Color(0.45, 0.66, 1.0, 0.40), false, 1.0)

	# 2.5 仅在大地图已探索区域叠绘电路连线、物流连线（含中继两侧渐变红线）、小圈节点、哨塔监控框与受击城墙「!」。
	if is_full_map:
		_draw_network_overlays()
		_draw_watchtower_and_wall_alerts()

	# 3. 绘制全部主基地与分基地标记。
	var font := ThemeDB.fallback_font
	var in_tp := bool(_current_base_info.get("valid", false))
	var cur_id := String(_current_base_info.get("id", ""))
	if _territory_system != null:
		for base_info in _territory_system.get_all_bases_info():
			var is_main := bool(base_info["is_main"])
			var b_cell := Vector2.ZERO if is_main else Vector2(base_info["cell"] as Vector2i) + Vector2(0.5, 0.5)
			var p := _cell_to_screen(b_cell)
			var r := (6.5 if is_main else 5.0) if is_full_map else (4.2 if is_main else 3.2)
			var is_cur := in_tp and String(base_info["id"]) == cur_id
			var is_hov := is_full_map and not _hovered_base.is_empty() and String(_hovered_base["id"]) == String(base_info["id"])
			var fill_c := Color(0.32, 0.95, 1.0, 1.0) if is_main else Color(0.46, 0.92, 0.84, 1.0)
			if is_cur:
				fill_c = Color(1.0, 0.86, 0.36, 1.0)
			elif is_hov and in_tp:
				fill_c = Color(0.68, 1.0, 0.62, 1.0)
			var diamond := PackedVector2Array([
				p + Vector2(0.0, -r),
				p + Vector2(r, 0.0),
				p + Vector2(0.0, r),
				p + Vector2(-r, 0.0),
			])
			draw_colored_polygon(diamond, fill_c)
			var border_c := Color(0.08, 0.12, 0.15, 1.0) if not is_hov else Color(1.0, 1.0, 1.0, 1.0)
			var border_loop := PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]])
			draw_polyline(border_loop, border_c, 1.4, true)
			if is_full_map and font != null:
				draw_string(font, p + Vector2(r + 3.0, 3.5), String(base_info["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, fill_c)

	# 4. 绘制玩家当前位置指示点。
	var player_p := _cell_to_screen(_player_cell_pos)
	var pulse := 0.78 + 0.22 * sin(_pulse_time * 4.5)
	draw_circle(player_p, (4.8 if is_full_map else 3.6) * pulse, Color(1.0, 0.84, 0.25, 0.35))
	draw_circle(player_p, 2.8 if is_full_map else 2.2, Color(0.08, 0.10, 0.12, 1.0))
	draw_circle(player_p, 2.0 if is_full_map else 1.5, Color(1.0, 0.90, 0.38, 1.0))

	# 5. 只对木框内的字使用主题色，地图地物与网络沿用原色。小地图专属提示角标：「M 地图」与可传送青色指示灯；大地图专属像素高亮与悬停提示。
	if not is_full_map:
		if font != null:
			draw_style_box(chip_style, Rect2(2.0, size.y - 13.0, 36.0, 11.0))
			draw_string(font, Vector2(6.0, size.y - 4.0), "M 地图", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, get_theme_color(&"paper", &"CityWallSkin"))
		if in_tp:
			var badge_rect := Rect2(size.x - 34.0, 2.0, 32.0, 11.0)
			draw_style_box(chip_style, badge_rect)
			if font != null:
				draw_string(font, Vector2(size.x - 30.0, 11.0), "可传送", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, get_theme_color(&"water", &"CityWallSkin"))
	elif not _drag_moved and _hover_pixel_ready and not _hovered_pixel.is_empty() and _hover_mouse.x >= 0.0:
		var h_cell: Vector2i = _hovered_pixel["cell"]
		var cell_tl := _cell_to_screen(Vector2(h_cell))
		var cell_rect := Rect2(cell_tl, Vector2(_zoom, _zoom))
		draw_rect(cell_rect, Color(1.0, 0.94, 0.56, 0.95), false, 1.4)
		if _zoom < 4.0:
			var cell_center := cell_tl + Vector2(_zoom, _zoom) * 0.5
			draw_rect(Rect2(cell_center - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(1.0, 0.92, 0.45, 0.72), false, 1.0)
		if font != null:
			var title_text := "[%s] %s  (%d, %d)" % [String(_hovered_pixel["category"]), String(_hovered_pixel["name"]), h_cell.x, h_cell.y]
			var hint_text := String(_hovered_pixel["hint"])
			var title_w := font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			var hint_w := font.get_string_size(hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
			var box_w := maxf(title_w + 22.0, hint_w + 16.0)
			var box_h := 36.0
			var box_pos := _hover_mouse + Vector2(14.0, 14.0)
			if box_pos.x + box_w > size.x - 6.0:
				box_pos.x = _hover_mouse.x - box_w - 10.0
			if box_pos.y + box_h > size.y - 6.0:
				box_pos.y = _hover_mouse.y - box_h - 10.0
			box_pos.x = clampf(box_pos.x, 6.0, maxf(6.0, size.x - box_w - 6.0))
			box_pos.y = clampf(box_pos.y, 6.0, maxf(6.0, size.y - box_h - 6.0))
			box_pos = box_pos.round()
			var tip_rect := Rect2(box_pos, Vector2(ceilf(box_w), box_h))
			draw_style_box(get_theme_stylebox(&"panel", &"WorldTooltip"), tip_rect)
			var swatch_color: Color = _hovered_pixel.get("color", Color(0.95, 0.88, 0.58, 1.0))
			draw_rect(Rect2(box_pos + Vector2(7.0, 7.0), Vector2(8.0, 8.0)), swatch_color)
			draw_string(font, box_pos + Vector2(19.0, 15.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, get_theme_color(&"accent", &"CityWallSkin"))
			draw_string(font, box_pos + Vector2(7.0, 29.0), hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, get_theme_color(&"muted", &"CityWallSkin"))


func _draw_network_overlays() -> void:
	var view_rect := Rect2(Vector2.ZERO, size).grow(14.0)
	if _power_system != null:
		var power_snap := _power_system.get_map_network_snapshot()
		var p_edges: Array = power_snap.get("edges", [])
		var line_w := clampf(_zoom * 0.45, 0.9, 1.6)
		for edge_v: Variant in p_edges:
			var edge: Dictionary = edge_v
			var from_cell: Vector2i = edge["from_cell"]
			var to_cell: Vector2i = edge["to_cell"]
			if not _map_system.is_cell_explored(from_cell) and not _map_system.is_cell_explored(to_cell):
				continue
			var p0 := _cell_to_screen(edge["from"] as Vector2)
			var p1 := _cell_to_screen(edge["to"] as Vector2)
			if not _segment_intersects_rect(p0, p1, view_rect):
				continue
			var edge_powered: bool = bool(edge.get("powered", true))
			if edge_powered:
				draw_line(p0, p1, Color(0.14, 0.72, 0.95, 0.28), line_w * 2.2, true)
				draw_line(p0, p1, Color(0.48, 0.94, 1.00, 0.88), line_w, true)
			else:
				# 未通电骨干最小生成树以暗淡青灰细线显示，方便在大地图上提前规划供电拓展方向。
				draw_line(p0, p1, Color(0.18, 0.28, 0.36, 0.24), line_w * 1.6, true)
				draw_line(p0, p1, Color(0.36, 0.52, 0.64, 0.72), line_w * 0.85, true)

		var p_nodes: Array = power_snap.get("nodes", [])
		var base_r := clampf(_zoom * 0.58, 1.35, 2.35)
		for node_v: Variant in p_nodes:
			var node: Dictionary = node_v
			var cell: Vector2i = node["cell"]
			if not _map_system.is_cell_explored(cell):
				continue
			var pos := _cell_to_screen(node["pos"] as Vector2)
			if not view_rect.has_point(pos):
				continue
			var kind := int(node["kind"])
			var powered := bool(node["powered"])
			var r := base_r + (0.35 if kind == StructureCatalog.Id.GENERATOR else 0.0)
			var ring_col := Color(0.32, 0.95, 1.0, 0.95)
			if kind == StructureCatalog.Id.TESLA_COIL:
				ring_col = Color(0.55, 0.96, 1.0, 0.95) if powered else Color(0.45, 0.62, 0.72, 0.85)
			elif kind != StructureCatalog.Id.GENERATOR:
				ring_col = Color(0.62, 0.94, 1.0, 0.92) if powered else Color(0.48, 0.56, 0.64, 0.80)
			_draw_small_node_circle(pos, r, ring_col)

	if _logistics_system != null:
		var log_snap := _logistics_system.get_map_network_snapshot()
		var l_edges: Array = log_snap.get("edges", [])
		var norm_w := clampf(_zoom * 0.42, 0.9, 1.5)
		var core_half_w := clampf(_zoom * 0.34, 0.85, 1.55)
		var outer_half_w := core_half_w * 2.8
		for edge_v: Variant in l_edges:
			var edge: Dictionary = edge_v
			var from_cell: Vector2i = edge["from_cell"]
			var to_cell: Vector2i = edge["to_cell"]
			if not _map_system.is_cell_explored(from_cell) and not _map_system.is_cell_explored(to_cell):
				continue
			var p0 := _cell_to_screen(edge["from"] as Vector2)
			var p1 := _cell_to_screen(edge["to"] as Vector2)
			if not _segment_intersects_rect(p0, p1, view_rect):
				continue
			if bool(edge.get("is_red", false)):
				LogisticsSystem.draw_red_gradient_polyline(self, PackedVector2Array([p0, p1]), core_half_w, outer_half_w)
			else:
				draw_line(p0, p1, Color(0.06, 0.07, 0.09, 0.85), norm_w * 2.1, true)
				draw_line(p0, p1, Color(0.92, 0.82, 0.56, 0.90), norm_w, true)

		var l_nodes: Array = log_snap.get("nodes", [])
		var node_r := clampf(_zoom * 0.55, 1.30, 2.20)
		for node_v: Variant in l_nodes:
			var node: Dictionary = node_v
			var cell: Vector2i = node["cell"]
			if not _map_system.is_cell_explored(cell):
				continue
			var pos := _cell_to_screen(node["pos"] as Vector2)
			if not view_rect.has_point(pos):
				continue
			var is_relay := bool(node["is_relay"])
			var ring_col := Color(1.0, 0.42, 0.34, 0.96) if is_relay else Color(0.96, 0.88, 0.62, 0.94)
			_draw_small_node_circle(pos, node_r + (0.2 if is_relay else 0.0), ring_col)


## 绘制极小空心圆圈作为网络节点标记，保持大地图信息密度清晰不遮挡地形。
func _draw_small_node_circle(center: Vector2, radius: float, ring_color: Color) -> void:
	draw_circle(center, radius + 0.5, Color(0.05, 0.08, 0.10, 0.88))
	draw_arc(center, radius, 0.0, TAU, 14, ring_color, 1.0, true)


## 仅在大地图模式下绘制通电哨塔的 2×2 区块监控边界，以及监控范围内正在遭受攻击的城墙感叹号。
func _draw_watchtower_and_wall_alerts() -> void:
	var view_rect := Rect2(Vector2.ZERO, size).grow(16.0)
	if _power_system != null and _map_system != null:
		var side_cells := maxi(1, _watchtower_chunks_side) * Generator.SIDE
		@warning_ignore("integer_division")
		var half := side_cells / 2
		for tower_cell: Vector2i in _power_system.get_powered_watchtower_cells():
			if not _map_system.is_cell_explored(tower_cell):
				continue
			var area := Rect2i(tower_cell - Vector2i(half, half), Vector2i(side_cells, side_cells))
			var tl := _cell_to_screen(Vector2(area.position))
			var sz := Vector2(area.size) * _zoom
			var screen_rect := Rect2(tl, sz)
			if view_rect.intersects(screen_rect):
				draw_rect(screen_rect, Color(1.0, 0.84, 0.36, 0.30), false, 1.1)

	if _enemy_system == null:
		return
	var font := ThemeDB.fallback_font
	var pulse := 0.76 + 0.24 * absf(sin(_pulse_time * 6.5))
	for wall_cell: Vector2i in _enemy_system.get_alerted_wall_cells():
		var pos := _cell_to_screen(Vector2(wall_cell) + Vector2(0.5, 0.5))
		if not view_rect.has_point(pos):
			continue
		var r := clampf(_zoom * 1.15, 5.5, 8.5)
		var diamond := PackedVector2Array([
			pos + Vector2(0.0, -r),
			pos + Vector2(r, 0.0),
			pos + Vector2(0.0, r),
			pos + Vector2(-r, 0.0),
		])
		draw_colored_polygon(diamond, Color(0.88, 0.14, 0.16, 0.92 * pulse))
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(1.0, 0.88, 0.36, pulse), 1.2, true)
		if font != null:
			draw_string(font, pos + Vector2(-2.2, 3.6), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.96, 0.76, 1.0))


static func _segment_intersects_rect(p0: Vector2, p1: Vector2, rect: Rect2) -> bool:
	var seg_min := Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y))
	var seg_max := Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y))
	return Rect2(seg_min, seg_max - seg_min).intersects(rect, true)
