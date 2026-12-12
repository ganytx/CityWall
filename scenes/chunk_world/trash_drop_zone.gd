extends PanelContainer
## 基地仓库右下角垃圾桶投放区：接受从基地仓库或随身物品栏拖入的整格物品并销毁。

signal item_dropped(source: String, slot_index: int)

var _drag_over: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "将基地仓库或随身栏物品拖至此处销毁"
	mouse_exited.connect(_clear_hover)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_set_drag_over(false)


func _clear_hover() -> void:
	_set_drag_over(false)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	var ok: bool = data is Dictionary and (data as Dictionary).get("kind") == "inventory_slot"
	_set_drag_over(ok)
	return ok


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	_set_drag_over(false)
	if not data is Dictionary:
		return
	var dict := data as Dictionary
	if dict.get("kind") != "inventory_slot":
		return
	item_dropped.emit(String(dict.get("source", "")), int(dict.get("slot_index", -1)))


func _set_drag_over(active: bool) -> void:
	if _drag_over == active:
		return
	_drag_over = active
	# 反馈跟随原有的拖放判定，只有可接收的物品悬停时才点亮边框。
	theme_type_variation = &"TrashWellActive" if active else &"TrashWell"
	queue_redraw()


func _draw() -> void:
	var cx := floorf(size.x * 0.5)
	var icon := get_theme_icon(&"trash", &"CityWallSkin")
	var tint := get_theme_color(&"bad", &"CityWallSkin") if _drag_over else Color.WHITE
	draw_texture(icon, Vector2(cx - 7, 8), tint)

	var font := ThemeDB.fallback_font
	if font != null:
		var caption := "松手销毁" if _drag_over else "垃圾桶"
		var text_c := get_theme_color(&"danger", &"CityWallSkin") if _drag_over else get_theme_color(&"muted", &"CityWallSkin")
		var text_w := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		draw_string(font, Vector2(cx - text_w * 0.5, size.y - 6.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, text_c)
