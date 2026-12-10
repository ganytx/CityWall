extends Node2D
## 区块世界主控制器：通过组合协调投影、视觉渲染、流送、掉落物、挖掘交互与原点基地。
## 存档、内存数据和近场场景节点各自独立管理生命周期，不再继承 ForestPreview。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const WorldVisuals = preload("res://scenes/chunk_world/world_visuals.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const MiningSystem = preload("res://scenes/chunk_world/mining_system.gd")
const BuildSystem = preload("res://scenes/chunk_world/build_system.gd")
const PowerSystem = preload("res://scenes/chunk_world/power_system.gd")
const LogisticsSystem = preload("res://scenes/chunk_world/logistics_system.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const ChunkSave = preload("res://scenes/chunk_world/chunk_save.gd")
const PlayerController = preload("res://scenes/player/player_controller.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const ItemRegistry = preload("res://scenes/items/item_registry.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")
const Hotbar = preload("res://scenes/hotbar/hotbar.gd")
const SpawnBase = preload("res://scenes/chunk_world/spawn_base.gd")
const BaseCraftPanel = preload("res://scenes/chunk_world/base_craft_panel.gd")
const WOOD = preload("res://assets/items/wood.tres")
const PICKAXE = preload("res://assets/items/pickaxe.tres")
const CHUNK_GROUND = preload("res://scenes/chunk_world/chunk_ground.gdshader")
const PLANE_GEOMETRY = preload("res://scenes/chunk_world/chunk_plane_geometry.gdshader")
const DIRT = preload("res://assets/world/forest/ground_dirt.png")
const MOSS = preload("res://assets/world/forest/ground_moss.png")

const DATA_RADIUS: int = 11
const DATA_SIDE: int = DATA_RADIUS * 2 + 1
const DATA_COUNT: int = DATA_SIDE * DATA_SIDE
## 出生区块和一圈邻块就绪后开放移动，内存窗口继续补齐。
const SPAWN_READY_RADIUS: int = 1
const VIEW_MARGIN_PX: float = 192.0
## 前景树冠放大后会伸出原贴图范围，保留绘制和预载余量，避免在视野边缘被裁掉。
const PERSPECTIVE_ART_MARGIN: float = 128.0
const VIEW_FOLLOW_MARGIN: float = 64.0
## 出生保护区内的空格，角色向右两格即可进入。
const DROP_TEST_CELL := Generator.SPAWN_CELL + Vector2i(2, 0)
const BASE_STORAGE_SLOTS: int = 30
const LOGISTICS_SAVE_DEBOUNCE: float = 0.5

## 0 表示首次启动抽正整数种子并记为默认世界；填写非零种子可直接打开对应存档。
@export var world_seed: int = 0
@export_range(0.0, 1.0, 0.05) var tree_density: float = 0.68
@export_range(0.0, 1.0, 0.05) var grass_density: float = 0.62
@export var show_grid: bool = false

@export_group("Vegetation")
## 相对于原贴图的基础尺寸倍率。只缩放树立绘与投影，碰撞体跟随原有占格。
@export_range(1.0, 6.0, 0.25) var tree_visual_scale: float = 1.5
## 树根从占地中心向屏幕下方移动的距离，以一个逻辑格为单位。
@export_range(0.0, 0.45, 0.01) var tree_root_lowering: float = 0.25

@export_group("Depth")
## F4 在同种子、同逻辑位置切换景深与基础显示。
@export var depth_enabled: bool = true
@export_range(0.5, 1.0, 0.03125) var ground_y_scale: float = 0.6875
@export_range(0.0, 0.5, 0.01) var haze_strength: float = 0.28
@export var haze_color := Color(0.38, 0.48, 0.52, 1.0)
@export_range(0.0, 0.3, 0.01) var near_shade: float = 0.10
@export_range(0.0, 0.4, 0.01) var form_shading: float = 0.18
@export_range(0.0, 0.4, 0.01) var woodland_shade: float = 0.18

@export_group("Shadows")
@export_range(0.1, 1.2, 0.05) var shadow_length: float = 0.65
@export_range(-1.0, 1.0, 0.05) var shadow_slant: float = 0.55
@export_range(0.0, 0.7, 0.01) var shadow_opacity: float = 0.38
@export var shadow_color := Color(0.10, 0.16, 0.24, 1.0)
@export_range(0.0, 0.6, 0.01) var contact_shadow_opacity: float = 0.30

@export_group("Streaming")
@export_range(1, 16) var data_chunks_per_frame: int = 4
@export_range(1, 8) var view_chunks_per_frame: int = 2
## 读盘或生成按整区块分批，达到时间预算后把其余区块留给下一帧。
@export_range(500, 12000, 500) var data_budget_usec: int = 2500
@export_range(1, 5) var minimum_view_radius: int = 2
@export_range(1, 32) var rebase_distance_chunks: int = 8

@export_group("Perspective")
## 游戏内 F2 只切换近大远小，F4 仍控制整套景深效果。
@export var perspective_enabled: bool = true
## 控制越靠画面下方越大的程度。默认在视野上、下缘的横向倍率约为 0.77 和 1.23。
@export_range(0.0, 0.65, 0.01) var perspective_strength: float = 0.46

@export_group("Base")
## 光柱连同横向晕光的宽度。随镜头所在排的透视倍率缩放，高度随视口延伸至上沿。
@export_range(8.0, 64.0, 1.0) var base_beam_width: float = 28.0

@export_group("Drop Test")
@export var drop_test_enabled: bool = true
@export_range(0.05, 5.0, 0.05) var drop_test_interval: float = 1.0
## 增加单次件数可快速检验 99 件拆堆、满栏和部分拾取。
@export_range(1, 999, 1) var drop_test_amount: int = 1

@export_group("Interaction")
## 玩家脚底到目标格中心的欧氏距离，单位为尚未投影的世界格。
@export_range(1.0, 20.0, 0.5) var interaction_range_cells: float = 8.0
@export_range(1, 99, 1) var pickaxe_damage: int = 5
@export_range(1, 999, 1) var grass_health: int = 5
@export_range(1, 999, 1) var small_tree_health: int = 20
@export_range(1, 999, 1) var large_tree_health: int = 50
@export_range(1, 999, 1) var small_rock_health: int = 15
@export_range(1, 999, 1) var large_rock_health: int = 40
@export_range(1, 999, 1) var stone_wall_health: int = 25
@export_range(1, 999, 1) var floor_health: int = 10
@export_range(1, 999, 1) var extractor_health: int = 20
@export_range(1, 999, 1) var generator_health: int = 30
@export_range(1, 999, 1) var tesla_coil_health: int = 20
@export_range(1, 999, 1) var transporter_health: int = 15
@export_range(1, 999, 1) var relay_health: int = 20
@export_range(1, 999, 1) var copper_mine_health: int = 20
@export_range(0, 99, 1) var small_tree_wood: int = 5
@export_range(0, 99, 1) var large_tree_wood: int = 15
@export_range(0, 99, 1) var small_rock_stone: int = 3
@export_range(0, 99, 1) var large_rock_stone: int = 10
## 每次命中重置等待时间。等待结束后按每秒血量线性回复。
@export_range(0.0, 30.0, 0.5) var tree_regeneration_delay: float = 3.0
@export_range(0.0, 10.0, 0.1) var tree_regeneration_rate: float = 1.0

@export_group("Power")
## 发电机、特斯拉装置与开采器之间的无线电力连接半径（单位：逻辑世界格）。
@export_range(1.0, 24.0, 0.5) var power_range_cells: float = 8.0
## 每台发电机最多同时驱动的耗电装置（开采器）数量；特斯拉中继不占名额。
@export_range(1, 32, 1) var generator_capacity: int = 5
## 通电初级开采器每产出 1 个铜矿所需时间（秒）。
@export_range(0.5, 30.0, 0.5) var extractor_interval: float = 6.0

@export_group("Logistics")
## 运输装置与中继站正交（横平竖直）最大连接格距。
@export_range(1, 16, 1) var logistics_range_cells: int = 5
## 单个物品运输装置存储上限（包含待运出与正朝它飞来的在途物品）。
@export_range(1, 99, 1) var transporter_capacity: int = 10
## 单个物流中继站存储上限（包含待运出与正朝它飞来的在途物品）。
@export_range(1, 99, 1) var relay_capacity: int = 20
## 基地自动吸取掉落物及直接投递判定（0跳）半径，单位：逻辑世界格。
@export_range(1, 8, 1) var base_absorb_radius: int = 3
## 物品沿黑线运输的移动速度（逻辑格/秒）。
@export_range(0.5, 16.0, 0.25) var logistics_travel_speed: float = 2.5
## 单个节点连续向下一跳发送物品的时间间隔（秒）。
@export_range(0.08, 3.0, 0.05) var logistics_send_interval: float = 0.35
## 单个节点从周围 3×3 吸取地面掉落物的时间间隔（秒）。
@export_range(0.08, 3.0, 0.05) var logistics_pickup_interval: float = 0.25

@onready var chunk_ground: Node2D = $ChunkGround
@onready var shadows: Node2D = $Shadows
@onready var contacts: Node2D = $ContactShadows
@onready var streaming_edges: CollisionShape2D = $StreamingBoundary/Edges
@onready var objects: Node2D = $YSorted
@onready var player: PlayerController = $YSorted/Player
@onready var player_sprite: AnimatedSprite2D = $YSorted/Player/AnimatedSprite2D
@onready var beam_anchor: Node2D = $YSorted/BeamAnchor
@onready var base_beam: ColorRect = $YSorted/BeamAnchor/BaseBeam
@onready var world_camera: Camera2D = $WorldCamera
@onready var logistics_lines: Node2D = $LogisticsLines
@onready var power_arcs: Node2D = $PowerArcs
@onready var grid_overlay: Node2D = $GridOverlay
@onready var hotbar: Hotbar = $HUD/Hotbar
@onready var interaction_cursor: Line2D = $HUD/InteractionCursor
@onready var seed_label: Label = $HUD/SeedLabel
@onready var craft_panel: BaseCraftPanel = $HUD/BaseCraftPanel
@onready var new_world_button: Button = $HUD/NewWorldButton
@onready var new_world_dialog: CenterContainer = $HUD/NewWorldDialog
@onready var new_world_confirm: Button = $HUD/NewWorldDialog/Card/Content/Actions/Confirm
@onready var new_world_cancel: Button = $HUD/NewWorldDialog/Card/Content/Actions/Cancel

## 手动点击「新世界」后跨 reload_current_scene() 传递新种子；即使 Inspector 填了固定种子也能生效。
static var _pending_new_world_seed: int = 0

class ChunkView:
	var terrain: ColorRect
	# 左上格是自然物件的稳定键。大树四个根格通过生成数据解析到同一键。
	var props: Dictionary[Vector2i, WorldVisuals.PropView] = {}
	# 单独保存实体碰撞物件，供接触阴影快速绘制与 O(1) 区块卸载。
	var solid_props: Array[WorldVisuals.PropView] = []


var seed_value: int = 0
var camera: Camera2D

var _projection := WorldProjection.new()
var _visuals := WorldVisuals.new()
var _drop_system := DropSystem.new()
var _mining_system := MiningSystem.new()
var _build_system := BuildSystem.new()
var _power_system := PowerSystem.new()
var _logistics_system := LogisticsSystem.new()
var _base_inventory := Inventory.new(BASE_STORAGE_SLOTS)
var _generator: Generator
var _save := ChunkSave.new()
var _player_save_ready: bool = false
var _logistics_save_timer: float = -1.0
var _saved_loads: int = 0
var _new_chunks: int = 0
var _retrofitted_chunks: int = 0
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
var _depth_toggle_queued: bool = false
var _boundary_dirty: bool = true
var _boundary_shape := ConcavePolygonShape2D.new()
var _perspective_cull_padding := Vector2.ZERO
var _tree_extent := Vector2.ZERO
var _drop_test_elapsed: float = 0.0
var _collected_total: int = 0
var _spawn_base: SpawnBase
var _player_shadow: AnimatedSprite2D
var _player_shadow_material: ShaderMaterial
var _player_contact_polygon := PackedVector2Array()


func _ready() -> void:
	player.set_physics_process(false)
	# 玩家先在物理帧移动，世界相机随后取得脚底位置。相机的历史位置由本场景管理。
	process_physics_priority = player.process_physics_priority + 1
	var player_camera: Camera2D = $YSorted/Player/Camera2D
	_camera_framing = player_camera.position + player_camera.offset
	world_camera.zoom = player_camera.zoom
	player_camera.enabled = false
	camera = world_camera

	_sync_module_configs()
	_setup_view_layers()
	_setup_perspective_geometry()
	_tree_extent = _visuals.tree_art_extent()
	_drop_system.configure(
		objects,
		_visuals,
		_projection,
		_is_cell_active,
		_local_origin_pixels,
		_perspective_rate,
		_get_cull_padding
	)
	_power_system.configure(
		power_arcs,
		_projection,
		_drop_system,
		_local_ground,
		_build_system.is_cell_blocked
	)
	_logistics_system.configure(
		logistics_lines,
		_projection,
		_drop_system,
		_base_inventory,
		hotbar.inventory,
		_local_ground,
		_build_system.is_cell_blocked,
		_player_ground_pos
	)
	_logistics_system.state_changed.connect(_on_logistics_topology_changed)
	_build_system.configure(
		objects,
		shadows,
		contacts,
		player,
		hotbar.inventory,
		_projection,
		_visuals,
		_drop_system,
		_power_system,
		_logistics_system,
		_save,
		{
			"local_ground": _local_ground,
			"cull_padding": _get_cull_padding,
			"perspective_rate": _perspective_rate,
			"get_data_chunk": _get_data_chunk,
			"cached_or_saved_chunk": _cached_or_saved_chunk,
			"is_chunk_active": _is_chunk_active,
			"remove_active_prop": _remove_active_prop_at,
		}
	)
	_mining_system.configure(
		objects,
		interaction_cursor,
		player,
		hotbar,
		craft_panel,
		_projection,
		_visuals,
		_drop_system,
		_build_system,
		_power_system,
		_logistics_system,
		_perspective_rate(),
		{
			"is_ready": _is_interaction_ready,
			"is_ui_blocking": _is_ui_blocking,
			"is_cell_active": _is_cell_active,
			"local_ground": _local_ground,
			"world_cell_at_view": world_cell_at_view,
			"world_cell_at_screen": world_cell_at_screen,
			"active_prop_at": _active_prop_at,
			"active_chunk_prop": _active_chunk_prop,
			"commit_removal": _commit_natural_removal,
			"cull_padding": _get_cull_padding,
			"canvas_transform": get_canvas_transform,
			"viewport": get_viewport,
		}
	)

	craft_panel.configure(hotbar.inventory, _base_inventory, _can_reach_base)
	new_world_button.pressed.connect(_on_new_world_pressed)
	new_world_confirm.pressed.connect(_on_new_world_confirmed)
	new_world_cancel.pressed.connect(new_world_dialog.hide)
	logistics_lines.draw.connect(_draw_logistics_lines)
	power_arcs.draw.connect(_draw_power_arcs)
	get_viewport().size_changed.connect(_on_viewport_size_changed)

	player.position = view_at_world_cell(Generator.SPAWN_CELL)
	_apply_depth_mode()
	camera.enabled = true
	camera.make_current()
	_update_camera()
	var requested_seed := world_seed
	if _pending_new_world_seed > 0:
		requested_seed = _pending_new_world_seed
		_pending_new_world_seed = 0
	_choose_seed(requested_seed)
	if _save.open_world(requested_seed, seed_value, tree_density, grass_density) != OK:
		_stop_for_storage_error()
		return
	seed_value = _save.seed_value
	if not _load_or_init_player_state():
		return
	if not _load_logistics_state():
		return
	hotbar.inventory.changed.connect(_on_player_state_changed)
	_base_inventory.changed.connect(_on_player_state_changed)
	hotbar.selection_changed.connect(_on_hotbar_selection_changed)
	_generator = Generator.new(seed_value, _save.tree_density, _save.grass_density)
	_build_system.set_generator(_generator)
	_player_chunk = Generator.cell_to_chunk(world_cell_at_view(player.position))
	_refresh_data_window()
	_refresh_view_window()
	_update_hud()


func _sync_module_configs() -> void:
	_visuals.depth_enabled = depth_enabled
	_visuals.haze_strength = haze_strength
	_visuals.haze_color = haze_color
	_visuals.near_shade = near_shade
	_visuals.form_shading = form_shading
	_visuals.shadow_length = shadow_length
	_visuals.shadow_slant = shadow_slant
	_visuals.shadow_opacity = shadow_opacity
	_visuals.shadow_color = shadow_color
	_visuals.contact_shadow_opacity = contact_shadow_opacity
	_visuals.tree_visual_scale = tree_visual_scale
	_visuals.tree_root_lowering = tree_root_lowering

	_mining_system.interaction_range_cells = interaction_range_cells
	_mining_system.pickaxe_damage = pickaxe_damage
	_mining_system.grass_health = grass_health
	_mining_system.small_tree_health = small_tree_health
	_mining_system.large_tree_health = large_tree_health
	_mining_system.small_rock_health = small_rock_health
	_mining_system.large_rock_health = large_rock_health
	_mining_system.stone_wall_health = stone_wall_health
	_mining_system.floor_health = floor_health
	_mining_system.extractor_health = extractor_health
	_mining_system.generator_health = generator_health
	_mining_system.tesla_coil_health = tesla_coil_health
	_mining_system.transporter_health = transporter_health
	_mining_system.relay_health = relay_health
	_mining_system.copper_mine_health = copper_mine_health
	_mining_system.small_tree_wood = small_tree_wood
	_mining_system.large_tree_wood = large_tree_wood
	_mining_system.small_rock_stone = small_rock_stone
	_mining_system.large_rock_stone = large_rock_stone
	_mining_system.tree_regeneration_delay = tree_regeneration_delay
	_mining_system.tree_regeneration_rate = tree_regeneration_rate

	_power_system.power_range_cells = power_range_cells
	_power_system.generator_capacity = generator_capacity
	_power_system.extractor_interval = extractor_interval

	_logistics_system.logistics_range_cells = logistics_range_cells
	_logistics_system.transporter_capacity = transporter_capacity
	_logistics_system.relay_capacity = relay_capacity
	_logistics_system.base_absorb_radius = base_absorb_radius
	_logistics_system.logistics_travel_speed = logistics_travel_speed
	_logistics_system.logistics_send_interval = logistics_send_interval
	_logistics_system.logistics_pickup_interval = logistics_pickup_interval

	_projection.perspective_strength = _perspective_rate()


func _choose_seed(requested_seed: int = 0) -> void:
	seed_value = requested_seed
	if seed_value == 0:
		seed_value = _draw_random_seed()


func _draw_random_seed(exclude_seed: int = 0) -> int:
	var random_seed := RandomNumberGenerator.new()
	random_seed.randomize()
	var candidate := random_seed.randi_range(1, 2147483647)
	while candidate == exclude_seed:
		candidate = random_seed.randi_range(1, 2147483647)
	return candidate


func _setup_view_layers() -> void:
	_build_player_effects()
	var contact_material := _visuals.make_shadow_material(1.0, _perspective_rate())
	contact_material.set_shader_parameter("height_fade", false)
	contact_material.set_shader_parameter("shadow_opacity", 1.0)
	contacts.material = contact_material
	contacts.draw.connect(_draw_contacts)
	grid_overlay.draw.connect(_draw_grid)
	grid_overlay.visible = show_grid


func _build_player_effects() -> void:
	var rate := _perspective_rate()
	var player_material := ShaderMaterial.new()
	player_material.shader = WorldVisuals.SPRITE_SHADER
	# 动画使用独立材质以匹配脚底偏移，和静态物件共用根部统一缩放规则。
	player_material.set_shader_parameter("root_offset_y", -player_sprite.position.y)
	player_material.set_shader_parameter("form_shading", 0.0)
	player_sprite.material = player_material
	_visuals.register_depth_material(player_material, rate)

	var held_material := ShaderMaterial.new()
	held_material.shader = WorldVisuals.SPRITE_SHADER
	held_material.set_shader_parameter("form_shading", 0.0)
	player.held_visual.material = held_material
	_visuals.register_depth_material(held_material, rate)

	_player_shadow = AnimatedSprite2D.new()
	_player_shadow.name = "ProjectedShadow"
	_player_shadow.sprite_frames = player_sprite.sprite_frames
	_player_shadow.centered = player_sprite.centered
	_player_shadow.offset = player_sprite.offset
	_player_shadow.z_as_relative = false
	_player_shadow.z_index = -2
	var frame_texture := player_sprite.sprite_frames.get_frame_texture(player_sprite.animation, 0)
	var root_local_y := -player_sprite.position.y
	var sprite_top := player_sprite.offset.y
	if player_sprite.centered:
		sprite_top -= frame_texture.get_height() * 0.5
	_player_shadow_material = _visuals.make_shadow_material(root_local_y - sprite_top, rate)
	_player_shadow_material.set_shader_parameter("root_local_y", root_local_y)
	_player_shadow.material = _player_shadow_material
	player.add_child(_player_shadow)
	var contact := player.get_node("Shadow") as Polygon2D
	_player_contact_polygon = contact.polygon
	contact.z_as_relative = false
	contact.z_index = -1
	_sync_player_shadow()


func _setup_perspective_geometry() -> void:
	# 真正的撞击在原坐标计算。仅把绘制出来的格线、边界和脚底接触阴影投影到地面。
	var plane_material := ShaderMaterial.new()
	plane_material.shader = PLANE_GEOMETRY
	grid_overlay.material = plane_material
	(player.get_node("Shadow") as Polygon2D).material = plane_material
	_visuals.register_depth_material(plane_material, _perspective_rate())


func _perspective_rate() -> float:
	return clampf(perspective_strength, 0.0, 0.65) if depth_enabled and perspective_enabled else 0.0


func _get_cull_padding() -> Vector2:
	return _perspective_cull_padding


func _is_interaction_ready() -> bool:
	return _movement_ready and _storage_error.is_empty()


func _is_ui_blocking(screen_position: Vector2) -> bool:
	if craft_panel.visible or new_world_dialog.visible:
		return true
	if hotbar.covers_screen_point(screen_position):
		return true
	if not new_world_button.is_visible_in_tree():
		return false
	var button_local := new_world_button.get_global_transform_with_canvas().affine_inverse() * screen_position
	return Rect2(Vector2.ZERO, new_world_button.size).has_point(button_local)


func _on_new_world_pressed() -> void:
	new_world_button.release_focus()
	_mining_system.cancel_input()
	craft_panel.hide()
	new_world_dialog.show()


func _on_new_world_confirmed() -> void:
	var new_seed := _draw_random_seed(seed_value)
	# 更新默认世界指向为新种子，保留旧种子目录不被删除；随后重载场景从零构建新世界。
	if _save.save_default_seed(new_seed) != OK:
		new_world_dialog.hide()
		_stop_for_storage_error()
		return
	_pending_new_world_seed = new_seed
	get_tree().reload_current_scene()
func _is_cell_active(cell: Vector2i) -> bool:
	return _active.has(Generator.cell_to_chunk(cell))


func _is_chunk_active(coordinate: Vector2i) -> bool:
	return _active.has(coordinate)


func _get_data_chunk(coordinate: Vector2i) -> Generator.Chunk:
	return _data.get(coordinate) as Generator.Chunk


func _remove_active_prop_at(coordinate: Vector2i, cell: Vector2i) -> void:
	var chunk_view: ChunkView = _active.get(coordinate)
	if chunk_view == null:
		return
	var prop: WorldVisuals.PropView = chunk_view.props.get(cell)
	if prop == null:
		return
	chunk_view.props.erase(cell)
	if prop.collider != null:
		chunk_view.solid_props.erase(prop)
	_visuals.remove_prop(prop, objects, shadows)
	_build_system.on_nature_removed(prop.placement.cells)
	contacts.queue_redraw()
	if grid_overlay.visible:
		grid_overlay.queue_redraw()


func _load_or_init_player_state() -> bool:
	var player_state := _save.read_player_state()
	if _save.last_code != OK:
		_stop_for_storage_error()
		return false
	if player_state.is_empty():
		# 新世界首次进入：发放初始镐子并写入首份 player.save（含空基地仓库）。
		hotbar.inventory.try_insert(PICKAXE, 1)
		if _save.write_player_state(hotbar.inventory.serialize(), hotbar.selected_index, _base_inventory.serialize()) != OK:
			_stop_for_storage_error()
			return false
	else:
		var saved_slots: Array = player_state["slots"]
		if not hotbar.inventory.deserialize(saved_slots, ItemRegistry.get_item):
			_save.last_code = ERR_FILE_CORRUPT
			_save.last_error = "玩家物品栏存档内容无效"
			_stop_for_storage_error()
			return false
		var saved_base_slots: Array = player_state["base_slots"]
		if not saved_base_slots.is_empty() and not _base_inventory.deserialize(saved_base_slots, ItemRegistry.get_item):
			_save.last_code = ERR_FILE_CORRUPT
			_save.last_error = "基地仓库存档内容无效"
			_stop_for_storage_error()
			return false
		hotbar.select_slot(player_state["selected_index"])
	_player_save_ready = true
	return true


func _load_logistics_state() -> bool:
	var logistics_state := _save.read_logistics_state()
	if _save.last_code != OK:
		_stop_for_storage_error()
		return false
	if not logistics_state.is_empty():
		if not _logistics_system.deserialize(logistics_state, ItemRegistry.get_item):
			_save.last_code = ERR_FILE_CORRUPT
			_save.last_error = "物流网络存档内容无效"
			_stop_for_storage_error()
			return false
	return true


func _on_player_state_changed() -> void:
	_save_player_state()


func _on_hotbar_selection_changed(_index: int) -> void:
	_save_player_state()


func _save_player_state() -> void:
	if not _player_save_ready or not _storage_error.is_empty():
		return
	if _save.write_player_state(hotbar.inventory.serialize(), hotbar.selected_index, _base_inventory.serialize()) != OK:
		_stop_for_storage_error()


func _on_logistics_topology_changed() -> void:
	_save_logistics_state()


func _save_logistics_state() -> void:
	if not _player_save_ready or not _storage_error.is_empty():
		return
	var payload := _logistics_system.serialize()
	_logistics_save_timer = -1.0
	if _save.write_logistics_state(payload["nodes"], payload["next_order_id"]) != OK:
		_stop_for_storage_error()


func _exit_tree() -> void:
	if _logistics_save_timer >= 0.0 or _logistics_system.pop_save_dirty():
		_save_logistics_state()


## 供工厂、仓库等建筑共用的占地校验（requires_floor 为 true 时要求占地内全部铺有地板）。
func can_place_building(footprint: Rect2i, requires_floor: bool) -> bool:
	return _build_system.can_place_building(footprint, requires_floor)


func _local_origin_pixels() -> Vector2:
	return Vector2(_origin_chunk * Generator.PIXELS)


func _player_ground_pos() -> Vector2:
	return _local_origin_pixels() + _projection.view_to_ground(player.position)


func _on_viewport_size_changed() -> void:
	_refresh_view_window()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_F2:
		perspective_enabled = not perspective_enabled
		var rate := _perspective_rate()
		_projection.perspective_strength = rate
		_visuals.set_perspective_rate(rate)
		_refresh_view_window()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F3:
		grid_overlay.visible = not grid_overlay.visible
		grid_overlay.queue_redraw()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F4:
		_depth_toggle_queued = not _depth_toggle_queued
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if new_world_dialog.visible:
			new_world_dialog.hide()
			get_viewport().set_input_as_handled()
			return
		if craft_panel.visible:
			craft_panel.hide()
			get_viewport().set_input_as_handled()
			return
	if not event is InputEventMouseButton or not event.pressed or craft_panel.visible or new_world_dialog.visible:
		return
	if not _movement_ready or _is_ui_blocking(event.position):
		return
	if event.button_index == MOUSE_BUTTON_RIGHT and _can_reach_base() and _mouse_hits_base(event.position):
		_mining_system.cancel_input()
		craft_panel.open_panel()
		get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		_mining_system.handle_left_pressed(event.position)
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	# 释放在 GUI 拦截之前处理，拖进物品栏松手也会结束连续挥动。
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_mining_system.handle_left_released()


## 把当前画面坐标转成绝对世界格。切换景深、迁移局部原点均不改变该格的编号。
func world_cell_at_view(view_position: Vector2) -> Vector2i:
	var ground_position := _projection.view_to_ground(view_position) / float(Generator.CELL_SIZE)
	var cell := Vector2i(floori(ground_position.x), floori(ground_position.y))
	return _origin_chunk * Generator.SIDE + cell


## 将绝对格的中心投影到当前局部画面坐标。用中心而非格边，便于角色站位和命中测试。
func view_at_world_cell(world_cell: Vector2i) -> Vector2:
	var center := _local_ground(world_cell) + Vector2.ONE * Generator.CELL_SIZE * 0.5
	return _projection.ground_to_view(center)


## 鼠标拾取入口：输入视口坐标，先撤销平滑相机的画布变换，再撤销绘制透视。
## 玩家脚底、树根和建造占格都仍使用原来的世界格坐标。
func world_cell_at_screen(screen_position: Vector2) -> Vector2i:
	var visual_position := get_canvas_transform().affine_inverse() * screen_position
	return world_cell_at_view(_projection.unproject_drawn(visual_position))


func _mouse_hits_base(screen_position: Vector2) -> bool:
	if Generator.BASE_FOOTPRINT.has_point(world_cell_at_screen(screen_position)):
		return true
	# 点击立绘时撤销相机、近大远小和信标的放大倍率，再检查本体的非透明像素。
	var sprite_position := _base_beacon_screen_transform().affine_inverse() * screen_position
	return _spawn_base.beacon.get_rect().has_point(sprite_position) and _spawn_base.beacon.is_pixel_opaque(sprite_position)


func _can_reach_base() -> bool:
	if _spawn_base == null or not _is_interaction_ready():
		return false
	return _mining_system.can_reach_local_ground(_local_ground(Generator.BASE_CENTER))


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
	if Generator.BASE_FOOTPRINT.has_point(world_cell):
		result["kind"] = &"spawn_base"
		result["solid"] = true
		result["footprint"] = Generator.BASE_FOOTPRINT
	elif world_cell in Generator.BASE_PILLAR_CELLS:
		result["kind"] = &"base_pillar"
		result["solid"] = true
		result["footprint"] = Rect2i(world_cell, Vector2i.ONE)
	elif occupant != null and not Generator.SPAWN_CLEAR.intersects(occupant.cells):
		var root := occupant.cells.position
		var owner := data
		if not Rect2i(data.origin, Vector2i.ONE * Generator.SIDE).has_point(root):
			owner = _cached_or_saved_chunk(Generator.cell_to_chunk(root))
			if owner == null and _save.last_code != OK:
				push_error(_save.last_error)
				return {}
		if owner == null or not owner.removed_nature.has(_local_index(root - owner.origin)):
			result["kind"] = WorldVisuals.kind_name(occupant.kind)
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


## 所有物品都通过这个入口进入地面状态，输入绝对格而不是当前投影位置。
func spawn_item_drop(cell: Vector2i, item: ItemDefinition, amount: int = 1) -> void:
	_drop_system.spawn_drop(cell, item, amount)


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
	_data_queue = _farthest_first(_data_window, _data)


func _refresh_view_window() -> void:
	# 用视口半宽高和留边计算近场范围，让镜头边缘之外的树冠和阴影也能提前准备。
	var chunk_extent := _projection.ground_to_view(Vector2.ONE * Generator.PIXELS)
	var half_view := get_viewport_rect().size / camera.zoom * 0.5
	var rate := _perspective_rate()
	# 透视会把远处更多的地面带进同一个视口。用最远一行的反投影范围估算需要预载的区块。
	var flat_half_view := half_view / (1.0 - rate * 0.5)
	var art_margin := PERSPECTIVE_ART_MARGIN if rate > 0.0 else 0.0
	# 放大的树可能根在屏外，树冠或影子却在视野内。提前激活根所在区块，避免镜头移动时树突然出现。
	var shadow_reach := Vector2(
		maxf(absf(shadow_slant), 0.58), maxf(shadow_length * _projection.y_scale, 0.30)) * _tree_extent.y
	var tree_reach := Vector2(_tree_extent.x * 0.5 + shadow_reach.x, maxf(_tree_extent.y, shadow_reach.y))
	var view_padding := (tree_reach + Vector2.ONE * VIEW_FOLLOW_MARGIN).max(Vector2.ONE * (VIEW_MARGIN_PX + art_margin))
	var need := (flat_half_view + view_padding) / chunk_extent
	var cull_padding := flat_half_view - half_view + Vector2.ONE * art_margin
	_refresh_perspective_bounds(cull_padding)
	var radius := Vector2i(
		clampi(ceili(need.x), minimum_view_radius, DATA_RADIUS),
		clampi(ceili(need.y), minimum_view_radius, DATA_RADIUS))
	var window := Rect2i(_player_chunk - radius, radius * 2 + Vector2i.ONE)
	if window == _view_window:
		return
	_view_window = window
	_update_contact_bounds()
	for coordinate in _active.keys():
		if not _view_window.has_point(coordinate):
			_remove_view(coordinate)
	_view_queue = _farthest_first(_view_window, _active)


func _farthest_first(window: Rect2i, existing: Dictionary) -> Array[Vector2i]:
	# 只收集缺失区块后再排序，避免在 23×23 窗口上反复排序已经存在的 500 多个区块。
	# 队列从尾部弹出，远处排在前、近处排在后，出生周围优先加载。
	var result: Array[Vector2i] = []
	for y in range(window.position.y, window.end.y):
		for x in range(window.position.x, window.end.x):
			var coordinate := Vector2i(x, y)
			if not existing.has(coordinate):
				result.append(coordinate)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _ring(a - _player_chunk) > _ring(b - _player_chunk))
	return result


func _ring(delta: Vector2i) -> int:
	return maxi(absi(delta.x), absi(delta.y))


func _process(delta: float) -> void:
	_update_camera()
	if not _storage_error.is_empty():
		_update_atmosphere()
		_update_hud()
		return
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
	_update_base_beam()
	if _movement_ready:
		_collected_total += _drop_system.collect_near(player.position, hotbar.inventory)
	_power_system.advance(delta)
	_logistics_system.advance(delta)
	if _logistics_system.pop_save_dirty() and _logistics_save_timer < 0.0:
		_logistics_save_timer = LOGISTICS_SAVE_DEBOUNCE
	if _logistics_save_timer >= 0.0:
		_logistics_save_timer -= delta
		if _logistics_save_timer <= 0.0:
			_save_logistics_state()
	_drop_system.advance(delta)
	_mining_system.advance(delta)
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
		if not data.rocks_initialized:
			# 旧地形、建设字段、已破坏记录以原档为准。补石结果写盘成功后才进入运行时。
			_generator.place_rocks(data)
			if _save.write_chunk(coordinate, data, data.cell_payloads) != OK:
				_stop_for_storage_error()
				return false
			_retrofitted_chunks += 1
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
	interaction_cursor.hide()
	beam_anchor.hide()
	base_beam.hide()
	craft_panel.hide()
	new_world_dialog.hide()
	_update_hud()


func _physics_process(delta: float) -> void:
	if _depth_toggle_queued:
		_depth_toggle_queued = false
		depth_enabled = not depth_enabled
		_visuals.depth_enabled = depth_enabled
		_projection.perspective_strength = _perspective_rate()
		_apply_depth_mode()
		_refresh_view_window()
	var coordinate := Generator.cell_to_chunk(world_cell_at_view(player.position))
	if coordinate != _player_chunk:
		_player_chunk = coordinate
		if _ring(coordinate - _origin_chunk) >= rebase_distance_chunks:
			_shift_origin(coordinate)
		_refresh_data_window()
		_refresh_view_window()
	# 物理帧里的景深切换、原点迁移和旧实例回收也会改变边界，须在下一次角色移动前更新。
	_update_streaming_boundary()
	if _movement_ready:
		_update_drop_test(delta)
		_collected_total += _drop_system.collect_near(player.position, hotbar.inventory)
	_camera_previous = _camera_current
	var weight := 1.0 - exp(-player.camera_follow_speed * delta)
	_camera_current = _camera_current.lerp(player.position + _camera_framing, weight)


func _shift_origin(coordinate: Vector2i) -> void:
	# 同时平移玩家、镜头两帧位置和场景物件。插值两端都平移后，玩家在屏幕上的相对位置连续。
	var shift := _projection.ground_to_view(Vector2(coordinate - _origin_chunk) * Generator.PIXELS)
	_origin_chunk = coordinate
	player.position -= shift
	player.reset_physics_interpolation()
	_camera_previous -= shift
	_camera_current -= shift
	_reposition_scene()


func _apply_depth_mode() -> void:
	var player_ground := _projection.view_to_ground(player.position)
	_projection.y_scale = clampf(ground_y_scale, 0.5, 1.0) if depth_enabled else 1.0
	player.configure_ground_projection(_projection.y_scale)
	player.position = _projection.ground_to_view(player_ground)
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	_reposition_scene()
	_apply_depth_materials()
	_camera_current = player.position + _camera_framing
	_camera_previous = _camera_current
	_update_camera()


func _apply_depth_materials() -> void:
	_visuals.apply_depth_materials(_perspective_rate())
	_player_shadow.visible = depth_enabled
	_player_shadow.transform = _visuals.shadow_transform(Vector2.ZERO, _projection.y_scale) * player_sprite.transform
	_player_shadow.reset_physics_interpolation()
	var contact := player.get_node("Shadow") as Polygon2D
	var projected_contact := PackedVector2Array()
	for point in _player_contact_polygon:
		projected_contact.append(_projection.ground_to_view(point))
	contact.polygon = projected_contact
	contacts.visible = depth_enabled
	contacts.queue_redraw()


func _update_camera() -> void:
	# 渲染帧在相邻物理帧之间插值。WorldCamera 自带插值已关闭，避免同一位置补两次。
	var fraction := Engine.get_physics_interpolation_fraction()
	camera.position = _camera_previous.lerp(_camera_current, fraction)
	camera.force_update_scroll()
	var height := get_viewport_rect().size.y / camera.zoom.y
	_projection.update_camera_view(camera.get_screen_center_position(), height)


func _update_atmosphere() -> void:
	_visuals.update_atmosphere(_projection.view_center, _projection.view_height)


func _sync_player_shadow() -> void:
	_player_shadow.animation = player_sprite.animation
	_player_shadow.frame = player_sprite.frame
	_player_shadow.flip_h = player_sprite.flip_h
	_player_shadow.flip_v = player_sprite.flip_v


func _reposition_scene() -> void:
	for coordinate in _active:
		_project_ground(_active[coordinate].terrain, coordinate * Generator.SIDE)
	for chunk_view: ChunkView in _active.values():
		for view: WorldVisuals.PropView in chunk_view.props.values():
			_visuals.project_prop(view, _local_ground(view.placement.cells.position), _projection)
			_set_prop_bounds(view)
	_drop_system.reposition_all()
	_build_system.reposition_all()
	_mining_system.reposition_all()
	_position_base()
	_update_contact_bounds()
	_boundary_dirty = true
	contacts.queue_redraw()
	logistics_lines.queue_redraw()
	power_arcs.queue_redraw()
	grid_overlay.queue_redraw()


func _project_ground(rect: ColorRect, origin: Vector2i) -> void:
	rect.position = _projection.ground_to_view(_local_ground(origin))
	rect.size = _projection.ground_to_view(Vector2.ONE * Generator.PIXELS)
	var terrain_material := rect.material as ShaderMaterial
	terrain_material.set_shader_parameter("chunk_display_size", rect.size)
	WorldProjection.set_visual_bounds(rect, Rect2(Vector2.ZERO, rect.size), _perspective_cull_padding)
	rect.reset_physics_interpolation()


func _refresh_perspective_bounds(padding: Vector2) -> void:
	if padding.is_equal_approx(_perspective_cull_padding):
		return
	_perspective_cull_padding = padding
	# Godot 的 CPU 裁剪看不到顶点着色器的位移。这些范围只是预留绘制裁剪余量。
	for view: ChunkView in _active.values():
		WorldProjection.set_visual_bounds(view.terrain, Rect2(Vector2.ZERO, view.terrain.size), padding)
		for prop: WorldVisuals.PropView in view.props.values():
			_set_prop_bounds(prop)
	_drop_system.refresh_bounds()
	_build_system.refresh_bounds()
	_mining_system.refresh_bounds()
	_set_base_visual_bounds()
	WorldProjection.set_visual_bounds(player_sprite, Rect2(-64.0, -64.0, 128.0, 128.0), padding)
	WorldProjection.set_visual_bounds(player.held_visual, Rect2(-64.0, -64.0, 128.0, 128.0), padding)
	WorldProjection.set_visual_bounds(_player_shadow, Rect2(-64.0, -64.0, 128.0, 128.0), padding)
	WorldProjection.set_visual_bounds(player.get_node("Shadow") as Polygon2D, Rect2(-16.0, -10.0, 32.0, 20.0), padding)
	_update_contact_bounds()


func _set_prop_bounds(prop: WorldVisuals.PropView) -> void:
	WorldProjection.set_visual_bounds(prop.sprite, prop.sprite.get_rect(), _perspective_cull_padding)
	if prop.shadow != null:
		WorldProjection.set_visual_bounds(prop.shadow, prop.shadow.get_rect(), _perspective_cull_padding)


func _update_contact_bounds() -> void:
	if not _view_window.has_area():
		return
	var start := _projection.ground_to_view(_local_ground(_view_window.position * Generator.SIDE))
	var extent := _projection.ground_to_view(Vector2(_view_window.size) * Generator.PIXELS)
	WorldProjection.set_visual_bounds(contacts, Rect2(start, extent), _perspective_cull_padding)


func _draw_contacts() -> void:
	var all_solids: Array[WorldVisuals.PropView] = []
	for chunk_view: ChunkView in _active.values():
		all_solids.append_array(chunk_view.solid_props)
	_visuals.draw_contacts(contacts, all_solids, _projection)
	_build_system.draw_structure_contacts(contacts)


func _draw_logistics_lines() -> void:
	_logistics_system.draw_logistics(logistics_lines)


func _draw_power_arcs() -> void:
	_power_system.draw_power_arcs(power_arcs)


func _add_view(coordinate: Vector2i, data: Generator.Chunk) -> void:
	var view := ChunkView.new()
	view.terrain = _create_ground(coordinate, data)
	var base_footprint := Generator.spawn_base_at(coordinate)
	if base_footprint.has_area():
		var make_sprite := func(texture: Texture2D) -> Sprite2D:
			return _visuals.upright_sprite(texture, _perspective_rate())
		_spawn_base = SpawnBase.new(base_footprint, Generator.BASE_PILLAR_CELLS, Generator.CELL_SIZE, make_sprite)
		objects.add_child(_spawn_base)
		_position_base()
	var own_area := Rect2i(data.origin, Vector2i.ONE * Generator.SIDE)
	for tree in data.trees:
		var root := tree.cells.position
		if own_area.has_point(root) and not data.removed_nature.has(_local_index(root - data.origin)):
			_add_prop(view, tree)
	for rock in data.rocks:
		if not data.removed_nature.has(_local_index(rock.cells.position - data.origin)):
			_add_prop(view, rock)
	for y in range(Generator.SIDE):
		for x in range(Generator.SIDE):
			var index := y * Generator.SIDE + x
			if data.grass[index] > 0 and not data.removed_nature.has(index):
				_add_prop(view, data.natural_at(Vector2i(x, y)))
	# 地面和碰撞都已放入场景，现在才发布该区块可用。
	_active[coordinate] = view
	_build_system.activate_chunk_structures(coordinate, data)
	for view_item: BuildSystem.StructureView in _build_system.get_chunk_structures(coordinate):
		_mining_system.sync_structure_wear_on_load(view_item)
	_drop_system.on_chunk_activated(coordinate, Generator.SIDE)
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
		# 基地核心和八根柱子横跨 (0,0) 周边的四个区块；归属区块 (0,0) 未加载前不得放行另外三块。
		if coordinate in Generator.BASE_CHUNKS and not _active.has(Generator.BASE_CHUNK):
			continue
		# 大树由占地左上角的区块创建，可能从北边、西边或西北角跨进来。
		# 这三处的场景都就绪时，本区块才有完整的实际碰撞。
		if (_active.has(coordinate + Vector2i.UP)
				and _active.has(coordinate + Vector2i.LEFT)
				and _active.has(coordinate - Vector2i.ONE)):
			walkable[coordinate] = true
	var segments := PackedVector2Array()
	for coordinate in walkable:
		var top_left := _projection.ground_to_view(_local_ground(coordinate * Generator.SIDE))
		var bottom_right := top_left + _projection.ground_to_view(Vector2.ONE * Generator.PIXELS)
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
	# 既有存档的植物可能压到新基地。只在展示和碰撞层让出保护区，原区块数据仍保留。
	if Generator.SPAWN_CLEAR.intersects(placement.cells):
		return
	var prop := _visuals.create_prop(placement, objects, shadows, _perspective_rate())
	view.props[placement.cells.position] = prop
	if prop.collider != null:
		view.solid_props.append(prop)
	_visuals.project_prop(prop, _local_ground(placement.cells.position), _projection)
	_set_prop_bounds(prop)
	_mining_system.sync_prop_wear_on_load(prop)


func _active_prop_at(cell: Vector2i) -> WorldVisuals.PropView:
	# 点击只访问已激活区块，不为鼠标悬停或连续攻击读取新档、生成地图。
	var coordinate := Generator.cell_to_chunk(cell)
	if not _active.has(coordinate) or not _data.has(coordinate):
		return null
	var chunk := _data[coordinate]
	var placement := chunk.natural_at(cell - chunk.origin)
	if placement == null:
		return null
	# 大树根部跨区块时，四格均从左上格所在区块取同一个物件。
	var root := placement.cells.position
	return _active_chunk_prop(root)


func _active_chunk_prop(root: Vector2i) -> WorldVisuals.PropView:
	var owner: ChunkView = _active.get(Generator.cell_to_chunk(root))
	return owner.props.get(root) if owner != null else null


func _commit_natural_removal(prop: WorldVisuals.PropView) -> bool:
	var root := prop.placement.cells.position
	var coordinate := Generator.cell_to_chunk(root)
	var chunk := _data[coordinate]
	var index := _local_index(root - chunk.origin)
	# 先将破坏记录写进唯一的根部区块，再删画面、碰撞和影子。写盘失败就回滚内存标记。
	chunk.removed_nature[index] = true
	if _save.write_chunk(coordinate, chunk, chunk.cell_payloads) != OK:
		chunk.removed_nature.erase(index)
		push_error(_save.last_error)
		return false
	var chunk_view := _active[coordinate]
	chunk_view.props.erase(root)
	if prop.collider != null:
		chunk_view.solid_props.erase(prop)
	_visuals.remove_prop(prop, objects, shadows)
	_build_system.on_nature_removed(prop.placement.cells)
	contacts.queue_redraw()
	if grid_overlay.visible:
		grid_overlay.queue_redraw()
	return true


func _update_drop_test(delta: float) -> void:
	if not drop_test_enabled:
		return
	var interval := maxf(0.05, drop_test_interval)
	_drop_test_elapsed += delta
	var ticks := floori(_drop_test_elapsed / interval)
	if ticks > 0:
		_drop_test_elapsed -= ticks * interval
		_drop_system.spawn_drop(DROP_TEST_CELL, WOOD as ItemDefinition, ticks * drop_test_amount)


func _create_ground(coordinate: Vector2i, data: Generator.Chunk) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var terrain_material := ShaderMaterial.new()
	terrain_material.shader = CHUNK_GROUND
	terrain_material.set_shader_parameter("dirt_texture", DIRT)
	terrain_material.set_shader_parameter("moss_texture", MOSS)
	var image := Image.create_from_data(Generator.MASK_SIDE, Generator.MASK_SIDE, false, Image.FORMAT_R8, data.moss)
	terrain_material.set_shader_parameter("terrain_mask", ImageTexture.create_from_image(image))
	terrain_material.set_shader_parameter("chunk_pixels", float(Generator.PIXELS))
	terrain_material.set_shader_parameter("mask_inner_side", float(Generator.SIDE))
	var origin_x := int(data.origin.x) * Generator.CELL_SIZE
	var origin_y := int(data.origin.y) * Generator.CELL_SIZE
	# 贴图和林下明暗按绝对坐标对齐；只传入重复周期内的偏移，走远后也不会出现接缝漂移。
	terrain_material.set_shader_parameter("texture_phase", Vector2(
		posmod(origin_x, 2 * DIRT.get_width()), posmod(origin_y, 2 * DIRT.get_height())))
	terrain_material.set_shader_parameter("grain_phase", Vector2(posmod(origin_x, 1024), posmod(origin_y, 1024)))
	terrain_material.set_shader_parameter("canopy_phase", fposmod(origin_x * 0.031 + origin_y * 0.019, TAU))
	terrain_material.set_shader_parameter("woodland_shade", woodland_shade)
	_build_system.bind_chunk_ground(coordinate, data, terrain_material)
	_visuals.register_depth_material(terrain_material, _perspective_rate())
	rect.material = terrain_material
	chunk_ground.add_child(rect)
	_project_ground(rect, data.origin)
	return rect


func _remove_view(coordinate: Vector2i) -> void:
	var view := _active[coordinate]
	_active.erase(coordinate)
	if coordinate == Generator.BASE_CHUNK and _spawn_base != null:
		objects.remove_child(_spawn_base)
		_spawn_base.queue_free()
		_spawn_base = null
		beam_anchor.hide()
		base_beam.hide()
		craft_panel.hide()
	_build_system.deactivate_chunk(coordinate)
	_drop_system.on_chunk_deactivated(coordinate, Generator.SIDE)
	_boundary_dirty = true
	_visuals.unregister_depth_material(view.terrain.material as ShaderMaterial)
	chunk_ground.remove_child(view.terrain)
	view.terrain.queue_free()
	for prop in view.props.values():
		_visuals.remove_prop(prop, objects, shadows)
	contacts.queue_redraw()


func _position_base() -> void:
	if _spawn_base != null:
		var base_center := _projection.ground_to_view(_local_ground(Generator.BASE_CENTER))
		_spawn_base.position_in_view(base_center, _projection.y_scale)
		_set_base_visual_bounds()


## 重建直立精灵着色器使用的根部透视变换。光口跟随放大后的贴图，点击也使用同一个变换。
func _base_beacon_world_transform() -> Transform2D:
	var anchor := _spawn_base.position
	var weight := _projection.drawn_scale_at(anchor.y)
	var perspective := Transform2D(Vector2(weight, 0), Vector2(0, weight), _projection.project_drawn(anchor))
	return perspective * _spawn_base.beacon.transform


func _base_beacon_screen_transform() -> Transform2D:
	return get_canvas_transform() * _base_beacon_world_transform()


func _update_base_beam() -> void:
	if _spawn_base == null or not _spawn_base.beacon.is_visible_in_tree():
		beam_anchor.hide()
		base_beam.hide()
		return
	var sprite_rect := _spawn_base.beacon.get_rect()
	var world_transform := _base_beacon_world_transform()
	var screen_transform := get_canvas_transform() * world_transform
	var first := screen_transform * sprite_rect.position
	var last := screen_transform * sprite_rect.end
	var visible_body := Rect2(first, last - first).abs()
	var viewport_rect := get_viewport_rect()
	# 按信标本体判断出屏。即使一段假设的光线还会贯穿视口，本体离屏时也必须收掉。
	var emitter_screen := screen_transform * Vector2(sprite_rect.get_center().x, sprite_rect.position.y + 2.0)
	var show_beam := viewport_rect.intersects(visible_body) and emitter_screen.y > viewport_rect.position.y
	beam_anchor.visible = show_beam
	base_beam.visible = show_beam
	if not show_beam:
		return
	# 光柱挂在 YSorted/BeamAnchor 下，用信标根部坐标参与 2.5D 遮挡排序，矩形伸向当前视口顶边。
	var emitter_world := world_transform * Vector2(sprite_rect.get_center().x, sprite_rect.position.y + 2.0)
	var top_world := get_canvas_transform().affine_inverse() * Vector2(emitter_screen.x, viewport_rect.position.y)
	var world_scale := world_transform.x.length() / SpawnBase.SPIRE_VISUAL_SCALE
	var width := base_beam_width * world_scale
	beam_anchor.position = _spawn_base.position
	base_beam.position = Vector2(emitter_world.x - width * 0.5, top_world.y) - beam_anchor.position
	base_beam.size = Vector2(width, maxf(0.0, emitter_world.y - top_world.y))


func _set_base_visual_bounds() -> void:
	if _spawn_base == null:
		return
	for sprite in _spawn_base.visuals:
		WorldProjection.set_visual_bounds(sprite, sprite.get_rect(), _perspective_cull_padding)


func _update_hud() -> void:
	var perspective_label := "开" if _perspective_rate() > 0.0 else "关"
	var text := "种子 %d   ·   丛林   ·   F2 透视%s   ·   F3 区块   ·   F4 景深" % [seed_value, perspective_label]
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
		text += "\n读档 %d   新建 %d   补石 %d" % [_saved_loads, _new_chunks, _retrofitted_chunks]
		if interaction_cursor.visible:
			var target_cell := world_cell_at_screen(get_viewport().get_mouse_position())
			text += _mining_system.format_target_debug(target_cell)
		if drop_test_enabled:
			var on_ground := _drop_system.total_amount_near(DROP_TEST_CELL, 1)
			text += "\n测试格 %s   附近地上 %d   已捡 %d" % [DROP_TEST_CELL, on_ground, _collected_total]
	if seed_label.text != text:
		seed_label.text = text


func _draw_grid() -> void:
	var half_view := get_viewport_rect().size / camera.zoom * 0.5
	var center := camera.get_screen_center_position()
	# 远处的一行收得更窄，因此格线需要覆盖反投影之后更宽的上方范围。
	var far_left := _projection.unproject_drawn(center - half_view)
	var far_right := _projection.unproject_drawn(center + Vector2(half_view.x, -half_view.y))
	var near_edge := _projection.unproject_drawn(center + half_view)
	var first := world_cell_at_view(far_left)
	var last := world_cell_at_view(Vector2(far_right.x, near_edge.y)) + Vector2i.ONE
	var area := Rect2i(first, last - first)
	var top_left := _projection.ground_to_view(_local_ground(first))
	var bottom_right := _projection.ground_to_view(_local_ground(last))
	var grid_color := Color(0.87, 0.92, 0.75, 0.19)
	var chunk_color := Color(0.95, 0.79, 0.32, 0.78)
	for x in range(first.x, last.x + 1):
		var px := _local_ground(Vector2i(x, first.y)).x
		var border := posmod(x, Generator.SIDE) == 0
		grid_overlay.draw_line(Vector2(px, top_left.y), Vector2(px, bottom_right.y),
			chunk_color if border else grid_color, 2.0 if border else 1.0)
	for y in range(first.y, last.y + 1):
		var py := _projection.ground_to_view(_local_ground(Vector2i(first.x, y))).y
		var border := posmod(y, Generator.SIDE) == 0
		grid_overlay.draw_line(Vector2(top_left.x, py), Vector2(bottom_right.x, py),
			chunk_color if border else grid_color, 2.0 if border else 1.0)
	for chunk_view: ChunkView in _active.values():
		for view: WorldVisuals.PropView in chunk_view.props.values():
			if not area.intersects(view.placement.cells):
				continue
			var color := Color(1.0, 0.62, 0.32, 0.78) if view.placement.is_solid() else Color(0.38, 0.87, 0.46, 0.45)
			_draw_cell_rect(view.placement.cells, color)
	_build_system.draw_debug_overlay(grid_overlay, area)
	if _spawn_base != null:
		_draw_cell_rect(_logistics_system.get_base_absorb_rect(), Color(0.50, 0.92, 0.58, 0.45))
		_draw_cell_rect(Generator.BASE_FOOTPRINT, Color(0.41, 0.91, 0.88, 0.96))
		for pillar_cell in Generator.BASE_PILLAR_CELLS:
			_draw_cell_rect(Rect2i(pillar_cell, Vector2i.ONE), Color(0.41, 0.91, 0.88, 0.78))
	_draw_cell_rect(Rect2i(world_cell_at_view(player.position), Vector2i.ONE), Color(0.42, 0.80, 1.0, 0.85))
	if drop_test_enabled and area.has_point(DROP_TEST_CELL):
		_draw_cell_rect(Rect2i(DROP_TEST_CELL, Vector2i.ONE), Color(0.98, 0.82, 0.34, 0.9))
	if streaming_edges.shape != null:
		# 红线标记暂时挡住未就绪区域的物理边缘，便于用低加载预算复验。
		grid_overlay.draw_multiline(_boundary_shape.segments, Color(0.96, 0.33, 0.31, 0.85), 2.0)


func _draw_cell_rect(cells: Rect2i, color: Color) -> void:
	var rect := _projection.rect_to_view(Rect2(_local_ground(cells.position), Vector2(cells.size) * Generator.CELL_SIZE))
	grid_overlay.draw_rect(rect.grow(-1.0), color, false, 2.0)
