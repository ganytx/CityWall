extends Button
## 支持拖拽预览与跨栏拖放的库存槽位按钮，同时保留原有单击快捷存取。

const Inventory = preload("res://scenes/items/item_inventory.gd")

var source_kind: String = ""
var slot_index: int = -1
var get_stack_fn: Callable
var drop_slot_fn: Callable


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not get_stack_fn.is_valid():
		return null
	var stack: Inventory.Stack = get_stack_fn.call(source_kind, slot_index) as Inventory.Stack
	if stack == null or stack.item == null:
		return null

	var preview := PanelContainer.new()
	# 拖拽预览随鼠标浮动，复用快捷栏选中框并保持像素纹理清晰。
	preview.theme_type_variation = &"SelectedInventorySlot"
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.custom_minimum_size = Vector2(28, 28)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(22, 22)
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture = stack.item.icon
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(icon_rect)

	if stack.amount > 1:
		var qty := Label.new()
		qty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qty.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		qty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		qty.add_theme_font_size_override("font_size", 9)
		# 拖动中的堆叠数字与快捷栏共用亮字和深描边，图标本身保持原色。
		qty.add_theme_color_override("font_color", get_theme_color(&"title", &"CityWallSkin"))
		qty.add_theme_color_override("font_outline_color", get_theme_color(&"ink", &"CityWallSkin"))
		qty.add_theme_constant_override("outline_size", 3)
		qty.text = str(stack.amount)
		preview.add_child(qty)

	set_drag_preview(preview)
	return {"kind": "inventory_slot", "source": source_kind, "slot_index": slot_index}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.get("kind") != "inventory_slot":
		return false
	return String(data.get("source", "")) != source_kind or int(data.get("slot_index", -1)) != slot_index


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not _can_drop_data(Vector2.ZERO, data) or not drop_slot_fn.is_valid():
		return
	drop_slot_fn.call(String(data["source"]), int(data["slot_index"]), source_kind, slot_index)
