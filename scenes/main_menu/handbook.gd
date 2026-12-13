extends ColorRect
## 每页共用三个图文栏。只画静态贴图，不创建真实设备，也不访问玩家存档或菜单背景世界。
## 主题按字典的插入顺序排列，每栏依次给出小标题、短句和从后往前叠放的图层。

const PINE = preload("res://assets/world/forest/tree_pine.png")
const ROCK = preload("res://assets/world/forest/rock_large_gray.png")
const PICK = preload("res://assets/items/pickaxe.png")
const BEACON = preload("res://assets/world/forest/spawn_beacon.png")
const POST = preload("res://assets/world/build/sub_base.png")
const WALL = preload("res://assets/world/build/stone_wall.png")
const CRYSTAL = preload("res://assets/world/build/blue_crystal.png")
const GENERATOR = preload("res://assets/world/build/generator.png")
const COIL = preload("res://assets/world/build/tesla_coil.png")
const MINE = preload("res://assets/world/build/basic_extractor.png")
const ORE = preload("res://assets/world/build/copper_ore.png")
const TRANSPORT = preload("res://assets/world/build/item_transporter.png")
const RELAY = preload("res://assets/world/build/logistics_relay.png")
const KILN = preload("res://assets/world/build/brick_factory.png")
const FACTORY = preload("res://assets/world/build/bullet_factory.png")
const SHADOW = preload("res://assets/world/enemies/shadow_front_0.png")
const GUN = preload("res://assets/items/machine_gun.png")
const OAK = preload("res://assets/world/biomes/plains/tree_oak.png")
const SNOW_PINE = preload("res://assets/world/biomes/snow/tree_snow_spruce.png")
const SAND_ROCK = preload("res://assets/world/biomes/desert/rock_sand_outcrop.png")
const WOOD = preload("res://assets/items/wood.png")
const STONE = preload("res://assets/items/stone.png")
const COPPER = preload("res://assets/items/copper.png")

## 贴图参数是相对栏中心的横向偏移、显示高度、离底高度（逻辑像素），始终保留原图比例。
## 连线与白点画在设备下面。所有位置只用于手册排版，和世界里的网格距离无关。
const PAGES := {
	"玩法": [
		["采集", "用镐子收集资源，\n合成自动化设备。", [[PINE, -18, 100, 5], [ROCK, 19, 36, 0], [PICK, 29, 42, 36]]],
		["自动化", "建立电力和物流网络，\n把物资运回基地。", [[GENERATOR, -38, 76, 4], [COIL, 0, 105, 4], [TRANSPORT, 39, 62, 4]]],
		["守卫", "建造城墙和防御设施，\n挡住暗影，守住基地。\n建分基地，继续扩张。", [[SHADOW, 39, 76, 3], [WALL, -32, 68, 2], [WALL, 0, 68, 2]]],
	],
	"基地": [
		["工坊", "靠近基地，右键打开工坊。\n基地可合成、存储和升级。", [[BEACON, 0, 112, 0]]],
		["回收物资", "把物资送回基地，\n仓库里的材料可以合成。", [[WOOD, -39, 42, 0], [COPPER, 0, 46, 44], [STONE, 39, 42, 0]]],
		["守住主基地", "主基地被攻破，\n游戏结束。", [[BEACON, -25, 110, 4], [SHADOW, 24, 80, 0]]],
	],
	"电力": [
		["发电", "在蓝水晶上建发电机。\n发电机的供电名额有限。", [[CRYSTAL, 0, 51, 0], [GENERATOR, 0, 72, 42]]],
		["导电", "用特斯拉装置接通电网。\n大部分自动化设施需电。", [["arc"], [GENERATOR, -32, 78, 4], [COIL, 32, 110, 4]]],
		["供电", "白线连着的设备\n已经通电。", [["wire"], [COIL, -37, 110, 4], [MINE, 32, 76, 4]]],
	],
	"物流": [
		["运输器", "自动吸收附近的掉落物。\n上下左右可连，最多两条。", [[TRANSPORT, 0, 84, 3], [WOOD, -41, 31, 1], [STONE, 40, 29, 13]]],
		["中继站", "可从多个方向接货，\n只选一个方向输出。", [["junction"], [TRANSPORT, -49, 45, 6], [TRANSPORT, 0, 45, 65], [RELAY, 0, 55, 6], [TRANSPORT, 49, 45, 6]]],
		["入库", "线路与基地连通后，\n物品会自动送回仓库。", [["cargo"], [RELAY, -42, 63, 6], [POST, 37, 87, 6]]],
	],
	"防御": [
		["城墙", "用石墙挡住暗影。", [[WALL, -42, 66, 22], [WALL, 0, 66, 22], [WALL, 42, 66, 22]]],
		["机枪塔", "机枪能消灭暗影。\n有弹药就能开火。", [[GUN, 0, 75, 13]]],
		["暗影", "夜里出现，\n会攻击玩家和基地。", [[SHADOW, 0, 94, 4]]],
	],
	"工厂": [
		["取料", "工厂运行时，\n自动消耗基地仓库的材料。", [[COPPER, -40, 42, 32], [STONE, 40, 42, 0], [FACTORY, 0, 93, 0]]],
		["补弹", "子弹厂生产弹药，\n送给前线机枪塔。", [[FACTORY, -26, 82, 21], [GUN, 34, 54, 0]]],
		["修墙", "砖厂生产砖块，\n修补附近的墙和门。", [[KILN, -26, 81, 22], [WALL, 40, 61, 0]]],
	],
	"领土": [
		["划定领土", "基地和分基地附近\n是你的领土。", [["claim"], [BEACON, 0, 103, 9]]],
		["建设", "有些设备只能在领土内建。\n领土内不会生成暗影。", [["claim"], [KILN, 0, 82, 9]]],
		["扩张", "用分基地扩张领土，\n也可以设立飞地。", [["outpost"], [BEACON, -40, 100, 9], [POST, 39, 72, 9]]],
	],
	"生态": [
		["平原与森林", "平原地势开阔。\n森林适合树木生长。", [[OAK, -35, 68, 0], [PINE, 25, 105, 0]]],
		["雪地", "雪地有很多蓝水晶。", [[SNOW_PINE, -24, 106, 1], [CRYSTAL, 30, 60, 0]]],
		["沙漠", "沙漠铜矿富集。", [[SAND_ROCK, 20, 53, 37], [ORE, -24, 55, 0]]],
	],
}


@onready var back_button: Button = $Center/Card/Content/Header/BackBtn
@onready var _tabs: HBoxContainer = $Center/Card/Content/Tabs
@onready var _steps: HBoxContainer = $Center/Card/Content/Steps

var _pictures: Array[Control] = []
var _titles: Array[Label] = []
var _captions: Array[Label] = []
var _page: Array = []


func _ready() -> void:
	$Center/Card/Content/Header/Mark.texture = get_theme_icon(&"beacon", &"CityWallSkin")
	var group := ButtonGroup.new()
	for topic: String in PAGES:
		var tab := Button.new()
		tab.text = topic
		tab.toggle_mode = true
		tab.button_group = group
		tab.custom_minimum_size.y = 25
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 12)
		var selected := get_theme_stylebox(&"workshop_selected", &"CityWallSkin")
		tab.add_theme_stylebox_override("pressed", selected)
		tab.add_theme_stylebox_override("hover_pressed", selected)
		tab.pressed.connect(_select_page.bind(topic))
		_tabs.add_child(tab)

	# 同一套标题、插图和说明反复使用，翻页时无需销毁控件或重新连接信号。
	for i in range(3):
		if i > 0:
			var divider := ColorRect.new()
			divider.custom_minimum_size.x = 1
			divider.color = get_theme_color(&"divider", &"CityWallSkin")
			_steps.add_child(divider)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 5)
		_steps.add_child(column)
		var art := Control.new()
		art.custom_minimum_size = Vector2(148, 116)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.draw.connect(_draw_picture.bind(art, i))
		column.add_child(art)
		_pictures.append(art)
		_titles.append(_add_label(column, &"TimberAccent", 13))
		_captions.append(_add_label(column, &"TimberTitle", 11))


func _add_label(column: VBoxContainer, style: StringName, font_size: int) -> Label:
	var label := Label.new()
	label.theme_type_variation = style
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	column.add_child(label)
	return label


func open() -> void:
	var first := _tabs.get_child(0) as Button
	first.button_pressed = true
	_select_page(first.text)
	show()
	first.grab_focus()


func _select_page(topic: String) -> void:
	_page = PAGES[topic]
	for i in range(_pictures.size()):
		_titles[i].text = _page[i][0]
		_captions[i].text = _page[i][1]
		_pictures[i].queue_redraw()


## 在对应 Control 的 draw 信号中绘制，保持像素对齐。每页只在切换或尺寸变化时重绘。
func _draw_picture(art: Control, index: int) -> void:
	if _page.is_empty():
		return
	var origin := Vector2(floorf(art.size.x * 0.5), art.size.y - 2.0)
	for layer: Array in _page[index][2]:
		if layer[0] is String:
			_draw_link(art, origin, layer[0])
			continue
		var texture: Texture2D = layer[0]
		var height := float(layer[2])
		var width := roundf(height * texture.get_width() / texture.get_height())
		var pos := origin + Vector2(float(layer[1]) - floorf(width * 0.5), -height - float(layer[3]))
		art.draw_texture_rect(texture, Rect2(pos, Vector2(width, height)), false)


## 示意线沿用世界中的颜色区分电弧、供电白线与物流出口。静止白点标示在途货物。
func _draw_link(art: Control, origin: Vector2, kind: String) -> void:
	var ink := get_theme_color(&"ink", &"CityWallSkin")
	match kind:
		"arc":
			var arc := PackedVector2Array([origin + Vector2(-32, -67), origin + Vector2(-4, -89),
				origin + Vector2(0, -80), origin + Vector2(32, -105)])
			art.draw_polyline(arc, get_theme_color(&"water", &"CityWallSkin"), 2.0)
		"wire":
			art.draw_line(origin + Vector2(-37, -9), origin + Vector2(32, -9), Color.WHITE, 2.0)
		"junction":
			var hub := origin + Vector2(0, -23)
			art.draw_line(hub, hub + Vector2(-49, 0), ink, 4.0)
			art.draw_line(hub, hub + Vector2(0, -58), ink, 4.0)
			art.draw_line(hub, hub + Vector2(49, 0), Color("f34b39"), 4.0)
		"claim", "outpost":
			# 用淡色轮廓画出基地保护范围。飞地在图示中与主基地隔开，留出未覆盖的间隙。
			var border := get_theme_color(&"water", &"CityWallSkin")
			if kind == "claim":
				art.draw_rect(Rect2(origin + Vector2(-61, -35), Vector2(122, 35)), border, false, 1.0)
			else:
				art.draw_rect(Rect2(origin + Vector2(-69, -33), Vector2(58, 33)), border, false, 1.0)
				art.draw_rect(Rect2(origin + Vector2(10, -33), Vector2(58, 33)), border, false, 1.0)
		"cargo":
			art.draw_line(origin + Vector2(-42, -23), origin + Vector2(37, -23), Color("f34b39"), 4.0)
			for x in [-14, 0, 14]:
				art.draw_rect(Rect2(origin + Vector2(x - 2, -25), Vector2(4, 4)), Color.WHITE)
