extends CenterContainer
## 基地面板共用深木框样式，提供合成、共享仓库、产量和升级页。
## 工坊合成优先消耗基地仓库材料，不足部分自动从玩家物品栏扣除，成品放入玩家物品栏。

const UpgradeRadar = preload("res://scenes/chunk_world/upgrade_radar.gd")
const Progression = preload("res://scenes/chunk_world/progression_system.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const ItemRegistry = preload("res://scenes/items/item_registry.gd")
const ProductionStatsSystem = preload("res://scenes/chunk_world/production_stats_system.gd")
const SlotButton = preload("res://scenes/chunk_world/inventory_slot_button.gd")
const TrashDropZone = preload("res://scenes/chunk_world/trash_drop_zone.gd")
const WOOD = preload("res://assets/items/wood.tres")
const STONE = preload("res://assets/items/stone.tres")
const COPPER = preload("res://assets/items/copper.tres")
const EXTRACTOR = preload("res://assets/items/basic_extractor.tres")
const GENERATOR = preload("res://assets/items/generator.tres")
const TESLA_COIL = preload("res://assets/items/tesla_coil.tres")
const ITEM_TRANSPORTER = preload("res://assets/items/item_transporter.tres")
const LOGISTICS_RELAY = preload("res://assets/items/logistics_relay.tres")
const TREE_FARM = preload("res://assets/items/tree_farm.tres")
const SUB_BASE = preload("res://assets/items/sub_base.tres")
const BULLET_FACTORY = preload("res://assets/items/bullet_factory.tres")
const BRICK_FACTORY = preload("res://assets/items/brick_factory.tres")
const MACHINE_GUN = preload("res://assets/items/machine_gun.tres")
const WATCHTOWER = preload("res://assets/items/watchtower.tres")
const STONE_WALL = preload("res://assets/items/stone_wall.tres")
const SAFE_GATE = preload("res://assets/items/safe_gate.tres")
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
@export_range(1, 99, 1) var tree_farm_wood_cost: int = 10
@export_range(1, 99, 1) var tree_farm_stone_cost: int = 10
@export_range(1, 99, 1) var sub_base_wood_cost: int = 40
@export_range(1, 99, 1) var sub_base_copper_cost: int = 40
@export_range(1, 99, 1) var bullet_factory_stone_cost: int = 20
@export_range(1, 99, 1) var bullet_factory_copper_cost: int = 15
@export_range(1, 99, 1) var brick_factory_stone_cost: int = 25
@export_range(1, 99, 1) var brick_factory_copper_cost: int = 10
@export_range(1, 99, 1) var machine_gun_stone_cost: int = 10
@export_range(1, 99, 1) var machine_gun_copper_cost: int = 12
@export_range(1, 99, 1) var watchtower_wood_cost: int = 12
@export_range(1, 99, 1) var watchtower_stone_cost: int = 8
@export_range(1, 99, 1) var watchtower_copper_cost: int = 4
@export_range(1, 99, 1) var stone_wall_cost: int = 4
@export_range(1, 99, 1) var safe_gate_stone_cost: int = 12
@export_range(1, 99, 1) var safe_gate_wood_cost: int = 3
@export_range(1, 99, 1) var wood_floor_cost: int = 1
@export_range(1, 99, 1) var stone_floor_cost: int = 1

class Ingredient:
	var item: ItemDefinition
	var amount: int

	func _init(p_item: ItemDefinition, p_amount: int) -> void:
		item = p_item
		amount = p_amount


class Recipe:
	var category: String
	var order_index: int
	var ingredients: Array[Ingredient] = []
	var output: ItemDefinition
	var amount: int
	var description: String

	func _init(p_category: String, p_order: int, p_ingredients: Array, p_output: ItemDefinition, p_amount: int, p_desc: String) -> void:
		category = p_category
		order_index = p_order
		# GDScript 数组字面量为无类型 Array，需用 assign() 转入强类型数组避免传参报错。
		ingredients.assign(p_ingredients)
		output = p_output
		amount = p_amount
		description = p_desc

	func total_ingredient_count() -> int:
		var total := 0
		for entry in ingredients:
			total += entry.amount
		return total

	func build_cost_map() -> Dictionary[StringName, int]:
		var costs: Dictionary[StringName, int] = {}
		for entry in ingredients:
			costs[entry.item.item_id] = entry.amount
		return costs


class CategorySpec:
	var id: String
	var title: String
	var subtitle: String
	var icon_item: ItemDefinition

	func _init(p_id: String, p_title: String, p_subtitle: String, p_icon: ItemDefinition) -> void:
		id = p_id
		title = p_title
		subtitle = p_subtitle
		icon_item = p_icon


class CategoryWidget:
	var spec: CategorySpec
	var button: Button
	var badge: Label
	var quick_button: Button


class SlotWidget:
	var button: Button
	var icon: TextureRect
	var count: Label


@onready var _tab_craft: Button = $Card/Content/Header/TabCraft
@onready var _tab_storage: Button = $Card/Content/Header/TabStorage
@onready var _tab_upgrade: Button = $Card/Content/Header/TabUpgrade
@onready var _upgrade_page: VBoxContainer = $Card/Content/UpgradePage
@onready var _upgrade_summary: Label = $Card/Content/UpgradePage/Top/Summary
@onready var _upgrade_radar: UpgradeRadar = $Card/Content/UpgradePage/Body/Radar
@onready var _upgrade_rows: GridContainer = $Card/Content/UpgradePage/Body/Actions/Rows
@onready var _upgrade_heading: Label = $Card/Content/UpgradePage/Body/Actions/Detail/Info/Heading
@onready var _upgrade_effect: Label = $Card/Content/UpgradePage/Body/Actions/Detail/Info/Effect
@onready var _upgrade_cost: Label = $Card/Content/UpgradePage/Body/Actions/Detail/Info/Cost
@onready var _pay: Button = $Card/Content/UpgradePage/Body/Actions/Detail/Info/Pay
@onready var _upgrade_hint: Label = $Card/Content/UpgradePage/Top/Hint
@onready var _tab_stats: Button = $Card/Content/Header/TabStats
@onready var _close: Button = $Card/Content/Header/Close
@onready var _craft_page: VBoxContainer = $Card/Content/CraftPage
@onready var _category_page: VBoxContainer = $Card/Content/CraftPage/CategoryPage
@onready var _category_grid: GridContainer = $Card/Content/CraftPage/CategoryPage/CategoryGrid
@onready var _detail_page: VBoxContainer = $Card/Content/CraftPage/DetailPage
@onready var _back_btn: Button = $Card/Content/CraftPage/DetailPage/NavRow/BackBtn
@onready var _category_title: Label = $Card/Content/CraftPage/DetailPage/NavRow/CategoryTitle
@onready var _quick_tabs: HBoxContainer = $Card/Content/CraftPage/DetailPage/NavRow/QuickTabs
@onready var _recipe_list: VBoxContainer = $Card/Content/CraftPage/DetailPage/Body/ListPanel/Scroll/RecipeList
@onready var _icon: TextureRect = $Card/Content/CraftPage/DetailPage/Body/DetailPanel/DetailBox/Preview/IconPedestal/Icon
@onready var _output_name: Label = $Card/Content/CraftPage/DetailPage/Body/DetailPanel/DetailBox/Preview/Info/OutputName
@onready var _output_desc: Label = $Card/Content/CraftPage/DetailPage/Body/DetailPanel/DetailBox/Preview/Info/OutputDesc
@onready var _ingredients_box: VBoxContainer = $Card/Content/CraftPage/DetailPage/Body/DetailPanel/DetailBox/Ingredients
@onready var _status: Label = $Card/Content/CraftPage/DetailPage/Body/DetailPanel/DetailBox/Status
@onready var _craft: Button = $Card/Content/CraftPage/DetailPage/Body/DetailPanel/DetailBox/Craft
@onready var _storage_page: VBoxContainer = $Card/Content/StoragePage
@onready var _deposit_all: Button = $Card/Content/StoragePage/StorageTop/DepositAll
@onready var _storage_grid: GridContainer = $Card/Content/StoragePage/StoragePanel/StorageScroll/StorageGrid
@onready var _bag_grid: GridContainer = $Card/Content/StoragePage/BagRow/BagGrid
@onready var _trash_zone: TrashDropZone = $Card/Content/StoragePage/BagRow/TrashZone
@onready var _storage_status: Label = $Card/Content/StoragePage/StorageStatus
@onready var _stats_page: VBoxContainer = $Card/Content/StatsPage
@onready var _stats_summary: Label = $Card/Content/StatsPage/StatsTop/StatsSummary
@onready var _stats_list: VBoxContainer = $Card/Content/StatsPage/StatsPanel/StatsScroll/StatsList
@onready var _stats_empty: Label = $Card/Content/StatsPage/StatsEmpty

## 页签、动态分类卡和配方按钮共用项目主题。选中与具备材料的状态各取对应的纹理。
@onready var _row_normal_style := get_theme_stylebox(&"workshop_row", &"CityWallSkin")
@onready var _row_hover_style := get_theme_stylebox(&"workshop_hover", &"CityWallSkin")
@onready var _row_pressed_style := get_theme_stylebox(&"workshop_pressed", &"CityWallSkin")
@onready var _row_selected_style := get_theme_stylebox(&"workshop_selected", &"CityWallSkin")
@onready var _craft_ready_style := get_theme_stylebox(&"craft_ready", &"CityWallSkin")
@onready var _craft_ready_hover_style := get_theme_stylebox(&"craft_hover", &"CityWallSkin")
@onready var _craft_dim_style := get_theme_stylebox(&"craft_disabled", &"CityWallSkin")

var _progression: Progression
var _read_effect: Callable
var _purchase: Callable
var _group := Progression.BASE
var _group_buttons: Dictionary[String, Button] = {}
var _inventory: Inventory
var _base_inventory: Inventory
var _production_stats: ProductionStatsSystem
var _can_craft_here: Callable
var _recipes: Array[Recipe] = []
var _categories: Array[CategorySpec] = []
var _category_widgets: Array[CategoryWidget] = []
var _visible_recipes: Array[Recipe] = []
var _active_category: String = "build"
var _craft_subpage: int = 0
var _selected_recipe: Recipe
var _active_tab: int = 0
var _stats_refresh_timer: float = 0.0
var _row_buttons: Array[Button] = []
var _row_badges: Array[Label] = []
var _storage_widgets: Array[SlotWidget] = []
var _bag_widgets: Array[SlotWidget] = []


func _ready() -> void:
	_categories.assign([
		CategorySpec.new("build", "基础建设", "地板 · 石墙 · 安全城门", STONE_WALL as ItemDefinition),
		CategorySpec.new("power", "电力能源", "发电机 · 特斯拉装置", GENERATOR as ItemDefinition),
		CategorySpec.new("logistics", "采矿物流", "采矿 · 传输 · 中继站", ITEM_TRANSPORTER as ItemDefinition),
		CategorySpec.new("industry", "工业农业", "树场 · 子弹厂 · 砖厂", BULLET_FACTORY as ItemDefinition),
		CategorySpec.new("defense", "防御领地", "机枪塔 · 哨塔 · 分基地", MACHINE_GUN as ItemDefinition),
	])
	_recipes.assign([
		Recipe.new(
			"build", 0,
			[Ingredient.new(WOOD as ItemDefinition, wood_floor_cost)],
			WOOD_FLOOR as ItemDefinition,
			1,
			"铺设地面"
		),
		Recipe.new(
			"build", 1,
			[Ingredient.new(STONE as ItemDefinition, stone_floor_cost)],
			STONE_FLOOR as ItemDefinition,
			1,
			"铺设地面"
		),
		Recipe.new(
			"build", 2,
			[Ingredient.new(STONE as ItemDefinition, stone_wall_cost)],
			STONE_WALL as ItemDefinition,
			1,
			"阻挡暗影"
		),
		Recipe.new(
			"build", 3,
			[Ingredient.new(STONE as ItemDefinition, safe_gate_stone_cost), Ingredient.new(WOOD as ItemDefinition, safe_gate_wood_cost)],
			SAFE_GATE as ItemDefinition,
			1,
			"建在石墙间 · 玩家可通行"
		),
		Recipe.new(
			"power", 4,
			[Ingredient.new(COPPER as ItemDefinition, tesla_copper_cost), Ingredient.new(STONE as ItemDefinition, tesla_stone_cost)],
			TESLA_COIL as ItemDefinition,
			1,
			"向周围供电"
		),
		Recipe.new(
			"power", 5,
			[Ingredient.new(COPPER as ItemDefinition, generator_copper_cost), Ingredient.new(STONE as ItemDefinition, generator_stone_cost), Ingredient.new(WOOD as ItemDefinition, generator_wood_cost)],
			GENERATOR as ItemDefinition,
			1,
			"建于蓝水晶上"
		),
		Recipe.new(
			"logistics", 6,
			[Ingredient.new(WOOD as ItemDefinition, transporter_wood_cost), Ingredient.new(COPPER as ItemDefinition, transporter_copper_cost)],
			ITEM_TRANSPORTER as ItemDefinition,
			1,
			"2 向 · 容量 10"
		),
		Recipe.new(
			"logistics", 7,
			[Ingredient.new(STONE as ItemDefinition, stone_cost), Ingredient.new(WOOD as ItemDefinition, wood_cost)],
			EXTRACTOR as ItemDefinition,
			output_amount,
			"建于铜矿脉上"
		),
		Recipe.new(
			"logistics", 8,
			[Ingredient.new(WOOD as ItemDefinition, relay_wood_cost), Ingredient.new(COPPER as ItemDefinition, relay_copper_cost)],
			LOGISTICS_RELAY as ItemDefinition,
			1,
			"4 向 · 容量 20"
		),
		Recipe.new(
			"industry", 9,
			[Ingredient.new(WOOD as ItemDefinition, tree_farm_wood_cost), Ingredient.new(STONE as ItemDefinition, tree_farm_stone_cost)],
			TREE_FARM as ItemDefinition,
			1,
			"2×2 · 需通电与树种"
		),
		Recipe.new(
			"industry", 10,
			[Ingredient.new(STONE as ItemDefinition, bullet_factory_stone_cost), Ingredient.new(COPPER as ItemDefinition, bullet_factory_copper_cost)],
			BULLET_FACTORY as ItemDefinition,
			1,
			"2×2 · 需 4×4 地板"
		),
		Recipe.new(
			"industry", 11,
			[Ingredient.new(STONE as ItemDefinition, brick_factory_stone_cost), Ingredient.new(COPPER as ItemDefinition, brick_factory_copper_cost)],
			BRICK_FACTORY as ItemDefinition,
			1,
			"2×2 · 需 4×4 地板"
		),
		Recipe.new(
			"defense", 12,
			[Ingredient.new(STONE as ItemDefinition, machine_gun_stone_cost), Ingredient.new(COPPER as ItemDefinition, machine_gun_copper_cost)],
			MACHINE_GUN as ItemDefinition,
			1,
			"需弹药 · 无需供电"
		),
		Recipe.new(
			"defense", 13,
			[Ingredient.new(WOOD as ItemDefinition, watchtower_wood_cost), Ingredient.new(STONE as ItemDefinition, watchtower_stone_cost), Ingredient.new(COPPER as ItemDefinition, watchtower_copper_cost)],
			WATCHTOWER as ItemDefinition,
			1,
			"需通电 · 监控 2×2 区块"
		),
		Recipe.new(
			"defense", 14,
			[Ingredient.new(WOOD as ItemDefinition, sub_base_wood_cost), Ingredient.new(COPPER as ItemDefinition, sub_base_copper_cost)],
			SUB_BASE as ItemDefinition,
			1,
			"铺地板 · 仓库 +5 格"
		),
	])
	_build_category_cards()
	_build_slot_grid(_storage_grid, 30, _storage_widgets, "base", _on_storage_slot_pressed)
	_build_slot_grid(_bag_grid, 10, _bag_widgets, "bag", _on_bag_slot_pressed)
	_back_btn.pressed.connect(_return_to_categories)
	_tab_craft.pressed.connect(_on_craft_tab_pressed)
	_tab_storage.pressed.connect(_switch_tab.bind(1))
	_tab_stats.pressed.connect(_switch_tab.bind(2))
	_tab_upgrade.pressed.connect(_switch_tab.bind(3))
	_trash_zone.item_dropped.connect(_on_trash_dropped)
	_deposit_all.pressed.connect(_on_deposit_all_pressed)
	_craft.pressed.connect(_craft_pressed)
	_close.pressed.connect(hide)
	_switch_tab(0)


func _process(delta: float) -> void:
	if not visible:
		return
	if _can_craft_here.is_valid() and not _can_craft_here.call():
		hide()
		return
	if _active_tab != 2:
		return
	_stats_refresh_timer -= delta
	if _stats_refresh_timer <= 0.0:
		_stats_refresh_timer = 0.5
		_refresh_stats_view()


func configure(inventory: Inventory, base_inventory: Inventory, reach_check: Callable, production_stats: ProductionStatsSystem = null) -> void:
	_inventory = inventory
	_base_inventory = base_inventory
	_production_stats = production_stats
	_can_craft_here = reach_check
	if not inventory.changed.is_connected(_on_inventory_changed):
		inventory.changed.connect(_on_inventory_changed)
	if base_inventory != null and not base_inventory.changed.is_connected(_on_inventory_changed):
		base_inventory.changed.connect(_on_inventory_changed)
	if _production_stats != null and not _production_stats.stats_changed.is_connected(_on_stats_changed):
		_production_stats.stats_changed.connect(_on_stats_changed)


## 按钮只在世界初始化时创建一次。收料、击杀和升级只刷新数值，不重复添加信号。
func configure_upgrades(progress: Progression, effects: Callable, purchase: Callable) -> void:
	_progression = progress
	_read_effect = effects
	_purchase = purchase
	var icons := {Progression.BASE: SUB_BASE, Progression.WALL: STONE_WALL,
		Progression.TRANSPORT: ITEM_TRANSPORTER, Progression.PRODUCTION: BRICK_FACTORY,
		Progression.POWER: TESLA_COIL, Progression.GUN: MACHINE_GUN}
	for key: String in Progression.TITLES:
		var row := Button.new()
		# 六个按钮保持原来的选择入口。两列均分，极高等级的完整数字见右下详情。
		row.custom_minimum_size = Vector2(0, 19)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.clip_text = true
		row.focus_mode = Control.FOCUS_NONE
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.icon = (icons[key] as ItemDefinition).icon
		row.expand_icon = true
		row.add_theme_constant_override("icon_max_width", 15)
		row.add_theme_font_size_override("font_size", 10)
		row.pressed.connect(_select_group.bind(key))
		_upgrade_rows.add_child(row)
		_group_buttons[key] = row
	_pay.pressed.connect(_upgrade_pressed)


func _select_group(key: String) -> void:
	_group = key
	refresh_upgrades()


func _upgrade_pressed() -> void:
	if _active_tab != 3 or not visible or not _purchase.is_valid():
		return
	if bool(_purchase.call(_group)):
		_upgrade_hint.text = "%s Lv.%d · 耐久回满" % [Progression.TITLES[_group], _progression.level(_group)]
	refresh_upgrades(true)


## 此页只计共享仓库，不把随身材料算作可用。升级成功后可以连续购买，但每次都重新验价。
func refresh_upgrades(keep_hint: bool = false) -> void:
	if _active_tab != 3 or _progression == null:
		return
	var level := _progression.level(_group)
	var required := _progression.needed_xp()
	_upgrade_radar.update_levels(_progression, _group)
	_upgrade_summary.text = "基地 Lv.%d   经验 %d / %d   击杀 +%d" % [
		_progression.base_level, _progression.xp, required, Progression.XP_PER_KILL]
	for key: String in _group_buttons:
		var button := _group_buttons[key]
		button.text = "%s  Lv.%d" % [UpgradeRadar.short_title(key), _progression.level(key)]
		_apply_button_styles(button, _row_selected_style if key == _group else _row_normal_style, _row_hover_style)
	_upgrade_heading.text = "%s   Lv.%d → %d" % [Progression.TITLES[_group], level, level + 1]
	_upgrade_effect.text = String(_read_effect.call(_group))
	# 高等级的生产预览同一行有四个数字，先压缩箭头附近的空隙，保留完整数值。
	if _group == Progression.PRODUCTION and level >= 100:
		_upgrade_effect.text = _upgrade_effect.text.replace(" → ", "→").replace("   ", " ")
	var lines := PackedStringArray()
	if _group == Progression.BASE:
		lines.append("经验  %d / %d" % [_progression.xp, required])
	else:
		var price := _progression.costs(_group)
		for id: StringName in price:
			var owned := _base_inventory.count_item(id)
			var item: ItemDefinition = ItemRegistry.get_item(id)
			lines.append("%s   %d / %d%s" % [item.display_name, owned, price[id],
				"   缺 %d" % (price[id] - owned) if owned < price[id] else ""])
	_upgrade_cost.text = "\n".join(lines)
	var reason := _progression.blocked_reason(_group, _base_inventory)
	_pay.disabled = not reason.is_empty()
	_pay.text = reason if _pay.disabled else "升级至 Lv.%d" % (level + 1)
	_apply_button_styles(_pay, _craft_dim_style if _pay.disabled else _craft_ready_style, _craft_ready_hover_style)
	_pay.add_theme_stylebox_override("disabled", _craft_dim_style)
	_upgrade_cost.theme_type_variation = &"TimberGood" if not _pay.disabled else &"TimberMuted"
	if not keep_hint:
		_upgrade_hint.text = "金框为上限，青色为当前等级"


func open_panel() -> void:
	_status.text = ""
	_storage_status.text = ""
	_craft_subpage = 0
	_switch_tab(0)
	show()


func _on_craft_tab_pressed() -> void:
	_craft_subpage = 0
	_switch_tab(0)


func _return_to_categories() -> void:
	_craft_subpage = 0
	_status.text = ""
	_refresh_all()


func _enter_category(category_id: String) -> void:
	_active_category = category_id
	_craft_subpage = 1
	_selected_recipe = null
	_status.text = ""
	_refresh_all()


func _switch_tab(tab_index: int) -> void:
	_active_tab = tab_index
	_craft_page.visible = tab_index == 0
	_storage_page.visible = tab_index == 1
	_stats_page.visible = tab_index == 2
	_upgrade_page.visible = tab_index == 3
	_stats_refresh_timer = 0.5
	_status.text = ""
	_storage_status.text = ""
	_refresh_all()


func _build_category_cards() -> void:
	for spec in _categories:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 56)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_enter_category.bind(spec.id))
		_apply_button_styles(button, _row_normal_style, _row_hover_style)
		_category_grid.add_child(button)

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		button.add_child(margin)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		margin.add_child(row)

		var icon_box := PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(34, 34)
		icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_box.theme_type_variation = &"ItemPedestal"
		row.add_child(icon_box)

		var icon := TextureRect.new()
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = spec.icon_item.icon if spec.icon_item != null else null
		icon_box.add_child(icon)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_theme_constant_override("separation", 1)
		row.add_child(info)

		var top_line := HBoxContainer.new()
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(top_line)

		var title_lbl := Label.new()
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_lbl.add_theme_font_size_override("font_size", 12)
		title_lbl.add_theme_color_override("font_color", get_theme_color(&"title", &"CityWallSkin"))
		title_lbl.text = spec.title
		top_line.add_child(title_lbl)

		var badge_lbl := Label.new()
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_lbl.add_theme_font_size_override("font_size", 10)
		top_line.add_child(badge_lbl)

		var sub_lbl := Label.new()
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_lbl.add_theme_font_size_override("font_size", 9)
		sub_lbl.add_theme_color_override("font_color", get_theme_color(&"muted", &"CityWallSkin"))
		sub_lbl.text = spec.subtitle
		info.add_child(sub_lbl)

		var q_btn := Button.new()
		q_btn.custom_minimum_size = Vector2(38, 20)
		q_btn.focus_mode = Control.FOCUS_NONE
		q_btn.add_theme_font_size_override("font_size", 9)
		q_btn.text = spec.title.substr(0, 2)
		q_btn.pressed.connect(_enter_category.bind(spec.id))
		_quick_tabs.add_child(q_btn)

		var cw := CategoryWidget.new()
		cw.spec = spec
		cw.button = button
		cw.badge = badge_lbl
		cw.quick_button = q_btn
		_category_widgets.append(cw)


func _rebuild_visible_recipe_rows() -> void:
	for child in _recipe_list.get_children():
		_recipe_list.remove_child(child)
		child.queue_free()
	_row_buttons.clear()
	_row_badges.clear()

	for i in range(_visible_recipes.size()):
		var recipe := _visible_recipes[i]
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
		name_label.add_theme_color_override("font_color", get_theme_color(&"paper", &"CityWallSkin"))
		name_label.text = recipe.output.display_name
		row.add_child(name_label)

		var badge := Label.new()
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_font_size_override("font_size", 10)
		row.add_child(badge)
		_row_badges.append(badge)


func _build_slot_grid(grid: GridContainer, count: int, out_widgets: Array[SlotWidget], source_kind: String, on_click: Callable) -> void:
	for i in range(count):
		var button := SlotButton.new()
		button.source_kind = source_kind
		button.slot_index = i
		button.get_stack_fn = _get_slot_stack
		button.drop_slot_fn = _on_slot_drag_dropped
		button.custom_minimum_size = Vector2(32, 26)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(on_click.bind(i))
		_apply_button_styles(button, get_theme_stylebox(&"panel", &"InventorySlot"), _row_hover_style)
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
		count_label.add_theme_color_override("font_color", get_theme_color(&"paper", &"CityWallSkin"))
		count_label.add_theme_color_override("font_outline_color", get_theme_color(&"ink", &"CityWallSkin"))
		count_label.add_theme_constant_override("outline_size", 3)
		button.add_child(count_label)

		var widget := SlotWidget.new()
		widget.button = button
		widget.icon = icon
		widget.count = count_label
		out_widgets.append(widget)


func _select_recipe(index: int) -> void:
	if index < 0 or index >= _visible_recipes.size():
		return
	var chosen := _visible_recipes[index]
	if _selected_recipe != chosen:
		_selected_recipe = chosen
		_status.text = ""
	_refresh_row_styles()
	_refresh_selected_view()


func _on_inventory_changed() -> void:
	if visible:
		_refresh_all()


func _on_stats_changed() -> void:
	if visible and _active_tab == 2:
		_refresh_stats_view()


func _refresh_all() -> void:
	var used := _base_inventory.used_slot_count() if _base_inventory != null else 0
	var total := _base_inventory.slots.size() if _base_inventory != null else 30
	_tab_storage.text = "仓库 %d/%d" % [used, total]
	_apply_button_styles(_tab_craft, _row_selected_style if _active_tab == 0 else _row_normal_style, _row_hover_style)
	_apply_button_styles(_tab_storage, _row_selected_style if _active_tab == 1 else _row_normal_style, _row_hover_style)
	_apply_button_styles(_tab_stats, _row_selected_style if _active_tab == 2 else _row_normal_style, _row_hover_style)
	_apply_button_styles(_tab_upgrade, _row_selected_style if _active_tab == 3 else _row_normal_style, _row_hover_style)
	if _active_tab == 3:
		refresh_upgrades()
		return
	_apply_button_styles(_back_btn, _row_normal_style, _row_hover_style)
	_apply_button_styles(_deposit_all, _craft_ready_style, _craft_ready_hover_style)
	_category_page.visible = _craft_subpage == 0
	_detail_page.visible = _craft_subpage == 1
	_refresh_category_cards()
	_refresh_visible_recipes()
	_refresh_row_styles()
	_refresh_selected_view()
	# 高等级仓库可能有多页，隐藏时避免反复遍历槽位。
	if _active_tab == 1:
		_refresh_storage_view()
	if _active_tab == 2:
		_refresh_stats_view()


func _refresh_category_cards() -> void:
	for cw in _category_widgets:
		var total_count := 0
		var ready_count := 0
		for r in _recipes:
			if r.category != cw.spec.id:
				continue
			total_count += 1
			if _has_materials(r):
				ready_count += 1
		if ready_count > 0:
			cw.badge.text = "可制 %d/%d" % [ready_count, total_count]
			cw.badge.add_theme_color_override("font_color", get_theme_color(&"good", &"CityWallSkin"))
		else:
			cw.badge.text = "0/%d" % total_count
			cw.badge.add_theme_color_override("font_color", get_theme_color(&"dim", &"CityWallSkin"))
		var is_cur := cw.spec.id == _active_category
		if is_cur:
			_category_title.text = cw.spec.title
		_apply_button_styles(cw.quick_button, _row_selected_style if is_cur else _row_normal_style, _row_hover_style)


## 按「是否可制作（可制优先）→ 配方需要物品总数量（少到多）→ 原料种类数 → 原始顺序」动态排序当前模块配方。
func _refresh_visible_recipes() -> void:
	_visible_recipes.clear()
	for r in _recipes:
		if r.category == _active_category:
			_visible_recipes.append(r)
	_visible_recipes.sort_custom(func(a: Recipe, b: Recipe) -> bool:
		var can_a := _has_materials(a)
		var can_b := _has_materials(b)
		if can_a != can_b:
			return can_a
		var cost_a := a.total_ingredient_count()
		var cost_b := b.total_ingredient_count()
		if cost_a != cost_b:
			return cost_a < cost_b
		if a.ingredients.size() != b.ingredients.size():
			return a.ingredients.size() < b.ingredients.size()
		return a.order_index < b.order_index)
	if not _visible_recipes.is_empty() and (_selected_recipe == null or not _visible_recipes.has(_selected_recipe)):
		_selected_recipe = _visible_recipes[0]
	_rebuild_visible_recipe_rows()


func _refresh_row_styles() -> void:
	for i in range(_row_buttons.size()):
		var recipe := _visible_recipes[i]
		var button := _row_buttons[i]
		var selected := recipe == _selected_recipe
		if selected:
			_apply_button_styles(button, _row_selected_style, _row_selected_style)
		else:
			_apply_button_styles(button, _row_normal_style, _row_hover_style)
		var craftable := _has_materials(recipe)
		# 总材料数容易被误读为能合成的件数。这里只显示状态，各项用量见配方详情。
		var badge := _row_badges[i]
		if craftable:
			badge.text = "可制"
			badge.add_theme_color_override("font_color", get_theme_color(&"good", &"CityWallSkin"))
		else:
			badge.text = "缺料"
			badge.add_theme_color_override("font_color", get_theme_color(&"dim", &"CityWallSkin"))


func _refresh_selected_view() -> void:
	if _visible_recipes.is_empty():
		return
	if _selected_recipe == null or not _visible_recipes.has(_selected_recipe):
		_selected_recipe = _visible_recipes[0]
	var active := _selected_recipe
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
		label.add_theme_color_override("font_color", get_theme_color(&"paper", &"CityWallSkin"))
		label.text = entry.item.display_name
		row.add_child(label)

		var owned := _combined_count(entry.item.item_id)
		var enough := owned >= entry.amount
		var count_label := Label.new()
		count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count_label.add_theme_font_size_override("font_size", 11)
		count_label.add_theme_color_override("font_color",
			get_theme_color(&"good", &"CityWallSkin") if enough else get_theme_color(&"bad", &"CityWallSkin"))
		count_label.text = "%d / %d" % [owned, entry.amount]
		row.add_child(count_label)

	var ready_to_craft := _has_materials(active)
	if ready_to_craft:
		_apply_button_styles(_craft, _craft_ready_style, _craft_ready_hover_style)
		_craft.add_theme_color_override("font_color", get_theme_color(&"paper", &"CityWallSkin"))
	else:
		_apply_button_styles(_craft, _craft_dim_style, _craft_dim_style)
		_craft.add_theme_color_override("font_color", get_theme_color(&"dim", &"CityWallSkin"))


func _refresh_storage_view() -> void:
	if _base_inventory != null and _storage_widgets.size() != _base_inventory.slots.size():
		for child in _storage_grid.get_children():
			_storage_grid.remove_child(child)
			child.queue_free()
		_storage_widgets.clear()
		_build_slot_grid(_storage_grid, _base_inventory.slots.size(), _storage_widgets, "base", _on_storage_slot_pressed)
	if _inventory != null and _bag_widgets.size() != _inventory.slots.size():
		for child in _bag_grid.get_children():
			_bag_grid.remove_child(child)
			child.queue_free()
		_bag_widgets.clear()
		_build_slot_grid(_bag_grid, _inventory.slots.size(), _bag_widgets, "bag", _on_bag_slot_pressed)
	_sync_widgets(_base_inventory, _storage_widgets)
	_sync_widgets(_inventory, _bag_widgets)


func _refresh_stats_view() -> void:
	for child in _stats_list.get_children():
		_stats_list.remove_child(child)
		child.queue_free()
	if _production_stats == null:
		_stats_summary.text = "产量统计未启用"
		_stats_empty.visible = true
		return
	var snap := _production_stats.get_snapshot()
	var total_in_sum: int = int(snap["total_in"])
	var in_min_sum: int = int(snap["in_per_min"])
	var out_min_sum: int = int(snap["out_per_min"])
	var net_sum := in_min_sum - out_min_sum
	var net_prefix := "+" if net_sum >= 0 else ""
	_stats_summary.text = "累计入库 %d · 每分 +%d / -%d · 净 %s%d" % [
		total_in_sum, in_min_sum, out_min_sum, net_prefix, net_sum
	]
	var rows: Array = snap["rows"]
	_stats_empty.visible = rows.is_empty()
	for row_v: Variant in rows:
		if not row_v is Dictionary:
			continue
		var entry := row_v as Dictionary
		var item_id: StringName = entry["item_id"]
		var item_def := ItemRegistry.get_item(item_id)
		var row_box := HBoxContainer.new()
		row_box.custom_minimum_size = Vector2(0, 22)
		row_box.add_theme_constant_override("separation", 6)
		_stats_list.add_child(row_box)

		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(18, 18)
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture = item_def.icon if item_def != null else null
		row_box.add_child(icon_rect)

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", get_theme_color(&"paper", &"CityWallSkin"))
		name_lbl.text = item_def.display_name if item_def != null else String(item_id)
		row_box.add_child(name_lbl)

		var tot_lbl := Label.new()
		tot_lbl.custom_minimum_size = Vector2(62, 0)
		tot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tot_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tot_lbl.add_theme_font_size_override("font_size", 11)
		tot_lbl.add_theme_color_override("font_color", get_theme_color(&"paper", &"CityWallSkin"))
		tot_lbl.text = str(int(entry["total_in"]))
		row_box.add_child(tot_lbl)

		var in_min := int(entry["in_per_min"])
		var in_lbl := Label.new()
		in_lbl.custom_minimum_size = Vector2(58, 0)
		in_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		in_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		in_lbl.add_theme_font_size_override("font_size", 11)
		in_lbl.add_theme_color_override("font_color", get_theme_color(&"good", &"CityWallSkin") if in_min > 0 else get_theme_color(&"dim", &"CityWallSkin"))
		in_lbl.text = "+%d/分" % in_min
		row_box.add_child(in_lbl)

		var out_min := int(entry["out_per_min"])
		var out_lbl := Label.new()
		out_lbl.custom_minimum_size = Vector2(58, 0)
		out_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		out_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		out_lbl.add_theme_font_size_override("font_size", 11)
		out_lbl.add_theme_color_override("font_color", get_theme_color(&"bad", &"CityWallSkin") if out_min > 0 else get_theme_color(&"dim", &"CityWallSkin"))
		out_lbl.text = "-%d/分" % out_min
		row_box.add_child(out_lbl)

		var net_min := int(entry["net_per_min"])
		var net_lbl := Label.new()
		net_lbl.custom_minimum_size = Vector2(54, 0)
		net_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		net_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		net_lbl.add_theme_font_size_override("font_size", 11)
		var net_c := get_theme_color(&"good", &"CityWallSkin") if net_min > 0 else (get_theme_color(&"bad", &"CityWallSkin") if net_min < 0 else get_theme_color(&"dim", &"CityWallSkin"))
		net_lbl.add_theme_color_override("font_color", net_c)
		net_lbl.text = ("%+d/分" % net_min) if net_min != 0 else "0/分"
		row_box.add_child(net_lbl)


func _get_slot_stack(source_kind: String, slot_index: int) -> Inventory.Stack:
	var inv := _base_inventory if source_kind == "base" else _inventory
	if inv == null or slot_index < 0 or slot_index >= inv.slots.size():
		return null
	return inv.slots[slot_index]


func _on_slot_drag_dropped(from_source: String, from_idx: int, to_source: String, to_idx: int) -> void:
	if not _can_craft_here.call():
		hide()
		return
	if _base_inventory == null or _inventory == null:
		return
	if from_source == to_source:
		var inv := _base_inventory if from_source == "base" else _inventory
		if inv.move_or_swap_slot(from_idx, to_idx):
			_refresh_all()
		return
	if from_source == "bag" and to_source == "base":
		var moved := _inventory.transfer_slot_to(from_idx, _base_inventory)
		if moved > 0:
			_storage_status.add_theme_color_override("font_color", get_theme_color(&"good", &"CityWallSkin"))
			_storage_status.text = "已存入 %d 件" % moved
			_refresh_all()
		else:
			_storage_status.add_theme_color_override("font_color", get_theme_color(&"accent", &"CityWallSkin"))
			_storage_status.text = "仓库已满"
	elif from_source == "base" and to_source == "bag":
		var moved := _base_inventory.transfer_slot_to(from_idx, _inventory)
		if moved > 0:
			_storage_status.add_theme_color_override("font_color", get_theme_color(&"good", &"CityWallSkin"))
			_storage_status.text = "已取出 %d 件" % moved
			_refresh_all()
		else:
			_storage_status.add_theme_color_override("font_color", get_theme_color(&"accent", &"CityWallSkin"))
			_storage_status.text = "背包已满"


func _on_trash_dropped(source_kind: String, slot_index: int) -> void:
	if not _can_craft_here.call():
		hide()
		return
	var inv := _base_inventory if source_kind == "base" else _inventory
	if inv == null:
		return
	var removed: Inventory.Stack = inv.clear_slot(slot_index)
	if removed == null:
		return
	_storage_status.add_theme_color_override("font_color", get_theme_color(&"bad", &"CityWallSkin"))
	_storage_status.text = "已销毁 %s ×%d" % [removed.item.display_name, removed.amount]
	_refresh_all()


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
	# 页签和快捷分类共用选中状态。每次刷新都写回普通色，避免切页后旧页签残留金字。
	# 配方行有独立子标签，只切换木框，保留可制和缺料的语义色。
	if normal_style == _row_selected_style or normal_style == _row_normal_style:
		var selected := normal_style == _row_selected_style
		button.add_theme_color_override(&"font_color", get_theme_color(&"accent" if selected else &"paper", &"CityWallSkin"))
		button.add_theme_color_override(&"font_hover_color", get_theme_color(&"accent" if selected else &"title", &"CityWallSkin"))
	button.add_theme_stylebox_override(&"normal", normal_style)
	button.add_theme_stylebox_override(&"hover", normal_style if normal_style == _row_selected_style else hover_style)
	button.add_theme_stylebox_override(&"pressed", _row_pressed_style)
	button.add_theme_stylebox_override(&"hover_pressed", _row_pressed_style)


func _craft_pressed() -> void:
	# 点击按钮时重新判定距离。角色跑出范围或区块卸载时，旧面板不能远程合成。
	if not _can_craft_here.call():
		hide()
		return
	if _selected_recipe == null:
		return
	var active := _selected_recipe
	match Inventory.try_craft_combined(_base_inventory, _inventory, _inventory, active.build_cost_map(), active.output, active.amount):
		Inventory.CraftResult.OK:
			_status.add_theme_color_override("font_color", get_theme_color(&"good", &"CityWallSkin"))
			_status.text = "已合成%s" % active.output.display_name
			_refresh_all()
		Inventory.CraftResult.MISSING_ITEMS:
			_status.add_theme_color_override("font_color", get_theme_color(&"bad", &"CityWallSkin"))
			_status.text = "材料不足"
		Inventory.CraftResult.NO_SPACE:
			_status.add_theme_color_override("font_color", get_theme_color(&"accent", &"CityWallSkin"))
			_status.text = "背包空间不足"


func _on_storage_slot_pressed(slot_index: int) -> void:
	if not _can_craft_here.call():
		hide()
		return
	if _base_inventory == null or _inventory == null:
		return
	var moved := _base_inventory.transfer_slot_to(slot_index, _inventory)
	if moved > 0:
		_storage_status.add_theme_color_override("font_color", get_theme_color(&"good", &"CityWallSkin"))
		_storage_status.text = "已取出 %d 件" % moved
		_refresh_all()
	elif slot_index < _base_inventory.slots.size() and _base_inventory.slots[slot_index] != null:
		_storage_status.add_theme_color_override("font_color", get_theme_color(&"accent", &"CityWallSkin"))
		_storage_status.text = "背包已满"


func _on_bag_slot_pressed(slot_index: int) -> void:
	if not _can_craft_here.call():
		hide()
		return
	if _base_inventory == null or _inventory == null:
		return
	var moved := _inventory.transfer_slot_to(slot_index, _base_inventory)
	if moved > 0:
		_storage_status.add_theme_color_override("font_color", get_theme_color(&"good", &"CityWallSkin"))
		_storage_status.text = "已存入 %d 件" % moved
		_refresh_all()
	elif slot_index < _inventory.slots.size() and _inventory.slots[slot_index] != null:
		_storage_status.add_theme_color_override("font_color", get_theme_color(&"accent", &"CityWallSkin"))
		_storage_status.text = "仓库已满"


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
		_storage_status.add_theme_color_override("font_color", get_theme_color(&"good", &"CityWallSkin"))
		_storage_status.text = "已存入 %d 件材料" % total_moved
		_refresh_all()
	else:
		_storage_status.add_theme_color_override("font_color", get_theme_color(&"muted", &"CityWallSkin"))
		_storage_status.text = "无可存材料或仓库已满"
