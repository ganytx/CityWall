extends CenterContainer
## 单行物品栏。槽位和数量由 ItemInventory 管理，本脚本负责显示和选槽。

const ItemInventory = preload("res://scenes/items/item_inventory.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const SLOT_SIZE := Vector2(30.0, 30.0)
const SLOT_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]

## 选槽或拾取改变了当前手持物。空槽发出 null；只改变数量时不重新装备。
signal selected_item_changed(item: ItemDefinition)
## 任意选槽索引变化时发出（含在两个空槽间切换），用于同步保存玩家选中格。
signal selection_changed(index: int)

@export_range(1, 12, 1) var slot_count: int = 10
@export var slot_style: StyleBox
@export var selected_slot_style: StyleBox
## 切换物品栏或选中新物品后名称提示显示的总时长（秒，含末尾 0.6s 淡出）。
@export_range(0.5, 5.0, 0.1) var name_display_duration: float = 1.8

@onready var _frame: PanelContainer = $Layout/Frame
@onready var slots: HBoxContainer = $Layout/Frame/Slots
@onready var _item_name_label: Label = $Layout/ItemNameLabel
@onready var inventory := ItemInventory.new(slot_count)

## 首格索引为 0。选中空格是有效状态，拾取更新不改变当前选择。
var selected_index: int = 0
var _panels: Array[PanelContainer] = []
var _icons: Array[TextureRect] = []
var _counts: Array[Label] = []
var _selected_item: ItemDefinition
var _name_timer: float = 0.0


func _ready() -> void:
	for index in range(slot_count):
		_add_slot(index)
	inventory.changed.connect(_refresh_slots)
	_refresh_slots()
	_refresh_selection()
	_show_item_name(_selected_item)


func _process(delta: float) -> void:
	if _name_timer <= 0.0:
		return
	_name_timer = maxf(0.0, _name_timer - delta)
	if _name_timer <= 0.0:
		_item_name_label.visible = false
	elif _name_timer < 0.6:
		_item_name_label.modulate = Color(1.0, 1.0, 1.0, _name_timer / 0.6)
	else:
		_item_name_label.modulate = Color.WHITE


func _add_slot(index: int) -> void:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = SLOT_SIZE
	# 空槽也接收左键。滚轮事件继续传给统一的输入处理，悬停物品栏时不会重复切换。
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	slot.gui_input.connect(_on_slot_input.bind(index))
	slots.add_child(slot)
	_panels.append(slot)
	# 槽位始终留有图标和数字两个图层，拾取只更新它们，不重新创建控件。
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(icon)
	_icons.append(icon)
	var count_label := Label.new()
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count_label.add_theme_font_size_override("font_size", 10)
	count_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.79))
	count_label.add_theme_color_override("font_outline_color", Color(0.07, 0.085, 0.1))
	count_label.add_theme_constant_override("outline_size", 3)
	slot.add_child(count_label)
	_counts.append(count_label)


func _refresh_slots() -> void:
	for i in range(inventory.slots.size()):
		var stack := inventory.slots[i]
		_icons[i].texture = stack.item.icon if stack != null else null
		_counts[i].text = str(stack.amount) if stack != null else ""
		_panels[i].tooltip_text = stack.item.display_name if stack != null else ""
	_sync_selected_item()


func get_selected_item() -> ItemDefinition:
	return _selected_item


## 交互检测使用可见框的范围，栏外的全宽布局与上方名称提示不会挡住地面。
func covers_screen_point(screen_position: Vector2) -> bool:
	var local_point := _frame.get_global_transform_with_canvas().affine_inverse() * screen_position
	return is_visible_in_tree() and Rect2(Vector2.ZERO, _frame.size).has_point(local_point)


func _sync_selected_item() -> void:
	var stack := inventory.slots[selected_index]
	var item: ItemDefinition = stack.item if stack != null else null
	if item != _selected_item:
		_selected_item = item
		_show_item_name(item)
		selected_item_changed.emit(item)


func _show_item_name(item: ItemDefinition) -> void:
	if _item_name_label == null:
		return
	if item == null:
		_name_timer = 0.0
		_item_name_label.visible = false
		return
	_item_name_label.text = item.display_name
	_item_name_label.modulate = Color.WHITE
	_item_name_label.visible = true
	_name_timer = maxf(0.5, name_display_duration)


func _on_slot_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		select_slot(index)
		_panels[index].accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var index := SLOT_KEYS.find(event.physical_keycode)
		if select_slot(index):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not _panels.is_empty():
		var direction := 0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			direction = -1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			direction = 1
		if direction != 0:
			# 首尾相接。槽数改为 1～12 时，只有当前存在的槽才能被选中。
			select_slot(posmod(selected_index + direction, _panels.size()))
			get_viewport().set_input_as_handled()


func select_slot(index: int) -> bool:
	if index < 0 or index >= _panels.size():
		return false
	if index != selected_index:
		selected_index = index
		_refresh_selection()
		_sync_selected_item()
		_show_item_name(_selected_item)
		selection_changed.emit(selected_index)
	return true


func _refresh_selection() -> void:
	for i in range(_panels.size()):
		var style := selected_slot_style if i == selected_index else slot_style
		if style != null:
			_panels[i].add_theme_stylebox_override("panel", style)
		else:
			_panels[i].remove_theme_stylebox_override("panel")
