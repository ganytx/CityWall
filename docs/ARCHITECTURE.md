# 架构与文件索引

本文记录玩法的位置与依赖。根目录 `project.godot` 以移动测试场景为入口。正面与背面的待机和移动使用已有图集。下列未落地的游戏模块仍为候选。

## 候选模块及职责

| 功能 | 建议职责 | 建议交互 | 对应计划 |
| --- | --- | --- | --- |
| 项目入口 | 组装游戏世界、输入和界面，记录可直接运行的入口场景 | 将操作交给负责该行为的模块 | [T0、T1（候选）](TASK_PLAN.md) |
| 平面世界 | 按种子生成区块地表和自然占格，按窗口流送数据与画面 | 通过绝对格坐标查询自然物件；矿脉和其他群系待定 | T-WORLD-01、T-WORLD-03 |
| 建造与城墙 | 处理放置、限制与城墙状态。需要成本时与后勤交互 | 查询放置条件，报告放置结果 | T2 |
| 管道物流 | 管理端点、连接、已确认的转运规则与在途状态 | 向资源来源请求资源，向目的地交付并处理交付结果 | T3、T6、T7 |
| 后勤 | 管理资源来源、接收、库存与消耗中经用户确认的部分 | 向物流公开来源或目的地，向使用资源的功能公开必要操作 | T4 |
| 怪物与防御 | 管理虚构怪物行为及约定的防御判定 | 查询世界和目标，通过城墙支持的入口交互 | T5 |
| 界面与配置 | 界面展示已确认的状态，配置提供明确的调参入口 | 展示库存、运输或验收所需反馈，读取对应模块的配置 | 随当前任务接入 |

模块按功能描述，实际场景树、目录、脚本语言和消息接口以用户需求和已有工程为准。候选数据流是「资源来源 → 管道转运 → 后勤接收 → 已确认的资源用途」。确认物流规则时要明确哪个模块持有库存、哪个模块记账在途数量、满仓和断线时如何更新状态。

## 实现时的参考

- 优先沿用已有目录和代码约定。新功能可按场景或功能把关联场景、脚本和专用资源放在一起。参见 [Godot 项目组织](https://docs.godotengine.org/en/stable/tutorials/best_practices/project_organization.html)。
- 若使用 GDScript，可在适合的场景或资源中通过 `@export` 提供 Inspector 调参。多实例共用的配置可考虑自定义 `Resource`。明确哪些是共享配置、哪些是场景覆盖。库存余量和城墙当前耐久一类运行状态应有清晰的所属实例。参见 [导出属性](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_exports.html) 和 [Godot Resources](https://docs.godotengine.org/en/stable/tutorials/scripting/resources.html)。
- 当取舍影响实现时，用项目实际的 Godot 4 小版本核对 API，再将定案记入 [决策记录](DECISIONS.md)。

## 已存在的工程文件

| 真实路径 | 类型 | 功能与职责 | 入口或被谁引用 | 关联任务 |
| --- | --- | --- | --- | --- |
| `project.godot` | Godot 工程配置 | 指定移动测试为主场景，保存 WASD Input Map 与基础画布尺寸 | 由用户在 Godot 中打开并运行 | T-CHAR-04 |
| `scenes/movement_test/movement_test.tscn` | 启动场景 | 放置玩家、测试场地边界与按键提示 | `project.godot` 的主场景；实例化 `player.tscn` | T-CHAR-04 |
| `scenes/movement_test/test_ground.gd` | 测试场地绘制脚本 | 从场景的 `Ground/Boundary` 读取矩形，绘制网格与参照地砖 | 挂在启动场景的 `Ground` | T-CHAR-04 |
| `scenes/player/player.tscn` | 角色场景 | `Player` 以脚底为原点，包含脚部碰撞、`AnimatedSprite2D`、`HeldItem` 绘制节点和跟随相机 | 被移动测试、森林与区块场景实例化 | T-CHAR-04、T-ITEM-03 |
| `scenes/player/player_controller.gd` | 角色控制脚本 | 读取 WASD、移动车身、配置地面投影和动画；按正背面与左右朝向绘制手持图标，使用动画达到或越过命中帧时发出一次 `use_impact`（防掉帧漏判） | `ChunkWorld` 将 Hotbar 的选中物品转给 `MiningSystem` / `set_held_item()`，通过 `play_use()` 触发动作 | T-CHAR-04、T-WORLD-02、T-ITEM-03、T-REFACTOR-01 |
| `scenes/forest_preview/forest_preview.tscn` | 独立森林样板场景 | 地面、投影层、ContactShadows 接触阴影层、边界、Y 排序、玩家及调试层 | 打开后按 F6，复用 `player.tscn` | T-WORLD-01、T-WORLD-02 |
| `scenes/forest_preview/forest_layout.gd` | 森林布局 | 保存格尺寸、地表值和占格表，按种子放置草和树。大树全部占地格共享同一物件 | `generate()` 生成数据，`get_occupant()` 查询格内容 | T-WORLD-01 |
| `scenes/forest_preview/forest_preview.gd` | 独立森林样板显示脚本 | 组装固定布局，提供角色与物件投影、视觉材质、阴影与 F3/F4 输入 | 仅服务于独立样板 `forest_preview.tscn`；不再被 `chunk_world.gd` 继承 | T-WORLD-01～02 |
| `scenes/forest_preview/forest_projection.gd` | 森林样板坐标转换 | `ground_to_view()`、`view_to_ground()`、`rect_to_view()` 在逻辑地面与画面平面间转换 | `forest_preview.gd` 持有实例；区块世界改用 `WorldProjection` | T-WORLD-02 |
| `scenes/forest_preview/forest_ground.gdshader` | 地面过渡着色器 | 按地表遮罩混合泥地和苔地；增加林地遮阴与地面空气透视 | Ground 的 ShaderMaterial，由显示脚本传入遮罩、视觉参数及相机中心 | T-WORLD-01、T-WORLD-02 |
| `scenes/forest_preview/forest_depth.gdshaderinc` | 公共景深函数 | 相对相机距离控制远景褪色、降饱和与前景压暗 | 被地面、精灵及阴影 shader include；无模糊采样 | T-WORLD-02 |
| `scenes/forest_preview/forest_sprite.gdshader` | 直立精灵着色 | 按根部 Y 统一衰减；区块场景再把脚底投影到地面，整张立绘共用根部格宽倍率 | 草树按贴图共享材质，玩家单独材质；固定森林样板的近大远小默认为 0 | T-WORLD-02、T-WORLD-04 |
| `scenes/forest_preview/forest_shadow.gdshader` | 投影着色 | 从精灵 alpha 生成固定色投影、贴地投影并校正梯形的 UV 插值 | 树影、ContactShadows 和运行时 Player/ProjectedShadow 均参与空气透视；人物影子同步动画帧和翻转 | T-WORLD-02、T-WORLD-04 |
| `scenes/forest_preview/forest_perspective.gdshaderinc` | 共享透视函数 | 从当前相机中心和视野高度计算分母，提供地面投影和反投影 | 被区块地表、精灵、阴影和调试图元复用 | T-WORLD-04 |
| `assets/world/forest/` | 森林美术 | 泥苔地表；`tree_amber.png`、`tree_pine.png`、`tree_tall_fir.png`、`tree_tall_elm.png`；`grass_thin.png`、`grass_moss.png`、`grass_tall_reed.png`、`grass_tall_straw.png` | 森林共用显示脚本按存档变体索引选择贴图。旧 `tree_oak.png`、`grass_olive.png`、`grass_straw.png` 作为历史源素材。来源见 [SOURCE.md](../assets/world/forest/SOURCE.md) | T-WORLD-01、T-WORLD-05 |
| `docs/previews/forest_style.png` | 画风示意 | 用同组素材离线合成的空地画面 | 审阅素材比例与配色 | T-WORLD-01 |
| `scenes/chunk_world/chunk_world.tscn` | 可运行的区块世界场景 | 近处地表、阴影、Y 排序（含 `BeamAnchor/BaseBeam` 光柱）、`LogisticsLines` 物流黑线层、`PowerArcs` 电弧层、玩家、独立 WorldCamera、区块调试与 HUD（含 `Hotbar`、`BaseCraftPanel`、`NewWorldButton`、`NewWorldDialog`）和 StreamingBoundary 临时碰撞 | 在编辑器打开后按 F6，复用 `player.tscn` | T-WORLD-03、T-ITEM-03、T-REFACTOR-01、T-POWER-01、T-LOGISTICS-01 |
| `scenes/chunk_world/chunk_world.gd` | 区块流送与世界主控 | 直接继承 `Node2D`，通过显式 `preload` 组合 `WorldProjection`、`WorldVisuals`、`DropSystem`、`BuildSystem`、`PowerSystem`、`LogisticsSystem`、`MiningSystem` 与 30 格 `_base_inventory`；管理流送、相机、基地边界校验、物流状态定时落盘和世界格读写 | 地格反投影用 `world_cell_at_screen()`，跨区块树统一归属左上根格 | T-WORLD-03、T-ITEM-03、T-REFACTOR-01、T-POWER-01、T-LOGISTICS-01 |
| `scenes/chunk_world/world_projection.gd` | 投影工具脚本 | 统一管理斜俯视 `y_scale`、相机近大远小透视与反投影以及 `set_visual_bounds()` CPU 裁剪外扩 | 由 `ChunkWorld`、`DropSystem`、`MiningSystem`、`PowerSystem` 与 `WorldVisuals` 显式 `preload` 共用 | T-REFACTOR-01 |
| `scenes/chunk_world/world_visuals.gd` | 视觉渲染脚本 | 管理树/草/石贴图数组、材质缓存与大气参数，创建/销毁直立精灵与阴影，并用预计算单位圆仅对实体物件绘制接触阴影 | 由 `ChunkWorld`、`DropSystem`、`BuildSystem` 和 `MiningSystem` 显式 `preload` 组合调用 | T-REFACTOR-01 |
| `scenes/chunk_world/drop_system.gd` | 掉落表现层脚本 | 绑定 `WorldDrops` 信号与近场区块激活状态，管理地面掉落实体渲染与朝向投递/区域收料接口 | 由 `ChunkWorld` 持有，`MiningSystem`、`PowerSystem` 与 `LogisticsSystem` 调用 | T-REFACTOR-01、T-POWER-01、T-LOGISTICS-01 |
| `scenes/chunk_world/power_system.gd` | 电力网络与电弧脚本 | 管理发电机、特斯拉中继与开采器节点表，BFS 计算 8 格连通分量并按每台发电机 5 个名额供电；推进开采器 6 秒自动产铜并绘制动态锯齿电流电弧 | 由 `ChunkWorld` 每帧推进与绘制，`BuildSystem` 注册/注销电力设施，`MiningSystem` 查询 F3 状态 | T-POWER-01 |
| `scenes/chunk_world/logistics_system.gd` | 物流网络与基地收料脚本 | 管理物品运输装置（2 连/10 容）与中继站（4 连/20 容）正交 5 格顺时针匹配、压线重配、基地跳数 BFS、3 格自动收料、沿线渲染传输掉落物、加粗中继输出方向箭头及序列存盘 | 由 `ChunkWorld` 每帧推进与绘制，`BuildSystem` 注册/拆除节点，`MiningSystem` 查询 F3 状态 | T-LOGISTICS-01 |
| `scenes/chunk_world/build_system.gd` | 建造与矿脉显示脚本 | 编码/解码 `cell_payloads`，维护活跃区块 `floor_mask`、地表铜矿/蓝水晶显示、石墙及电力/物流设施实例与碰撞，执行资源格限制、自动清草、地板返还及 `can_place_building()` 地板校验 | 由 `ChunkWorld` 组合并与 `PowerSystem`、`LogisticsSystem`、`MiningSystem` 协同 | T-BUILD-01、T-POWER-01、T-LOGISTICS-01 |
| `scenes/chunk_world/mining_system.gd` | 挖掘与建造交互脚本 | 管理鼠标格框、交互距离、手持建造、镐子挥动命中（自然物→玩家结构→地板→无限铜矿脉）、根部血条、碎屑粒子与 F3 电力/物流状态展示 | 由 `ChunkWorld` 组合并传入受控回调 | T-REFACTOR-01、T-BUILD-01、T-POWER-01、T-LOGISTICS-01 |
| `scenes/chunk_world/chunk_save.gd` | 区块、仓库与物流存档 | 读写地表、植被、石头、破坏记录、建设载荷、`default_world.save`、`player.save`（含玩家栏与基地 30 格 `base_slots`）及 `logistics.save` | `ChunkWorld` 在加载、物品变更、拓扑变动与退出时调用 | T-WORLD-03、T-ITEM-04、T-REFACTOR-01、T-BUILD-01、T-LOGISTICS-01 |
| `scenes/chunk_world/spawn_base.gd` | 原点基地 | 2×2 核心加八个 1 格柱子碰撞（静态缓存贴图防泄漏）。各柱立绘单独参与 Y 排序 | `ChunkGenerator.spawn_base_at()` 指定唯一归属区块。世界传入标量地面纵向比例和已投影的原点 | T-ITEM-05、D-26、T-REFACTOR-01、T-LOGISTICS-01 |
| `scenes/chunk_world/base_beam.gdshader` | 信标动态光柱 | 通过加色混合绘制青蓝光芯和晕光 | `ChunkWorld` 在 `YSorted/BeamAnchor` 定位光口并延伸至视口上沿。本体离屏或基地卸载时收起光柱 | D-26、D-28 |
| `scenes/chunk_world/base_craft_panel.tscn`、`scenes/chunk_world/base_craft_panel.gd` | 基地工坊与仓库双页签面板 | 提供「工坊合成」（8 配方、合并仓库与背包显示、优先扣基地仓库）与「基地仓库 (30 格)」（点击存取及一键存料） | `ChunkWorld` 右键基地打开，`ItemInventory.try_craft_combined()` 原子扣料提交 | T-ITEM-05、T-REFACTOR-01、T-LOGISTICS-01 |
| `scenes/chunk_world/natural_hit_effect.gd` | 自然目标血量与根部血条 | 处理受伤后的血量与回血，按剩余比例绘制像素血条，按占地子格累计局部受损比例（钳制 `[0,1]` 防止越界） | `MiningSystem` 管理根格、透视与血条回收，`ChunkWorld` 负责实际破坏写盘 | T-ITEM-03、T-ITEM-04、T-REFACTOR-01 |
| `scenes/chunk_world/mining_particles.gd` | 一次挖掘命中的碎屑 | 用当前物件材质的代表色绘制像素颗粒，命中后飞出并淡去 | 从命中子格在根部的视觉位置发出，`MiningSystem` 推进生命周期 | T-ITEM-04 |
| `scenes/chunk_world/chunk_generator.gd` | 自然地图生成器 | `generate_chunk()` 通过种子与绝对区块坐标计算 18×18 苔量遮罩、16×16 植被占地及跨界树；定义基地 4 区块及加宽柱阵 | 返回 `RefCounted` 数据，可脱离场景批量生成。`biome_at()` 是群系查询入口 | T-WORLD-03、T-REFACTOR-01 |
| `scenes/chunk_world/chunk_ground.gdshader` | 按区块绘制泥苔地表 | 先投影四角，再对画面逐像素反投影到原地表 UV；保留泥苔跨区块过渡 | 只在渲染区给每块地面设置对应遮罩与区块显示尺寸 | T-WORLD-03、T-WORLD-04 |
| `scenes/chunk_world/chunk_plane_geometry.gdshader` | 调试格线与地面图元透视 | 让 F3 格线、加载边缘和玩家脚边的接触阴影与地形共用投影 | `ChunkWorld` 初始化时设置材质。实际碰撞形状保留原空间坐标 | T-WORLD-04 |
| `scenes/hotbar/hotbar.tscn`、`scenes/hotbar/hotbar.gd` | 单行物品栏 | 区块场景的 HUD 子场景，显示槽位并处理选槽。选槽或拾取改变当前选中物品时发出 `selected_item_changed` | 持有 `ItemInventory`，收到 `changed` 后刷新图标与数量。可见栏框屏蔽地面点击 | T-ITEM-01、T-ITEM-02、T-ITEM-03 |
| `scenes/items/item_inventory.gd` | 物品栏与仓库数据 | 管理槽位与堆叠。提供 `try_insert()`、`try_consume()`、`transfer_slot_to()`、跨库存原子 `try_craft_combined()` 与 `serialize()` / `deserialize()` | Hotbar、基地 30 格仓库、BaseCraftPanel 与 ChunkSave 共用 | T-ITEM-02、T-ITEM-05、T-REFACTOR-01、T-BUILD-01、T-LOGISTICS-01 |
| `scenes/items/item_registry.gd` | 物品注册表 | 集中 `preload` 全部已定义 `.tres` 物品并提供 `get_item(item_id)` 解析入口 | `ChunkWorld` 读取 `player.save` 与 `logistics.save` 时调用 | T-BUILD-01、T-LOGISTICS-01 |
| `scenes/items/world_drops.gd` | `WorldDrops` 掉落实体数据 | 管理独立 `DropEntity`（随机弹散、漂浮、超 5 合并、朝向投出、区域吸取与邻域拾取），支持跨卸载保留内存数量 | `DropSystem` 与 `LogisticsSystem` 调用 | T-ITEM-02、T-REFACTOR-01、T-LOGISTICS-01 |
| `assets/world/build/` | 建筑与矿脉素材 | `floor_wood.png`、`floor_stone.png`、`stone_wall.png`、`copper_ore.png`、`blue_crystal.png`、`basic_extractor.png`、`generator.png`、`tesla_coil.png`、`item_transporter.png`、`logistics_relay.png`，来源见 [SOURCE.md](../assets/world/build/SOURCE.md) | `chunk_ground.gdshader` 与 `build_system.gd` 加载使用 | T-BUILD-01、T-POWER-01、T-LOGISTICS-01 |
| `assets/items/item_transporter.tres`、`item_transporter.png` | 物品运输装置物品 | 稳定 ID 为 `item_transporter`，`place_category = STRUCTURE`，24×24 px 图标 | 基地工坊合成（2 木+2 铜）后放置参与物流运输 | T-LOGISTICS-01 |
| `assets/items/logistics_relay.tres`、`logistics_relay.png` | 物流中继站物品 | 稳定 ID 为 `logistics_relay`，`place_category = STRUCTURE`，24×24 px 图标 | 基地工坊合成（5 木+5 铜）后充当 4 向中继与加粗输出枢纽 | T-LOGISTICS-01 |
| `assets/items/copper.tres`、`copper.png` | 铜矿物品 | 稳定 ID 为 `copper`，24×24 px 图标 | 手挖铜矿脉或通电开采器掉落，用于合成发电机与特斯拉装置 | T-POWER-01 |
| `assets/items/generator.tres`、`generator.png` | 发电机物品 | 稳定 ID 为 `generator`，`place_category = STRUCTURE`，24×24 px 图标 | 基地工坊合成后放置在蓝水晶上提供 5 台设备供电能力 | T-POWER-01 |
| `assets/items/tesla_coil.tres`、`tesla_coil.png` | 特斯拉装置物品 | 稳定 ID 为 `tesla_coil`，`place_category = STRUCTURE`，24×24 px 图标 | 基地工坊合成后充当 8 格无线输电中继 | T-POWER-01 |
| `assets/items/item_definition.gd`、`assets/items/wood.tres`、`assets/items/wood.png` | 物品定义和木头图标 | `Resource` 保存稳定 ID、中文显示名、物品栏图标、可选地面立绘和最大堆叠。木头图标为 24×24 px | 木头是测试刷出的物品，掉落与物品栏共享。同一图标的来源见 [物品素材](../assets/items/SOURCE.md) | T-ITEM-01、T-ITEM-02 |
| `assets/items/pickaxe.tres`、`assets/items/pickaxe.png` | 起始镐子 | 稳定 ID 为 `pickaxe`，20×20 px 透明图标，握点设在木柄 | `ChunkWorld` 发放到首格。手持、物品栏和掉落沿用同一资源定义 | T-ITEM-03 |
| `assets/items/stone.tres`、`assets/items/stone.png` | 石头物品 | 稳定 ID 为 `stone`，24×24 px 透明图标，使用默认堆叠上限 | 共用于掉落、物品栏和手持 | T-ITEM-04 |
| `assets/items/basic_extractor.tres`、`assets/items/basic_extractor.png` | 初级开采器物品 | 稳定 ID 为 `basic_extractor`，24×24 px 像素图标 | 基地合成产物，和其他物品共享物品栏与手持规则 | T-ITEM-05 |
| `assets/items/stone_wall.tres`、`stone_wall.png` | 石墙物品 | 稳定 ID 为 `stone_wall`，24×24 px 城垛石砖图标 | 基地合成产物（4 石头→1），共享物品栏与掉落规则 | T-REFACTOR-01 |
| `assets/items/wood_floor.tres`、`wood_floor.png` | 木制地板物品 | 稳定 ID 为 `wood_floor`，24×24 px 木板地板图标 | 基地合成产物（1 木头→1），共享物品栏与掉落规则 | T-REFACTOR-01 |
| `assets/items/stone_floor.tres`、`stone_floor.png` | 石制地板物品 | 稳定 ID 为 `stone_floor`，24×24 px 石板地板图标 | 基地合成产物（1 石头→1），共享物品栏与掉落规则 | T-REFACTOR-01 |
| `assets/world/forest/spawn_beacon.png`、`assets/world/forest/base_column_atlas.png` | 原点基地美术 | 用户最终附件拆出的信标和六块柱阵图集 | `spawn_base.gd` 裁取信标本体，并复用四个独立柱纹样摆放八柱。素材来源见 [森林素材](../assets/world/forest/SOURCE.md#基地素材) | T-ITEM-05、D-26 |
| `assets/world/forest/rock_small_gray.png`、`rock_small_moss.png`、`rock_large_gray.png`、`rock_large_brown.png` | 石头立绘 | 两个小石头变体和两个大石头变体，来源见 [森林素材](../assets/world/forest/SOURCE.md#石头素材) | `forest_preview.gd` 以固定变体编号选择立绘，复用根部透视和落影 | T-ITEM-04 |
| `assets/characters/player/player_sprite_frames.tres` | Godot 动画资源 | 正背面待机、走路和四帧单次使用动画，可在 SpriteFrames 面板编辑素材时序 | 由 `Player/AnimatedSprite2D` 读取，播放速度适配使用动作的整轮长度 | T-CHAR-04、T-ITEM-03 |
| `assets/characters/player/source/character.aseprite` | 原始立绘副本 | 32×64、单帧；保留用户指定素材 | 导出时作为首帧一致性参照 | T-CHAR-01 |
| `assets/characters/player/source/character_idle.aseprite` | 可编辑动画源 | 基于 `citywall-character-front-idle.aseprite`，已同步用户在图集中修改的眨眼画面。保存8帧及 `Idle` 标签和时长 | 导出工具读取；用户用 Aseprite 编辑 | T-CHAR-01 |
| `assets/characters/player/character_idle.png` | PNG 图集 | 256×64 横排 8 帧，每帧32×64，透明背景 | 被 `player_sprite_frames.tres` 的 `idle_front` 引用 | T-CHAR-01、T-CHAR-04 |
| `assets/characters/player/frames/idle_00.png`～`idle_07.png` | 8 张逐帧 PNG | 按播放顺序导出，可逐帧检查 | 对应 JSON 的 `frames[].filename` | T-CHAR-01 |
| `assets/characters/player/character_idle.json` | 导出元数据 | 每帧矩形、原始毫秒时长、标签、源文件哈希和 GIF 预览时长 | 后续接入时读取时序；由导出工具生成 | T-CHAR-01 |
| `docs/previews/character_idle.gif` | 动画预览 | 6 倍整数放大，循环播放；不用于游戏贴图 | 用户验收 | T-CHAR-01 |
| `docs/previews/character_idle_frames.png` | 静态帧检查图 | 4 倍放大，标明原始帧时长 | 逐帧观察眨眼、呼吸与轮廓 | T-CHAR-01 |
| `assets/characters/player/source/character_back.aseprite` | 背面立绘 | 从附件重建的单帧偏侧背面，32×64，透明背景 | 背面待机的首帧参照 | T-CHAR-01B |
| `assets/characters/player/source/character_idle_back.aseprite` | 背面动画源 | 8 帧呼吸，头发随头部一起起伏，`Idle` 标签 | 供 Aseprite 编辑及素材工具导出 | T-CHAR-01B |
| `assets/characters/player/character_idle_back.png` | 背面图集 | 256×64 横排 8 帧，每帧 32×64，透明背景 | 被 `player_sprite_frames.tres` 的 `idle_back` 引用 | T-CHAR-01B、T-CHAR-04 |
| `assets/characters/player/frames/back/idle_00.png`～`idle_07.png` | 背面逐帧 PNG | 按播放顺序保存 8 帧 | 对应背面 JSON 的 `frames[].filename` | T-CHAR-01B |
| `assets/characters/player/character_idle_back.json` | 背面时序 | 记录图集矩形、帧时长、`Idle` 标签与源文件校验值 | 供后续按原节奏播放 | T-CHAR-01B |
| `docs/previews/character_idle_back.gif` | 背面动画预览 | 6 倍像素放大，2.37 秒循环 | 用户验收 | T-CHAR-01B |
| `docs/previews/character_idle_back_frames.png` | 背面帧检查图 | 4 倍像素放大并标记各帧时长 | 用户逐帧比较 | T-CHAR-01B |
| `assets/characters/player/source/character_walk_front.aseprite`、`character_walk_back.aseprite` | 移动动画源 | 正面与背面各 8 帧，带 `Walk` 标签 | Aseprite 时间轴、素材导出工具 | T-CHAR-02 |
| `assets/characters/player/character_walk_front.png`、`character_walk_back.png` | 移动图集 | 每张 256×64，横排 8 个透明帧 | 被 `player_sprite_frames.tres` 的 `walk_front`、`walk_back` 引用 | T-CHAR-02、T-CHAR-04 |
| `assets/characters/player/frames/walk_front/`、`frames/walk_back/` | 移动逐帧 PNG | 每个目录的 `walk_00.png`～`walk_07.png` 与对应图集一致 | 对应 JSON 中的 `frames[].filename` | T-CHAR-02 |
| `assets/characters/player/character_walk_front.json`、`character_walk_back.json` | 移动时序 | 记录帧区间、帧时长与源文件校验值 | 供后续按帧播放 | T-CHAR-02 |
| `docs/previews/character_walk_front.gif`、`character_walk_back.gif` 及两个同名前缀的 `_frames.png` | 移动预览 | GIF 显示循环，帧检查图供比较原帧 | 用户验收 | T-CHAR-02 |
| `assets/characters/player/source/character_use_front.aseprite`、`character_use_back.aseprite` | 放置／使用动画源 | 正面与背面各 4 帧，`Use` 标签设置为单次播放 | Aseprite 时间轴、素材导出工具 | T-CHAR-03 |
| `assets/characters/player/character_use_front.png`、`character_use_back.png` | 放置／使用图集 | 每张 128×64，横排 4 个透明帧 | 由 `player_sprite_frames.tres` 切取并用于区块交互 | T-CHAR-03、T-ITEM-03 |
| `assets/characters/player/frames/use_front/`、`frames/use_back/` | 放置／使用逐帧 PNG | 每个目录的 `use_00.png`～`use_03.png` 与对应图集一致 | 对应 JSON 中的 `frames[].filename` | T-CHAR-03 |
| `assets/characters/player/character_use_front.json`、`character_use_back.json` | 放置／使用时序 | 帧区间、帧时长、源文件校验值与单次播放设定 | 供后续接入时读取 | T-CHAR-03 |
| `docs/previews/character_use_front.gif`、`character_use_back.gif` 及两个同名前缀的 `_frames.png` | 放置／使用预览 | 单次播放的 GIF 与静态帧检查图 | 用户验收 | T-CHAR-03 |
| `tools/export_character_idle.py` | 离线素材工具 | 从 RGBA Aseprite 源动画导出 PNG、JSON 和 GIF | Python 与 Pillow。默认正面待机，`--back` 背面待机，`--walk front/back` 移动，`--use front/back` 放置／使用。方向参数任选其一 | T-CHAR-01、T-CHAR-01B、T-CHAR-02、T-CHAR-03 |
| 角色图集、逐帧图和帧检查图旁的 `.png.import` 文件 | Godot 导入描述 | Godot 为 PNG 生成的导入设置 | Godot 资源系统 | 素材导入 |

素材从 Aseprite 源文件导出为 PNG 图集、逐帧 PNG、时序 JSON 和 GIF。手改 PNG 图集后，须按帧把画面同步到源文件再运行导出工具，以免旧帧覆盖图集。帧时长在 Aseprite 时间轴调整。工具支持普通 RGBA 图层、正常混合和完全不透明的 cel。复杂分组、混合或 tilemap 应使用 Aseprite 原生导出。

先登记实际的 `project.godot` 路径及其项目入口。之后，每次新增或改动功能都要更新真实路径和职责。资源路径可记录为 `res://` 路径，仓库外层文件使用仓库相对路径。场景补充关键节点，脚本补充入口方法或信号，资源补充被引用位置及对应参数编号。文件移动时同步更新入口和使用方，删除时清理对应索引行及交叉引用。

## 从功能找文件

远处物流接线预留在坐标与数据层。`ChunkWorld._data` 为存档数据的内存缓存，`_active` 是可回收的近场实例。未来物流系统独立用绝对世界格或区块＋局部格记录状态并管理运行时钟。`get_natural_cell()` 优先使用缓存或区块文件，未探索的区块可临时采样；所有查询均不扩展加载范围。若要扫描多格，从 `ChunkSave.read_chunk()` 一次取得已有快照，未探索的区域再调用 `generate_chunk()`。`write_cell_payload()` 在提交成功后更新内存，空字节串移除该格字段；此接口用于单格建设数据写入。多格设施的一致性和物流批量持久化由相应模块负责。

后续建造拾取应使用 `ChunkWorld.world_cell_at_screen(viewport_position)`，先撤销相机画布变换，再撤销视觉透视。玩家、物件和碰撞本身的局部坐标仍用 `world_cell_at_view()`。`ChunkWorld._refresh_view_window()` 依反投影的视野范围扩大场景预载，并设置画面裁剪余量，使原坐标在画面外的树仍能正确进入画面。

物品掉落与存档中的天然地图分开管理。`WorldDrops` 在内存中持续记录独立 `DropEntity`，区块卸载只移除 `DropSystem._views` 里的精灵。局部 1.5 格邻域内实体数超过 5 个时，自动将同类多余实体滑行合并到主堆，真实件数在实体内叠加。回到区块时重建显示，重开场景清空本轮掉落和物品栏内容。`Tree Visual Scale` 当前默认 `1.5`，由 `WorldVisuals` 设置树精灵和局部投影尺寸；近场预载计算使用最大树贴图尺寸及斜影延伸，树碰撞仍按占地创建。

为每个已落地的功能保留一条能直接用于排查的记录。

```text
功能名与任务编号
触发方式与入口场景
场景路径及关键节点
脚本路径及入口方法或信号
配置或素材资源路径及引用方
状态的所属模块
参数编号与验收记录
```

随包 Markdown 文件的索引见 [README](../README.md)。参数的实际调节位置见 [机制参数清单](PARAMETERS.md)。
