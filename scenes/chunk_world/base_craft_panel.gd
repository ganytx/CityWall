extends CenterContainer
## 基地面板：整合「工坊合成」与「基地仓库 (30 格)」双页签。
## 工坊合成优先消耗基地仓库材料，不足部分自动从玩家物品栏扣除，成品放入玩家物品栏。

const Inventory = preload("res://scenes/items/item_inventory.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const WOOD = preload("res://assets/items/wood.tres")
const STONE = preload("res://assets/items/stone.tres")
const COPPER = preload("res://assets/items/copper.tres")
const EXTRACTOR = preload("res://assets/items/basic_extractor.tres")
const GENERATOR = preload("res://assets/items/generator.tres")
const TESLA_COIL = preload("res://assets/items/tesla_coil.tres")
const ITEM_TRANSPORTER = preload("res://assets/items/item_transporter.tres")
const LOGISTICS_RELAY = preload("res://assets/items/logistics_relay.tres")
const STONE_WALL = preload("res://assets/items/stone_wall.tres")
const WOOD_FLOOR = preload("res://assets/items/wood_floor.tres")
const STONE_FLOOR = preload("res://assets/items/stone_floor.tres")

@export_range(1, 99, 1) var wood_cost: int = 5
@export_range(1, 99, 1) var stone_cost: int = 5
@export_range(1, 99, 1) var output_amount: int = 1
@export_range(1, 99, 1) var generator_copper_cost: int = 5
@export_range(1, 99, 1) var generator_stone_cost: int = 10
@export_range(1, 99, 1) var generator_wood_cost: int = 5
@export_range(1, 99, 1) var tesla_copper_cost: int = 2
@export_range(1, 99, 1) var tesla_stone_cost: int = 4
@export_range(1, 99, 1) var transporter_wood_cost: int = 2
@export_range(1, 99, 1) var transporter_copper_cost: int = 2
@export_range(1, 99, 1) var relay_wood_cost: int = 5
@export_range(1, 99, 1) var relay_copper_cost: int = 5
@export_range(1, 99, 1) var stone_wall_cost: int = 4
@export_range(1, 99, 1) var wood_floor_cost: int = 1
@export_range(1, 99, 1) var stone_floor_cost: int = 1

@export_group("Styles")
@export var row_normal_style: StyleBox
@export var row_hover_style: StyleBox
@export var row_selected_style: StyleBox
@export var craft_ready_style: StyleBox
@export var craft_ready_hover_style: StyleBox
@export var craft_dim_style: StyleBox

class Ingredient:
	var item: ItemDefinition
	var amount: int

	func _init(p_item: ItemDefinition, p_amount: int) -> void:
		item = p_item
		amount = p_amount


class Recipe:
	var ingredients: Array[Ingredient] = []
	var output: ItemDefinition
	var amount: int
	var description: String

	func _init(p_ingredients: Array, p_output: ItemDefinition, p_amount: int, p_desc: String) -> void:
		# GDScript 数组字面量为无类型 Array，需用 assign() 转入强类型数组避免传参报错。
		ingredients.assign(p_ingredients)
		output = p_output
		amount = p_amount
		description = p_desc

	func build_cost_map() -> Dictionary[StringName, int]:
		var costs: Dictionary[StringName, int] = {}
		for entry in ingredients:
			costs[entry.item.item_id] = entry.amount
		return costs


class SlotWidget:
	var button: Button
	var icon: TextureRect
	var count: Label


@onready var _tab_craft: Button = $Card/Content/Header/TabCraft
@onready var _tab_storage: Button = $Card/Content/Header/TabStorage
@onready var _close: Button = $Card/Content/Header/Close
@onready var _craft_body: HBoxContainer = $Card/Content/Body
@onready var _recipe_list: VBoxContainer = $Card/Content/Body/ListPanel/Scroll/RecipeList
@onready var _icon: TextureRect = $Card/Content/Body/DetailPanel/DetailBox/Preview/IconPedestal/Icon
@onready var _output_name: Label = $Card/Content/Body/DetailPanel/DetailBox/Preview/Info/OutputName
@onready var _output_desc: Label = $Card/Content/Body/DetailPanel/DetailBox/Preview/Info/OutputDesc
@onready var _ingredients_box: VBoxContainer = $Card/Content/Body/DetailPanel/DetailBox/Ingredients
@onready var _status: Label = $Card/Content/Body/DetailPanel/DetailBox/Status
@onready var _craft: Button = $Card/Content/Body/DetailPanel/DetailBox/Craft
@onready var _storage_page: VBoxContainer = $Card/Content/StoragePage
@onready var _deposit_all: Button = $Card/Content/StoragePage/StorageTop/DepositAll
@onready var _storage_grid: GridContainer = $Card/Content/StoragePage/StoragePanel/StorageGrid
@onready var _bag_grid: GridContainer = $Card/Content/StoragePage/BagGrid
@onready var _storage_status: Label = $Card/Content/StoragePage/StorageStatus

var _inventory: Inventory
var _base_inventory: Inventory
var _can_craft_here: Callable
var _recipes: Array[Recipe] = []
var _selected_index: int = 0
var _active_tab: int = 0
var _row_buttons: Array[Button] = []
var _row_badges: Array[Label] = []
var _storage_widgets: Array[SlotWidget] = []
var _bag_widgets: Array[SlotWidget] = []


func _ready() -> void:
	_recipes.assign([
		Recipe.new(
			[Ingredient.new(STONE as ItemDefinition, stone_cost), Ingredient.new(WOOD as ItemDefinition, wood_cost)],
			EXTRACTOR as ItemDefinition,
			output_amount,
			"需建于铜矿脉 · 通电自动采铜"
		),
		Recipe.new(
			[Ingredient.new(COPPER as ItemDefinition, generator_copper_cost), Ingredient.new(STONE as ItemDefinition, generator_stone_cost), Ingredient.new(WOOD as ItemDefinition, generator_wood_cost)],
			GENERATOR as ItemDefinition,
			1,
			"需建于蓝水晶 · 供电 5 台装置"
		),
		Recipe.new(
			[Ingredient.new(COPPER as ItemDefinition, tesla_copper_cost), Ingredient.new(STONE as ItemDefinition, tesla_stone_cost)],
			TESLA_COIL as ItemDefinition,
			1,
			"8格无线输电中继 · 不占名额"
		),
		Recipe.new(
			[Ingredient.new(WOOD as ItemDefinition, transporter_wood_cost), Ingredient.new(COPPER as ItemDefinition, transporter_copper_cost)],
			ITEM_TRANSPORTER as ItemDefinition,
			1,
			"直连≤5格 · 2向线 · 容量10"
		),
		Recipe.new(
			[Ingredient.new(WOOD as ItemDefinition, relay_wood_cost), Ingredient.new(COPPER as ItemDefinition, relay_copper_cost)],
			LOGISTICS_RELAY as ItemDefinition,
			1,
			"直连≤5格 · 4向加粗输出 · 容量20"
		),
		Recipe.new(
			[Ingredient.new(STONE as ItemDefinition, stone_wall_cost)],
			STONE_WALL as ItemDefinition,
			1,
			"防御建筑 · 产出 ×1"
		),
		Recipe.new(
			[Ingredient.new(WOOD as ItemDefinition, wood_floor_cost)],
			WOOD_FLOOR as ItemDefinition,
			1,
			"铺装地板 · 产出 ×1"
		),
		Recipe.new(
			[Ingredient.new(STONE as ItemDefinition, stone_floor_cost)],
			STONE_FLOOR as ItemDefinition,
			1,
			"铺装地板 · 产出 ×1"
		),
	])
	_build_recipe_rows()
	_build_slot_grid(_storage_grid, 30, _storage_widgets, _on_storage_slot_pressed)
	_build_slot_grid(_bag_grid, 9, _bag_widgets, _on_bag_slot_pressed)
	_tab_craft.pressed.connect(_switch_tab.bind(0))
	_tab_storage.pressed.connect(_switch_tab.bind(1))
	_deposit_all.pressed.connect(_on_deposit_all_pressed)
	_craft.pressed.connect(_craft_pressed)
	_close.pressed.connect(hide)
	_switch_tab(0)


func configure(inventory: Inventory, base_inventory: Inventory, reach_check: Callable) -> void:
	_inventory = inventory
	_base_inventory = base_inventory
	_can_craft_here = reach_check
	if not inventory.changed.is_connected(_on_inventory_changed):
		inventory.changed.connect(_on_inventory_changed)
	if base_inventory != null and not base_inventory.changed.is_connected(_on_inventory_changed):
		base_inventory.changed.connect(_on_inventory_changed)


func open_panel() -> void:
	_status.text = ""
	_storage_status.text = ""
	_refresh_all()
	show()


func _switch_tab(tab_index: int) -> void:
	_active_tab = tab_index
	_craft_body.visible = tab_index == 0
	_storage_page.visible = tab_index == 1
	_status.text = ""
	_storage_status.text = ""
	_refresh_all()


func _build_recipe_rows() -> void:
	for i in range(_recipes.size()):
		var recipe := _recipes[i]
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 32)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_select_recipe.bind(i))
		_recipe_list.add_child(button)
		_row_buttons.append(button)

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 6)
		margin.add_theme_constant_override("margin_right", 6)
		margin.add_theme_constant_override("margin_top", 3)
		margin.add_theme_constant_override("margin_bottom", 3)
		button.add_child(margin)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 6)
		margin.add_child(row)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(20, 20)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = recipe.output.icon
		row.add_child(icon)

		var name_label := Label.new()
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.add_theme_font_size_override("font_size", 11)
		name_label.add_theme_color_override("font_color", Color(0.95, 0.91, 0.80))
		name_label.text = recipe.output.display_name
		row.add_child(name_label)

		var badge := Label.new()
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_font_size_override("font_size", 10)
		row.add_child(badge)
		_row_badges.append(badge)


func _build_slot_grid(grid: GridContainer, count: int, out_widgets: Array[SlotWidget], on_click: Callable) -> void:
	for i in range(count):
		var button := Button.new()
		button.custom_minimum_size = Vector2(34, 26)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(on_click.bind(i))
		_apply_button_styles(button, row_normal_style, row_hover_style)
		grid.add_child(button)

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 4)
		margin.add_theme_constant_override("margin_right", 4)
		margin.add_theme_constant_override("margin_top", 2)
		margin.add_theme_constant_override("margin_bottom", 2)
		button.add_child(margin)

		var icon := TextureRect.new()
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(icon)

		var count_label := Label.new()
		count_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count_label.add_theme_font_size_override("font_size", 9)
		count_label.add_theme_color_override("font_color", Color(0.98, 0.96, 0.88))
		count_label.add_theme_color_override("font_shadow_color", Color(0.05, 0.07, 0.09))
		count_label.add_theme_constant_override("shadow_offset_x", 1)
		count_label.add_theme_constant_override("shadow_offset_y", 1)
		button.add_child(count_label)

		var widget := SlotWidget.new()
		widget.button = button
		widget.icon = icon
		widget.count = count_label
		out_widgets.append(widget)


func _select_recipe(index: int) -> void:
	if index < 0 or index >= _recipes.size():
		return
	if _selected_index != index:
		_selected_index = index
		_status.text = ""
	_refresh_all()


func _on_inventory_changed() -> void:
	if visible:
		_refresh_all()


func _refresh_all() -> void:
	var used := _base_inventory.used_slot_count() if _base_inventory != null else 0
	var total := _base_inventory.slots.size() if _base_inventory != null else 30
	_tab_storage.text = "基地仓库 (%d/%d)" % [used, total]
	_apply_button_styles(_tab_craft, row_selected_style if _active_tab == 0 else row_normal_style, row_hover_style)
	_apply_button_styles(_tab_storage, row_selected_style if _active_tab == 1 else row_normal_style, row_hover_style)
	_apply_button_styles(_deposit_all, craft_ready_style, craft_ready_hover_style)
	_refresh_row_styles()
	_refresh_selected_view()
	_refresh_storage_view()


func _refresh_row_styles() -> void:
	for i in range(_row_buttons.size()):
		var button := _row_buttons[i]
		var selected := i == _selected_index
		if selected:
			_apply_button_styles(button, row_selected_style, row_selected_style)
		else:
			_apply_button_styles(button, row_normal_style, row_hover_style)
		var craftable := _has_materials(_recipes[i])
		var badge := _row_badges[i]
		if craftable:
			badge.text = "可制"
			badge.add_theme_color_override("font_color", Color(0.55, 0.88, 0.64))
		else:
			badge.text = "×%d" % _recipes[i].amount
			badge.add_theme_color_override("font_color", Color(0.54, 0.60, 0.60))


func _refresh_selected_view() -> void:
	if _recipes.is_empty():
		return
	var active := _recipes[_selected_index]
	_icon.texture = active.output.icon
	_output_name.text = active.output.display_name
	_output_desc.text = active.description

	for child in _ingredients_box.get_children():
		_ingredients_box.remove_child(child)
		child.queue_free()

	for entry in active.ingredients:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_ingredients_box.add_child(row)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(16, 16)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = entry.item.icon
		row.add_child(icon)

		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.86))
		label.text = entry.item.display_name
		row.add_child(label)

		var owned := _combined_count(entry.item.item_id)
		var enough := owned >= entry.amount
		var count_label := Label.new()
		count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count_label.add_theme_font_size_override("font_size", 11)
		count_label.add_theme_color_override("font_color",
			Color(0.55, 0.88, 0.64) if enough else Color(0.93, 0.50, 0.45))
		count_label.text = "%d / %d" % [owned, entry.amount]
		row.add_child(count_label)

	var ready_to_craft := _has_materials(active)
	if ready_to_craft:
		_apply_button_styles(_craft, craft_ready_style, craft_ready_hover_style)
		_craft.add_theme_color_override("font_color", Color(0.99, 0.95, 0.84))
	else:
		_apply_button_styles(_craft, craft_dim_style, craft_dim_style)
		_craft.add_theme_color_override("font_color", Color(0.62, 0.66, 0.66))


func _refresh_storage_view() -> void:
	_sync_widgets(_base_inventory, _storage_widgets)
	_sync_widgets(_inventory, _bag_widgets)


func _sync_widgets(inv: Inventory, widgets: Array[SlotWidget]) -> void:
	for i in range(widgets.size()):
		var widget := widgets[i]
		var stack: Inventory.Stack = inv.slots[i] if (inv != null and i < inv.slots.size()) else null
		if stack == null:
			widget.icon.texture = null
			widget.count.text = ""
			widget.button.tooltip_text = ""
		else:
			widget.icon.texture = stack.item.icon
			widget.count.text = str(stack.amount) if stack.amount > 1 else ""
			widget.button.tooltip_text = "%s ×%d" % [stack.item.display_name, stack.amount]


func _combined_count(item_id: StringName) -> int:
	var base_count := _base_inventory.count_item(item_id) if _base_inventory != null else 0
	var bag_count := _inventory.count_item(item_id) if _inventory != null else 0
	return base_count + bag_count


func _has_materials(recipe: Recipe) -> bool:
	if _inventory == null:
		return false
	for entry in recipe.ingredients:
		if _combined_count(entry.item.item_id) < entry.amount:
			return false
	return true


func _apply_button_styles(button: Button, normal_style: StyleBox, hover_style: StyleBox) -> void:
	if normal_style != null:
		button.add_theme_stylebox_override("normal", normal_style)
		button.add_theme_stylebox_override("focus", normal_style)
	if hover_style != null:
		button.add_theme_stylebox_override("hover", hover_style)
		button.add_theme_stylebox_override("pressed", hover_style)


func _craft_pressed() -> void:
	# 点击按钮时重新判定距离。角色跑出范围或区块卸载时，旧面板不能远程合成。
	if not _can_craft_here.call():
		hide()
		return
	var active := _recipes[_selected_index]
	match Inventory.try_craft_combined(_base_inventory, _inventory, _inventory, active.build_cost_map(), active.output, active.amount):
		Inventory.CraftResult.OK:
			_status.add_theme_color_override("font_color", Color(0.62, 0.90, 0.68))
			_status.text = "%s已放入物品栏" % active.output.display_name
			_refresh_all()
		Inventory.CraftResult.MISSING_ITEMS:
			_status.add_theme_color_override("font_color", Color(0.93, 0.54, 0.47))
			_status.text = "所需材料不足"
		Inventory.CraftResult.NO_SPACE:
			_status.add_theme_color_override("font_color", Color(0.94, 0.81, 0.56))
			_status.text = "物品栏放不下成品"


func _on_storage_slot_pressed(slot_index: int) -> void:
	if not _can_craft_here.call():
		hide()
		return
	if _base_inventory == null or _inventory == null:
		return
	var moved := _base_inventory.transfer_slot_to(slot_index, _inventory)
	if moved > 0:
		_storage_status.add_theme_color_override("font_color", Color(0.62, 0.90, 0.68))
		_storage_status.text = "已取出 %d 件至随身物品栏" % moved
		_refresh_all()
	elif slot_index < _base_inventory.slots.size() and _base_inventory.slots[slot_index] != null:
		_storage_status.add_theme_color_override("font_color", Color(0.94, 0.81, 0.56))
		_storage_status.text = "随身物品栏已满"


func _on_bag_slot_pressed(slot_index: int) -> void:
	if not _can_craft_here.call():
		hide()
		return
	if _base_inventory == null or _inventory == null:
		return
	var moved := _inventory.transfer_slot_to(slot_index, _base_inventory)
	if moved > 0:
		_storage_status.add_theme_color_override("font_color", Color(0.62, 0.90, 0.68))
		_storage_status.text = "已存入 %d 件至基地仓库" % moved
		_refresh_all()
	elif slot_index < _inventory.slots.size() and _inventory.slots[slot_index] != null:
		_storage_status.add_theme_color_override("font_color", Color(0.94, 0.81, 0.56))
		_storage_status.text = "基地仓库已满"


func _on_deposit_all_pressed() -> void:
	if not _can_craft_here.call():
		hide()
		return
	if _base_inventory == null or _inventory == null:
		return
	var total_moved := 0
	for i in range(_inventory.slots.size()):
		var stack := _inventory.slots[i]
		if stack == null:
			continue
		if stack.item.item_id not in [&"wood", &"stone", &"copper"]:
			continue
		total_moved += _inventory.transfer_slot_to(i, _base_inventory)
	if total_moved > 0:
		_storage_status.add_theme_color_override("font_color", Color(0.62, 0.90, 0.68))
		_storage_status.text = "已一键存入 %d 件基础材料" % total_moved
		_refresh_all()
	else:
		_storage_status.add_theme_color_override("font_color", Color(0.75, 0.80, 0.78))
		_storage_status.text = "无可存入材料或基地仓库已满"
