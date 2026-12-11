extends PanelContainer
## 基地仓库右下角垃圾桶投放区：接受从基地仓库或随身物品栏拖入的整格物品并销毁。

signal item_dropped(source: String, slot_index: int)

var _drag_over: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "将基地仓库或随身栏物品拖至此处销毁"
	mouse_exited.connect(_clear_hover)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _drag_over:
		_drag_over = false
		queue_redraw()


func _clear_hover() -> void:
	if _drag_over:
		_drag_over = false
		queue_redraw()


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	var ok: bool = data is Dictionary and (data as Dictionary).get("kind") == "inventory_slot"
	if ok != _drag_over:
		_drag_over = ok
		queue_redraw()
	return ok


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	_drag_over = false
	queue_redraw()
	if not data is Dictionary:
		return
	var dict := data as Dictionary
	if dict.get("kind") != "inventory_slot":
		return
	item_dropped.emit(String(dict.get("source", "")), int(dict.get("slot_index", -1)))


func _draw() -> void:
	var panel_rect := Rect2(Vector2.ZERO, size)
	var bg_c := Color(0.28, 0.11, 0.11, 0.96) if _drag_over else Color(0.11, 0.095, 0.105, 0.95)
	var border_c := Color(0.98, 0.44, 0.36, 1.0) if _drag_over else Color(0.56, 0.34, 0.30, 0.95)
	draw_rect(panel_rect, bg_c)
	draw_rect(panel_rect.grow(-0.5), border_c, false, 1.4 if _drag_over else 1.0)

	var cx := size.x * 0.5
	var top_y := 8.0
	var metal := Color(0.95, 0.64, 0.56, 1.0) if _drag_over else Color(0.70, 0.72, 0.74, 0.95)
	var dark_metal := Color(0.42, 0.24, 0.24, 1.0) if _drag_over else Color(0.26, 0.29, 0.31, 0.95)

	# 像素风格垃圾桶图标（提手、桶盖与带竖纹的桶身）。
	draw_rect(Rect2(cx - 4.0, top_y, 8.0, 2.0), metal)
	draw_rect(Rect2(cx - 10.0, top_y + 2.0, 20.0, 3.0), metal)
	draw_rect(Rect2(cx - 8.0, top_y + 6.0, 16.0, 15.0), dark_metal)
	draw_rect(Rect2(cx - 8.0, top_y + 6.0, 16.0, 15.0), metal, false, 1.0)
	for rib in [-4.0, 0.0, 4.0]:
		draw_line(Vector2(cx + rib, top_y + 9.0), Vector2(cx + rib, top_y + 18.0), metal, 1.0)

	var font := ThemeDB.fallback_font
	if font != null:
		var caption := "松手销毁" if _drag_over else "垃圾桶"
		var text_c := Color(1.0, 0.80, 0.74, 1.0) if _drag_over else Color(0.76, 0.78, 0.78, 0.95)
		var text_w := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		draw_string(font, Vector2(cx - text_w * 0.5, size.y - 6.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, text_c)
