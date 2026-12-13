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
const TerritorySystem = preload("res://scenes/chunk_world/territory_system.gd")
const FarmingSystem = preload("res://scenes/chunk_world/farming_system.gd")
const FactorySystem = preload("res://scenes/chunk_world/factory_system.gd")
const WorldMapSystem = preload("res://scenes/chunk_world/world_map_system.gd")
const WorldMapUI = preload("res://scenes/chunk_world/world_map_ui.gd")
const ProductionStatsSystem = preload("res://scenes/chunk_world/production_stats_system.gd")
const DayNightSystem = preload("res://scenes/chunk_world/day_night_system.gd")
const WorldAudio = preload("res://scenes/audio/world_audio.gd")
const TimeHudBadge = preload("res://scenes/chunk_world/time_hud_badge.gd")
const EnemySystem = preload("res://scenes/chunk_world/enemy_system.gd")
const AlertBanner = preload("res://scenes/chunk_world/alert_banner.gd")
const AlertVignette = preload("res://scenes/chunk_world/alert_vignette.gd")
const SnowWeather = preload("res://scenes/chunk_world/snow_weather.gd")
const GameOverMenu = preload("res://scenes/chunk_world/game_over_menu.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const ChunkStreamWorker = preload("res://scenes/chunk_world/chunk_stream_worker.gd")
const ChunkSave = preload("res://scenes/chunk_world/chunk_save.gd")
const PlayerController = preload("res://scenes/player/player_controller.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const ItemRegistry = preload("res://scenes/items/item_registry.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")
const Hotbar = preload("res://scenes/hotbar/hotbar.gd")
const SpawnBase = preload("res://scenes/chunk_world/spawn_base.gd")
const Progression = preload("res://scenes/chunk_world/progression_system.gd")
const BaseCraftPanel = preload("res://scenes/chunk_world/base_craft_panel.gd")
const HoverTooltip = preload("res://scenes/chunk_world/hover_tooltip.gd")
const PauseMenu = preload("res://scenes/chunk_world/pause_menu.gd")
const MAIN_MENU_SCENE_PATH := "res://scenes/main_menu/main_menu.tscn"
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
## 近场所需范围以外，额外留一圈已创建的画面和碰撞，供玩家掉头时复用。
const VIEW_RETENTION_CHUNKS: int = 1
const VIEW_MARGIN_PX: float = 192.0
## 前景树冠放大后会伸出原贴图范围，保留绘制和预载余量，避免在视野边缘被裁掉。
const PERSPECTIVE_ART_MARGIN: float = 128.0
const VIEW_FOLLOW_MARGIN: float = 64.0
const BASE_STORAGE_SLOTS: int = 30
const LOGISTICS_SAVE_DEBOUNCE: float = 0.5
## 云影在世界平面上沿偏东南方向移动。向量长度接近 1，便于用逻辑像素/秒调参。
const CLOUD_DRIFT_DIRECTION := Vector2(0.94, 0.342)
## 旧云场的软边范围。覆盖比例以这个云场为基准，1.0 恢复原云影密度。
const BASE_CLOUD_DENSITY_RANGE := Vector2(0.46, 0.73)
const MAP_SAVE_DEBOUNCE: float = 6.0

## 0 表示首次启动抽正整数种子并记为默认世界；填写非零种子可直接打开对应存档。
@export var world_seed: int = 0
@export_range(0.0, 1.0, 0.05) var tree_density: float = 0.68
@export_range(0.0, 1.0, 0.05) var grass_density: float = 0.62
@export var show_grid: bool = false

@export_group("Biomes")
## 单个生态区块单元默认边长（逻辑格；46 格约合 8.3 区块/片，接近 8～9 区块尺度）。
@export_range(24, 96, 2) var biome_cell_side: int = 46
## 相邻生态交界的过渡宽度（逻辑格）。
@export_range(1.0, 12.0, 0.5) var biome_blend_cells: float = 5.5
## 四个生物群系的随机出现权重（计算时自动归一化，默认森林/平原为主、雪地/沙漠较低）。
@export_range(0.0, 1.0, 0.02) var forest_biome_weight: float = 0.37
@export_range(0.0, 1.0, 0.02) var plains_biome_weight: float = 0.33
@export_range(0.0, 1.0, 0.02) var snow_biome_weight: float = 0.15
@export_range(0.0, 1.0, 0.02) var desert_biome_weight: float = 0.15
## 是否在雪地生态启用像素风飘雪粒子特效，以及最大同时渲染雪花数。
@export var snow_weather_enabled: bool = true
@export_range(16, 400, 8) var snow_max_particles: int = 120
## 平原 / 雪地树木密度（森林沿用 tree_density，沙漠恒为 0 无树无仙人掌）。
@export_range(0.0, 1.0, 0.02) var plains_tree_density: float = 0.1
@export_range(0.0, 1.0, 0.02) var snow_tree_density: float = 0.2
## 各生态 4×4 组岩石生成概率（森林 / 平原 / 雪地 / 沙漠）。
@export_range(0.0, 1.0, 0.02) var forest_rock_chance: float = 0.32
@export_range(0.0, 1.0, 0.02) var plains_rock_chance: float = 0.16
@export_range(0.0, 1.0, 0.02) var snow_rock_chance: float = 0.16
@export_range(0.0, 1.0, 0.02) var desert_rock_chance: float = 0.32
## 各生态每 8×8 格组铜矿生成概率（沙漠为主产区，雪地为 0）。
@export_range(0.0, 1.0, 0.01) var forest_copper_chance: float = 0.03
@export_range(0.0, 1.0, 0.01) var plains_copper_chance: float = 0.04
@export_range(0.0, 1.0, 0.02) var desert_copper_chance: float = 0.5
## 各生态每 16×16 区块蓝水晶生成概率（雪地为主产区，沙漠为 0）。
@export_range(0.0, 1.0, 0.01) var forest_crystal_chance: float = 0.04
@export_range(0.0, 1.0, 0.01) var plains_crystal_chance: float = 0.06
@export_range(0.0, 1.0, 0.02) var snow_crystal_chance: float = 0.8
## 1.0 仅使用原候选点，2.0 给第二个雪地候选点同样的出现概率。
@export_range(1.0, 2.0, 0.1) var snow_crystal_density_multiplier: float = 2.0

@export_group("Vegetation")
## 相对于原贴图的基础尺寸倍率。只缩放树立绘与投影，碰撞体跟随原有占格。
@export_range(1.0, 6.0, 0.25) var tree_visual_scale: float = 1.5
## 树根从占地中心向屏幕下方移动的距离，以一个逻辑格为单位。
@export_range(0.0, 0.45, 0.01) var tree_root_lowering: float = 0.25

@export_group("Building Visuals")
## 哨塔立绘和投影的基础倍率。缩放后仍从占地南缘起立。
@export_range(1.0, 2.5, 0.05) var watchtower_visual_scale: float = 1.5

## 两种工厂共用显示倍率，保留 64×56 源图、2×2 占地和现有碰撞。
@export_range(1.0, 2.0, 0.05) var factory_visual_scale: float = 1.25

## 墙、门共用屏幕基准高度（透视前）。宽度仍为一格，实际像素只在立绘 Y 轴缩放。
@export_range(50.0, 90.0, 1.0) var wall_visual_height_px: float = 66.0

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
## 进入可移动状态后单独限制挂载。地表和物件分帧处理，预留物理更新及渲染提交时间。
@export_range(250, 2500, 50) var mount_budget_usec: int = 900
## 每帧最多创建的自然物、建筑根格合计。脚本计时不包含帧末的物理注册和 Y 排序。
@export_range(2, 64, 1) var mount_items_per_frame: int = 12
## 关闭后用于对比无后台线程的同步路径。启动世界时读取，运行中不切换线程。
@export var threaded_streaming: bool = true
## 主线程接收、挂载、回收和历史地图共用的软时限。后台有独立的有界队列。
@export_range(500, 12000, 500) var data_budget_usec: int = 2500
## 到达 23×23 数据窗口的最外几圈时重定中心，旧窗口与新窗口重叠的部分直接复用。
@export_range(1, 10, 1) var data_recenter_edge_chunks: int = 4
@export_range(1, 5) var minimum_view_radius: int = 2
@export_range(1, 32) var rebase_distance_chunks: int = 16
## 关闭后未修改过的纯天然区块不抢在移动流送帧同步落盘，有破坏或建造时仍按原子事务立即写盘。
@export var eager_save_untouched_chunks: bool = false

@export_group("Perspective")
## 近大远小由场景配置控制，运行时随 F4 的整套景深切换生效。
@export var perspective_enabled: bool = true
## 控制越靠画面下方越大的程度。默认在视野上、下缘的横向倍率约为 0.77 和 1.23。
@export_range(0.0, 0.65, 0.01) var perspective_strength: float = 0.46

@export_group("Base")
## 光柱连同横向晕光的宽度。随镜头所在排的透视倍率缩放，高度随视口延伸至上沿。
@export_range(8.0, 64.0, 1.0) var base_beam_width: float = 28.0
## 主基地核心最大耐久；归零时游戏结束（全建筑中耐久最高）。
@export_range(50, 2000, 10) var main_base_max_health: int = 300
## 主基地信标按现实时间累积，攒满一点才结算，默认每 5 秒回复一点。暂停时随世界模拟停住，与 F7/F8 的昼夜时间倍率独立。
@export_range(0.0, 10.0, 0.1) var main_base_regen_per_second: float = 0.2

## 仅主基地信标具备脉冲防御。半径取地面格距，间隔按未加速的游戏秒，命中时扣减暗影生命。
## 不占供电名额、不消耗库存，分基地不会继承。最小间隔须覆盖单颗脉冲的飞行时间。
@export_range(1.0, 16.0, 0.5) var base_pulse_range_cells: float = 6.0
@export_range(0.25, 5.0, 0.05) var base_pulse_interval: float = 0.8
@export_range(1.0, 100.0, 1.0) var base_pulse_damage: float = 12.0

@export_group("Interaction")
## 玩家脚底到目标格中心的欧氏距离，单位为尚未投影的世界格。
@export_range(1.0, 20.0, 0.5) var interaction_range_cells: float = 6.0
## 一级基地时的单次镐击耐久扣除。升级倍率沿用同级城墙的耐久倍率。
@export_range(1, 99, 1) var pickaxe_damage: int = 5
@export_range(1, 999, 1) var grass_health: int = 5
@export_range(1, 999, 1) var small_tree_health: int = 20
@export_range(1, 999, 1) var large_tree_health: int = 50
@export_range(1, 999, 1) var small_rock_health: int = 15
@export_range(1, 999, 1) var large_rock_health: int = 40
@export_range(1, 999, 1) var stone_wall_health: int = 80
@export_range(1, 999, 1) var floor_health: int = 10
@export_range(1, 999, 1) var extractor_health: int = 12
## 运输器、中继站、发电机和特斯拉的一级耐久，以及所属类别每升一级的耐久增量。
## 耐久按设施等级独立计算，暗影实际需要的击数取决于夜数和难度。
@export_range(1, 999, 1) var network_base_health: int = 20
@export_range(0, 999, 1) var network_health_per_level: int = 6
@export_range(1, 999, 1) var sapling_health: int = 5
@export_range(1, 999, 1) var tree_farm_health: int = 15
@export_range(1, 999, 1) var sub_base_health: int = 160
@export_range(1, 999, 1) var bullet_factory_health: int = 18
@export_range(1, 999, 1) var brick_factory_health: int = 18
@export_range(1, 999, 1) var machine_gun_health: int = 25
@export_range(1, 999, 1) var watchtower_health: int = 25
@export_range(1, 999, 1) var copper_mine_health: int = 20
@export_range(0, 99, 1) var small_tree_wood: int = 5
@export_range(0, 99, 1) var large_tree_wood: int = 15
@export_range(0, 99, 1) var small_rock_stone: int = 3
@export_range(0, 99, 1) var large_rock_stone: int = 10
## 砍倒树木时掉落树种的概率（默认 30%）。
@export_range(0.0, 1.0, 0.05) var tree_seed_drop_chance: float = 0.30
## 每次命中重置等待时间。等待结束后按每秒血量线性回复。
@export_range(0.0, 30.0, 0.5) var tree_regeneration_delay: float = 3.0
@export_range(0.0, 10.0, 0.1) var tree_regeneration_rate: float = 1.0

@export_group("Power")
## 发电机、特斯拉装置与开采器之间的无线电力连接半径（单位：逻辑世界格）。
@export_range(1.0, 24.0, 0.5) var power_range_cells: float = 8.0
## 每台发电机最多同时驱动的耗电装置（开采器/自动树场）数量；特斯拉中继不占名额。
@export_range(1, 32, 1) var generator_capacity: int = 5
## 通电采矿机每次产出所需时间（秒）。
@export_range(0.5, 30.0, 0.5) var extractor_interval: float = 6.0
## 采矿机产出铜矿的概率（默认 1/3 产铜、2/3 产石头）。
@export_range(0.0, 1.0, 0.01) var extractor_copper_chance: float = 0.3333

@export_group("Farming")
## 玩家在泥土/苔地直接种下树种后变成大树所需时间（默认 600 秒 = 10 分钟）。
@export_range(1.0, 1800.0, 1.0) var sapling_grow_seconds: float = 600.0
## 通电且已投种的 2×2 自动树场完成一轮长大砍伐并重种的时间（秒，默认 3 分钟 = 180 s）。
@export_range(2.0, 600.0, 1.0) var tree_farm_grow_seconds: float = 180.0
## 自动树场每轮自动砍伐产出的木头件数。
@export_range(1, 30, 1) var tree_farm_wood_output: int = 5

@export_group("Territory")
## 每座主/分基地提供的领地边长（单位：区块，1 区块 = 16 格；默认 3×3 区块 = 48×48 格）。
@export_range(1, 8, 1) var territory_chunks_side: int = TerritorySystem.DEFAULT_TERRITORY_CHUNKS_SIDE
## 为步 2 预留的每座基地周边工厂区边长（单位：区块；默认 2×2 区块 = 32×32 格）。
@export_range(1, 6, 1) var factory_chunks_side: int = 2
## 每建造一座分基地为共享基地仓库额外扩充的格子数。
@export_range(1, 20, 1) var sub_base_bonus_slots: int = 5
## 分基地无柱子，玩家进入其周围多少格内即可开启基地间传送。
@export_range(1, 8, 1) var sub_base_teleport_radius: int = 3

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
## 单个物流节点吸取掉落物的时间间隔（秒）。
@export_range(0.08, 3.0, 0.05) var logistics_pickup_interval: float = 0.25
## 物品运输器的圆形吸取半径，以逻辑地面格为单位。
@export_range(0.5, 8.0, 0.5) var transporter_pickup_radius_cells: float = 2.0

@export_group("Factory")
## 子弹工厂每批消耗基地铜矿产出子弹的间隔（秒）。
@export_range(0.2, 20.0, 0.1) var bullet_produce_interval: float = 2.0
## 子弹工厂每批消耗基地仓库铜矿数。
@export_range(1, 20, 1) var bullet_copper_cost: int = 1
## 子弹工厂每批产出子弹数。
@export_range(1, 50, 1) var bullet_batch_output: int = 5
## 子弹工厂内部缓冲上限。
@export_range(5, 200, 5) var bullet_buffer_max: int = 30
## 子弹工厂沿蓝线向 32×32 格内机枪塔装填 1 发子弹的间隔（秒）。
@export_range(0.1, 10.0, 0.05) var bullet_supply_interval: float = 0.4
## 砖厂每批消耗基地石头产出砖块的间隔（秒）。
@export_range(0.2, 20.0, 0.1) var brick_produce_interval: float = 2.5
## 砖厂每批消耗基地仓库石头数。
@export_range(1, 20, 1) var brick_stone_cost: int = 1
## 砖厂每批产出砖块数。
@export_range(1, 20, 1) var brick_batch_output: int = 1
## 砖厂内部缓冲上限。
@export_range(5, 200, 5) var brick_buffer_max: int = 20
## 砖厂沿蓝线用 1 块砖修复 32×32 格内受损石墙的间隔（秒）。
@export_range(0.1, 10.0, 0.05) var brick_repair_interval: float = 0.8
## 每块砖可为受损石墙回复的血量。
@export_range(1.0, 100.0, 1.0) var brick_heal_amount: float = 10.0
## 每座机枪塔的弹容量上限。
@export_range(1, 100, 1) var machine_gun_max_ammo: int = 10
## 通电且有弹的机枪塔警戒摆动速度（弧度/秒）。
@export_range(0.0, 4.0, 0.05) var turret_sweep_speed: float = 0.65
## 机枪塔自动索敌射程（单位：逻辑世界格）。
@export_range(2.0, 24.0, 0.5) var turret_range_cells: float = 10.0
## 机枪塔自动开火间隔（秒/发）。
@export_range(0.08, 3.0, 0.02) var turret_fire_interval: float = 0.40
## 机枪塔每发子弹对暗影造成的伤害。
@export_range(1.0, 100.0, 1.0) var turret_bullet_damage: float = 12.0
## 鼠标停留在游戏物体上多久（秒）弹出详细信息浮窗。
@export_range(0.1, 2.0, 0.05) var hover_tooltip_delay: float = 0.5
## 按住 Q 键开始连续丢弃物品前的等待延迟（秒）。
@export_range(0.08, 1.0, 0.02) var drop_key_initial_delay: float = 0.28
## 按住 Q 键连续丢弃手中物品的间隔（秒/个）。
@export_range(0.03, 0.5, 0.01) var drop_key_repeat_interval: float = 0.09
## 按 Q 主动丢出的物品对玩家本人的防立即吸回保护时间（秒）。
@export_range(0.2, 3.0, 0.1) var player_drop_pickup_delay: float = 1.0

@export_group("Map")
## 小地图与大地图相对实际相机可见屏幕向外多探索一圈的格数（默认 5 格，仅点亮视野及外扩缘）。
@export_range(0, 16, 1) var map_explore_margin_cells: int = 5

@export_group("Time")
## 完整 24 小时游戏日对应的现实分钟数（默认 12 分钟，正常速度下 1 现实秒推进 2 游戏分钟）。
@export_range(0.5, 120.0, 0.5) var day_length_minutes: float = 12.0
## 新世界初始时间（小时，06:00～20:00 为白天，默认上午 08:00）。
@export_range(0.0, 23.95, 0.25) var initial_time_hours: float = 8.0
## 昼夜流逝倍速（正常为 1.0；可按 F7 在 ×1 / ×30 / ×120 间切换演示）。
@export_range(0.0, 240.0, 1.0) var time_scale: float = 1.0
## 是否启用昼夜实时光色、日/月太阳高度与动态投影。
@export var dynamic_lighting_enabled: bool = true
## 夜间最低环境光亮度基准（默认 0.30，越低夜色越暗、夜间光源越醒目）。
@export_range(0.08, 0.85, 0.02) var night_ambient_brightness: float = 0.30
## 夜间是否启用主/分基地、蓝水晶、发电机、通电特斯拉与运行中工厂/机枪塔的真 2D 点光源。
@export var night_lights_enabled: bool = true
## 在现有点光池中选优先级最高、同级最近的灯投影。设为 0 可单独关闭灯影。
@export_range(0, 8, 1) var night_shadow_light_limit: int = 4
## 局部泛光叠加系数。设为 0 可单独关闭泛光，便于和原画面对比。
@export_range(0.0, 1.0, 0.01) var night_bloom_strength: float = 0.30
## 当前灯能量乘最亮颜色通道后达到此阈值，才开始淡入泛光。
@export_range(0.0, 1.5, 0.05) var night_bloom_threshold: float = 0.60
## 泛光的名义半径占当前点光照明半径的比例，和灯芯共用根部的透视倍率。
@export_range(0.10, 0.75, 0.01) var night_bloom_radius_ratio: float = 0.30
## 夜间点光源像素风分档漫反射级数（仿 sprite-lamp-godot toon 量化）。
@export_range(2, 10, 1) var light_shade_levels: int = 5
## 地表与立体精灵程序化法线强度（决定受光侧面明暗立体对比度）。
@export_range(0.0, 1.0, 0.05) var light_normal_strength: float = 0.85

@export_group("Atmosphere")
## 云影采样按地面坐标定位，逐渐在夜间消失。周期表示云场重复一圈的世界宽度。
@export var cloud_shadows_enabled: bool = true
@export_range(0.0, 0.6, 0.01) var cloud_shadow_strength: float = 0.33
## 保留原云场多少覆盖面积。按实际噪声分布修剪云缘与浓云核心，独立于云影深浅。
@export_range(0.0, 1.0, 0.01) var cloud_coverage_ratio: float = 0.05:
	set(value):
		cloud_coverage_ratio = value
		if is_node_ready():
			_refresh_cloud_density_range()
@export_range(0.0, 64.0, 1.0) var cloud_shadow_speed_px: float = 12.0
@export_range(512.0, 8192.0, 32.0) var cloud_world_period_px: float = 6144.0
## 调色根据同一昼夜时钟推导色温，强度控制调色前后的混合比例。
@export var day_color_grade_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var day_color_grade_strength: float = 0.35
## 光束从太阳所在一侧出现，峰值和时段共同控制最终叠加强度。
@export var sun_shafts_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var sun_shaft_strength: float = 0.28
## 薄雾沿画面远端渐厚，并沿用当前群系和昼夜的雾色。设为 0 可关闭。
@export_range(0.0, 0.4, 0.01) var distance_mist_strength: float = 0.28
## 焦带以角色为中心，前景与远景向两端渐糊。设为 0 可关闭。
@export_range(0.0, 1.0, 0.01) var depth_blur_strength: float = 0.05
## 画面上下两端的目标软焦半径，用逻辑像素计量，再换算为连续的高斯模糊层。
@export_range(0.5, 6.0, 0.25) var depth_blur_radius_px: float = 3.25

@export_group("Enemies")
## 第几晚起开始刷新暗影敌人（默认前两晚安全，第 3 晚起生成）。
@export_range(1, 20, 1) var enemy_start_night: int = 3
## 从首个有暗影的夜晚起，每晚入夜后首波出现的延迟（现实秒）。
@export_range(1.0, 120.0, 1.0) var wave_first_delay_seconds: float = 8.0
## 同晚内相邻两波暗影刷新的时间间隔（秒）。
@export_range(10.0, 300.0, 5.0) var wave_interval_seconds: float = 65.0
## 首个有暗影的夜晚，每波的基础数量。
@export_range(1, 20, 1) var wave_base_count: int = 4
## 从首个有暗影的夜晚算起，每增加一晚，每波额外递增的暗影数量。
@export_range(0, 10, 1) var wave_count_per_night: int = 1
## 单波刷怪数量上限。
@export_range(1, 30, 1) var wave_max_count: int = 20
## 世界内同时存在的活跃暗影总上限。
@export_range(5, 100, 5) var max_active_enemies: int = 50
## 每只暗影的最大生命值。
@export_range(5.0, 200.0, 5.0) var shadow_max_health: float = 35.0
## 以每只暗影的地面位置为中心，横纵各延伸半个边长。与哨塔参数独立。
@export_range(1, 6, 1) var shadow_chase_chunks_side: int = 2
## 追逐和攻城都相对玩家的基础地面移速计算，玩家停步、撞墙时暗影仍能正常前进。
@export_range(0.1, 3.0, 0.05) var shadow_speed_multiplier: float = 1.2
## 暗影每次攻击建筑或石墙造成的伤害。
@export_range(1.0, 100.0, 1.0) var shadow_attack_damage: float = 10.0
## 暗影连续攻击建筑或石墙的间隔（秒）。
@export_range(0.2, 5.0, 0.1) var shadow_attack_interval: float = 1.0
## 暗影碰触秒杀玩家的判定半径（逻辑像素）。
@export_range(8.0, 40.0, 1.0) var shadow_kill_player_radius: float = 18.0
## 暗影经过时清除身边掉落物的半径（逻辑像素）。
@export_range(8.0, 96.0, 2.0) var shadow_clear_drop_radius: float = 42.0
## 每座通电哨塔管辖的警告与大地图感叹号监控范围边长（单位：区块，默认 2×2 区块 = 32×32 格）。
@export_range(1, 6, 1) var watchtower_chunks_side: int = 2
## 玩家被暗影秒杀后等待在主基地复活的时间（秒）。
@export_range(1.0, 30.0, 0.5) var respawn_delay_seconds: float = 5.0
## 玩家复活后防止再次被贴身暗影连续秒杀的短暂保护时间（秒）。
@export_range(0.0, 10.0, 0.5) var respawn_invuln_seconds: float = 2.0
## 二级警报触发屏幕四周红色氛围闪烁的次数、单次周期与峰值透明度。
@export_range(1, 10, 1) var alert_tier2_flash_count: int = 3
@export_range(0.2, 2.0, 0.05) var alert_tier2_cycle_seconds: float = 0.70
@export_range(0.05, 0.90, 0.02) var alert_tier2_peak_alpha: float = 0.36
## 三级警报触发屏幕四周红色氛围闪烁的次数、单次周期与峰值透明度。
@export_range(1, 12, 1) var alert_tier3_flash_count: int = 5
@export_range(0.2, 2.0, 0.05) var alert_tier3_cycle_seconds: float = 0.54
@export_range(0.05, 0.90, 0.02) var alert_tier3_peak_alpha: float = 0.56

@onready var world_modulate: CanvasModulate = $WorldModulate
@onready var world_atmosphere: ColorRect = $WorldAtmosphere/Composite
@onready var _atmosphere_material := world_atmosphere.material as ShaderMaterial
@onready var _cloud_noise := _atmosphere_material.get_shader_parameter("cloud_field") as NoiseTexture2D
@onready var chunk_ground: Node2D = $ChunkGround
@onready var shadows: Node2D = $Shadows
@onready var contacts: Node2D = $ContactShadows
@onready var factory_ground_wires: Node2D = $FactoryGroundWires
@onready var streaming_edges: CollisionShape2D = $StreamingBoundary/Edges
@onready var objects: Node2D = $YSorted
@onready var player: PlayerController = $YSorted/Player
@onready var world_audio: WorldAudio = $WorldAudio
@onready var player_sprite: AnimatedSprite2D = $YSorted/Player/AnimatedSprite2D
@onready var beam_anchor: Node2D = $YSorted/BeamAnchor
@onready var base_beam: ColorRect = $YSorted/BeamAnchor/BaseBeam
@onready var world_camera: Camera2D = $WorldCamera
@onready var logistics_lines: Node2D = $LogisticsLines
@onready var factory_lines: Node2D = $FactoryLines
@onready var power_arcs: Node2D = $PowerArcs
@onready var combat_effects: Node2D = $CombatEffects
@onready var snow_weather: SnowWeather = $SnowWeather
@onready var night_lights: Node2D = $NightLights
@onready var grid_overlay: Node2D = $GridOverlay
@onready var hotbar: Hotbar = $HUD/Hotbar
@onready var interaction_cursor: Line2D = $HUD/InteractionCursor
@onready var seed_label: Label = $HUD/SeedLabel
@onready var craft_panel: BaseCraftPanel = $HUD/BaseCraftPanel
@onready var hover_tooltip: HoverTooltip = $HUD/HoverTooltip
@onready var alert_vignette: AlertVignette = $HUD/AlertVignette
@onready var alert_banner: AlertBanner = $HUD/AlertBanner
@onready var respawn_overlay: CenterContainer = $HUD/RespawnOverlay
@onready var respawn_label: Label = $HUD/RespawnOverlay/Card/InfoLabel
@onready var minimap_panel: PanelContainer = $HUD/MinimapPanel
@onready var minimap_canvas: WorldMapUI = $HUD/MinimapPanel/MinimapCanvas
@onready var time_badge: TimeHudBadge = $HUD/TimeBadge
@onready var territory_label: Label = $HUD/TerritoryLabel
@onready var territory_notice: Label = $HUD/TerritoryNotice
@onready var territory_notice_timer: Timer = $HUD/TerritoryNotice/ClearTimer
@onready var full_map_overlay: CenterContainer = $HUD/FullMapOverlay
@onready var full_map_status: Label = $HUD/FullMapOverlay/Card/Content/Header/StatusLabel
@onready var full_map_locate: Button = $HUD/FullMapOverlay/Card/Content/Header/LocateBtn
@onready var full_map_close: Button = $HUD/FullMapOverlay/Card/Content/Header/CloseBtn
@onready var full_map_canvas: WorldMapUI = $HUD/FullMapOverlay/Card/Content/MapFrame/FullMapCanvas
@onready var pause_menu: PauseMenu = $PauseLayer/PauseOverlay
@onready var game_over_menu: GameOverMenu = $PauseLayer/GameOverOverlay


## 只复用已离开场景树的地表资源，不缓存旧建筑、碰撞或区块数据。
class GroundBuffers:
	var material := ShaderMaterial.new()
	var moss: ImageTexture
	var biome: ImageTexture
	var floor_mask: ImageTexture


class ChunkView:
	var buffers: GroundBuffers
	var terrain: ColorRect
	var contact_layer: Node2D
	# 左上格是自然物件的稳定键。大树四个根格通过生成数据解析到同一键。
	var props: Dictionary[Vector2i, WorldVisuals.PropView] = {}
	# 单独保存实体碰撞物件，供本区块接触阴影绘制与投影更新。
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
var _territory_system := TerritorySystem.new()
var _farming_system := FarmingSystem.new()
var _factory_system := FactorySystem.new()
var _map_system := WorldMapSystem.new()
var _production_stats := ProductionStatsSystem.new()
var _day_night := DayNightSystem.new()
var _enemy_system := EnemySystem.new()
var _progression := Progression.new()
var _base_inventory := Inventory.new(BASE_STORAGE_SLOTS)
var _generator: Generator
var _save := ChunkSave.new()
var _player_save_ready: bool = false
var _logistics_save_timer: float = -1.0
var _farming_save_timer: float = -1.0
var _factory_save_timer: float = -1.0
var _power_save_timer: float = -1.0
var _map_save_timer: float = -1.0
var _stats_save_timer: float = -1.0
var _time_save_timer: float = -1.0
var _combat_save_timer: float = -1.0
var _main_base_health: float = 300.0
var _regen_credit := 0.0
var _enemies_killed: int = 0
var _player_dead: bool = false
var _respawn_timer: float = 0.0
var _respawn_invuln_timer: float = 0.0
var _respawn_blocked_message: String = ""
var _game_over: bool = false
var _last_explore_rect := Rect2i()
var _current_lighting: Dictionary = {}
var _cloud_drift_uv := Vector2.ZERO
var _cloud_texture_ready: bool = false
var _last_shadow_slant: float = INF
var _last_shadow_length: float = INF
var _last_shadow_opacity: float = -1.0
var _last_pad_preview: Dictionary = {"visible": false}
var _q_held: bool = false
var _q_repeat_timer: float = 0.0
var _teleport_fx_timer: float = 0.0
var _teleport_fx_cell := Vector2i.ZERO
var _teleport_error: String = ""
var _saved_loads: int = 0
var _new_chunks: int = 0
var _retrofitted_chunks: int = 0
var _storage_error: String = ""
## 写盘失败时保留已加载的状态供重试。读档失败仍单独拦截，避免用未读完的状态覆盖原档。
var _save_write_error: String = ""
var _suppress_player_autosave: bool = false
var _applying_sub_base_tx: bool = false
var _exiting_world: bool = false
# _data 保存已读盘或已经成功写盘的数据，_active 只保存有画面和碰撞的区块。
var _data: Dictionary[Vector2i, Generator.Chunk] = {}
var _active: Dictionary[Vector2i, ChunkView] = {}
var _data_queue: Array[Vector2i] = []
var _view_queue: Array[Vector2i] = []
# 常驻后台线程只负责读和算。界面、物理、存档提交与下列队列只由主线程操作。
var _stream_worker := ChunkStreamWorker.new()
var _background_ready := false
var _retire_queue: Array[Vector2i] = []
# 数据窗口重定中心时先移出查询表，分帧释放大量树石对象，避免在物理帧集中析构。
var _retired_data: Array[Generator.Chunk] = []
var _ground_pool: Array[GroundBuffers] = []
# 移动时装卸交替让出一帧，避免同帧同时触发旧碰撞移除与新碰撞注册。
var _retired_view_last_frame := false
var _mount: ChunkView
var _mount_coord := Vector2i.ZERO
var _mount_props: Array[Layout.Placement] = []
var _mount_index := 0
# F3 展示上一秒内各阶段峰值。后台为单块，主线程为一次调度或一次物理帧。
var _peak_worker := 0
var _peak_stream := 0
var _peak_mount := 0
var _last_contact_opacity := -1.0
var _contact_draw_usec := 0
var _peak_contacts := 0
var _peak_ground := 0
var _peak_objects := 0
var _peak_publish := 0
var _peak_retire := 0
var _peak_window := 0
var _peak_map := 0
var _peak_map_save := 0
var _peak_boundary := 0
var _peak_frame := 0
var _last_frame_usec := 0
var _sample_start := 0
var _timing_text := ""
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
var _spawn_base: SpawnBase
var _player_shadow: AnimatedSprite2D
var _player_shadow_material: ShaderMaterial
var _player_contact_polygon := PackedVector2Array()
var _plains_ground_a: Texture2D
var _plains_ground_b: Texture2D
var _snow_ground_a: Texture2D
var _snow_ground_b: Texture2D
var _desert_ground_a: Texture2D
var _desert_ground_b: Texture2D


func _ready() -> void:
	get_tree().paused = false
	get_tree().set_auto_accept_quit(false)
	player.set_physics_process(false)
	world_audio.set_listener($YSorted/Player/AudioListener2D as AudioListener2D)
	# HUD 文字会随世界名、窗口宽度和 F3 调试内容换行。横幅排在文字下方，右侧留给地图。
	seed_label.minimum_size_changed.connect(_fit_status_readout)
	_fit_status_readout()
	# 玩家先在物理帧移动，世界相机随后取得脚底位置。相机的历史位置由本场景管理。
	process_physics_priority = player.process_physics_priority + 1
	var player_camera: Camera2D = $YSorted/Player/Camera2D
	_camera_framing = player_camera.position + player_camera.offset
	world_camera.zoom = player_camera.zoom
	player_camera.enabled = false
	camera = world_camera

	if _cloud_noise != null:
		_cloud_noise.changed.connect(_refresh_cloud_density_range)
		_refresh_cloud_density_range()
	_sync_module_configs()
	_refresh_territory_label()
	territory_notice_timer.timeout.connect(territory_notice.hide)
	_load_biome_ground_textures()
	_setup_view_layers()
	_setup_perspective_geometry()
	_tree_extent = _visuals.tree_art_extent()
	_drop_system.configure(
		objects,
		_logistics_system.pick_production_landing,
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
		_build_system.is_cell_blocked,
		_territory_system,
		_is_cell_active
	)
	_territory_system.bases_changed.connect(_on_bases_changed)
	_logistics_system.configure(
		logistics_lines,
		_projection,
		_drop_system,
		_base_inventory,
		hotbar.inventory,
		_territory_system,
		_local_ground,
		_build_system.is_cell_blocked,
		_player_pickup_ground_pos,
		_is_cell_active
	)
	_logistics_system.state_changed.connect(_on_logistics_topology_changed)
	_farming_system.configure(
		_drop_system,
		_power_system,
		_build_system.promote_sapling_to_tree,
		_build_system.update_farm_stage_visual,
		_build_system.pick_free_adjacent_cell
	)
	_farming_system.state_changed.connect(_on_farming_state_changed)
	_factory_system.configure(
		factory_lines,
		_projection,
		_power_system,
		_base_inventory,
		_local_ground,
		_mining_system.get_damaged_wall_cells,
		_mining_system.repair_wall,
		_build_system.update_turret_visual,
		_territory_system,
		_build_system.update_factory_visual,
		_is_cell_active
	)
	_factory_system.state_changed.connect(_on_factory_state_changed)
	_factory_system.set_ground_wires_layer(factory_ground_wires, _build_system.is_cell_blocked_cached)
	_power_system.network_rebuilt.connect(_factory_system.sync_all_factory_visuals)
	# 最后一台设备断电后仍需清掉上一帧缓存的白线。
	_power_system.network_rebuilt.connect(factory_ground_wires.queue_redraw)
	_build_system.configure(
		objects,
		shadows,
		player,
		hotbar.inventory,
		_projection,
		_visuals,
		_drop_system,
		_power_system,
		_logistics_system,
		_territory_system,
		_farming_system,
		_factory_system,
		_save,
		{
			"local_ground": _local_ground,
			"cull_padding": _get_cull_padding,
			"perspective_rate": _perspective_rate,
			"get_data_chunk": _get_data_chunk,
			"cached_or_saved_chunk": _cached_or_saved_chunk,
			"is_chunk_active": _is_chunk_active,
			"remove_active_prop": _remove_active_prop_at,
			"mark_map_dirty": _map_system.mark_chunk_dirty,
			"storage_error": _on_build_storage_error,
			"apply_player_payment": _apply_player_build_payment,
			"player_ground_pos": _player_ground_pos,
			"can_commit": _can_write_live_state,
			"prepare_sub_base_change": _prepare_sub_base_change,
			"apply_sub_base_change": _apply_sub_base_change,
			"structures_changed": _on_structures_changed,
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
		_territory_system,
		_farming_system,
		_factory_system,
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
	_mining_system.placement_succeeded.connect(func(cell: Vector2i) -> void:
		world_audio.play_at(WorldAudio.Cue.PLACE, view_at_world_cell(cell))
	)
	_mining_system.pickaxe_hit.connect(func(cell: Vector2i) -> void:
		world_audio.play_at(WorldAudio.Cue.MINING, view_at_world_cell(cell))
	)
	_enemy_system.configure(
		objects,
		combat_effects,
		_visuals,
		_projection,
		_drop_system,
		_build_system,
		_mining_system,
		_power_system,
		_territory_system,
		{
			"local_origin_pixels": _local_origin_pixels,
			"is_cell_active": _is_cell_active,
			"cull_padding": _get_cull_padding,
			"perspective_rate": _perspective_rate,
			"on_alert": _on_enemy_alert,
			"on_player_killed": _on_player_killed_by_shadow,
			"on_main_base_damaged": _on_main_base_damaged,
			"on_enemy_killed": _on_shadow_killed,
			"is_game_over": _is_game_over,
		}
	)

	craft_panel.configure(hotbar.inventory, _base_inventory, _can_reach_base, _production_stats)
	craft_panel.configure_upgrades(_progression, _level_effect, _try_upgrade)
	_map_system.configure(null, _cached_or_saved_chunk, _get_data_chunk)
	minimap_canvas.configure(_map_system, _territory_system)
	full_map_canvas.configure(_map_system, _territory_system, _power_system, _logistics_system, _enemy_system, watchtower_chunks_side)
	minimap_canvas.open_full_map_requested.connect(_open_full_map)
	full_map_canvas.teleport_requested.connect(teleport_to_base)
	full_map_canvas.hover_status_changed.connect(_on_full_map_hover_changed)
	full_map_locate.pressed.connect(full_map_canvas.center_on_player)
	full_map_close.pressed.connect(_close_full_map)
	pause_menu.resume_requested.connect(_resume_from_pause)
	pause_menu.save_requested.connect(_on_pause_save_pressed)
	pause_menu.exit_to_menu_requested.connect(_on_pause_exit_pressed)
	game_over_menu.reload_save_requested.connect(_on_game_over_reload_pressed)
	game_over_menu.exit_to_menu_requested.connect(_on_game_over_exit_pressed)
	logistics_lines.draw.connect(_draw_logistics_lines)
	factory_ground_wires.draw.connect(_draw_factory_ground_wires)
	factory_lines.draw.connect(_draw_factory_lines)
	power_arcs.draw.connect(_draw_power_arcs)
	combat_effects.draw.connect(_draw_combat_effects)
	get_viewport().size_changed.connect(_on_viewport_size_changed)

	player.position = view_at_world_cell(Generator.SPAWN_CELL)
	_apply_depth_mode()
	camera.enabled = true
	camera.make_current()
	_update_camera()
	var requested_seed := world_seed
	_choose_seed(requested_seed)
	if _save.open_world(requested_seed, seed_value, tree_density, grass_density) != OK:
		_stop_for_storage_error()
		return
	seed_value = _save.seed_value
	_enemy_system.difficulty = _save.difficulty
	# 旧档树场也需要按四格的主生态计算速度，因此先设置生成器，再恢复农业状态。
	_generator = Generator.new(seed_value, _save.tree_density, _save.grass_density)
	_sync_generator_biome_configs(_generator)
	_farming_system.set_generator(_generator)
	if not _load_or_init_player_state():
		return
	if not _load_optional_state(_save.read_logistics_state, _restore_logistics, "物流网络存档内容无效"):
		return
	# 先还原物流中的已有连接和在途物，再按等级补线。电网扫描与工厂生产都使用升级后的规格。
	_apply_levels()
	if not _load_optional_state(_save.read_farming_state, _farming_system.deserialize, "农业生长存档内容无效"):
		return
	if not _load_optional_state(_save.read_factory_state, _factory_system.deserialize, "工业与防御存档内容无效"):
		return
	if not _load_optional_state(_save.read_map_state, _map_system.deserialize, "探索地图存档内容无效"):
		return
	if not _load_optional_state(_save.read_production_stats, _production_stats.deserialize, "基地产量统计存档无效"):
		return
	_day_night.day_count = 1
	_day_night.time_hours = initial_time_hours
	if not _load_optional_state(_save.read_time_state, _day_night.deserialize, "世界时间存档无效"):
		return
	_main_base_health = float(_base_hp_limit())
	_enemies_killed = _progression.credited_kills
	if not _load_optional_state(_save.read_combat_state, _restore_combat_state, "战斗与主基地存档内容无效"):
		return
	if not _load_power_state():
		return
	_player_save_ready = true
	_apply_day_night_lighting(true)
	if _player_dead:
		player.velocity = Vector2.ZERO
		player.set_physics_process(false)
		player.hide()
		if _player_shadow != null:
			_player_shadow.hide()
		_update_respawn_overlay()
		if respawn_overlay != null:
			respawn_overlay.show()
	hotbar.inventory.changed.connect(_on_player_state_changed)
	_base_inventory.changed.connect(_on_player_state_changed)
	_base_inventory.item_inserted.connect(_production_stats.record_in)
	_base_inventory.item_consumed.connect(_production_stats.record_out)
	hotbar.selection_changed.connect(_on_hotbar_selection_changed)
	_power_system.state_changed.connect(_save_power_state)
	if threaded_streaming:
		# 复制同一份 Inspector 参数，后台独享生成器与缓存，不从工作线程读取场景节点。
		var background_generator := Generator.new(seed_value, _save.tree_density, _save.grass_density)
		_sync_generator_biome_configs(background_generator)
		var start_error := _stream_worker.start(background_generator)
		_background_ready = start_error == OK
		if _background_ready:
			_save.chunk_will_write.connect(_stream_worker.cancel_read)
		else:
			push_warning("区块后台线程启动失败，改用同步流送：" + error_string(start_error))
	_build_system.set_generator(_generator)
	_map_system.set_generator(_generator)
	_player_chunk = Generator.cell_to_chunk(world_cell_at_view(player.position))
	_refresh_streaming_windows()
	_update_hud()
	MusicManager.enter_world()
	MusicManager.update_world_context(_generator.biome_id_at(world_cell_at_view(player.position)), _day_night.is_daytime())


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
	_build_system.watchtower_visual_scale = watchtower_visual_scale
	_build_system.factory_visual_scale = factory_visual_scale
	_build_system.wall_visual_height_px = wall_visual_height_px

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
	_mining_system.sapling_health = sapling_health
	_mining_system.tree_farm_health = tree_farm_health
	_mining_system.sub_base_health = sub_base_health
	_mining_system.bullet_factory_health = bullet_factory_health
	_mining_system.brick_factory_health = brick_factory_health
	_mining_system.machine_gun_health = machine_gun_health
	_mining_system.watchtower_health = watchtower_health
	_mining_system.copper_mine_health = copper_mine_health
	_mining_system.small_tree_wood = small_tree_wood
	_mining_system.large_tree_wood = large_tree_wood
	_mining_system.small_rock_stone = small_rock_stone
	_mining_system.large_rock_stone = large_rock_stone
	_mining_system.tree_seed_drop_chance = tree_seed_drop_chance
	_mining_system.tree_regeneration_delay = tree_regeneration_delay
	_mining_system.tree_regeneration_rate = tree_regeneration_rate

	_power_system.apply_specs(power_range_cells, generator_capacity)
	_power_system.extractor_interval = extractor_interval
	_power_system.extractor_copper_chance = extractor_copper_chance

	_farming_system.sapling_grow_seconds = sapling_grow_seconds
	_farming_system.tree_farm_grow_seconds = tree_farm_grow_seconds
	_farming_system.tree_farm_wood_output = tree_farm_wood_output

	_territory_system.territory_chunks_side = territory_chunks_side
	_save.territory_chunks_side = territory_chunks_side
	_territory_system.factory_chunks_side = factory_chunks_side
	_territory_system.sub_base_teleport_radius = sub_base_teleport_radius

	_logistics_system.logistics_range_cells = logistics_range_cells
	_logistics_system.transporter_capacity = transporter_capacity
	_logistics_system.relay_capacity = relay_capacity
	_logistics_system.base_absorb_radius = base_absorb_radius
	_logistics_system.logistics_travel_speed = logistics_travel_speed
	_logistics_system.logistics_send_interval = logistics_send_interval
	_logistics_system.logistics_pickup_interval = logistics_pickup_interval
	_logistics_system.transporter_pickup_radius_cells = transporter_pickup_radius_cells

	# 两座工厂原图等高，状态图标按同一显示高度跟随屋顶，切换景深时由 FactorySystem 重新定位。
	_factory_system.factory_height_px = BuildSystem.BULLET_FACTORY_TEX.get_height() * factory_visual_scale
	_factory_system.factory_supply_chunks_side = factory_chunks_side
	_factory_system.bullet_produce_interval = bullet_produce_interval
	_factory_system.bullet_copper_cost = bullet_copper_cost
	_factory_system.bullet_batch_output = bullet_batch_output
	_factory_system.bullet_buffer_max = bullet_buffer_max
	_factory_system.bullet_supply_interval = bullet_supply_interval
	_factory_system.brick_produce_interval = brick_produce_interval
	_factory_system.brick_stone_cost = brick_stone_cost
	_factory_system.brick_batch_output = brick_batch_output
	_factory_system.brick_buffer_max = brick_buffer_max
	_factory_system.brick_repair_interval = brick_repair_interval
	_factory_system.brick_heal_amount = brick_heal_amount
	_factory_system.machine_gun_max_ammo = machine_gun_max_ammo
	_factory_system.turret_sweep_speed = turret_sweep_speed
	_factory_system.turret_range_cells = turret_range_cells
	_factory_system.turret_fire_interval = turret_fire_interval
	_factory_system.turret_bullet_damage = turret_bullet_damage

	_enemy_system.base_pulse_range_cells = base_pulse_range_cells
	_enemy_system.base_pulse_interval = base_pulse_interval
	_enemy_system.base_pulse_damage = base_pulse_damage
	_enemy_system.enemy_start_night = enemy_start_night
	_enemy_system.wave_first_delay_seconds = wave_first_delay_seconds
	_enemy_system.wave_interval_seconds = wave_interval_seconds
	_enemy_system.wave_base_count = wave_base_count
	_enemy_system.wave_count_per_night = wave_count_per_night
	_enemy_system.wave_max_count = wave_max_count
	_enemy_system.max_active_enemies = max_active_enemies
	_enemy_system.shadow_max_health = shadow_max_health
	_enemy_system.health_per_night = Progression.SHADOW_HP_STEP
	_enemy_system.attack_per_night = Progression.SHADOW_ATTACK_STEP
	_enemy_system.shadow_chase_chunks_side = shadow_chase_chunks_side
	_enemy_system.shadow_attack_damage = shadow_attack_damage
	_enemy_system.shadow_attack_interval = shadow_attack_interval
	_enemy_system.shadow_kill_player_radius = shadow_kill_player_radius
	_enemy_system.shadow_clear_drop_radius = shadow_clear_drop_radius
	_enemy_system.watchtower_chunks_side = watchtower_chunks_side
	if hover_tooltip != null:
		hover_tooltip.hover_delay = hover_tooltip_delay
	if alert_vignette != null:
		alert_vignette.tier2_flash_count = alert_tier2_flash_count
		alert_vignette.tier2_cycle_seconds = alert_tier2_cycle_seconds
		alert_vignette.tier2_peak_alpha = alert_tier2_peak_alpha
		alert_vignette.tier3_flash_count = alert_tier3_flash_count
		alert_vignette.tier3_cycle_seconds = alert_tier3_cycle_seconds
		alert_vignette.tier3_peak_alpha = alert_tier3_peak_alpha
	if full_map_canvas != null:
		full_map_canvas.hover_delay = hover_tooltip_delay
	if snow_weather != null:
		snow_weather.weather_enabled = snow_weather_enabled
		snow_weather.max_particles = snow_max_particles

	_day_night.day_length_minutes = day_length_minutes
	_day_night.time_scale = time_scale
	_day_night.dynamic_lighting_enabled = dynamic_lighting_enabled
	_day_night.night_ambient_brightness = night_ambient_brightness
	_day_night.night_lights_enabled = night_lights_enabled
	_day_night.night_shadow_light_limit = night_shadow_light_limit
	_day_night.night_bloom_strength = night_bloom_strength
	_day_night.night_bloom_threshold = night_bloom_threshold
	_day_night.night_bloom_radius_ratio = night_bloom_radius_ratio
	_visuals.light_shade_levels = float(light_shade_levels)
	_visuals.light_normal_strength = light_normal_strength

	_projection.perspective_strength = _perspective_rate()


func _load_biome_ground_textures() -> void:
	_plains_ground_a = WorldVisuals._load_biome_tex("res://assets/world/biomes/plains/ground_meadow.png", MOSS)
	_plains_ground_b = WorldVisuals._load_biome_tex("res://assets/world/biomes/plains/ground_path.png", DIRT)
	_snow_ground_a = WorldVisuals._load_biome_tex("res://assets/world/biomes/snow/ground_snow.png", MOSS)
	_snow_ground_b = WorldVisuals._load_biome_tex("res://assets/world/biomes/snow/ground_frost.png", DIRT)
	_desert_ground_a = WorldVisuals._load_biome_tex("res://assets/world/biomes/desert/ground_sand.png", DIRT)
	_desert_ground_b = WorldVisuals._load_biome_tex("res://assets/world/biomes/desert/ground_sandstone.png", DIRT)


func _sync_generator_biome_configs(target: Generator) -> void:
	target.biome_cell_side = biome_cell_side
	target.biome_blend_cells = biome_blend_cells
	target.forest_biome_weight = forest_biome_weight
	target.plains_biome_weight = plains_biome_weight
	target.snow_biome_weight = snow_biome_weight
	target.desert_biome_weight = desert_biome_weight
	target.plains_tree_density = plains_tree_density
	target.snow_tree_density = snow_tree_density
	target.forest_rock_chance = forest_rock_chance
	target.plains_rock_chance = plains_rock_chance
	target.snow_rock_chance = snow_rock_chance
	target.desert_rock_chance = desert_rock_chance
	target.forest_copper_chance = forest_copper_chance
	target.plains_copper_chance = plains_copper_chance
	target.desert_copper_chance = desert_copper_chance
	target.forest_crystal_chance = forest_crystal_chance
	target.plains_crystal_chance = plains_crystal_chance
	target.snow_crystal_chance = snow_crystal_chance
	target.snow_crystal_density_multiplier = snow_crystal_density_multiplier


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
	var contact_material := _visuals.make_shadow_material(1.0, _perspective_rate(), false)
	contact_material.set_shader_parameter("height_fade", false)
	contact_material.set_shader_parameter("shadow_opacity", _visuals.contact_shadow_opacity)
	contacts.material = contact_material
	_day_night.configure_light_pool(night_lights, _collect_night_occluders)
	var unshaded_overlay := CanvasItemMaterial.new()
	unshaded_overlay.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	logistics_lines.material = unshaded_overlay
	factory_ground_wires.material = unshaded_overlay
	factory_lines.material = unshaded_overlay
	power_arcs.material = unshaded_overlay
	combat_effects.material = unshaded_overlay
	grid_overlay.draw.connect(_draw_grid)
	grid_overlay.visible = show_grid


func _build_player_effects() -> void:
	var rate := _perspective_rate()
	var frame_texture := player_sprite.sprite_frames.get_frame_texture(player_sprite.animation, 0)
	var frame_size := frame_texture.get_size()
	var sprite_origin := player_sprite.offset - (frame_size * 0.5 if player_sprite.centered else Vector2.ZERO)
	var player_material := ShaderMaterial.new()
	player_material.shader = WorldVisuals.SPRITE_SHADER
	# 动画使用独立材质以匹配脚底偏移与中心对齐图框，使 2.5D 法线和脚底缩放坐标正确落在 [0,1]。
	player_material.set_shader_parameter("sprite_rect", Vector4(
		sprite_origin.x, sprite_origin.y, frame_size.x, frame_size.y))
	player_material.set_shader_parameter("root_offset_y", -player_sprite.position.y)
	player_material.set_shader_parameter("form_shading", 0.0)
	player_sprite.material = player_material
	_visuals.register_sprite_material(player_material, rate)

	var held_material := ShaderMaterial.new()
	held_material.shader = WorldVisuals.SPRITE_SHADER
	held_material.set_shader_parameter("sprite_rect", Vector4(-24.0, -40.0, 48.0, 40.0))
	held_material.set_shader_parameter("form_shading", 0.08)
	player.held_visual.material = held_material
	_visuals.register_sprite_material(held_material, rate)

	_player_shadow = AnimatedSprite2D.new()
	_player_shadow.name = "ProjectedShadow"
	_player_shadow.sprite_frames = player_sprite.sprite_frames
	_player_shadow.centered = player_sprite.centered
	_player_shadow.offset = player_sprite.offset
	_player_shadow.z_as_relative = false
	_player_shadow.z_index = -2
	var root_local_y := -player_sprite.position.y
	var sprite_top := sprite_origin.y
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
	return _movement_ready and _storage_error.is_empty() and not _player_dead and not _game_over


## 玩家尚未入场或已阵亡时不占用地面掉落物的拾取优先权。
func _player_pickup_ground_pos() -> Vector2:
	return _player_ground_pos() if _can_player_collect_drops() else Vector2(INF, INF)


func _can_player_collect_drops() -> bool:
	return _movement_ready and not _player_dead and not _game_over


func _is_game_over() -> bool:
	return _game_over


func _is_ui_blocking(screen_position: Vector2) -> bool:
	if craft_panel.visible or full_map_overlay.visible or pause_menu.visible or _game_over:
		return true
	if hotbar.covers_screen_point(screen_position):
		return true
	if minimap_panel.is_visible_in_tree():
		var mm_local := minimap_panel.get_global_transform_with_canvas().affine_inverse() * screen_position
		if Rect2(Vector2.ZERO, minimap_panel.size).has_point(mm_local):
			return true
	return false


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
	_factory_system.invalidate_wire_paths()
	var fp := prop.placement.cells
	for cy in range(Generator.cell_to_chunk(fp.position).y, Generator.cell_to_chunk(fp.end - Vector2i.ONE).y + 1):
		for cx in range(Generator.cell_to_chunk(fp.position).x, Generator.cell_to_chunk(fp.end - Vector2i.ONE).x + 1):
			_map_system.mark_chunk_dirty(Vector2i(cx, cy))
	chunk_view.contact_layer.queue_redraw()
	if grid_overlay.visible:
		grid_overlay.queue_redraw()


## 读档或升级后从一级 Inspector 数值重新推导属性，绝不在上次结果上重复叠加。
## 这里只更新现有系统的实际输入，旧建筑与后续建造的同类建筑因此总是同步生效。
func _apply_levels() -> void:
	var wall_level := _progression.level(Progression.WALL)
	var power := _progression.level(Progression.POWER) - 1
	var logistics := _progression.level(Progression.TRANSPORT) - 1
	var production := _progression.level(Progression.PRODUCTION) - 1
	var guns := _progression.level(Progression.GUN) - 1
	_mining_system.stone_wall_health = Progression.wall_health_at(stone_wall_health, wall_level)
	_mining_system.pickaxe_damage = _pickaxe_damage_at(_progression.base_level)
	_mining_system.power_network_health = _network_health_at(power + 1)
	_mining_system.logistics_network_health = _network_health_at(logistics + 1)
	_power_system.apply_specs(power_range_cells + power * Progression.POWER_RANGE_STEP,
		generator_capacity + power * Progression.CAPACITY_STEP)
	var reach := logistics_range_cells + logistics * Progression.TRANSPORT_RANGE_STEP
	if reach > _logistics_system.logistics_range_cells:
		_logistics_system.extend_reach(reach)
	_farming_system.tree_farm_wood_output = tree_farm_wood_output + production * Progression.TREE_STEP
	_power_system.extractor_output = 1 + production * Progression.ORE_STEP
	_factory_system.bullet_batch_output = bullet_batch_output + production * Progression.BULLET_STEP
	_factory_system.brick_batch_output = brick_batch_output + production * Progression.BRICK_STEP
	# 工厂按完整批次入库。高等级若仍使用固定缓冲上限，会出现永远装不下一批的停产。
	_factory_system.bullet_buffer_max = maxi(bullet_buffer_max, _factory_system.bullet_batch_output)
	_factory_system.brick_buffer_max = maxi(brick_buffer_max, _factory_system.brick_batch_output)
	_factory_system.turret_bullet_damage = turret_bullet_damage + guns * Progression.DAMAGE_STEP


## 应用等级和升级预览共用这个公式。每次从一级耐久重新计算，读档不会重复累加。
func _network_health_at(device_level: int) -> int:
	return network_base_health + (device_level - 1) * network_health_per_level


## 镐子随主基地等级变强，即使墙门类别还未升级。保留小数，让同级石墙和镐击
## 以相同倍率成长，从而保持完好同级墙门的基础拆除次数。
func _pickaxe_damage_at(base_level: int) -> float:
	var initial_wall_health := maxi(1, stone_wall_health)
	var scaled_wall_health := Progression.wall_health_at(initial_wall_health, base_level)
	return float(pickaxe_damage) * (float(scaled_wall_health) / initial_wall_health)


## 直接读取正在使用的值，显示本级与下级差异。仓库显示总容量，含分基地提供的格子。
func _level_effect(group: String) -> String:
	match group:
		Progression.BASE:
			return "耐久上限  %d → %d\n仓库格数  %d → %d\n单次镐击  %.2f → %.2f" % [
				_base_hp_limit(), _base_hp_limit() + Progression.HP_STEP, _base_inventory.slots.size(),
				_base_inventory.slots.size() + Progression.SLOTS_STEP,
				_mining_system.pickaxe_damage, _pickaxe_damage_at(_progression.base_level + 1)]
		Progression.WALL:
			var next_level := _progression.level(Progression.WALL) + 1
			return "石墙与城门\n耐久上限  %d → %d\n升级回满耐久" % [
				_mining_system.stone_wall_health, Progression.wall_health_at(stone_wall_health, next_level)]
		Progression.TRANSPORT:
			var reach := _logistics_system.logistics_range_cells
			return "直连距离  %d → %d 格\n耐久上限  %d → %d" % [
				reach, reach + Progression.TRANSPORT_RANGE_STEP, _mining_system.logistics_network_health,
				_network_health_at(_progression.level(Progression.TRANSPORT) + 1)]
		Progression.PRODUCTION:
			var wood := _farming_system.tree_farm_wood_output
			var ore := _power_system.extractor_output
			var bullets := _factory_system.bullet_batch_output
			var bricks := _factory_system.brick_batch_output
			return "每批产量\n树场 %d → %d   采矿机 %d → %d\n子弹厂 %d → %d   砖厂 %d → %d" % [
				wood, wood + Progression.TREE_STEP, ore, ore + Progression.ORE_STEP,
				bullets, bullets + Progression.BULLET_STEP, bricks, bricks + Progression.BRICK_STEP]
		Progression.POWER:
			var radius := _power_system.power_range_cells
			var capacity := _power_system.generator_capacity
			return "特斯拉半径  %.1f → %.1f 格\n每台发电机  %d → %d 台设备\n耐久上限  %d → %d" % [
				radius, radius + Progression.POWER_RANGE_STEP, capacity, capacity + Progression.CAPACITY_STEP,
				_mining_system.power_network_health, _network_health_at(_progression.level(Progression.POWER) + 1)]
		Progression.GUN:
			var damage := _factory_system.turret_bullet_damage
			return "机枪塔单发伤害\n%.1f → %.1f" % [damage, damage + Progression.DAMAGE_STEP]
	return ""


## 页面可能已经打开很久。点击时重新核对距离、等级、经验及仓库，先把下一份完整快照
## 写入 player.save，再切换内存数据。扣料、升级和扩容之间不产生独立自动存档。
func _try_upgrade(group: String) -> bool:
	if not craft_panel.visible or not _can_reach_base() or not _can_write_live_state():
		return false
	if not _progression.blocked_reason(group, _base_inventory).is_empty():
		return false
	var costs := _progression.costs(group)
	var extra := Progression.SLOTS_STEP if group == Progression.BASE else 0
	var plan := _base_inventory.preview_upgrade(costs, _base_inventory.slots.size() + extra)
	if plan.is_empty():
		return false
	var next := _progression.preview(group)
	if _save.write_player_state(hotbar.inventory.serialize(), hotbar.selected_index, plan["serialized"],
			_territory_system.serialize_sub_bases(), _player_ground_pos(), next) != OK:
		_hold_for_save_retry()
		return false
	_progression.deserialize(next)
	if group == Progression.BASE:
		_main_base_health = float(_base_hp_limit())
		_regen_credit = 0.0
	_apply_levels()
	if group != Progression.BASE:
		_mining_system.restore_upgraded_group(group)
	_suppress_player_autosave = true
	_base_inventory.apply_resized_slots(plan["retained"])
	_suppress_player_autosave = false
	for id: StringName in costs:
		_base_inventory.item_consumed.emit(id, costs[id])
	if group == Progression.BASE:
		_save_combat_state()
	InterfaceAudio.play_upgrade()
	return true


func _load_or_init_player_state() -> bool:
	var player_state := _save.read_player_state()
	if _save.last_code != OK:
		_stop_for_storage_error()
		return false
	if player_state.is_empty():
		# 新世界首次进入：发放初始镐子并写入首份 player.save（含空基地仓库、空分基地与出生逻辑站位）。
		hotbar.inventory.try_insert(PICKAXE, 1)
		_progression.initialize_territory_record(_territory_system.get_territory_area())
		if _save.write_player_state(hotbar.inventory.serialize(), hotbar.selected_index, _base_inventory.serialize(), _territory_system.serialize_sub_bases(), _player_ground_pos(), _progression.serialize()) != OK:
			_stop_for_storage_error()
			return false
	else:
		# 等级先于仓库恢复，扩展槽位中的物品也要参与反序列化。
		if not _progression.deserialize(player_state["progression"]):
			_save.last_code = ERR_FILE_CORRUPT
			_save.last_error = "基地等级或经验存档内容无效"
			_stop_for_storage_error()
			return false
		var saved_slots: Array = player_state["slots"]
		if not hotbar.inventory.deserialize(saved_slots, ItemRegistry.get_item):
			_save.last_code = ERR_FILE_CORRUPT
			_save.last_error = "玩家物品栏存档内容无效"
			_stop_for_storage_error()
			return false
		var saved_sub_bases: Array = player_state["sub_bases"]
		if not saved_sub_bases.is_empty():
			if not _territory_system.deserialize_sub_bases(saved_sub_bases):
				_save.last_code = ERR_FILE_CORRUPT
				_save.last_error = "分基地存档内容无效"
				_stop_for_storage_error()
				return false
		# 老存档缺历史纪录时，用已恢复的领土作为纪录起点，不在读档时发奖励。
		_progression.initialize_territory_record(_territory_system.get_territory_area())
		var saved_base_slots: Array = player_state["base_slots"]
		# 调低每级容量时仍保留旧档已存物资，避免 deserialize 截掉末尾非空槽。
		var storage_size := _storage_size(_territory_system.sub_base_count())
		for i in range(saved_base_slots.size() - 1, storage_size - 1, -1):
			if saved_base_slots[i] != null:
				storage_size = i + 1
				break
		_base_inventory.resize_slots(storage_size)
		if not saved_base_slots.is_empty() and not _base_inventory.deserialize(saved_base_slots, ItemRegistry.get_item):
			_save.last_code = ERR_FILE_CORRUPT
			_save.last_error = "基地仓库存档内容无效"
			_stop_for_storage_error()
			return false
		hotbar.select_slot(player_state["selected_index"])
		if bool(player_state.get("has_player_pos", false)):
			var saved_pos: Vector2 = player_state["player_pos"]
			_apply_saved_player_position(saved_pos)
	return true


## 在读档初始化流送窗口之前，将显示原点、玩家脚底坐标与相机帧位置恢复到上次保存的逻辑位置。
func _apply_saved_player_position(saved_ground: Vector2) -> void:
	var cell_f := saved_ground / float(Generator.CELL_SIZE)
	var saved_cell := Vector2i(floori(cell_f.x), floori(cell_f.y))
	_origin_chunk = Generator.cell_to_chunk(saved_cell)
	player.position = _projection.ground_to_view(saved_ground - _local_origin_pixels())
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	_camera_current = player.position + _camera_framing
	_camera_previous = _camera_current
	camera.position = _camera_current
	camera.reset_physics_interpolation()
	_update_camera()
	_sync_player_shadow()


## 可选子系统存档用同一个失败入口。缺文件是合法旧档，格式损坏时停止初始化并保留原档。
func _load_optional_state(reader: Callable, deserialize: Callable, invalid_message: String) -> bool:
	var state: Dictionary = reader.call()
	if _save.last_code != OK:
		_stop_for_storage_error()
		return false
	if not state.is_empty() and not bool(deserialize.call(state)):
		_save.last_code = ERR_FILE_CORRUPT
		_save.last_error = invalid_message
		_stop_for_storage_error()
		return false
	return true


func _restore_logistics(state: Dictionary) -> bool:
	return _logistics_system.deserialize(state, ItemRegistry.get_item)


func _restore_combat_state(state: Dictionary) -> bool:
	var hp_val := float(state.get("main_base_health", _base_hp_limit()))
	_main_base_health = clampf(hp_val, 1.0, float(_base_hp_limit()))
	_enemies_killed = maxi(_progression.credited_kills, int(state.get("enemies_killed", 0)))
	_progression.credit_to(_enemies_killed)
	if bool(state.get("pending_respawn", false)):
		_player_dead = true
		_respawn_timer = clampf(float(state.get("respawn_remaining", respawn_delay_seconds)), 0.5, maxf(1.0, respawn_delay_seconds))
		_respawn_blocked_message = ""
	return true


## 电网以存档中的绝对格为准，进入世界时只安排恢复任务，真正的扫描分摊到后续帧。
func _load_power_state() -> bool:
	var state := _save.read_power_state()
	if _save.last_code != OK or _power_system.begin_restore(_save, state) != OK:
		_stop_for_storage_error()
		return false
	return true


## 新建、读档、升级与分基地建拆使用同一套仓库容量公式。
func _storage_size(sub_count: int) -> int:
	return BASE_STORAGE_SLOTS + _progression.storage_bonus() + sub_count * sub_base_bonus_slots


func _base_hp_limit() -> int:
	return _progression.health_limit(main_base_max_health)


## 读档、建造和拆除分基地共用同一个变更信号，领地统计无需每帧扫描。
func _refresh_territory_label() -> void:
	territory_label.text = "领土 %d 格" % _territory_system.get_territory_area()


func _on_bases_changed() -> void:
	_refresh_territory_label()
	if not _applying_sub_base_tx:
		var target_slots := _storage_size(_territory_system.sub_base_count())
		var overflow := _base_inventory.resize_slots(target_slots)
		if not overflow.is_empty() and is_inside_tree():
			var drop_cell := world_cell_at_view(player.position)
			for stack in overflow:
				if stack != null and stack.item != null and stack.amount > 0:
					_drop_system.spawn_drop(drop_cell, stack.item, stack.amount)
	_logistics_system.on_bases_changed()
	# 先更新机枪的运行状态，再让电网重分配并刷新工厂。读档时会按恢复后的领土复算。
	_factory_system.on_territory_changed()
	_power_system.on_territory_changed()
	if grid_overlay.visible:
		grid_overlay.queue_redraw()
	if not _applying_sub_base_tx:
		_save_player_state()


## 分基地清单、仓库容量和扩张奖励一并预演，作为同一笔建造事务写入。
func _prepare_sub_base_change(cell: Vector2i, adding: bool) -> Dictionary:
	var sub_cells := _territory_system.get_sub_base_cells()
	if adding:
		if not sub_cells.has(cell):
			sub_cells.append(cell)
	else:
		sub_cells.erase(cell)
	sub_cells.sort()
	var serialized_subs: Array = []
	for sc in sub_cells:
		serialized_subs.append([sc.x, sc.y])
	var target_slots := _storage_size(sub_cells.size())
	var preview := _base_inventory.preview_resize_slots(target_slots)
	return {
		"cell": cell,
		"adding": adding,
		"retained": preview["retained"],
		"overflow": preview["overflow"],
		"overrides": {
			"sub_bases": serialized_subs,
			"base_slots": preview["serialized"],
			"progression": _progression.preview_territory_expansion(
				_territory_system.preview_expanded_territory_area(cell)) if adding else _progression.serialize(),
		},
	}


## 事务落盘后同步领地、仓库与经验。经验提示和音效只在真正跨档并写盘成功后触发。
func _apply_sub_base_change(plan: Dictionary, drop_overflow: bool) -> void:
	var cell: Vector2i = plan["cell"]
	var adding := bool(plan.get("adding", false))
	var retained: Array[Inventory.Stack] = plan["retained"]
	var overflow: Array[Inventory.Stack] = plan["overflow"]
	var previous_xp := _progression.xp
	var overrides: Dictionary = plan["overrides"]
	_progression.deserialize(overrides["progression"])
	_suppress_player_autosave = true
	_applying_sub_base_tx = true
	_base_inventory.apply_resized_slots(retained)
	if adding:
		_territory_system.register_sub_base(cell)
	else:
		_territory_system.unregister_sub_base(cell)
	_applying_sub_base_tx = false
	_suppress_player_autosave = false
	var earned_xp := _progression.xp - previous_xp
	if earned_xp > 0:
		# 领土提示放在面积下方，避免被同一时刻的守夜告警覆盖。
		territory_notice.text = "领土新纪录 %d 格 · +%d 经验" % [_progression.territory_record_area, earned_xp]
		territory_notice.show()
		territory_notice_timer.start()
		InterfaceAudio.play_upgrade()
		if craft_panel.visible:
			craft_panel.refresh_upgrades()
	if drop_overflow and not overflow.is_empty() and is_inside_tree():
		for stack in overflow:
			if stack != null and stack.item != null and stack.amount > 0:
				_drop_system.spawn_drop(cell, stack.item, stack.amount)


func _on_player_state_changed() -> void:
	if _suppress_player_autosave:
		return
	_save_player_state()


## 建造事务提交已原子写入 player.save；同步内存库存时抑制一次信号回写，避免重复写盘。
func _apply_player_build_payment(payment: Inventory.BuildPayment) -> void:
	_suppress_player_autosave = true
	hotbar.inventory.apply_build_payment(payment)
	_suppress_player_autosave = false


func _on_hotbar_selection_changed(_index: int) -> void:
	_save_player_state()


func _save_player_state() -> void:
	if not _can_write_live_state():
		return
	if _save.write_player_state(
		hotbar.inventory.serialize(),
		hotbar.selected_index,
		_base_inventory.serialize(),
		_territory_system.serialize_sub_bases(),
		_player_ground_pos(),
		_progression.serialize()
	) != OK:
		_hold_for_save_retry()


func _on_logistics_topology_changed() -> void:
	_save_logistics_state()


func _save_logistics_state() -> void:
	if not _can_write_live_state():
		return
	var payload := _logistics_system.serialize()
	_logistics_save_timer = -1.0
	if _save.write_logistics_state(payload["nodes"], payload["next_order_id"]) != OK:
		_hold_for_save_retry()


func _on_farming_state_changed() -> void:
	_save_farming_state()


func _save_farming_state() -> void:
	if not _can_write_live_state():
		return
	var payload := _farming_system.serialize()
	_farming_save_timer = -1.0
	if _save.write_farming_state(payload["saplings"], payload["farms"]) != OK:
		_hold_for_save_retry()


func _on_factory_state_changed() -> void:
	_save_factory_state()


func _save_factory_state() -> void:
	if not _can_write_live_state():
		return
	var payload := _factory_system.serialize()
	_factory_save_timer = -1.0
	if _save.write_factory_state(payload["factories"], payload["turrets"], payload["unprotected_walls"]) != OK:
		_hold_for_save_retry()


## 旧档扫描未完成时保留原有的电网存档，避免用只含部分设备的快照覆盖它。
func _save_power_state() -> void:
	if not _can_write_live_state() or not _power_system.is_restore_complete():
		return
	_power_save_timer = -1.0
	if _save.write_power_state(_power_system.serialize()) != OK:
		_hold_for_save_retry()


func _save_map_state() -> void:
	if not _can_write_live_state():
		return
	var started := Time.get_ticks_usec()
	_map_save_timer = -1.0
	if _save.write_map_state(_map_system.serialize()) != OK:
		_hold_for_save_retry()
	_peak_map_save = maxi(_peak_map_save, Time.get_ticks_usec() - started)


func _save_production_stats() -> void:
	if not _can_write_live_state():
		return
	_stats_save_timer = -1.0
	if _save.write_production_stats(_production_stats.serialize()) != OK:
		_hold_for_save_retry()


func _save_time_state() -> void:
	if not _can_write_live_state():
		return
	_time_save_timer = -1.0
	if _save.write_time_state(_day_night.day_count, _day_night.time_hours) != OK:
		_hold_for_save_retry()


func _save_combat_state() -> void:
	if not _can_write_live_state():
		return
	_combat_save_timer = -1.0
	if _save.write_combat_state(_main_base_health, _enemies_killed, _player_dead, _respawn_timer) != OK:
		_hold_for_save_retry()


func _can_write_live_state() -> bool:
	# 无法读入的新区块从未加入活动状态。允许把已经验证的世界状态保存后退出，
	# 此处只写子系统存档，待回滚的建造例外，必须先恢复其区块和扣料；游戏结束后不覆盖原档。
	return _player_save_ready and not _save.build_recovery_pending and _save_write_error.is_empty() and not _game_over and _main_base_health > 0.0


## 自动保存和手动保存走同一失败入口。暂停模拟以保留现场，修好存储条件后可以重试整次保存。
func _hold_for_save_retry() -> void:
	_save_write_error = _save.last_error
	push_error(_save_write_error)
	if not pause_menu.visible:
		craft_panel.hide()
		full_map_overlay.hide()
		_open_pause_menu()
	pause_menu.show_status(_save_write_error, true)


## 已回滚的施工也要给玩家提示。若回滚未完成，重试保存会先恢复原区块再保存其他进度。
func _on_build_storage_error() -> void:
	if _save.build_recovery_pending:
		_stop_for_storage_error()
	_hold_for_save_retry()


## 集中将玩家状态/站位、物流、农业、工业、探索位图、产量统计、昼夜时间与世界元数据全量写入磁盘。
func save_all_state() -> bool:
	if not _player_save_ready:
		return false
	if _save.build_recovery_pending:
		if _save.recover_build_transaction() != OK:
			_hold_for_save_retry()
			return false
		_storage_error = ""
		set_physics_process(true)
		player.set_physics_process(_movement_ready)
	_save_write_error = ""
	_save_player_state()
	_save_logistics_state()
	_save_farming_state()
	_save_factory_state()
	_save_power_state()
	_save_map_state()
	_save_production_stats()
	_save_time_state()
	_save_combat_state()
	if _can_write_live_state() and _save.touch_world_metadata() != OK:
		_hold_for_save_retry()
	return _can_write_live_state()


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or _exiting_world:
		return
	# 直接点击窗口关闭按钮（大退）不自动保存；仅还原树状态并退出，显式保存走暂停菜单「保存」或「退出」。
	_exiting_world = true
	var tree := get_tree()
	if tree != null:
		tree.paused = false
		tree.set_auto_accept_quit(true)
		tree.quit()


func _exit_tree() -> void:
	_stream_worker.stop()
	var tree := get_tree()
	if tree != null:
		tree.paused = false
		tree.set_auto_accept_quit(true)
	# 退出通知和菜单在节点仍可用时保存。这里的子节点已开始退树，只还原 SceneTree 设置。


## 供工厂、仓库等建筑共用的占地校验（requires_floor 为 true 时要求占地内全部铺有地板）。
func can_place_building(footprint: Rect2i, requires_floor: bool) -> bool:
	return _build_system.can_place_building(footprint, requires_floor)


func _local_origin_pixels() -> Vector2:
	return Vector2(_origin_chunk * Generator.PIXELS)


func _player_ground_pos() -> Vector2:
	return _local_origin_pixels() + _projection.view_to_ground(player.position)


func _on_viewport_size_changed() -> void:
	_refresh_streaming_windows()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_F3:
		grid_overlay.visible = not grid_overlay.visible
		grid_overlay.queue_redraw()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F4:
		_depth_toggle_queued = not _depth_toggle_queued
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F7:
		if time_scale < 15.0:
			time_scale = 30.0
		elif time_scale < 90.0:
			time_scale = 120.0
		else:
			time_scale = 1.0
		_day_night.time_scale = time_scale
		_apply_day_night_lighting(false)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F8:
		_day_night.add_hours(2.0)
		_apply_day_night_lighting(true)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_M:
		if _is_interaction_ready() and not pause_menu.visible:
			_toggle_full_map()
			get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_Q:
		if _is_interaction_ready() and not craft_panel.visible and not full_map_overlay.visible and not pause_menu.visible:
			_try_drop_held_item_one()
			_q_held = true
			_q_repeat_timer = maxf(0.05, drop_key_initial_delay)
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _game_over:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if full_map_overlay.visible:
			_close_full_map()
			get_viewport().set_input_as_handled()
			return
		if craft_panel.visible:
			craft_panel.hide()
			get_viewport().set_input_as_handled()
			return
		if not pause_menu.visible:
			_open_pause_menu()
			get_viewport().set_input_as_handled()
			return
	if not event is InputEventMouseButton or not event.pressed or craft_panel.visible or full_map_overlay.visible or pause_menu.visible:
		return
	if not _is_interaction_ready() or _is_ui_blocking(event.position):
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if _can_reach_base() and _mouse_hits_base(event.position):
			_mining_system.cancel_input()
			hover_tooltip.clear_hover()
			craft_panel.open_panel()
			get_viewport().set_input_as_handled()
		elif _try_handle_right_click_structure(event.position):
			get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		_mining_system.handle_left_pressed(event.position)
		get_viewport().set_input_as_handled()


func _open_pause_menu() -> void:
	_mining_system.cancel_input()
	_q_held = false
	hover_tooltip.clear_hover()
	world_audio.stop_walking()
	MusicManager.fade_out_for_overlay()
	var title_name := _save.world_name if not _save.world_name.is_empty() else "世界 #%d" % seed_value
	var detail := "种子 %d · 第 %d 天 %s" % [seed_value, _day_night.day_count, _day_night.format_clock()]
	pause_menu.open_menu(title_name, detail)
	get_tree().paused = true


func _resume_from_pause() -> void:
	if not _save_write_error.is_empty():
		pause_menu.show_status("请先重试保存。\n%s" % _save_write_error, true)
		return
	# 暂停期间没有渲染世界帧，恢复时重新取样，避免把停留菜单的时间记为卡顿。
	_last_frame_usec = 0
	pause_menu.close_menu()
	get_tree().paused = false
	if not full_map_overlay.visible:
		MusicManager.release_overlay_mute()


func _on_pause_save_pressed() -> void:
	if save_all_state():
		var clock_str := Time.get_time_string_from_system()
		if _storage_error.is_empty():
			pause_menu.show_status("已保存 · %s" % clock_str, false)
		else:
			pause_menu.show_status("已保存，区块加载仍暂停\n%s" % _storage_error, true)
	else:
		pause_menu.show_status(_save_failure_message(), true)


func _save_failure_message() -> String:
	if not _save_write_error.is_empty():
		return _save_write_error
	return _storage_error if not _storage_error.is_empty() else "加载中，暂不能保存"


## 未完成读档时没有可安全保存的游戏进度，可以返回菜单。已进入的世界必须保存成功后才能退出。
func _prepare_world_exit() -> bool:
	if not _player_save_ready or save_all_state():
		return true
	if not pause_menu.visible:
		_open_pause_menu()
	pause_menu.show_status(_save_failure_message(), true)
	return false


func _on_pause_exit_pressed() -> void:
	if not _prepare_world_exit():
		return
	_exiting_world = true
	MusicManager.fade_out_for_transition()
	var error := get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	if error != OK:
		_exiting_world = false
		MusicManager.enter_world()
		pause_menu.show_status("无法返回开始界面（%s）" % error_string(error), true)


func _try_handle_right_click_structure(screen_position: Vector2) -> bool:
	var cell := world_cell_at_screen(screen_position)
	if not _mining_system.can_reach_cell(cell):
		return false
	var st := _build_system.get_structure_view(cell)
	if st == null:
		return false
	if BuildSystem.is_factory_structure(st.structure_id):
		if _factory_system.toggle_factory_paused(st.cell):
			_update_hover_tooltip(0.0)
			return true
	elif st.structure_id == BuildSystem.StructureId.STONE_WALL or st.structure_id == BuildSystem.StructureId.SAFE_GATE:
		if _factory_system.toggle_wall_protection(st.cell):
			_update_hover_tooltip(0.0)
			return true
	return false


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
	var cell := world_cell_at_screen(screen_position)
	var st := _build_system.get_structure_view(cell)
	if st != null and st.structure_id == BuildSystem.StructureId.SUB_BASE:
		return _mining_system.can_reach_cell(cell)
	if _spawn_base == null:
		return false
	if Generator.BASE_FOOTPRINT.has_point(cell):
		return _mining_system.can_reach_local_ground(_local_ground(Generator.BASE_CENTER))
	# 点击主信标立绘时撤销相机、近大远小和放大倍率，检查本体非透明像素。
	var sprite_position := _base_beacon_screen_transform().affine_inverse() * screen_position
	if _spawn_base.beacon.get_rect().has_point(sprite_position) and _spawn_base.beacon.is_pixel_opaque(sprite_position):
		return _mining_system.can_reach_local_ground(_local_ground(Generator.BASE_CENTER))
	return false


func _can_reach_base() -> bool:
	if not _is_interaction_ready():
		return false
	return _territory_system.can_player_reach_any_base(_player_ground_pos(), interaction_range_cells * Generator.CELL_SIZE)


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
		"biome": _generator.biome_at(world_cell),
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
		var owner_chunk := data
		if not Rect2i(data.origin, Vector2i.ONE * Generator.SIDE).has_point(root):
			owner_chunk = _cached_or_saved_chunk(Generator.cell_to_chunk(root))
			if owner_chunk == null and _save.last_code != OK:
				push_error(_save.last_error)
				return {}
		if owner_chunk == null or not owner_chunk.removed_nature.has(_local_index(root - owner_chunk.origin)):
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


## 玩家在窗口内圈走动时沿用原中心。进入外圈后移到玩家处，重新获得完整的前后余量。
## 极大的视口可能提前看到外侧。此时也要让数据窗口覆盖画面和碰撞所需的区块。
func _refresh_data_window(required_views: Rect2i, force_center: bool) -> bool:
	var edge_chunks := clampi(data_recenter_edge_chunks, 1, DATA_RADIUS)
	if (not force_center and _data_window.has_area()
			and _data_window.grow(-edge_chunks).has_point(_player_chunk)
			and _data_window.encloses(required_views)):
		return false
	var padding := Vector2i.ONE * DATA_RADIUS
	var next_window := Rect2i(_player_chunk - padding, Vector2i.ONE * DATA_SIDE)
	var moved := next_window != _data_window
	_data_window = next_window
	_evict_out_of_window_data()
	return moved


## 先让数据窗口覆盖近场，随后按需排队。出生、走路、视口变化和传送共用此入口。
func _refresh_streaming_windows(force_data_center: bool = false) -> void:
	if _generator == null:
		return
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
	# 玩家可能位于当前所在区块边缘，追加 0.5 区块偏心补偿，避免某侧预载余量缩水导致露边。
	var need := (flat_half_view + view_padding) / chunk_extent + Vector2(0.5, 0.5)
	var cull_padding := flat_half_view - half_view + Vector2.ONE * art_margin
	_refresh_perspective_bounds(cull_padding)
	var radius := Vector2i(
		clampi(ceili(need.x), minimum_view_radius, DATA_RADIUS),
		clampi(ceili(need.y), minimum_view_radius, DATA_RADIUS))
	var window := Rect2i(_player_chunk - radius, radius * 2 + Vector2i.ONE)
	var data_window_moved := _refresh_data_window(window, force_data_center)
	var view_window_moved := window != _view_window
	if not view_window_moved and not data_window_moved:
		return
	_view_window = window
	var retained := _view_window.grow(VIEW_RETENTION_CHUNKS).intersection(_data_window)
	if _mount != null and not _view_window.has_point(_mount_coord):
		_cancel_mount()
	_retire_queue.clear()
	for coordinate: Vector2i in _active:
		if not retained.has_point(coordinate):
			_retire_queue.append(coordinate)
	# 仅重排还缺少的数据，屏内优先，外围按距玩家的圈数排列。
	if data_window_moved or not _data_queue.is_empty():
		_data_queue = _farthest_first(_data_window, _data, window)
	_view_queue = _farthest_first(_view_window, _active, _screen_chunk_rect())
	if _mount != null:
		_view_queue.erase(_mount_coord)


func _farthest_first(window: Rect2i, existing: Dictionary, priority_window: Rect2i = Rect2i()) -> Array[Vector2i]:
	# 数据窗口可能尚未重定中心，玩家到窗口最远一角最多相距 DATA_SIDE - 1。
	# 直接按距离入桶，免去跨区时对几百个坐标反复调用 GDScript 比较器。
	var buckets: Array[Array] = []
	for i in range(DATA_SIDE * 2):
		buckets.append([])
	for y in range(window.position.y, window.end.y):
		for x in range(window.position.x, window.end.x):
			var coordinate := Vector2i(x, y)
			if existing.has(coordinate):
				continue
			var rank := _ring(coordinate - _player_chunk)
			if not priority_window.has_point(coordinate):
				rank += DATA_SIDE
			buckets[rank].append(coordinate)
	var result: Array[Vector2i] = []
	for i in range(buckets.size() - 1, -1, -1):
		for coord: Vector2i in buckets[i]:
			result.append(coord)
	return result


func _ring(delta: Vector2i) -> int:
	return maxi(absi(delta.x), absi(delta.y))


## 物理帧只更新待办清单。这里按期限接收纯数据，分批建立场景并回收旧块。
## 每一段均允许先完成一个最小单位，避免低帧率设备永远卡在队首。
func _advance_streaming() -> bool:
	var start := Time.get_ticks_usec()
	var deadline := start + data_budget_usec
	if _background_ready:
		if not _accept_stream_results(deadline):
			return false

	var now := Time.get_ticks_usec()
	if now < deadline and (not _retired_data.is_empty() or not _retire_queue.is_empty()):
		for i in range(mini(data_chunks_per_frame, _retired_data.size())):
			_retired_data.pop_back()
			if Time.get_ticks_usec() >= deadline:
				break
		_peak_retire = maxi(_peak_retire, Time.get_ticks_usec() - now)
	var mount_pending := _mount != null or not _view_queue.is_empty()
	var reserve_for_mount := _movement_ready and mount_pending and _retired_view_last_frame
	_retired_view_last_frame = false
	if not reserve_for_mount and not _retire_queue.is_empty() and Time.get_ticks_usec() < deadline:
		# 不在跨区块的物理帧中成排销毁节点。掉头时清单会按新窗口重算。
		var old: Vector2i = _retire_queue.pop_back()
		if _active.has(old):
			_remove_view(old)
			_retired_view_last_frame = true
		_peak_retire = maxi(_peak_retire, Time.get_ticks_usec() - now)
	now = Time.get_ticks_usec()
	if now < deadline and mount_pending and not (_movement_ready and _retired_view_last_frame):
		var mount_until := mini(deadline, now + mount_budget_usec) if _movement_ready else deadline
		_advance_mounts(mount_until)
		_peak_mount = maxi(_peak_mount, Time.get_ticks_usec() - now)
	# 先用就绪数据挂载，再启动同步回退，避免单次生成超时导致开局一直等完 529 块。
	if not _background_ready and Time.get_ticks_usec() < deadline:
		for i in range(data_chunks_per_frame):
			if _data_queue.is_empty():
				break
			var coord: Vector2i = _data_queue.back()
			if not _data.has(coord) and not _load_streaming_chunk(coord):
				return false
			_data_queue.pop_back()
			if Time.get_ticks_usec() >= deadline:
				break
	if _movement_ready and _map_system.has_pending_bake() and Time.get_ticks_usec() < deadline:
		_advance_map_bake()
	if _background_ready:
		_feed_stream_worker()
	_peak_stream = maxi(_peak_stream, Time.get_ticks_usec() - start)
	return true


## 主线程不等待后台。最多预投两帧的数据量，跨窗口时旧任务不会长时间占据队首。
func _feed_stream_worker() -> void:
	while _stream_worker.count() < data_chunks_per_frame * 2 and not _data_queue.is_empty():
		var coord: Vector2i = _data_queue.pop_back()
		if not _data.has(coord) and not _stream_worker.has(coord):
			_stream_worker.submit(coord)


func _accept_stream_results(deadline: int) -> bool:
	for i in range(data_chunks_per_frame):
		var job := _stream_worker.take_ready()
		if job == null:
			break
		_peak_worker = maxi(_peak_worker, job.elapsed_usec)
		var coord := job.coord
		var needed := _data_window.has_point(coord) and not _data.has(coord)
		# 同格写盘、传送和回头都可能使旧读失效。地图专用副本不能绕过旧档补石流程。
		if job.cancelled or job.for_map:
			if needed and not _data_queue.has(coord):
				_data_queue.append(coord)
			if job.for_map and not job.cancelled and not needed and not _data.has(coord):
				if job.code != OK:
					push_warning(job.message)
				_map_system.finish_bake(coord, job.data)
		elif needed:
			if job.code != OK:
				_save.last_code = job.code
				_save.last_error = job.message
				_stop_for_storage_error()
				return false
			if not _commit_stream_data(coord, job.data, job.generated, job.retrofit):
				_data_queue.append(coord)
				return false
		if Time.get_ticks_usec() >= deadline:
			break
	return true


## 历史地图每次只补一张缩略图。窗口内复用同一份数据，窗口外只借用后台结果，不污染世界缓存。
func _advance_map_bake() -> void:
	var coord := _map_system.next_bake_coord()
	if _data.has(coord):
		_map_system.finish_bake(coord, _data[coord])
	elif not _data_window.has_point(coord):
		if _background_ready:
			if _stream_worker.count() < data_chunks_per_frame * 2:
				_stream_worker.submit(coord, true)
		else:
			var data := _save.read_chunk(coord)
			if data == null and _save.last_code == OK:
				data = _generator.generate_chunk(coord)
			_map_system.finish_bake(coord, data)


## 视野内优先。已经开始的区块可跨帧续装，未挂载完整前不会放行边界碰撞。
func _advance_mounts(deadline: int) -> void:
	var screen := _screen_chunk_rect()
	# 出生时仍按原上限准备画面；平时只推进一个区块，避免一次提交两套地表和碰撞。
	var limit := 1 if _movement_ready else view_chunks_per_frame
	for i in range(limit):
		if _mount == null:
			var selected := -1
			for j in range(_view_queue.size() - 1, -1, -1):
				var coord := _view_queue[j]
				if not _data.has(coord) or _active.has(coord):
					continue
				if selected == -1:
					selected = j
				if screen.has_point(coord):
					selected = j
					break
			if selected == -1:
				return
			var next := _view_queue[selected]
			_view_queue.remove_at(selected)
			var started := Time.get_ticks_usec()
			_begin_mount(next, _data[next])
			_peak_ground = maxi(_peak_ground, Time.get_ticks_usec() - started)
			# 地表贴图上传与大量精灵进入 Y 排序不要挤在同一帧。
			if _movement_ready or Time.get_ticks_usec() >= deadline:
				return
		if not _continue_mount(deadline) or Time.get_ticks_usec() >= deadline:
			return


## 真实帧间隔与脚本执行耗时分开计时。只每秒刷新一次数值，避免调试文字本身造成重复布局。
func _sample_streaming() -> void:
	var now := Time.get_ticks_usec()
	_peak_contacts = maxi(_peak_contacts, _contact_draw_usec)
	_contact_draw_usec = 0
	if _last_frame_usec > 0:
		_peak_frame = maxi(_peak_frame, now - _last_frame_usec)
	_last_frame_usec = now
	if _sample_start == 0:
		_sample_start = now
	if now - _sample_start < 1000000:
		return
	_timing_text = "峰值 ms  帧 %.1f  后台/块 %.1f  主流送 %.1f  装 %.1f  卸 %.1f  跨区 %.1f  边界 %.1f  探索 %.1f  地图存盘 %.1f" % [
		_peak_frame * 0.001, _peak_worker * 0.001, _peak_stream * 0.001, _peak_mount * 0.001,
		_peak_retire * 0.001, _peak_window * 0.001, _peak_boundary * 0.001, _peak_map * 0.001, _peak_map_save * 0.001]
	_timing_text += "\n地表 %.2f  物件 %.2f  完成挂载 %.2f  接触阴影 %.2f" % [
		_peak_ground * 0.001, _peak_objects * 0.001, _peak_publish * 0.001, _peak_contacts * 0.001]
	_peak_ground = 0
	_peak_objects = 0
	_peak_publish = 0
	_sample_start = now
	_peak_frame = 0
	_peak_worker = 0
	_peak_stream = 0
	_peak_mount = 0
	_peak_contacts = 0
	_peak_retire = 0
	_peak_window = 0
	_peak_map = 0
	_peak_map_save = 0
	_peak_boundary = 0


func _process(delta: float) -> void:
	_sample_streaming()
	_update_camera()
	if not _storage_error.is_empty():
		_update_atmosphere()
		_update_hud()
		return
	if not _advance_streaming():
		return
	if not _power_system.is_restore_complete():
		# 使用已有的分帧块数，直接复用在内存中的区块。远处只读数据，不创建场景节点。
		if _power_system.advance_restore(data_chunks_per_frame, _get_data_chunk, _build_system.find_power_roots) != OK:
			if _power_system.last_restore_write_failed:
				_hold_for_save_retry()
			else:
				_stop_for_storage_error()
			return
		if get_tree().paused:
			return
	_update_streaming_boundary()
	if not _movement_ready and _spawn_area_ready():
		_movement_ready = true
		if not _player_dead and not _game_over:
			player.set_physics_process(true)
	_update_day_night(delta)
	_update_atmosphere()
	_sync_player_shadow()
	_update_base_beam()
	_collect_player_drops()
	if _power_system.is_restore_complete():
		_power_system.advance(delta)
		# 即使没有工厂，开采器等用电设备的地线也要跟随相机投影和区块加载。
		if _power_system.has_supply_wires():
			factory_ground_wires.queue_redraw()
		_farming_system.advance(delta)
		_factory_system.advance(delta)
		_factory_system.advance_turret_combat(
			delta,
			_enemy_system.find_nearest_enemy_for_turret,
			_enemy_system.damage_enemy,
			_on_turret_shot
		)
	if not _game_over:
		_regenerate_main_base(delta)
		if _respawn_invuln_timer > 0.0:
			_respawn_invuln_timer = maxf(0.0, _respawn_invuln_timer - delta)
		if _player_dead:
			_respawn_timer = maxf(0.0, _respawn_timer - delta)
			_update_respawn_overlay()
			if _respawn_timer <= 0.0:
				_respawn_player_at_main_base()
		var player_vulnerable := _movement_ready and not _player_dead and _respawn_invuln_timer <= 0.0
		# 直接读取 Player 的生效配置，避免 Inspector 调速后仍使用旧值或重复计算纵向投影。
		_enemy_system.shadow_move_speed = player.move_speed * shadow_speed_multiplier
		_enemy_system.advance(delta, _day_night.day_count, _day_night.time_hours, _player_ground_pos(), player_vulnerable)
	if _game_over:
		return
	if alert_banner != null:
		alert_banner.advance(delta)
	if alert_vignette != null:
		alert_vignette.advance(delta)
	if snow_weather != null and _generator != null and player != null and camera != null:
		var player_cell: Vector2i = world_cell_at_view(player.position)
		var snow_w := _generator.biome_weights_at(player_cell).b
		var view_ext := Vector2(get_viewport_rect().size) / camera.zoom
		snow_weather.advance(delta, camera.get_screen_center_position(), view_ext, snow_w)
		MusicManager.update_world_context(_generator.biome_id_at(player_cell), _day_night.is_daytime())
	if _combat_save_timer >= 0.0:
		_combat_save_timer -= delta
		if _combat_save_timer <= 0.0:
			_save_combat_state()
	if _power_system.pop_save_dirty() and _power_save_timer < 0.0:
		_power_save_timer = LOGISTICS_SAVE_DEBOUNCE
	if _power_save_timer >= 0.0:
		_power_save_timer -= delta
		if _power_save_timer <= 0.0:
			_save_power_state()
	if _farming_system.pop_save_dirty() and _farming_save_timer < 0.0:
		_farming_save_timer = LOGISTICS_SAVE_DEBOUNCE
	if _farming_save_timer >= 0.0:
		_farming_save_timer -= delta
		if _farming_save_timer <= 0.0:
			_save_farming_state()
	if _factory_system.pop_save_dirty() and _factory_save_timer < 0.0:
		_factory_save_timer = LOGISTICS_SAVE_DEBOUNCE
	if _factory_save_timer >= 0.0:
		_factory_save_timer -= delta
		if _factory_save_timer <= 0.0:
			_save_factory_state()
	_logistics_system.advance(delta)
	if _logistics_system.pop_save_dirty() and _logistics_save_timer < 0.0:
		_logistics_save_timer = LOGISTICS_SAVE_DEBOUNCE
	if _logistics_save_timer >= 0.0:
		_logistics_save_timer -= delta
		if _logistics_save_timer <= 0.0:
			_save_logistics_state()
	_drop_system.advance(delta)
	_mining_system.advance(delta)
	var pad_preview := _mining_system.get_factory_pad_preview()
	if bool(pad_preview.get("visible", false)) or pad_preview != _last_pad_preview:
		_last_pad_preview = pad_preview
		factory_lines.queue_redraw()
	_process_q_drop_repeat(delta)
	var map_started := Time.get_ticks_usec()
	_update_map_exploration()
	_peak_map = maxi(_peak_map, Time.get_ticks_usec() - map_started)
	if _map_system.pop_save_dirty() and _map_save_timer < 0.0:
		_map_save_timer = MAP_SAVE_DEBOUNCE
	if _map_save_timer >= 0.0:
		_map_save_timer -= delta
		if _map_save_timer <= 0.0:
			_save_map_state()
	_production_stats.advance(delta)
	if _production_stats.pop_save_dirty() and _stats_save_timer < 0.0:
		_stats_save_timer = LOGISTICS_SAVE_DEBOUNCE
	if _stats_save_timer >= 0.0:
		_stats_save_timer -= delta
		if _stats_save_timer <= 0.0:
			_save_production_stats()
	_update_map_views(delta)
	if _teleport_fx_timer > 0.0:
		_teleport_fx_timer = maxf(0.0, _teleport_fx_timer - delta)
		power_arcs.queue_redraw()
	_update_hover_tooltip(delta)
	if grid_overlay.visible:
		grid_overlay.queue_redraw()
	_update_hud()


func _process_q_drop_repeat(delta: float) -> void:
	if not _q_held or not _is_interaction_ready() or craft_panel.visible or full_map_overlay.visible or pause_menu.visible:
		_q_held = false
		return
	if not Input.is_physical_key_pressed(KEY_Q):
		_q_held = false
		return
	_q_repeat_timer -= delta
	while _q_repeat_timer <= 0.0:
		_q_repeat_timer += maxf(0.03, drop_key_repeat_interval)
		if not _try_drop_held_item_one():
			_q_held = false
			break


func _try_drop_held_item_one() -> bool:
	var item := hotbar.get_selected_item()
	if item == null:
		return false
	var consumed := hotbar.inventory.try_consume_at(hotbar.selected_index, 1)
	if consumed == null:
		return false
	var origin_ground := _player_ground_pos()
	var dir := _pick_player_drop_direction(origin_ground)
	_drop_system.spawn_player_drop(origin_ground, consumed, dir, player_drop_pickup_delay)
	player.play_use(dir)
	return true


func _pick_player_drop_direction(origin_ground: Vector2) -> Vector2:
	var viewport := get_viewport()
	var mouse := viewport.get_mouse_position()
	if viewport.get_visible_rect().has_point(mouse) and not _is_ui_blocking(mouse):
		var visual_pos := get_canvas_transform().affine_inverse() * mouse
		var mouse_ground := _local_origin_pixels() + _projection.view_to_ground(_projection.unproject_drawn(visual_pos))
		var delta := mouse_ground - origin_ground
		if delta.length_squared() > 16.0:
			return delta.normalized()
	return Vector2(1.0 if player_sprite.flip_h else -1.0, -0.4 if player.facing_back else 0.4).normalized()


func _open_full_map() -> void:
	_mining_system.cancel_input()
	_q_held = false
	hover_tooltip.clear_hover()
	craft_panel.hide()
	_teleport_error = ""
	full_map_overlay.show()
	full_map_canvas.center_on_player()
	_refresh_full_map_status("")
	world_audio.stop_walking()
	MusicManager.fade_out_for_overlay()


func _close_full_map() -> void:
	if not full_map_overlay.visible:
		return
	full_map_overlay.hide()
	if not pause_menu.visible and not _game_over and not _exiting_world:
		MusicManager.release_overlay_mute()


func _toggle_full_map() -> void:
	if full_map_overlay.visible:
		_close_full_map()
	else:
		_open_full_map()


func _on_full_map_hover_changed(text: String) -> void:
	_refresh_full_map_status(text)


func _refresh_full_map_status(hover_text: String) -> void:
	if full_map_status == null:
		return
	if not _teleport_error.is_empty():
		full_map_status.text = _teleport_error
		return
	if not hover_text.is_empty():
		full_map_status.text = hover_text
		return
	var p_cell := world_cell_at_view(player.position)
	var cur := _territory_system.get_teleport_base_at(p_cell)
	if bool(cur.get("valid", false)):
		full_map_status.text = "%s · 点击其他基地传送" % String(cur["name"])
	else:
		full_map_status.text = "拖动 · 滚轮缩放"


func _update_map_views(delta: float) -> void:
	var p_ground := _player_ground_pos()
	var p_cell_float := p_ground / float(Generator.CELL_SIZE)
	var p_cell := Vector2i(floori(p_cell_float.x), floori(p_cell_float.y))
	var cur_base := _territory_system.get_teleport_base_at(p_cell)
	minimap_canvas.set_runtime_state(delta, p_cell_float, cur_base)
	full_map_canvas.set_runtime_state(delta, p_cell_float, cur_base)
	if full_map_overlay.visible and full_map_canvas._hovered_base.is_empty() and not full_map_canvas._hover_pixel_ready:
		_refresh_full_map_status("")


## 按当前帧实际相机视口四角的逆投影世界格矩形外扩一圈逐格点亮探索迷雾。
func _update_map_exploration() -> void:
	if not _movement_ready:
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var vis_rect := viewport.get_visible_rect()
	if vis_rect.size.x <= 0.0 or vis_rect.size.y <= 0.0:
		return
	var tl := world_cell_at_screen(vis_rect.position)
	var top_right := world_cell_at_screen(Vector2(vis_rect.end.x, vis_rect.position.y))
	var bl := world_cell_at_screen(Vector2(vis_rect.position.x, vis_rect.end.y))
	var br := world_cell_at_screen(vis_rect.end)
	var min_x := mini(mini(tl.x, top_right.x), mini(bl.x, br.x))
	var min_y := mini(mini(tl.y, top_right.y), mini(bl.y, br.y))
	var max_x := maxi(maxi(tl.x, top_right.x), maxi(bl.x, br.x))
	var max_y := maxi(maxi(tl.y, top_right.y), maxi(bl.y, br.y))
	var margin := maxi(0, map_explore_margin_cells)
	var reveal_rect := Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1).grow(margin)
	if reveal_rect == _last_explore_rect:
		return
	_last_explore_rect = reveal_rect
	_map_system.reveal_cell_rect(reveal_rect, mini(3, margin))


## 在基地之间执行跨区块安全瞬间传送：需位于主基地柱内或分基地 3 格内，目标基地优先落在安全通路格。
func teleport_to_base(base_info: Dictionary) -> void:
	if not _is_interaction_ready() or base_info.is_empty():
		return
	var p_cell := world_cell_at_view(player.position)
	var cur_base := _territory_system.get_teleport_base_at(p_cell)
	if not bool(cur_base.get("valid", false)):
		return
	if String(base_info.get("id", "")) == String(cur_base.get("id", "")):
		return
	_teleport_error = ""

	var target_is_main := bool(base_info.get("is_main", false))
	var target_base_cell := Vector2i.ZERO if target_is_main else (base_info["cell"] as Vector2i)
	var center_chunk := Generator.BASE_CHUNK if target_is_main else Generator.cell_to_chunk(target_base_cell)
	if not _preload_teleport_neighborhood(center_chunk):
		_evict_out_of_window_data()
		return

	var candidate: Variant = TerritorySystem.find_teleport_landing_cell(target_is_main, target_base_cell, _build_system.is_cell_blocked)
	if candidate == null:
		# 一次失败的跨地图预读不能扩大常驻窗口。已经落盘的新区块仍由原规则管理。
		_evict_out_of_window_data()
		_teleport_error = "传送失败，目标附近无空位"
		_refresh_full_map_status("")
		return
	var dest_cell: Vector2i = candidate
	var dest_chunk := Generator.cell_to_chunk(dest_cell)
	# 落脚格可跨过基地所在的区块边缘，补齐实际落点的邻区后才卸载原位置。
	if dest_chunk != center_chunk and not _preload_teleport_neighborhood(dest_chunk):
		_evict_out_of_window_data()
		return

	_close_full_map()
	craft_panel.hide()
	hover_tooltip.clear_hover()
	_mining_system.cancel_input()
	_q_held = false

	_cancel_mount()
	_origin_chunk = dest_chunk
	_player_chunk = dest_chunk
	_view_window = Rect2i()
	_view_queue.clear()
	for active_coord: Vector2i in _active.keys():
		_remove_view(active_coord)

	_refresh_streaming_windows(true)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c_coord := dest_chunk + Vector2i(dx, dy)
			if _data.has(c_coord) and not _active.has(c_coord):
				_add_view(c_coord, _data[c_coord])
	_view_queue = _farthest_first(_view_window, _active)

	player.position = view_at_world_cell(dest_cell)
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	_camera_current = player.position + _camera_framing
	_camera_previous = _camera_current
	_update_camera()
	_reposition_scene()
	if snow_weather != null and camera != null:
		snow_weather.reset_around(_camera_current, Vector2(get_viewport_rect().size) / camera.zoom)
	_last_explore_rect = Rect2i()
	_boundary_dirty = true
	_update_streaming_boundary()
	_teleport_fx_timer = 0.50
	_teleport_fx_cell = dest_cell
	power_arcs.queue_redraw()


func _preload_teleport_neighborhood(center_chunk: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var coordinate := center_chunk + Vector2i(dx, dy)
			if not _data.has(coordinate) and not _load_streaming_chunk(coordinate):
				return false
	return true


## 传送、复活和无后台线程的回退路径仍需在返回前确认落点安全。
func _load_streaming_chunk(coordinate: Vector2i) -> bool:
	var data := _save.read_chunk(coordinate)
	if _save.last_code != OK:
		_stop_for_storage_error()
		return false
	var generated := data == null
	var retrofit := not generated and not data.rocks_initialized
	if generated:
		data = _generator.generate_chunk(coordinate)
	elif retrofit:
		_generator.place_rocks(data)
	return _commit_stream_data(coordinate, data, generated, retrofit)


## 新块按配置选择落盘，旧档补石必须先落盘。后台和同步路径只在这里发布到主缓存。
func _commit_stream_data(coordinate: Vector2i, data: Generator.Chunk, generated: bool, retrofit: bool) -> bool:
	if retrofit or (generated and eager_save_untouched_chunks):
		if _save.write_chunk(coordinate, data, data.cell_payloads) != OK:
			_hold_for_save_retry()
			return false
	if generated:
		_new_chunks += 1
	else:
		_saved_loads += 1
		if retrofit:
			_retrofitted_chunks += 1
	_data[coordinate] = data
	_factory_system.on_chunk_available(data.origin)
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
	hover_tooltip.clear_hover()
	full_map_overlay.hide()
	_q_held = false
	_update_hud()


func _physics_process(delta: float) -> void:
	if _depth_toggle_queued:
		_depth_toggle_queued = false
		depth_enabled = not depth_enabled
		_visuals.depth_enabled = depth_enabled
		_projection.perspective_strength = _perspective_rate()
		_apply_depth_mode()
		_refresh_streaming_windows()
	var coordinate := Generator.cell_to_chunk(world_cell_at_view(player.position))
	if coordinate != _player_chunk:
		var window_start := Time.get_ticks_usec()
		_player_chunk = coordinate
		if _ring(coordinate - _origin_chunk) >= rebase_distance_chunks:
			_shift_origin(coordinate)
		_refresh_streaming_windows()
		_peak_window = maxi(_peak_window, Time.get_ticks_usec() - window_start)
	_build_system.refresh_crystal_collisions()
	# 物理帧里的景深切换、原点迁移和旧实例回收也会改变边界，须在下一次角色移动前更新。
	_update_streaming_boundary()
	_collect_player_drops()
	var is_walking: bool = _movement_ready and not _player_dead and not _game_over and not get_tree().paused and not full_map_overlay.visible and player.is_moving()
	world_audio.set_walking(is_walking)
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
	if snow_weather != null:
		snow_weather.shift_origin(shift)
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
	# 景深切换会改变地面纵向压缩；重新启用时才需要按新比例重建脚下椭圆。
	if depth_enabled:
		for view: ChunkView in _active.values():
			view.contact_layer.queue_redraw()


func _update_camera() -> void:
	# 渲染帧在相邻物理帧之间插值。WorldCamera 自带插值已关闭，避免同一位置补两次。
	var fraction := Engine.get_physics_interpolation_fraction()
	camera.position = _camera_previous.lerp(_camera_current, fraction)
	camera.force_update_scroll()
	var height := get_viewport_rect().size.y / camera.zoom.y
	_projection.update_camera_view(camera.get_screen_center_position(), height)


func _update_atmosphere() -> void:
	_visuals.update_atmosphere(_projection.view_center, _projection.view_height)


func _update_day_night(delta: float) -> void:
	_day_night.advance(delta)
	if dynamic_lighting_enabled and cloud_shadows_enabled and cloud_shadow_strength > 0.0:
		var uv_step := CLOUD_DRIFT_DIRECTION * (cloud_shadow_speed_px * delta / cloud_world_period_px)
		_cloud_drift_uv = (_cloud_drift_uv + uv_step).posmod(1.0)
	if _day_night.pop_save_dirty() and _time_save_timer < 0.0:
		_time_save_timer = LOGISTICS_SAVE_DEBOUNCE
	if _time_save_timer >= 0.0:
		_time_save_timer -= delta
		if _time_save_timer <= 0.0:
			_save_time_state()
	_apply_day_night_lighting(false)


func _apply_day_night_lighting(force_shadow_refresh: bool) -> void:
	var sample := _day_night.sample_lighting()
	if _generator != null and player != null and dynamic_lighting_enabled:
		var p_cell := world_cell_at_view(player.position)
		var bw := _generator.biome_weights_at(p_cell)
		var base_haze: Color = sample.get("haze_color_shader", sample["haze_color"])
		var biome_haze := (
			Color(0.38, 0.48, 0.52, 1.0) * bw.r
			+ Color(0.50, 0.57, 0.48, 1.0) * bw.g
			+ Color(0.72, 0.80, 0.88, 1.0) * bw.b
			+ Color(0.68, 0.58, 0.44, 1.0) * bw.a
		)
		var day_factor := (1.0 - float(sample["night_glow"])) * 0.50
		sample["haze_color_shader"] = base_haze.lerp(biome_haze, day_factor)
	_current_lighting = sample
	_visuals.apply_time_lighting(sample, force_shadow_refresh)
	# 共用材质接收昼夜透明度，三圈椭圆的相对透明度保存在顶点中，不随太阳方向反复重绘。
	if not is_equal_approx(_last_contact_opacity, _visuals.contact_shadow_opacity):
		_last_contact_opacity = _visuals.contact_shadow_opacity
		(contacts.material as ShaderMaterial).set_shader_parameter("shadow_opacity", _last_contact_opacity)
	if world_modulate != null:
		world_modulate.color = sample["ambient_light"]

	if base_beam != null and base_beam.material is ShaderMaterial:
		(base_beam.material as ShaderMaterial).set_shader_parameter("beam_intensity", float(sample["beam_intensity"]))
	if player != null and player.has_node("Shadow"):
		var player_contact := player.get_node("Shadow") as Polygon2D
		player_contact.color = Color(_visuals.shadow_color.r, _visuals.shadow_color.g, _visuals.shadow_color.b, _visuals.contact_shadow_opacity)

	var shadow_moved := force_shadow_refresh or (
		absf(_visuals.shadow_slant - _last_shadow_slant) > 0.004
		or absf(_visuals.shadow_length - _last_shadow_length) > 0.004
		or absf(_visuals.shadow_opacity - _last_shadow_opacity) > 0.01
	)
	if shadow_moved:
		_last_shadow_slant = _visuals.shadow_slant
		_last_shadow_length = _visuals.shadow_length
		_last_shadow_opacity = _visuals.shadow_opacity
		for chunk_view: ChunkView in _active.values():
			for prop: WorldVisuals.PropView in chunk_view.solid_props:
				_visuals.update_prop_shadow_transform(prop, _projection.y_scale)
		_build_system.refresh_shadow_transforms()
		if _player_shadow != null:
			if depth_enabled:
				_player_shadow.transform = _visuals.shadow_transform(Vector2.ZERO, _projection.y_scale) * player_sprite.transform
			else:
				_player_shadow.transform = Transform2D(Vector2(0.90, 0.0), Vector2(-0.58, -0.30), Vector2.ZERO) * player_sprite.transform
			_player_shadow.reset_physics_interpolation()

	var glow := float(sample["night_glow"])
	_update_night_point_lights(glow)
	_update_world_atmosphere(glow)
	if time_badge != null:
		time_badge.set_time_display(
			_day_night.day_count,
			_day_night.format_clock(),
			_day_night.get_phase_label(),
			_day_night.is_daytime(),
			_day_night.time_hours,
			_day_night.time_scale
		)


## NoiseTexture2D 异步生成，只在贴图生成或覆盖参数改变时统计一次灰阶分布。
## 等到实际云场可读再启用遮光，避免初始化时仍未上传的贴图导致全屏暗一下。
func _refresh_cloud_density_range() -> void:
	if _cloud_noise == null:
		return
	var image := _cloud_noise.get_image()
	_cloud_texture_ready = image != null and not image.is_empty()
	if not _cloud_texture_ready or cloud_coverage_ratio <= 0.0:
		return
	var density_range := BASE_CLOUD_DENSITY_RANGE
	if cloud_coverage_ratio < 1.0:
		# 目前的噪声纹理是灰阶。若以后在场景里给云场加渐变，换算在副本上进行。
		if image.get_format() != Image.FORMAT_L8:
			image = image.duplicate() as Image
			image.convert(Image.FORMAT_L8)
		var histogram := PackedInt32Array()
		histogram.resize(256)
		for level in image.get_data():
			histogram[level] += 1
		density_range.x = _cloud_cutoff_for_coverage(histogram, density_range.x, cloud_coverage_ratio)
		density_range.y = _cloud_cutoff_for_coverage(histogram, density_range.y, cloud_coverage_ratio)
		density_range.y = maxf(density_range.y, density_range.x + 1.0 / 255.0)
	_atmosphere_material.set_shader_parameter("cloud_density_range", density_range)


## 只保留超过原阈值区域中最浓的一部分。对云缘与浓云各计算一次，
## 使覆盖面积减少后仍有连续的软边与较深的云心。
static func _cloud_cutoff_for_coverage(histogram: PackedInt32Array, original_cutoff: float, coverage: float) -> float:
	var original_bin := floori(original_cutoff * 255.0) + 1
	var original_count := 0
	for level in range(original_bin, 256):
		original_count += histogram[level]
	if original_count == 0:
		return 1.0
	var target := float(original_count) * coverage
	var accumulated := 0
	for level in range(255, original_bin - 1, -1):
		var count := histogram[level]
		if count > 0 and accumulated + count >= target:
			var fraction := (target - accumulated) / float(count)
			return maxf(original_cutoff, (float(level) + 0.5 - fraction) / 255.0)
		accumulated += count
	return original_cutoff


## 光影后处理作为一张世界画面合成，位于世界与 HUD 之间。各效果用独立强度，
## 同时为零时直接隐藏整层，避免让渲染器为了零效果复制世界画面。
func _update_world_atmosphere(night_glow: float) -> void:
	if not dynamic_lighting_enabled:
		world_atmosphere.hide()
		return
	var hour := _day_night.time_hours
	# 早晚分别用两个平滑窗口淡入和淡出。与世界原有的日照方向一致，清晨从东侧入光。
	var morning := smoothstep(5.75, 7.0, hour) * (1.0 - smoothstep(7.25, 9.5, hour))
	var evening := smoothstep(16.5, 18.5, hour) * (1.0 - smoothstep(18.9, 20.0, hour))
	var cloud_active := cloud_shadows_enabled and cloud_coverage_ratio > 0.0 and _cloud_texture_ready
	var shade := cloud_shadow_strength * (1.0 - smoothstep(0.30, 0.85, night_glow)) if cloud_active else 0.0
	var grade := day_color_grade_strength if day_color_grade_enabled else 0.0
	var shafts := sun_shaft_strength * maxf(morning, evening) if sun_shafts_enabled else 0.0
	var mist := distance_mist_strength if depth_enabled else 0.0
	var blur := depth_blur_strength if depth_enabled else 0.0
	world_atmosphere.visible = shade > 0.0 or grade > 0.0 or shafts > 0.0 or mist > 0.0 or blur > 0.0
	if not world_atmosphere.visible:
		return
	var fx := _atmosphere_material
	fx.set_shader_parameter("cloud_strength", shade)
	fx.set_shader_parameter("grade_strength", grade)
	fx.set_shader_parameter("shaft_strength", shafts)
	fx.set_shader_parameter("mist_strength", mist)
	fx.set_shader_parameter("blur_strength", blur)
	if mist > 0.0 or blur > 0.0:
		# 从投影脚点算当前角色中心行。保留角色所在整条横向焦带，镜头缓慢跟随时也不糊角色。
		var foot := _projection.project_drawn(player.position)
		var body_y := foot.y + player_sprite.position.y * _projection.drawn_scale_at(player.position.y)
		var focus_y := (body_y - _projection.view_center.y) / _projection.view_height + 0.5
		fx.set_shader_parameter("focus_y", clampf(focus_y, 0.18, 0.82))
	if blur > 0.0:
		fx.set_shader_parameter("logical_pixel_uv", Vector2.ONE / Vector2(get_viewport_rect().size))
		fx.set_shader_parameter("blur_radius_px", depth_blur_radius_px)
	if mist > 0.0:
		# haze_color_shader 已为 CanvasModulate 预补偿，这里读到的是合成后的世界画面，先乘回环境光。
		var haze: Color = _current_lighting["haze_color_shader"]
		var ambient: Color = _current_lighting["ambient_light"]
		var mist_color := (haze * ambient).lerp(Color(0.74, 0.79, 0.82), lerpf(0.65, 0.18, night_glow))
		fx.set_shader_parameter("mist_color", mist_color)
	if grade > 0.0:
		fx.set_shader_parameter("grade_temperature", morning * 0.65 + evening * 0.90 - night_glow * 0.60)
		fx.set_shader_parameter("night_weight", night_glow)
	if shafts > 0.0:
		fx.set_shader_parameter("sun_from_right", morning > evening)
	if shade > 0.0 or shafts > 0.0:
		fx.set_shader_parameter("view_extent", Vector2(get_viewport_rect().size) / camera.zoom)
	if shade > 0.0:
		# 先在标量中用绝对原点取模，再加相机的局部地面坐标。避免把大世界坐标直接
		# 压进 Vector2，让迁移原点前后对同一绝对格采样时仍有亚像素精度。
		var origin_phase := Vector2(
			fposmod(float(_origin_chunk.x) * Generator.PIXELS, cloud_world_period_px),
			fposmod(float(_origin_chunk.y) * Generator.PIXELS, cloud_world_period_px)
		)
		var local_center := _projection.view_to_ground(_projection.view_center)
		var cloud_center := (origin_phase + local_center) / cloud_world_period_px - _cloud_drift_uv
		fx.set_shader_parameter("cloud_center_uv", cloud_center.posmod(1.0))
		fx.set_shader_parameter("cloud_world_period_px", cloud_world_period_px)
		fx.set_shader_parameter("ground_y_scale", _projection.y_scale)
		fx.set_shader_parameter("view_height", _projection.view_height)
		fx.set_shader_parameter("perspective_strength", _projection.perspective_strength)


func _update_night_point_lights(glow: float) -> void:
	if night_lights == null or camera == null:
		return
	var view_extent := Vector2(get_viewport_rect().size) / camera.zoom
	var cam_center := camera.get_screen_center_position()
	if glow <= 0.01 or not _day_night.night_lights_enabled:
		var empty_lights: Array[Dictionary] = []
		_day_night.update_point_lights(_projection, _projection.y_scale, cam_center, view_extent, empty_lights, glow)
		return
	var lights: Array[Dictionary] = []
	if _spawn_base != null:
		lights.append({
			"view_pos": _spawn_base.position,
			"glow_offset": _spawn_base.beacon.transform * _base_beacon_emitter_local(),
			"radius": 178.0,
			"height": 50.0,
			"energy": 1.45,
			"priority": 100,
			"color": Color(0.26, 0.90, 1.0, 1.0),
			"phase": 1.2,
		})
	_build_system.collect_night_lights(lights)
	_day_night.update_point_lights(_projection, _projection.y_scale, cam_center, view_extent, lights, glow)


## 收集有投影预算的灯所覆盖的轮廓。区域已由显示坐标反投影到压缩后的局部地平面，
## 直接读取当前挂在画面上的区块与建造实例，树被砍或墙被拆后下一次更新就会消失。
func _collect_night_occluders(light_bounds: Array[Rect2]) -> Array[Rect2]:
	var chunks: Dictionary[Vector2i, bool] = {}
	for bound in light_bounds:
		# 大树和大岩可能跨区块，显示实例归左上根格。查区块时留 2 格，随后按实际灯范围筛形状。
		var search := bound.grow(float(Generator.CELL_SIZE) * 2.0)
		var first := Generator.cell_to_chunk(world_cell_at_view(search.position))
		var last := Generator.cell_to_chunk(world_cell_at_view(search.end))
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				chunks[Vector2i(x, y)] = true

	var blockers: Array[Rect2] = []
	for coordinate in chunks:
		var chunk_view: ChunkView = _active.get(coordinate)
		if chunk_view == null:
			continue
		for prop: WorldVisuals.PropView in chunk_view.solid_props:
			var size := (prop.collider.shape as RectangleShape2D).size
			# 树木只用下移后的树根挡光，岩石使用贴近底座的轮廓。宽度从各自的占地碰撞尺寸推导。
			size *= Vector2(0.40, 0.48) if prop.placement.is_tree() else Vector2(0.78, 0.66)
			_append_night_occluder(Rect2(prop.node.position - size * 0.5, size), light_bounds, blockers)
		for view: BuildSystem.StructureView in _build_system.get_chunk_structures(coordinate):
			# 安全城门的蓝色光面可透光，只有实体石墙沿完整占地挡光。
			if view.structure_id == BuildSystem.StructureId.STONE_WALL and view.collider != null:
				var size := (view.collider.shape as RectangleShape2D).size
				_append_night_occluder(Rect2(view.node.position - size * 0.5, size), light_bounds, blockers)
	return blockers


static func _append_night_occluder(rect: Rect2, light_bounds: Array[Rect2], blockers: Array[Rect2]) -> void:
	for bound in light_bounds:
		if bound.intersects(rect):
			blockers.append(rect)
			return


func _sync_player_shadow() -> void:
	_player_shadow.animation = player_sprite.animation
	_player_shadow.frame = player_sprite.frame
	_player_shadow.flip_h = player_sprite.flip_h
	_player_shadow.flip_v = player_sprite.flip_v


func _reposition_scene() -> void:
	world_audio.stop_all()
	if _mount != null:
		_project_ground(_mount.terrain, _mount_coord * Generator.SIDE)
		for prop: WorldVisuals.PropView in _mount.props.values():
			_visuals.project_prop(prop, _local_ground(prop.placement.cells.position), _projection)
			_set_prop_bounds(prop)
	for coordinate in _active:
		_project_ground(_active[coordinate].terrain, coordinate * Generator.SIDE)
		_position_chunk_contacts(_active[coordinate])
	for chunk_view: ChunkView in _active.values():
		for view: WorldVisuals.PropView in chunk_view.props.values():
			_visuals.project_prop(view, _local_ground(view.placement.cells.position), _projection)
			_set_prop_bounds(view)
	_drop_system.reposition_all()
	_build_system.reposition_all()
	_mining_system.reposition_all()
	_enemy_system.reposition_all()
	_position_base()
	_boundary_dirty = true
	logistics_lines.queue_redraw()
	factory_ground_wires.queue_redraw()
	factory_lines.queue_redraw()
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
		_position_chunk_contacts(view)
		for prop: WorldVisuals.PropView in view.props.values():
			_set_prop_bounds(prop)
	_drop_system.refresh_bounds()
	_build_system.refresh_bounds()
	_mining_system.refresh_bounds()
	_enemy_system.refresh_bounds()
	_set_base_visual_bounds()
	WorldProjection.set_visual_bounds(player_sprite, Rect2(-64.0, -64.0, 128.0, 128.0), padding)
	WorldProjection.set_visual_bounds(player.held_visual, Rect2(-64.0, -64.0, 128.0, 128.0), padding)
	WorldProjection.set_visual_bounds(_player_shadow, Rect2(-64.0, -64.0, 128.0, 128.0), padding)
	WorldProjection.set_visual_bounds(player.get_node("Shadow") as Polygon2D, Rect2(-16.0, -10.0, 32.0, 20.0), padding)


func _set_prop_bounds(prop: WorldVisuals.PropView) -> void:
	WorldProjection.set_visual_bounds(prop.sprite, prop.sprite.get_rect(), _perspective_cull_padding)
	if prop.shadow != null:
		WorldProjection.set_visual_bounds(prop.shadow, prop.shadow.get_rect(), _perspective_cull_padding)


## 每块独立保留接触阴影的绘制命令。顶点使用区块局部坐标，移动显示原点时只平移图层。
## 单块变更无需重新遍历所有树石。额外两格覆盖跨界树、工厂和岩石根部偏移。
func _position_chunk_contacts(view: ChunkView) -> void:
	var layer := view.contact_layer
	layer.position = view.terrain.position
	layer.reset_physics_interpolation()
	var bounds := Rect2(Vector2.ZERO, view.terrain.size).grow(2.0 * Generator.CELL_SIZE)
	WorldProjection.set_visual_bounds(layer, bounds, _perspective_cull_padding)


func _attach_chunk_contacts(coord: Vector2i, view: ChunkView) -> void:
	var layer := Node2D.new()
	layer.use_parent_material = true
	layer.draw.connect(_draw_chunk_contacts.bind(coord))
	view.contact_layer = layer
	contacts.add_child(layer)
	_position_chunk_contacts(view)


func _draw_chunk_contacts(coord: Vector2i) -> void:
	var view: ChunkView = _active.get(coord)
	if view == null:
		return
	var started := Time.get_ticks_usec()
	_visuals.draw_contacts(view.contact_layer, view.solid_props, _projection, true)
	_build_system.draw_structure_contacts(view.contact_layer, coord)
	# draw 在流送函数返回后调用，单独累计同一帧中的多次局部重绘。
	_contact_draw_usec += Time.get_ticks_usec() - started


func _draw_logistics_lines() -> void:
	_logistics_system.draw_logistics(logistics_lines)


func _draw_factory_ground_wires() -> void:
	_power_system.draw_supply_wires(factory_ground_wires)
	_factory_system.draw_factory_ground_wires(factory_ground_wires)


func _draw_factory_lines() -> void:
	_factory_system.draw_factory_lines(factory_lines, _mining_system.get_factory_pad_preview())


func _draw_power_arcs() -> void:
	_power_system.draw_power_arcs(power_arcs)
	if _teleport_fx_timer > 0.0:
		var t := 1.0 - clampf(_teleport_fx_timer / 0.50, 0.0, 1.0)
		var base_view := _projection.ground_to_view(_local_ground(_teleport_fx_cell) + Vector2(0.5, 0.5) * float(Generator.CELL_SIZE))
		var weight := _projection.drawn_scale_at(base_view.y)
		var center := _projection.project_drawn(base_view)
		var r1 := lerpf(6.0, 28.0, t) * weight
		var r2 := lerpf(2.0, 18.0, t) * weight
		var alpha := (1.0 - t) * 0.90
		power_arcs.draw_arc(center, r1, 0.0, TAU, 24, Color(0.28, 0.95, 1.0, alpha), 2.0 * weight)
		power_arcs.draw_arc(center, r2, 0.0, TAU, 20, Color(0.84, 0.99, 1.0, alpha), 1.4 * weight)


func _draw_combat_effects() -> void:
	# 复用光柱和夜间泛光的灯口坐标。近场只负责显示，离屏时的冷却与命中仍由 EnemySystem 推进。
	if not _game_over and _spawn_base != null and _spawn_base.beacon.is_visible_in_tree():
		var emitter := _base_beacon_world_transform() * _base_beacon_emitter_local()
		_enemy_system.draw_base_pulse(combat_effects, emitter)
	_enemy_system.draw_combat_effects(combat_effects, _main_base_health, float(_base_hp_limit()))


## 掉落物自动拾取入栏（按要求去掉捡物品音效，仅保留安静入栏）。
func _collect_player_drops() -> void:
	if _can_player_collect_drops():
		_drop_system.collect_near(player.position, hotbar.inventory)


## 工厂系统扣除弹药后从同一回调派发弹道与声效。枪口坐标先由绝对地面换成局部显示坐标。
func _on_turret_shot(from_ground: Vector2, to_ground: Vector2) -> void:
	_enemy_system.add_bullet_tracer(from_ground, to_ground)
	var source_view := _projection.ground_to_view(from_ground - _local_origin_pixels())
	world_audio.play_at(WorldAudio.Cue.TURRET, source_view)


func _on_structures_changed(coordinate: Vector2i) -> void:
	var view: ChunkView = _active.get(coordinate)
	if view != null:
		view.contact_layer.queue_redraw()
	_enemy_system.invalidate_chunk_cache(coordinate)
	_factory_system.invalidate_wire_paths()


func _on_enemy_alert(tier: int, message: String) -> void:
	if alert_banner != null:
		alert_banner.push_alert(tier, message)
	if alert_vignette != null:
		alert_vignette.trigger_alert(tier)


func _on_shadow_killed() -> void:
	_enemies_killed += 1
	_progression.credit_to(_enemies_killed)
	if craft_panel.visible:
		craft_panel.refresh_upgrades()
	if _combat_save_timer < 0.0:
		_combat_save_timer = LOGISTICS_SAVE_DEBOUNCE


## 只在受损时累积恢复量。满血不能预存，连续挨打不重置计时，跨过多个周期时一次补齐。
func _regenerate_main_base(delta: float) -> void:
	var max_health := float(_base_hp_limit())
	if main_base_regen_per_second <= 0.0 or _main_base_health <= 0.0 or _main_base_health >= max_health:
		_regen_credit = 0.0
		return
	_regen_credit += main_base_regen_per_second * delta
	var whole := floori(_regen_credit + 0.000001)
	if whole <= 0:
		return
	_main_base_health = minf(max_health, _main_base_health + whole)
	_regen_credit = 0.0 if _main_base_health >= max_health else maxf(0.0, _regen_credit - whole)
	if _combat_save_timer < 0.0:
		_combat_save_timer = LOGISTICS_SAVE_DEBOUNCE


func _on_main_base_damaged(damage_amount: float) -> void:
	if _game_over or damage_amount <= 0.0:
		return
	_main_base_health = maxf(0.0, _main_base_health - damage_amount)
	if _main_base_health <= 0.0:
		_trigger_game_over()
		return
	_on_enemy_alert(3, "主基地受袭 · 耐久 %.0f/%d" % [_main_base_health, _base_hp_limit()])
	if _combat_save_timer < 0.0:
		_combat_save_timer = LOGISTICS_SAVE_DEBOUNCE


## 暗影碰触玩家秒杀：非工具类随身物品全部掉落于死亡点，保留镐子，隐藏玩家并开启 5 秒复活倒计时。
func _on_player_killed_by_shadow(_killer_ground: Vector2) -> void:
	if _player_dead or _game_over or _respawn_invuln_timer > 0.0:
		return
	# 死亡也走正常关图路径，释放音乐抽选锁；没有打开大地图时不会干扰现有伴奏。
	_player_dead = true
	_respawn_timer = maxf(1.0, respawn_delay_seconds)
	_respawn_blocked_message = ""
	_mining_system.cancel_input()
	_q_held = false
	hover_tooltip.clear_hover()
	craft_panel.hide()
	_close_full_map()

	var drop_cell := world_cell_at_view(player.position)
	var dropped_any := false
	_suppress_player_autosave = true
	for i in range(hotbar.inventory.slots.size()):
		var stack := hotbar.inventory.slots[i]
		if stack == null or stack.item == null:
			continue
		if stack.item.item_id == &"pickaxe":
			continue
		_drop_system.spawn_drop(drop_cell, stack.item, stack.amount)
		hotbar.inventory.slots[i] = null
		dropped_any = true
	_suppress_player_autosave = false
	if dropped_any:
		hotbar.inventory.changed.emit()

	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	player.hide()
	if _player_shadow != null:
		_player_shadow.hide()
	_update_respawn_overlay()
	if respawn_overlay != null:
		respawn_overlay.show()
	_save_combat_state()
	_on_enemy_alert(1, "阵亡 · 将在主基地复活")


func _update_respawn_overlay() -> void:
	if respawn_label == null:
		return
	if not _respawn_blocked_message.is_empty():
		respawn_label.text = _respawn_blocked_message
		return
	respawn_label.text = "%.1f 秒后复活" % maxf(0.0, _respawn_timer)


func _respawn_player_at_main_base() -> void:
	if _game_over:
		return
	# 先验证主基地邻域区块读盘与真实空格落点均就绪，再迁移视角与复活角色，绝不把玩家塞进墙内。
	if not _preload_teleport_neighborhood(Generator.BASE_CHUNK):
		_evict_out_of_window_data()
		_defer_respawn("等待主基地加载…")
		return
	var candidate: Variant = TerritorySystem.find_respawn_landing_cell(_build_system.is_cell_blocked)
	if candidate == null:
		_evict_out_of_window_data()
		_defer_respawn("等待安全复活点…")
		return
	var dest_cell: Vector2i = candidate
	var dest_chunk := Generator.cell_to_chunk(dest_cell)
	if dest_chunk != Generator.BASE_CHUNK and not _preload_teleport_neighborhood(dest_chunk):
		_evict_out_of_window_data()
		_defer_respawn("等待复活区加载…")
		return

	_respawn_blocked_message = ""
	_player_dead = false
	_respawn_invuln_timer = maxf(0.0, respawn_invuln_seconds)
	if respawn_overlay != null:
		respawn_overlay.hide()
	_cancel_mount()
	_origin_chunk = dest_chunk
	_player_chunk = dest_chunk
	_view_window = Rect2i()
	_view_queue.clear()
	for active_coord: Vector2i in _active.keys():
		_remove_view(active_coord)
	_refresh_streaming_windows(true)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c_coord := dest_chunk + Vector2i(dx, dy)
			if _data.has(c_coord) and not _active.has(c_coord):
				_add_view(c_coord, _data[c_coord])
	_view_queue = _farthest_first(_view_window, _active)

	player.position = view_at_world_cell(dest_cell)
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	player.show()
	if _player_shadow != null:
		_player_shadow.show()
	player.set_physics_process(_movement_ready)
	_camera_current = player.position + _camera_framing
	_camera_previous = _camera_current
	_update_camera()
	_reposition_scene()
	if snow_weather != null and camera != null:
		snow_weather.reset_around(_camera_current, Vector2(get_viewport_rect().size) / camera.zoom)
	_last_explore_rect = Rect2i()
	_boundary_dirty = true
	_update_streaming_boundary()
	_teleport_fx_timer = 0.50
	_teleport_fx_cell = dest_cell
	power_arcs.queue_redraw()
	_save_player_state()
	_save_combat_state()


func _defer_respawn(message: String) -> void:
	_player_dead = true
	_respawn_timer = 1.0
	_respawn_blocked_message = message
	_update_respawn_overlay()
	if respawn_overlay != null and not _game_over:
		respawn_overlay.show()


## 回收窗口外的内存副本，之后重访仍能从存档恢复地形与建设。
func _evict_out_of_window_data() -> void:
	for coordinate: Vector2i in _data.keys():
		if not _data_window.has_point(coordinate) and not _active.has(coordinate):
			_retired_data.append(_data[coordinate])
			_data.erase(coordinate)


func _trigger_game_over() -> void:
	if _game_over:
		return
	_game_over = true
	_player_dead = false
	_mining_system.cancel_input()
	_q_held = false
	hover_tooltip.clear_hover()
	craft_panel.hide()
	full_map_overlay.hide()
	pause_menu.close_menu()
	if respawn_overlay != null:
		respawn_overlay.hide()
	if alert_banner != null:
		alert_banner.clear_alerts()
	if alert_vignette != null:
		alert_vignette.clear()
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	combat_effects.queue_redraw()
	var world_title := _save.world_name if not _save.world_name.is_empty() else "世界 #%d" % seed_value
	if game_over_menu != null:
		game_over_menu.open_game_over(world_title, _day_night.day_count, _day_night.format_clock(),
			_enemies_killed, _territory_system.get_territory_area())
	MusicManager.fade_out_current(2.2)
	get_tree().paused = true


func _on_game_over_reload_pressed() -> void:
	_exiting_world = true
	MusicManager.fade_out_for_transition()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_game_over_exit_pressed() -> void:
	_exiting_world = true
	MusicManager.fade_out_for_transition()
	get_tree().paused = false
	var error := get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	if error != OK:
		_exiting_world = false
		if game_over_menu != null:
			game_over_menu.open_game_over("无法返回开始界面（%s）" % error_string(error),
				_day_night.day_count, _day_night.format_clock(), _enemies_killed, _territory_system.get_territory_area())


## 仅传送和复活使用同步入口。走路时由 _advance_mounts 传入本帧截止时间。
func _add_view(coordinate: Vector2i, data: Generator.Chunk) -> void:
	_begin_mount(coordinate, data)
	_continue_mount(0)


## 每次只保留一个在建视图，沿用原树、岩石、草的稳定创建顺序。
func _begin_mount(coordinate: Vector2i, data: Generator.Chunk) -> void:
	_mount_coord = coordinate
	_mount = ChunkView.new()
	_mount.buffers = GroundBuffers.new() if _ground_pool.is_empty() else _ground_pool.pop_back()
	_mount.terrain = _create_ground(coordinate, data, _mount.buffers)
	_mount_index = 0
	_mount_props.clear()
	var own_area := Rect2i(data.origin, Vector2i.ONE * Generator.SIDE)
	for tree in data.trees:
		if own_area.has_point(tree.cells.position):
			_mount_props.append(tree)
	_mount_props.append_array(data.rocks)
	for y in range(Generator.SIDE):
		for x in range(Generator.SIDE):
			if data.grass[y * Generator.SIDE + x] > 0:
				_mount_props.append(data.natural_at(Vector2i(x, y)))


## 预算按物件计数和实际用时双重限制。同步传送与复活传 0，必须一次完成。
func _mount_objects(coordinate: Vector2i, data: Generator.Chunk, view: ChunkView, deadline: int) -> bool:
	var limited := _movement_ready and deadline > 0
	var remaining := mount_items_per_frame if limited else 0
	while _mount_index < _mount_props.size():
		var placement := _mount_props[_mount_index]
		_mount_index += 1
		if not data.removed_nature.has(_local_index(placement.cells.position - data.origin)):
			_add_prop(view, placement, data)
			if limited:
				remaining -= 1
				if remaining == 0:
					return false
		if deadline > 0 and Time.get_ticks_usec() >= deadline:
			return false

	return _build_system.activate_chunk_structures(coordinate, data, deadline, remaining)


func _continue_mount(deadline: int) -> bool:
	var coordinate := _mount_coord
	var view := _mount
	var started := Time.get_ticks_usec()
	var complete := _mount_objects(coordinate, _data[coordinate], view, deadline)
	var finished := Time.get_ticks_usec()
	_peak_objects = maxi(_peak_objects, finished - started)
	if not complete:
		return false
	# 只有自然物、矿点和建筑都完成后才发布。临时边界在本帧结束前继续拦住未完成区块。
	var base_footprint := Generator.spawn_base_at(coordinate)
	if base_footprint.has_area():
		var make_sprite := func(texture: Texture2D) -> Sprite2D:
			return _visuals.upright_sprite(texture, _perspective_rate())
		_spawn_base = SpawnBase.new(base_footprint, Generator.BASE_PILLAR_CELLS, Generator.CELL_SIZE, make_sprite)
		objects.add_child(_spawn_base)
		_position_base()
	_active[coordinate] = view
	_attach_chunk_contacts(coordinate, view)
	for view_item: BuildSystem.StructureView in _build_system.get_chunk_structures(coordinate):
		_mining_system.sync_structure_wear_on_load(view_item)
	_drop_system.on_chunk_activated(coordinate, Generator.SIDE)
	_mount = null
	_mount_props.clear()
	_boundary_dirty = true
	_peak_publish = maxi(_peak_publish, Time.get_ticks_usec() - finished)
	return true


## 在建区块尚未发布基地和掉落精灵。已创建的部分建筑按正常离屏流程回收，保留远处生产。
func _cancel_mount() -> void:
	if _mount == null:
		return
	_release_view_nodes(_mount_coord, _mount)
	_mount = null
	_mount_props.clear()


## 计算当前相机实际可见视口覆盖到的区块包围矩形，并与 _view_window 求交用于屏内优先级补齐。
func _screen_chunk_rect() -> Rect2i:
	if camera == null or not _view_window.has_area():
		return Rect2i()
	var center := camera.get_screen_center_position()
	var half_view := get_viewport_rect().size / Vector2(maxf(camera.zoom.x, 0.1), maxf(camera.zoom.y, 0.1)) * 0.5
	var tl_cell := world_cell_at_view(_projection.unproject_drawn(center - half_view))
	var tr_cell := world_cell_at_view(_projection.unproject_drawn(Vector2(center.x + half_view.x, center.y - half_view.y)))
	var bl_cell := world_cell_at_view(_projection.unproject_drawn(Vector2(center.x - half_view.x, center.y + half_view.y)))
	var br_cell := world_cell_at_view(_projection.unproject_drawn(center + half_view))
	var min_c := Generator.cell_to_chunk(Vector2i(
		mini(mini(tl_cell.x, tr_cell.x), mini(bl_cell.x, br_cell.x)),
		mini(mini(tl_cell.y, tr_cell.y), mini(bl_cell.y, br_cell.y))
	))
	var max_c := Generator.cell_to_chunk(Vector2i(
		maxi(maxi(tl_cell.x, tr_cell.x), maxi(bl_cell.x, br_cell.x)),
		maxi(maxi(tl_cell.y, tr_cell.y), maxi(bl_cell.y, br_cell.y))
	))
	return Rect2i(min_c, max_c - min_c + Vector2i.ONE).intersection(_view_window)


func _spawn_area_ready() -> bool:
	# 起步前除出生点周围一圈外，同时确认当前屏幕可见区块均已挂载，避免刚进存档边缘露空。
	for y in range(-SPAWN_READY_RADIUS, SPAWN_READY_RADIUS + 1):
		for x in range(-SPAWN_READY_RADIUS, SPAWN_READY_RADIUS + 1):
			if not _active.has(_player_chunk + Vector2i(x, y)):
				return false
	var screen_rect := _screen_chunk_rect()
	if screen_rect.has_area():
		for sy in range(screen_rect.position.y, screen_rect.end.y):
			for sx in range(screen_rect.position.x, screen_rect.end.x):
				if not _active.has(Vector2i(sx, sy)):
					return false
	return true


func _update_streaming_boundary() -> void:
	if not _boundary_dirty:
		return
	var started := Time.get_ticks_usec()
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
	_peak_boundary = maxi(_peak_boundary, Time.get_ticks_usec() - started)


func _add_prop(view: ChunkView, placement: Layout.Placement, data: Generator.Chunk) -> void:
	# 既有存档的植物可能压到新基地。只在展示和碰撞层让出保护区，原区块数据仍保留。
	if Generator.SPAWN_CLEAR.intersects(placement.cells):
		return
	var biome_id := Generator.dominant_biome_from_weights(_generator.cell_weights_at(placement.cells.position, data))
	var prop := _visuals.create_prop(placement, objects, shadows, _perspective_rate(), biome_id)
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
	# 地表草和水晶可能共格。悬停、调试文字和镐击都优先选择实体水晶，
	# 水晶移除后露出原草丛，不额外更改该格的植被存档。
	if placement.kind == Layout.Kind.GRASS:
		var deposit := _build_system.get_deposit_view(cell)
		if deposit != null and deposit.kind == Generator.DepositKind.BLUE_CRYSTAL:
			return null
	# 大树根部跨区块时，四格均从左上格所在区块取同一个物件。
	var root := placement.cells.position
	return _active_chunk_prop(root)


func _active_chunk_prop(root: Vector2i) -> WorldVisuals.PropView:
	var owner_view: ChunkView = _active.get(Generator.cell_to_chunk(root))
	return owner_view.props.get(root) if owner_view != null else null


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
	_factory_system.invalidate_wire_paths()
	var fp := prop.placement.cells
	for cy in range(Generator.cell_to_chunk(fp.position).y, Generator.cell_to_chunk(fp.end - Vector2i.ONE).y + 1):
		for cx in range(Generator.cell_to_chunk(fp.position).x, Generator.cell_to_chunk(fp.end - Vector2i.ONE).x + 1):
			_map_system.mark_chunk_dirty(Vector2i(cx, cy))
	chunk_view.contact_layer.queue_redraw()
	if grid_overlay.visible:
		grid_overlay.queue_redraw()
	return true


func _create_ground(coordinate: Vector2i, data: Generator.Chunk, buffers: GroundBuffers) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var terrain_material := buffers.material
	if terrain_material.shader == null:
		terrain_material.shader = CHUNK_GROUND
	terrain_material.set_shader_parameter("dirt_texture", DIRT)
	terrain_material.set_shader_parameter("moss_texture", MOSS)
	terrain_material.set_shader_parameter("plains_a", _plains_ground_a)
	terrain_material.set_shader_parameter("plains_b", _plains_ground_b)
	terrain_material.set_shader_parameter("snow_a", _snow_ground_a)
	terrain_material.set_shader_parameter("snow_b", _snow_ground_b)
	terrain_material.set_shader_parameter("desert_a", _desert_ground_a)
	terrain_material.set_shader_parameter("desert_b", _desert_ground_b)
	var image := Image.create_from_data(Generator.MASK_SIDE, Generator.MASK_SIDE, false, Image.FORMAT_R8, data.moss)
	var biome_image: Image
	if data.biome_mask_bytes.is_empty():
		biome_image = _generator.build_biome_mask(data.origin)
	else:
		biome_image = Image.create_from_data(Generator.MASK_SIDE, Generator.MASK_SIDE, false, Image.FORMAT_RGBA8, data.biome_mask_bytes)
	# 相同尺寸、格式的遮罩可直接更新像素。缓冲区首次使用才分配显存并绑定材质。
	if buffers.moss == null:
		buffers.moss = ImageTexture.create_from_image(image)
		buffers.biome = ImageTexture.create_from_image(biome_image)
		terrain_material.set_shader_parameter("terrain_mask", buffers.moss)
		terrain_material.set_shader_parameter("biome_mask", buffers.biome)
	else:
		buffers.moss.update(image)
		buffers.biome.update(biome_image)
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
	buffers.floor_mask = _build_system.bind_chunk_ground(coordinate, data, terrain_material, buffers.floor_mask)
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
	_drop_system.on_chunk_deactivated(coordinate, Generator.SIDE)
	_boundary_dirty = true
	_release_view_nodes(coordinate, view)
	if not _data_window.has_point(coordinate):
		_data.erase(coordinate)


func _release_view_nodes(coordinate: Vector2i, view: ChunkView) -> void:
	_build_system.deactivate_chunk(coordinate)
	_visuals.unregister_depth_material(view.terrain.material as ShaderMaterial)
	chunk_ground.remove_child(view.terrain)
	view.terrain.material = null
	view.terrain.queue_free()
	# 只保留至多一排区块的材质。下次复用前重新上传三张遮罩和世界坐标参数。
	if _ground_pool.size() < DATA_SIDE:
		_ground_pool.append(view.buffers)
	for prop in view.props.values():
		_visuals.remove_prop(prop, objects, shadows)
	# 取消尚未挂完的区块时还没有接触阴影层。
	if view.contact_layer != null:
		contacts.remove_child(view.contact_layer)
		view.contact_layer.queue_free()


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


## 信标光柱和夜间局部泛光共用同一个贴图灯口。坐标先交给信标自身的缩放，再用整张精灵的根点透视。
func _base_beacon_emitter_local() -> Vector2:
	var sprite_rect := _spawn_base.beacon.get_rect()
	return Vector2(sprite_rect.get_center().x, sprite_rect.position.y + 2.0)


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
	var emitter_local := _base_beacon_emitter_local()
	var emitter_screen := screen_transform * emitter_local
	var show_beam := viewport_rect.intersects(visible_body) and emitter_screen.y > viewport_rect.position.y
	beam_anchor.visible = show_beam
	base_beam.visible = show_beam
	if not show_beam:
		return
	# 光柱挂在 YSorted/BeamAnchor 下，用信标根部坐标参与 2.5D 遮挡排序，矩形伸向当前视口顶边。
	var emitter_world := world_transform * emitter_local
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


## 常驻按键由场景中的 KeyHints 显示。世界信息和流送统计只在 F3 时拼接，
## 走路时的后台预载不再闪出状态框；无法移动的首次加载和存档异常仍单独提示。
func _update_hud() -> void:
	var text := ""
	if not _storage_error.is_empty():
		text = "区块存档异常，加载暂停。详见 Output"
	elif not _movement_ready:
		text = "准备出生区 %d/%d" % [_data.size(), DATA_COUNT]
	if grid_overlay.visible:
		var cell := world_cell_at_view(player.position)
		var biome_name := Generator.biome_display_name(_generator.biome_id_at(cell)) if _generator != null else "森林"
		var world_title := _save.world_name if not _save.world_name.is_empty() else "世界"
		if not text.is_empty():
			text += "\n"
		text += "%s · 种子 %d · 透视%s" % [world_title, seed_value, "开" if _perspective_rate() > 0.0 else "关"]
		var cur_night := EnemySystem.get_night_index(_day_night.day_count, _day_night.time_hours)
		var enemy_note := "暗影 %d 只" % _enemy_system.get_enemy_count() if cur_night >= enemy_start_night else ("安全夜 %d/%d" % [cur_night, enemy_start_night - 1] if cur_night > 0 else "白天安全")
		text += "\n%s   第 %d 天 %s（%s）   倍速 ×%.0f   %s   主基地 %.0f/%d" % [
			ChunkSave.DIFFICULTY_NAMES[_save.difficulty], _day_night.day_count, _day_night.format_clock(), _day_night.get_phase_label(),
			_day_night.time_scale, enemy_note, _main_base_health, _base_hp_limit()]
		text += "\n生态 %s   格 %s   区块 %s   数据 %d/%d   场景 %d" % [
			biome_name, cell, _player_chunk, _data.size(), DATA_COUNT, _active.size()]
		text += "   显示原点 %s" % _origin_chunk
		if _data_window.has_area():
			text += "   数据窗口中心 %s" % (_data_window.position + Vector2i.ONE * DATA_RADIUS)
		text += "\n读档 %d   新建 %d   补石 %d" % [_saved_loads, _new_chunks, _retrofitted_chunks]
		text += "   %s   待载 %d  在途 %d  待装 %d  待卸 %d" % [
			"后台" if _background_ready else "同步", _data_queue.size(), _stream_worker.count(),
			_view_queue.size() + int(_mount != null), _retire_queue.size() + _retired_data.size()]
		if not _timing_text.is_empty():
			text += "\n" + _timing_text
		if interaction_cursor.visible:
			var target_cell := world_cell_at_screen(get_viewport().get_mouse_position())
			text += _mining_system.format_target_debug(target_cell)
	if seed_label.text != text:
		seed_label.text = text
		seed_label.visible = not text.is_empty()
		_fit_status_readout()


func _fit_status_readout() -> void:
	# 隐藏时释放整块调试信息占用的高度。世界告警紧接在按键下方，F3 展开时才下移。
	if not seed_label.visible:
		alert_banner.position.y = seed_label.offset_top
		return
	# SeedLabel 横向左右锚定，垂直仅固定在顶部，修改 offset_bottom 避免直接覆盖 size 触发锚点警告。
	var readout_h: float = seed_label.get_combined_minimum_size().y
	seed_label.offset_bottom = seed_label.offset_top + readout_h
	alert_banner.position.y = seed_label.offset_bottom + 4.0


func _update_hover_tooltip(delta: float) -> void:
	if hover_tooltip == null:
		return
	var viewport := get_viewport()
	var mouse := viewport.get_mouse_position()
	var vp_size := viewport.get_visible_rect().size
	if not _is_interaction_ready() or not viewport.get_visible_rect().has_point(mouse) or _is_ui_blocking(mouse):
		hover_tooltip.clear_hover()
		return
	var info := _build_hover_info(mouse)
	if info.is_empty():
		hover_tooltip.clear_hover()
		return
	hover_tooltip.update_hover(delta, mouse, vp_size, String(info["key"]), String(info["title"]), String(info["body"]))


func _build_hover_info(screen_position: Vector2) -> Dictionary:
	var visual_pos := get_canvas_transform().affine_inverse() * screen_position
	var unproj := _projection.unproject_drawn(visual_pos)
	var world_ground := _local_origin_pixels() + _projection.view_to_ground(unproj)
	var enemy_info := _enemy_system.find_enemy_near_ground(world_ground, 24.0)
	if not enemy_info.is_empty():
		return {
			"key": "enemy:%d" % int(enemy_info["id"]),
			"title": "暗影",
			"body": "生命 %.0f/%.0f · 攻击 %.1f · 经验 +%d" % [
				float(enemy_info["hp"]), float(enemy_info["max_hp"]), _enemy_system.attack_now(), Progression.XP_PER_KILL],
		}
	var drop_info := _drop_system.find_drop_near_ground(world_ground, 18.0)
	if not drop_info.is_empty():
		return {
			"key": "drop:%d" % int(drop_info["id"]),
			"title": "%s ×%d" % [String(drop_info["name"]), int(drop_info["amount"])],
			"body": "掉落物",
		}

	var cell := world_cell_at_view(unproj)
	if _spawn_base != null:
		var hit_beacon := false
		var sprite_position := _base_beacon_screen_transform().affine_inverse() * screen_position
		if _spawn_base.beacon.get_rect().has_point(sprite_position) and _spawn_base.beacon.is_pixel_opaque(sprite_position):
			hit_beacon = true
		if Generator.BASE_FOOTPRINT.has_point(cell) or cell in Generator.BASE_PILLAR_CELLS or hit_beacon:
			var used := _base_inventory.used_slot_count()
			var cap := _base_inventory.slots.size()
			# 平时只列需要马上判断的状态。开启 F3 后，悬停仍能检查领地和脉冲参数。
			var details := "耐久 %.0f/%d · 仓库 %d/%d\n右键打开工坊" % [_main_base_health, _base_hp_limit(), used, cap]
			if grid_overlay.visible:
				details += "\n交互 %s 格 · 领地 %d×%d 区块\n脉冲 %.1f 格 · 每 %.2f 秒 %.0f 伤害" % [
					str(interaction_range_cells), _territory_system.territory_chunks_side, _territory_system.territory_chunks_side,
					base_pulse_range_cells, base_pulse_interval, base_pulse_damage]
			return {
				"key": "main_base",
				"title": "主基地  Lv.%d · 经验 %d/%d" % [_progression.base_level, _progression.xp, _progression.needed_xp()],
				"body": details,
			}

	var st := _build_system.get_structure_view(cell)
	if st != null:
		var profile := _mining_system.get_structure_profile(st.structure_id)
		var max_hp := int(profile["max_health"])
		var cur_hp := _mining_system.get_structure_health(st.cell, max_hp)
		var item_def := BuildSystem.item_for_structure_id(st.structure_id)
		var title := "成熟树木" if st.structure_id == BuildSystem.StructureId.GROWN_TREE else (item_def.display_name if item_def != null else "玩家设施")
		var group := String(Progression.GROUP.get(st.structure_id, ""))
		if not group.is_empty():
			title += "  Lv.%d" % _progression.level(group)
		var lines: Array[String] = ["耐久 %.0f/%d" % [cur_hp, max_hp]]
		match st.structure_id:
			BuildSystem.StructureId.TREE_FARM:
				lines.append("每批木头 ×%d" % _farming_system.tree_farm_wood_output)
			BuildSystem.StructureId.EXTRACTOR:
				lines.append("每批矿物 ×%d" % _power_system.extractor_output)
			BuildSystem.StructureId.BULLET_FACTORY:
				lines.append("每批子弹 ×%d" % _factory_system.bullet_batch_output)
			BuildSystem.StructureId.BRICK_FACTORY:
				lines.append("每批砖块 ×%d" % _factory_system.brick_batch_output)
			BuildSystem.StructureId.MACHINE_GUN:
				lines.append("单发伤害 %.1f" % _factory_system.turret_bullet_damage)
			BuildSystem.StructureId.RELAY, BuildSystem.StructureId.TRANSPORTER:
				lines.append("直连 %d 格" % _logistics_system.logistics_range_cells)
				var route := _logistics_system.get_node_debug_text(st.cell, true)
				if not route.is_empty():
					lines.append(route)
		var p_info := _power_system.get_node_debug_text(st.cell)
		# 工厂的状态已区分缺电与手动停产，缺电时无需再重复一行电网提示。
		var factory_unpowered := BuildSystem.is_factory_structure(st.structure_id) and not _power_system.is_powered(st.cell)
		var farm_outside := st.structure_id == BuildSystem.StructureId.TREE_FARM and _power_system.is_outside_operating_area(st.cell)
		if not p_info.is_empty() and not factory_unpowered and not farm_outside:
			lines.append(p_info)
		if st.structure_id == BuildSystem.StructureId.SAPLING:
			lines.append(_farming_system.get_sapling_debug_text(st.cell))
		elif st.structure_id == BuildSystem.StructureId.TREE_FARM:
			lines.append(_farming_system.get_farm_debug_text(st.cell))
		elif st.structure_id == BuildSystem.StructureId.SUB_BASE:
			lines.append("仓库 %d/%d · 领地 %d×%d 区块" % [
				_base_inventory.used_slot_count(), _base_inventory.slots.size(),
				_territory_system.territory_chunks_side, _territory_system.territory_chunks_side
			])
			lines.append("右键打开工坊")
		var f_info := _factory_system.get_debug_text(st.cell)
		if not f_info.is_empty():
			lines.append(f_info)
		return {
			"key": "st:%d:%d:%d" % [st.cell.x, st.cell.y, st.structure_id],
			"title": title,
			"body": "\n".join(lines),
		}

	var prop: WorldVisuals.PropView = _active_prop_at(cell)
	if prop != null:
		var p_prof := _mining_system.get_prop_profile(prop.placement.kind, prop.biome_id)
		var p_max := int(p_prof["max_health"])
		var p_hp := _mining_system.get_prop_health(prop.placement.cells.position, p_max)
		var p_name := _biome_prop_title(prop.placement.kind, prop.placement.variant, prop.biome_id)
		var p_drop := ""
		match prop.placement.kind:
			Layout.Kind.SMALL_TREE:
				p_drop = "木头 ×%d" % _mining_system.small_tree_wood
			Layout.Kind.LARGE_TREE:
				p_drop = "木头 ×%d" % _mining_system.large_tree_wood
			Layout.Kind.SMALL_ROCK:
				p_drop = "石头 ×%d" % _mining_system.small_rock_stone
			Layout.Kind.LARGE_ROCK:
				p_drop = "石头 ×%d" % _mining_system.large_rock_stone
			Layout.Kind.GRASS:
				p_drop = ""
		return {
			"key": "prop:%d:%d:%d" % [prop.placement.cells.position.x, prop.placement.cells.position.y, prop.placement.kind],
			"title": p_name,
			"body": ("%s · 血量 %.0f / %d" % [Generator.biome_display_name(prop.biome_id), p_hp, p_max]) + ("\n" + p_drop if not p_drop.is_empty() else ""),
		}

	var deposit := _build_system.get_deposit_view(cell)
	if deposit != null:
		if deposit.kind == Generator.DepositKind.COPPER_ORE:
			return {
				"key": "dep:%d:%d:copper" % [cell.x, cell.y],
				"title": "无限铜矿脉",
				"body": "可建采矿机",
			}
		return {
			"key": "dep:%d:%d:crystal" % [cell.x, cell.y],
			"title": "蓝水晶",
			"body": "可建发电机 · 供 %d 台 · 敲碎消失" % _power_system.generator_capacity,
		}

	var c_state := _build_system.get_cell_state(cell)
	if c_state["floor_id"] != BuildSystem.FloorId.NONE:
		var floor_item := BuildSystem.item_for_floor_id(c_state["floor_id"])
		var floor_name := floor_item.display_name if floor_item != null else "地板"
		var f_hp := _mining_system.get_floor_health(cell)
		return {
			"key": "floor:%d:%d:%d" % [cell.x, cell.y, int(c_state["floor_id"])],
			"title": floor_name,
			"body": "耐久 %.0f / %d" % [f_hp, _mining_system.floor_health],
		}

	return {}


static func _biome_prop_title(kind: Layout.Kind, variant: int, biome_id: int) -> String:
	match kind:
		Layout.Kind.SMALL_TREE, Layout.Kind.LARGE_TREE:
			match biome_id:
				Generator.BiomeId.PLAINS:
					return "白桦树" if (variant & 1) == 1 else "草原橡树"
				Generator.BiomeId.SNOW:
					return "寒松" if (variant & 1) == 1 else "覆雪云杉"
				_:
					return "大树" if kind == Layout.Kind.LARGE_TREE else "小树"
		Layout.Kind.SMALL_ROCK:
			match biome_id:
				Generator.BiomeId.PLAINS:
					return "草原石块"
				Generator.BiomeId.SNOW:
					return "冻岩碎石"
				Generator.BiomeId.DESERT:
					return "风化砂岩"
				_:
					return "小石头"
		Layout.Kind.LARGE_ROCK:
			match biome_id:
				Generator.BiomeId.SNOW:
					return "雪地花岗岩"
				Generator.BiomeId.DESERT:
					return "巨型砂岩露头" if (variant & 1) == 0 else "层状砂岩块"
				_:
					return "大石头"
		_:
			match biome_id:
				Generator.BiomeId.PLAINS:
					return "草原野花草甸"
				Generator.BiomeId.SNOW:
					return "寒地苔草" if (variant & 1) == 0 else "霜雪矮灌"
				Generator.BiomeId.DESERT:
					if (variant & 3) == 3:
						return "干枯漂木"
					return "荒漠灌木" if (variant & 3) == 2 else "荒漠旱草"
				_:
					return "丛林草丛"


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
	# F3 只检查可见区块的物件。2×2 大树的根在左上格，向右下各多保留一格。
	for coord: Vector2i in _active:
		if not area.intersects(Rect2i(coord * Generator.SIDE, Vector2i.ONE * (Generator.SIDE + 1))):
			continue
		var chunk_view := _active[coord]
		for view: WorldVisuals.PropView in chunk_view.props.values():
			if not area.intersects(view.placement.cells):
				continue
			var color := Color(1.0, 0.62, 0.32, 0.78) if view.placement.is_solid() else Color(0.38, 0.87, 0.46, 0.45)
			_draw_cell_rect(view.placement.cells, color)
	_build_system.draw_debug_overlay(grid_overlay, area)
	_draw_rect_list_bounds(area, _territory_system.get_all_territory_rects(), Color(0.24, 0.86, 0.94, 0.65))
	_draw_rect_list_bounds(area, _territory_system.get_all_factory_rects(), Color(0.42, 0.64, 0.98, 0.55))
	if interaction_cursor.visible:
		var hover_cell := world_cell_at_screen(get_viewport().get_mouse_position())
		var hover_st := _build_system.get_structure_view(hover_cell)
		if hover_st != null and BuildSystem.is_factory_structure(hover_st.structure_id):
			var supply_rects: Array[Rect2i] = [_factory_system.supply_rect_for_factory(hover_st.cell)]
			_draw_rect_list_bounds(area, supply_rects, Color(0.32, 0.78, 1.0, 0.72))
	for absorb_rect: Rect2i in _territory_system.get_all_base_absorb_rects(base_absorb_radius):
		if area.intersects(absorb_rect):
			_draw_cell_rect(absorb_rect, Color(0.50, 0.92, 0.58, 0.45))
	if _spawn_base != null:
		_draw_cell_rect(Generator.BASE_FOOTPRINT, Color(0.41, 0.91, 0.88, 0.96))
		for pillar_cell in Generator.BASE_PILLAR_CELLS:
			_draw_cell_rect(Rect2i(pillar_cell, Vector2i.ONE), Color(0.41, 0.91, 0.88, 0.78))
	_draw_cell_rect(Rect2i(world_cell_at_view(player.position), Vector2i.ONE), Color(0.42, 0.80, 1.0, 0.85))
	if streaming_edges.shape != null:
		# 红线标记暂时挡住未就绪区域的物理边缘，便于用低加载预算复验。
		grid_overlay.draw_multiline(_boundary_shape.segments, Color(0.96, 0.33, 0.31, 0.85), 2.0)


func _draw_rect_list_bounds(area: Rect2i, rects: Array[Rect2i], border_color: Color) -> void:
	var safe := area.grow(1)
	for rect: Rect2i in rects:
		if not rect.intersects(safe):
			continue
		var x0 := maxi(rect.position.x, safe.position.x)
		var x1 := mini(rect.end.x, safe.end.x)
		var y0 := maxi(rect.position.y, safe.position.y)
		var y1 := mini(rect.end.y, safe.end.y)
		if rect.position.y >= safe.position.y and rect.position.y <= safe.end.y and x0 < x1:
			_draw_ground_segment(Vector2(x0, rect.position.y), Vector2(x1, rect.position.y), border_color)
		if rect.end.y >= safe.position.y and rect.end.y <= safe.end.y and x0 < x1:
			_draw_ground_segment(Vector2(x0, rect.end.y), Vector2(x1, rect.end.y), border_color)
		if rect.position.x >= safe.position.x and rect.position.x <= safe.end.x and y0 < y1:
			_draw_ground_segment(Vector2(rect.position.x, y0), Vector2(rect.position.x, y1), border_color)
		if rect.end.x >= safe.position.x and rect.end.x <= safe.end.x and y0 < y1:
			_draw_ground_segment(Vector2(rect.end.x, y0), Vector2(rect.end.x, y1), border_color)


func _draw_ground_segment(cell_a: Vector2, cell_b: Vector2, color: Color) -> void:
	var origin_px := Vector2(_origin_chunk * Generator.SIDE)
	var p0 := _projection.ground_to_view((cell_a - origin_px) * Generator.CELL_SIZE)
	var p1 := _projection.ground_to_view((cell_b - origin_px) * Generator.CELL_SIZE)
	grid_overlay.draw_line(p0, p1, color, 2.0)


func _draw_cell_rect(cells: Rect2i, color: Color) -> void:
	var rect := _projection.rect_to_view(Rect2(_local_ground(cells.position), Vector2(cells.size) * Generator.CELL_SIZE))
	grid_overlay.draw_rect(rect.grow(-1.0), color, false, 2.0)
