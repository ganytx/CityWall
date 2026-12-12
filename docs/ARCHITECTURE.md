# 架构与文件索引

本文记录玩法的位置与依赖。根目录 `project.godot` 以开始界面场景（`scenes/main_menu/main_menu.tscn`）为入口。正面与背面的待机和移动使用已有图集。下列未落地的游戏模块仍为候选。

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

T-STABILITY-01 的数据边界：

- `ChunkWorld` 负责在退出前完成保存并处理失败。子系统档未读完时不生成覆盖数据。已加载世界的后续区块若读取失败，可以保存已加载的进度，坏块保留供检查。
- `ChunkSave` 使用 `build_transaction.save` 保护一次建造涉及的区块和放置扣料。事务成功后才改内存。进档先回滚未完成事务。其他子系统各自持有独立快照。
- `PowerSystem` 逐帧恢复供电节点。旧档首次用已存区块建立 `power_chunks/` 候选索引，之后只读候选块核对实际设施。`power.save` 记录优先级和开采进度。`BuildSystem.get_root_structure_view()` 只查内存里的近场视图。
- `TerritorySystem.find_teleport_landing_cell()` 负责候选格与优先级。`ChunkWorld` 负责预读、准备碰撞和切换相机。

| 真实路径 | 类型 | 功能与职责 | 入口或被谁引用 | 关联任务 |
| --- | --- | --- | --- | --- |
| `project.godot` | Godot 工程配置 | 指定开始界面为主场景，保存 WASD Input Map 与基础画布尺寸 | 由用户在 Godot 中打开并运行（F5 直达开始界面） | T-CHAR-04、T-MENU-01 |
| `scenes/main_menu/main_menu.tscn`、`scenes/main_menu/main_menu.gd`、`scenes/main_menu/menu_world_backdrop.gd`、`scenes/main_menu/menu_showcase_sprite.gdshader` | 开始界面、展示世界背景与多存档管理 | 提供「新世界」（自定义存档名与正整数种子防覆盖校验）、「加载存档」（多世界元数据展示、进入与二次确认删除）、「退出」；背景经 `1152×648` `SubViewport` 实时流式渲染只读专用展示世界（`menu_world_backdrop.gd`，预载窗至少 `8×6` 块，合并反投影视野及外围，首屏可见区就绪即渐亮并继续预载，复位分帧装卸并复用重叠区块，按实际投影轮廓裁剪 `Polygon2D` 地面，搭配无 `instance uniform` 的 `menu_showcase_sprite.gdshader` 实现零实例池占用），大视野缓慢右移巡游主基地、四生态、矿脉与雪地飘雪（保留旧版静态剪影脚本 `menu_backdrop.gd` 备查） | `project.godot` 主场景；选定或创建世界后先淡出 OP 再切换至 `chunk_world.tscn` | T-MENU-01、T-MENU-WORLD-01、T-POLISH-02 |
| `scenes/chunk_world/pause_menu.gd` | 游戏中暂停菜单控件 | 挂载于 `PauseLayer/PauseOverlay`（`PROCESS_MODE_ALWAYS`），提供「继续」「保存」「退出」与 `ESC` 恢复逻辑 | `ChunkWorld` 按 `ESC` 暂停游戏树后呼出，接收 `resume_requested`、`save_requested`、`exit_to_menu_requested` | T-MENU-01 |
| `scenes/movement_test/movement_test.tscn` | 独立移动测试场地 | 放置玩家、测试场地边界与按键提示 | 打开后按 F6 单独测试移动；实例化 `player.tscn` | T-CHAR-04 |
| `scenes/movement_test/test_ground.gd` | 测试场地绘制脚本 | 从场景的 `Ground/Boundary` 读取矩形，绘制网格与参照地砖 | 挂在启动场景的 `Ground` | T-CHAR-04 |
| `scenes/player/player.tscn` | 角色场景 | `Player` 以脚底为原点，包含脚部碰撞、`AnimatedSprite2D`、`HeldItem` 绘制节点和跟随相机 | 被移动测试、森林与区块场景实例化 | T-CHAR-04、T-ITEM-03 |
| `scenes/player/player_controller.gd` | 角色控制脚本 | 读取 WASD、移动车身、配置地面投影和动画；按正背面与左右朝向绘制手持图标，使用动画达到或越过命中帧时发出一次 `use_impact`（防掉帧漏判） | `ChunkWorld` 将 Hotbar 的选中物品转给 `MiningSystem` / `set_held_item()`，通过 `play_use()` 触发动作 | T-CHAR-04、T-WORLD-02、T-ITEM-03、T-REFACTOR-01 |
| `scenes/forest_preview/forest_preview.tscn` | 独立森林样板场景 | 地面、投影层、ContactShadows 接触阴影层、边界、Y 排序、玩家及调试层 | 打开后按 F6，复用 `player.tscn` | T-WORLD-01、T-WORLD-02 |
| `scenes/forest_preview/forest_layout.gd` | 森林布局 | 保存格尺寸、地表值和占格表，按种子放置草和树。大树全部占地格共享同一物件 | `generate()` 生成数据，`get_occupant()` 查询格内容 | T-WORLD-01 |
| `scenes/forest_preview/forest_preview.gd` | 独立森林样板显示脚本 | 组装固定布局，提供角色与物件投影、视觉材质、阴影与 F3/F4 输入 | 仅服务于独立样板 `forest_preview.tscn`；不再被 `chunk_world.gd` 继承 | T-WORLD-01～02 |
| `scenes/forest_preview/forest_projection.gd` | 森林样板坐标转换 | `ground_to_view()`、`view_to_ground()`、`rect_to_view()` 在逻辑地面与画面平面间转换 | `forest_preview.gd` 持有实例；区块世界改用 `WorldProjection` | T-WORLD-02 |
| `scenes/forest_preview/forest_ground.gdshader` | 地面过渡着色器 | 按地表遮罩混合泥地和苔地；增加林地遮阴与地面空气透视 | Ground 的 ShaderMaterial，由显示脚本传入遮罩、视觉参数及相机中心 | T-WORLD-01、T-WORLD-02 |
| `scenes/forest_preview/forest_depth.gdshaderinc` | 公共景深函数 | 相对相机距离控制远景褪色、降饱和与前景压暗 | 被地面、精灵及阴影 shader include；无模糊采样 | T-WORLD-02 |
| `scenes/forest_preview/forest_light.gdshaderinc` | 公共像素分档光照函数 | 参考 `sprite-lamp-godot` 对 `N·L` 与径向衰减做阶梯量化并按像素 alpha 裁剪输出 `LIGHT` | 被区块地表与直立精灵着色器复用 | T-TIME-01 |
| `scenes/forest_preview/forest_sprite.gdshader` | 直立精灵着色与受光 | 用普通 `uniform` 接收磨损，按根部 Y 统一衰减，合成屏幕对齐圆柱/半球程序化 `NORMAL_MAP` 并接入 `compute_pixel_light()` 分档受光 | 草树、角色与玩家建筑共用；无 `Light2D` 时默认样板表现不变 | T-WORLD-02～T-TIME-01 |
| `scenes/forest_preview/forest_shadow.gdshader` | 投影着色 | 从精灵 alpha 生成固定色投影、贴地投影并校正梯形的 UV 插值 | 树影、ContactShadows 和运行时 Player/ProjectedShadow 均参与空气透视；人物影子同步动画帧和翻转 | T-WORLD-02、T-WORLD-04 |
| `scenes/forest_preview/forest_perspective.gdshaderinc` | 共享透视函数 | 从当前相机中心和视野高度计算分母，提供地面投影和反投影 | 被区块地表、精灵、阴影和调试图元复用 | T-WORLD-04 |
| `assets/world/forest/` | 森林美术 | 泥苔地表；`tree_amber.png`、`tree_pine.png`、`tree_tall_fir.png`、`tree_tall_elm.png`；`grass_thin.png`、`grass_moss.png`、`grass_tall_reed.png`、`grass_tall_straw.png` | 森林共用显示脚本按存档变体索引选择贴图。旧 `tree_oak.png`、`grass_olive.png`、`grass_straw.png` 作为历史源素材。来源见 [SOURCE.md](../assets/world/forest/SOURCE.md) | T-WORLD-01、T-WORLD-05 |
| `docs/previews/forest_style.png`、`docs/previews/biomes_showcase.png` | 画风与四生态合集示意 | `forest_style.png` 为森林空地示意；`biomes_showcase.png` 为森林/平原/雪地/沙漠同比例四象限对比图 | 审阅各生态比例、配色与资源辨识度 | T-WORLD-01、T-BIOME-PREVIEW-01 |
| `scenes/biome_preview/biome_preview.tscn`、`biome_preview.gd`、`biome_layout.gd`、`biome_ground.gdshader` | 独立四生态展示样板场景 | 支持 `1～5` 切换四生态拼接全景与平原/雪地/沙漠/森林单生态视图，含跨生态边界平滑过渡、生态雾效、裸露铜矿/蓝水晶示范及 `Image.load_from_file()` 未导入回退；不修改 `chunk_world` | 复用 `player.tscn`、`forest_projection.gd`、`forest_sprite/shadow.gdshader`，待用户定案群系参数后接入主世界 | T-BIOME-PREVIEW-01 |
| `assets/world/biomes/` | 平原/雪地/沙漠扩展素材 | 按低像素写实方向制作的 `plains/`、`snow/`、`desert/` 地表（`152×76`）与植物/岩石贴图，沙漠不含仙人掌；尺寸与说明见 [SOURCE.md](../assets/world/biomes/SOURCE.md) | 供 `biome_preview` 展示，经用户确认后由主世界按生态采样引用 | T-BIOME-PREVIEW-01 |
| `scenes/chunk_world/chunk_world.tscn` | 可运行的区块世界场景 | 含 `WorldModulate`、`NightLights`、地面电线层（`FactoryGroundWires`）、Y 排序（含 `BeamAnchor/BaseBeam`）、`unshaded` 特效层（`LogisticsLines`、`FactoryLines`、`PowerArcs`、`CombatEffects`）、雪地天气特效（`SnowWeather`）、玩家、WorldCamera、HUD（含 `AlertVignette`、`AlertBanner`、`RespawnOverlay`、`HoverTooltip`、`MinimapPanel`、`TimeBadge`、`BaseCraftPanel`、`FullMapOverlay`）、`PauseLayer`（含 `PauseOverlay` 与 `GameOverOverlay`）和 StreamingBoundary | 由开始界面切入或在编辑器按 F6 启动，复用 `player.tscn` | T-WORLD-03～T-BIOME-03 |
| `scenes/chunk_world/snow_weather.gd` | 雪地像素风飘雪系统 | 维护 3 层景深像素雪粒对象池，按玩家所在处雪地权重平滑渐隐启停、随相机视口世界空间环绕并在 `ChunkWorld._shift_origin()` 时同步平移 | 挂于 `chunk_world.tscn` 的 `SnowWeather`，由 `ChunkWorld` 同步配置并每帧调用 `advance()` | T-BIOME-03 |
| `scenes/chunk_world/chunk_stream_worker.gd` | 每世界一个后台区块读取器 | 独享 `ChunkSave`、`Generator`，用 `Thread`、`Semaphore` 与短队列锁传送坐标和数据。读锁只保护读档与同坐标写前取消，计算阶段不持锁。后台不操作活动场景、不写盘 | `ChunkWorld` 控制投递、收取、弃用过期结果及退树时唤醒并等待退出 | T-PLAY-07 |
| `scenes/chunk_world/chunk_world.gd` | 区块流送与世界主控 | 组合协调全部子系统（含 `EnemySystem`）与 HUD/暂停/死亡复活/游戏结束界面；管理昼夜光影、暗影进攻、机枪还击、三级告警与屏幕红闪、主基地血量、全量保存 `save_all_state()`（大退关窗不再自动保存，仅由暂停菜单保存或退出触发） | `_advance_streaming()` 统一调度后台收发、分帧挂载、旧块回收与地图补算，`_advance_mounts()` 分开地表和物件，`GroundBuffers` 回收材质与遮罩，`_draw_chunk_contacts()` 只绘制所属区块，`_sample_streaming()` 记录 F3 峰值，死亡通过 `_close_full_map()` 解除地图静音。地格反投影用 `world_cell_at_screen()`，跨区块树统一归属左上根格 | T-WORLD-03～T-FACTORY-03 |
| `scenes/chunk_world/enemy_system.gd` | 暗影敌人与防御告警系统 | 按 `ChunkWorld` 每帧传入的玩家基础移速乘倍率推进追逐与行军，根据 `ChunkWorld.enemy_start_night` 管理波次生成（默认第 3 晚起）（按基地距离反比平方概率选定领地，在玩家进入追逐范围时临时改用玩家地面坐标，保留原基地 ID）、穿越树石/吞噬掉落物/遇墙强攻/沿途拆设施/秒杀玩家/白天散去、主基地离屏脉冲结算、`CombatEffects` 弹道与血条绘制（`ChunkWorld` 传入信标光口投影坐标，脉冲与机枪塔共用目标查询和击杀计数）及三级告警分发 | 由 `ChunkWorld` 推进与绘制，`FactorySystem` 机枪索敌与 `MiningSystem` 敌伤共建防御闭环 | T-ENEMY-01 |
| `scenes/chunk_world/alert_banner.gd`、`scenes/chunk_world/alert_vignette.gd`、`scenes/chunk_world/game_over_menu.gd` | 三级告警横幅、边缘红闪氛围与游戏结束界面 | `AlertBanner` 按 0～3 优先级提示黑夜/一/二/三级告警；`AlertVignette` 为二/三级警报提供屏幕四边红色氛围渐变闪烁；`GameOverMenu` 在主基地归零后冻结游戏并提供重载与返回主菜单 | 分别挂于 `HUD/AlertBanner`、`HUD/AlertVignette` 与 `PauseLayer/GameOverOverlay` | T-ENEMY-01、T-FACTORY-03 |
| `scenes/chunk_world/world_map_system.gd` | 探索位图、16×16 地图烘焙与地物查询 | 以每区块 `32` 字节 `16×16` 位图（`explored_masks` 存至 `map.save`）按相机视野外扩逐格记录探索，按所属区块过滤已碎水晶，复用区块内存中的生态与矿点数据。历史缩略图由后台准备区块，主线程在 `finish_bake()` 更新纹理，并提供含生态分类的地物悬停说明 `describe_explored_near()` | 由 `ChunkWorld` 按相机外扩视野逐格揭示，经回调接收 `BuildSystem` / 砍树变更通知，供 `WorldMapUI` 绘制与悬停查询 | T-MAP-01、T-BIOME-01 |
| `scenes/chunk_world/world_map_ui.gd` | 复用式小地图/大地图交互控件 | 按 `is_full_map` 渲染右上角小地图（跟随玩家、提示传送区、左键打开大地图）或全屏居中大地图（战雾迷雾、已探索区电路/物流网络与小圈节点及两侧渐变红线、拖拽、缩放、基地高亮传送及停留 `0.5 s` 后触发的像素格高亮与悬停提示框） | 分别挂于 `HUD/MinimapPanel/MinimapCanvas` 与 `HUD/FullMapOverlay/.../FullMapCanvas` | T-MAP-01 |
| `scenes/chunk_world/hover_tooltip.gd` | 0.5 秒鼠标停留浮窗 | 监听指针静止 `0.5s` 后自动弹出并防越界定位在视口内，持续实时刷新目标名称、血量、进度、弹药、保护与控制提示 | 挂于 `HUD/HoverTooltip`，由 `ChunkWorld._update_hover_tooltip()` 驱动 | T-FACTORY-02 |
| `scenes/chunk_world/world_projection.gd` | 投影工具脚本 | 统一管理斜俯视 `y_scale`、相机近大远小透视与反投影以及 `set_visual_bounds()` CPU 裁剪外扩 | 由 `ChunkWorld`、`DropSystem`、`MiningSystem`、`PowerSystem` 与 `WorldVisuals` 显式 `preload` 共用 | T-REFACTOR-01 |
| `scenes/chunk_world/world_visuals.gd` | 视觉渲染与四生态自然立绘脚本 | 经 `ItemDefinition.load_texture_from_res()` 安全加载四生态（森林/平原/雪地/沙漠，沙漠不含仙人掌）共 18 张自然树/草/石贴图并按生态与变体适配比例缩放、管理材质缓存与大气参数，创建/销毁直立精灵与阴影。`draw_contacts()` 支持区块局部坐标，世界以共享材质控制接触阴影透明度，菜单沿用原调用方式 | 由 `ChunkWorld`、`DropSystem`、`BuildSystem` 和 `MiningSystem` 显式 `preload` 组合调用 | T-REFACTOR-01、T-BIOME-01 |
| `scenes/chunk_world/drop_system.gd` | 掉落表现层脚本 | 绑定 `WorldDrops` 信号与近场区块激活状态，管理地面掉落实体渲染与朝向投递/区域收料接口。`spawn_production_drop()` 对树场与开采器调用 `LogisticsSystem.pick_production_landing()` 选格，再交给 `WorldDrops` 弹出 | 由 `ChunkWorld` 持有，`MiningSystem`、`PowerSystem`、`FarmingSystem` 与 `LogisticsSystem` 调用 | T-REFACTOR-01、T-POWER-01、T-LOGISTICS-01 |
| `scenes/chunk_world/power_system.gd` | 电力网络与电弧脚本 | 管理发电机、特斯拉中继、开采器（2/3 石 + 1/3 铜）、`2×2` 自动树场、子弹工厂、砖厂、机枪塔与哨塔节点表；对全部发电机与特斯拉按 8 格欧氏距离构造全局 Kruskal 最小生成树（仅骨干间渲染亮蓝电弧/暗青灰连线，不再对耗电设备画电流电弧），并按每台发电机 5 个名额供电。`_supply_sources` 记录设备与实际供电端，`ChunkWorld` 在 `FactoryGroundWires` 地面层调用 `draw_supply_wires()` 绘制白线，网络重算后立即刷新；电网重算后发出 `network_rebuilt` 信号同步工厂视觉 | 由 `ChunkWorld` 推进与绘制，`BuildSystem` 注册/注销节点，`WorldMapUI`、`FarmingSystem`、`FactorySystem` 与 `MiningSystem` 查询/展示 | T-POWER-01、T-TERRITORY-01、T-FACTORY-01、T-FACTORY-03 |
| `scenes/chunk_world/logistics_system.gd` | 物流网络与基地收料脚本 | 管理物品运输装置（2 连/10 容）与中继站（4 连/20 容）正交 5 格顺时针匹配、压线重配、多基地跳数 BFS、主/分基地 3 格向心吸收特效、为相邻生产设备选收料落点、玩家优先拾取避让、按在途进度绘制白点、中继输出两侧渐变红线（无箭头，经 `draw_red_gradient_polyline()` 与大地图共享）、`get_map_network_snapshot()` 只读快照及 `logistics.save` 持久保存（按发货格一次分组在途物品，保留节点和同起点物品顺序） | 由 `ChunkWorld` 推进与绘制，`BuildSystem` 注册/拆除节点，`TerritorySystem` 提供多基地列表 | T-LOGISTICS-01、T-TERRITORY-01 |
| `scenes/chunk_world/territory_system.gd` | 多基地领地、仓库与传送区校验 | 维护主基地与分基地集合（3×3 区块领地、2×2 区块工厂区、主基地柱内 `Rect2i(-4,-3,8,6)` 与分基地 `3` 格传送区），校验放置权限并提供全部基地清单、吸收矩形与可达判定 | 由 `ChunkWorld`、`BuildSystem`、`LogisticsSystem`、`WorldMapUI` 与 `MiningSystem` 共用 | T-TERRITORY-01、T-FACTORY-01、T-MAP-01 |
| `scenes/chunk_world/farming_system.gd` | 树种成长与自动树场脚本 | 维护手种树苗（600s）成长转树回调与 `2×2` 通电树场播种/进度推进（默认 180s）/自动砍伐掉木头循环，支持 `farming.save` 持久化 | 由 `ChunkWorld` 每帧推进，`BuildSystem` 注册/拆除，`MiningSystem` 投种与查询状态 | T-TERRITORY-01、T-FACTORY-01 |
| `scenes/chunk_world/factory_system.gd` | 工业设施与防御炮台脚本 | `on_chunk_available()` 按工厂寻路矩形决定是否失效线路缓存。管理子弹工厂与砖厂（无电自动暂停/接电自动恢复、上方闪电与停产标记跟随缩放后屋顶）、在 `FactoryGroundWires` 地面层用避障正交 BFS 绘制横平竖直蓝色电线与脉冲（按 8 邻域合并受保护墙段连线）、工厂右键停产与停机特效、石墙绿色微粒保护、机枪塔（弹容 10、警戒扫视、`advance_turret_combat()`）及 `factories.save` 持久化 | 由 `ChunkWorld` 每帧推进与绘制，`BuildSystem` 注册/拆除并经 `is_cell_blocked_cached()` 提供零读盘避障查询 | T-FACTORY-01～T-FACTORY-03 |
| `scenes/chunk_world/turret_head_view.gd` | 机枪塔旋转炮头与弹药条视图 | 挂于 `MACHINE_GUN` 的 `StaticBody2D` 下共用透视根点绘制双联可旋转枪管与紧凑弹药进度条 | 由 `BuildSystem` 创建并经 `FactorySystem` 回调更新旋转角与弹药数 | T-FACTORY-01 |
| `scenes/chunk_world/build_system.gd` | 建造与矿脉显示脚本 | `bind_chunk_ground()` 可复用地板遮罩，`draw_structure_contacts()` 只处理指定区块。`activate_chunk_structures()` 按矿点行和载荷索引续装，建筑根格与自然物共享单帧上限，完成后再发布碰撞就绪状态。4 字节 `cell_payloads` 编码支持 `2×2` 多格结构、领地与 `2×2` 区块工厂区/`4×4` 地板垫校验、地板渲染与矿脉显示（铜矿、蓝水晶共用 `1×1` `StaticBody2D` 碰撞并纳入避障，`break_crystal()` 成功写盘后注销矿点并通知地图。物理帧调用 `refresh_crystal_collisions()` 处理旧档站位重叠），提供 `is_cell_blocked_cached()` 供地面电线零读盘避障、以占地南缘对齐工厂、墙和门的立绘及投影，协调树场共根透视贴图、机枪塔炮头同步及分基地增删 | 由 `ChunkWorld` 组合并与 `PowerSystem`、`LogisticsSystem`、`TerritorySystem`、`FarmingSystem`、`FactorySystem`、`MiningSystem` 协同 | T-BUILD-01、T-POWER-01～T-BIOME-02 |
| `scenes/chunk_world/mining_system.gd` | 挖掘与建造交互脚本 | 处理蓝水晶单次镐击及拆发电机后停镐，管理单/多格绿红高亮框、手持工厂 `4×4` 地板预检、手持树种向树场投种、砍树 30% 掉树种、镐子拆除（含成树砍伐）、受损石墙查询/砖块回血、`apply_heal()` 减损，按需复制受损物件材质并在复原、移出场景时注销，以及 F3 工厂/炮台提示 | 由 `ChunkWorld` 组合并传入受控回调 | T-REFACTOR-01、T-BUILD-01、T-POWER-01、T-LOGISTICS-01、T-TERRITORY-01、T-FACTORY-01 |
| `scenes/chunk_world/chunk_save.gd` | 区块与全系统存档 | `configure_reader()` 为独立读取器绑定世界路径，`chunk_will_write` 在区块写入、建造提交和恢复前使同格旧读失效。读写地表、植被、建设载荷与可选 `removed_crystals` 局部格索引（旧档为空）、`world.save`（含 `world_name`、`updated_unix`）、`default_world.save`、`player.save`（含玩家站位 `player_pos`）、`logistics.save`、`farming.save`、`factories.save`、`map.save`、`stats.save` 与 `time.save`；提供开始界面多存档枚举 `list_worlds()`、查重/抽种与删除 `delete_world()` | `MainMenu` 与 `ChunkWorld` 共用 | T-WORLD-03～T-MENU-01 |
| `scenes/chunk_world/day_night_system.gd` | 昼夜时间、点光源、灯影与局部泛光 | 推进 24 小时时钟并保存 `time.save`，插值光色与计算日月斜影。复用 `16` 盏按透视裁剪的 `PointLight2D`，从 `ChunkWorld._collect_night_occluders()` 取活跃区块的遮光轮廓，投影后交给共享形状的 `LightOccluder2D`，并以叠加精灵绘制局部泛光 | 由 `ChunkWorld` 持有与推进，供 `WorldModulate`、`WorldVisuals` 与 `NightLights` 使用。`BuildSystem.collect_night_lights()` 为通电哨塔提供贴图灯罩坐标，主基地使用光柱的灯口坐标 | T-TIME-01、T-LIGHT-01 |
| `scenes/chunk_world/world_atmosphere.gdshader` | 世界画面的云影、调色、晨昏光束、薄雾与景深软化 | 单次世界后处理。云影复用反投影与无缝噪声，调色和光束按昼夜时刻混合。焦带读取屏幕副本的最近邻原图，失焦区读取同一副本的高斯 mip 层，并在线性采样的相邻层之间混合。薄雾使用独立的远景渐变 | 由 `chunk_world.tscn` 的 `WorldAtmosphere/Composite` 应用，绘制层位于世界与 HUD 之间。`ChunkWorld._update_world_atmosphere()` 传入焦点、目标软焦半径和合成参数，`_refresh_cloud_density_range()` 在噪声就绪或覆盖比例变动时校准云缘阈值 | T-LIGHT-02、T-LIGHT-03 |
| `scenes/chunk_world/time_hud_badge.gd` | HUD 昼夜时钟徽章 | 右栏常驻徽章，绘制像素太阳/弯月图标、24 小时制时刻、天数、昼夜阶段与演示倍速角标 | 挂于 `HUD/TimeBadge`，由 `ChunkWorld._apply_day_night_lighting()` 更新 | T-TIME-01 |
| `assets/fonts/wenquanyi_bitmap_song/wenquanyi_bitmap_song.fnt`、`wqy_atlas_00.png`、`wqy_atlas_01.png` | 文泉驿点阵宋体 12 px 原字形 | 从官方发布的 [文泉驿点阵宋体 1.0.0 RC1](https://sourceforge.net/projects/wqy/files/wqy-bitmapfont/1.0.0-RC1/) 转换成 AngelCode BMFont，源字形来自 [Debian 源码包](https://deb.debian.org/debian/pool/main/x/xfonts-wqy/)。原始 BDF 与生成器在同目录的 `source/`，许可及作者见 `COPYING.txt`、`README.upstream.txt` 和 `AUTHORS.txt` | `project.godot` 的 `gui/theme/custom_font` 供控件及 `ThemeDB.fallback_font` 自绘文字使用 | T-UI-FONT-01 |
| `assets/fonts/wenquanyi_bitmap_song/game_font.gd` | 位图字体系统补字入口 | 启动时恢复 BMFont 导入默认关闭的系统字体补字，原字体有字形的字符仍由位图字库显示 | 由 `project.godot` 的 `GameFont` 自动加载 | T-UI-FONT-01 |
| `assets/ui/pixel_theme.tres`、`assets/ui/timber.png`、`assets/ui/pixel_atlas.png` | 全局木框主题、九宫格图集与图标 | `timber.png` 的 30 个区域供 51 个 `StyleBoxTexture` 复用。面板与托盘通过 `axis_stretch_horizontal` 平铺顶梁，`expand_margin_top` 外扩装饰，保留原内容边距。原 `pixel_atlas.png` 提供信标、日、暮、月和垃圾桶图标 | `project.godot` 的 `gui/theme/custom` 加载。场景用控件变体，脚本通过 `CityWallSkin` 获取状态颜色、样式与图标。地图画布保留原有绘制 | T-UI-PIXEL-01、T-UI-WOOD-01 |
| `scenes/chunk_world/world_status_meter.gd` | 世界状态条绘制 | 将投影后的位置、尺寸和剩余量换算为整数像素，用深色边缘和亮上沿区分进度与底槽 | `natural_hit_effect.gd`、`enemy_system.gd` 与 `turret_head_view.gd` 调用，覆盖资源根部、基地、暗影和机枪 | T-UI-PIXEL-01 |
| `assets/audio/upgrade.wav` | 升级音效素材 | 48 kHz、16-bit PCM、立体声，供后续升级事件引用 | 用户提供的音频，见 [音频资产说明](../assets/audio/CREDITS.md) | T-ASSET-01 |
| `assets/audio/`与`assets/audio/music/` | 五个短音效 WAV 与 11 首背景伴奏（`op_*`/`a_*`/`c_*`/`d_*`/`n_*`） | 短音效为 `ui_click.wav`、`footstep.wav`、`placement.wav`、`pickaxe_hit.wav`、`turret_shot.wav`（`item_pickup.wav` 已停用，详见 `CREDITS.md`）；伴奏位于 `assets/audio/music/` | 分别由 `AudioWavLoader`（供 `InterfaceAudio`、`WorldAudio`）和 `MusicManager` 加载 | T-AUDIO-01、T-AUDIO-02、T-POLISH-01 |
| `scenes/audio/audio_wav_loader.gd` | WAV 运行时安全加载器 | 优先读取 Godot 已导入音频并可按需开启 `AudioStreamWAV` 前向循环；新 `.wav` 尚未导入时直接解析 RIFF/WAVE 构建 `AudioStreamWAV`。`load_pcm16()` 在导入缓存仍压缩且原文件可读时回退至源 WAV | 由 `InterfaceAudio` 与 `WorldAudio` 共用 | T-AUDIO-02、T-POLISH-01 |
| `scenes/audio/interface_audio.gd` | 界面点击声 | 监听进树的 `BaseButton.pressed`，快捷栏显式调用同一播放入口；附带细微音高随机起伏并允许暂停界面播放 | `project.godot` 自动加载 `InterfaceAudio`，经 `AudioWavLoader` 加载 `ui_click.wav` | T-AUDIO-01、T-AUDIO-02 |
| `scenes/audio/world_audio.gd` | 世界定位与脚步音效 | 复用 `AudioStreamPlayer2D` 声池播放放置/挖掘/机枪（已停用拾取音），按 5 段 PCM 单轨接续脚步（`-12 dB`、1.5 倍速），普通停步只取消下一步；重投影前停掉旧声效 | `ChunkWorld/WorldAudio` 使用 `Player/AudioListener2D`，经 `AudioWavLoader` 加载 `.wav` 供交互、移动与炮台回调调用 | T-AUDIO-01、T-AUDIO-02、T-POLISH-01 |
| `scenes/audio/music_manager.gd` | 全局动态伴奏管理器 | `PROCESS_MODE_ALWAYS` 双轨池；按场景/昼夜/脚下生态路由 `OP`/`A`/`C`/`D`/`N` 曲池、执行长留白、概率抽选和渐变。`MainMenu` 通过 `set_menu_dialog_open()` 独立调节 OP 音量倍率，世界暂停、大地图仍淡出静音 | `project.godot` 自动加载 `MusicManager`；由 `MainMenu` 与 `ChunkWorld` 在进入/切场景/开关弹窗/大地图与暂停时协同驱动 | T-AUDIO-02、T-AUDIO-UI-01、T-POLISH-01 |
| `scenes/chunk_world/spawn_base.gd` | 原点基地 | 2×2 核心加八个 1 格柱子碰撞（静态缓存贴图防泄漏）。信标底座下移，光柱跟随绘制矩形。各柱立绘单独参与 Y 排序 | `ChunkGenerator.spawn_base_at()` 指定唯一归属区块。世界传入标量地面纵向比例和已投影的原点 | T-ITEM-05、D-26、T-REFACTOR-01、T-LOGISTICS-01 |
| `scenes/chunk_world/base_beam.gdshader` | 信标动态光柱 | 通过加色混合绘制青蓝光芯和晕光 | `ChunkWorld` 在 `YSorted/BeamAnchor` 定位光口并延伸至视口上沿。本体离屏或基地卸载时收起光柱 | D-26、D-28 |
| `scenes/chunk_world/production_stats_system.gd` | 基地产量与消耗统计系统 | 追踪入库总量与最近 60 秒环形滑窗内每分钟进入量、每分钟消耗量及净速率，支持 `stats.save` 读写与快照排序 | 由 `ChunkWorld` 推进并绑定 `_base_inventory` 的 `item_inserted` / `item_consumed` 信号 | T-ECON-01 |
| `scenes/chunk_world/inventory_slot_button.gd` | 可拖拽库存槽位按钮 | 为仓库/随身栏槽位提供带图标数量缩略预览的拖拽发起与跨栏拖放接收，保留原单击信号 | 由 `BaseCraftPanel._build_slot_grid()` 实例化 | T-ECON-01 |
| `scenes/chunk_world/trash_drop_zone.gd` | 基地仓库垃圾桶投放区 | 自绘像素风垃圾桶与拖拽悬停红框反馈，接收拖入的仓库/随身栏物品并触发销毁 | 挂于 `base_craft_panel.tscn` 的 `StoragePage/BagRow/TrashZone` | T-ECON-01 |
| `scenes/chunk_world/base_craft_panel.tscn`、`scenes/chunk_world/base_craft_panel.gd` | 基地工坊、仓库与产量三页签面板 | 提供「工坊合成」（`5` 个分类模块先选后合，内页按可制与所需材料总数实时排序，含 15 配方优先扣共享仓库）、「基地仓库」（`30+5×N` 格、随身栏互转/拖拽整理与垃圾桶销毁）与「产量统计」（60 秒滑窗入库/消耗/净速率面板）；向右避让右侧 HUD `106 px` 并处于更高层，离开基地自动隐藏 | 仅由 `ChunkWorld` 靠近并右键主/分基地打开 | T-ITEM-05～T-GATE-UI-01 |
| `scenes/chunk_world/natural_hit_effect.gd` | 根部血条显示 | 根据传入的剩余血量比例绘制像素血条 | `MiningSystem` 管理血条的创建、透视和回收 | T-STABILITY-01 |
| `scenes/chunk_world/mining_damage_state.gd` | 逻辑伤势与回血 | 保存目标类型、生命值、命中部位与回血计时 | `MiningSystem` 按绝对格持有，砖厂通过 `MiningSystem.repair_wall()` 修理 | T-STABILITY-01 |
| `scenes/chunk_world/structure_catalog.gd` | 建筑定义目录 | 集中稳定的建筑存档编号、对应物品、占格尺寸 | 建造、物流、电力、领地和工厂共用 | T-STABILITY-01 |
| `scenes/chunk_world/mining_particles.gd` | 一次挖掘命中的碎屑 | 用当前物件材质的代表色绘制像素颗粒，命中后飞出并淡去 | 从命中子格在根部的视觉位置发出，`MiningSystem` 推进生命周期 | T-ITEM-04 |
| `scenes/chunk_world/chunk_generator.gd` | 自然地图与四生态生成器 | `prepare_stream_data()` 预计算地表遮罩字节、格子生态权重和天然矿点，运行时缓存不序列化。Voronoi + 域扭曲算法计算 `biome_weights_at()` / `biome_id_at()` / `biome_at()` 与 `18×18` 无缝 `build_biome_mask()`；`generate_chunk()` 按四生态差异生成树/草/石并控制 `deposit_at()` 分生态铜/水晶密度。传入区块时排除已破碎水晶，菜单只使用种子推算，兼容原有二进制存档 | 返回 `RefCounted` 数据，可脱离场景批量生成；由 `ChunkWorld` 同步 `Biomes` 导出配置 | T-WORLD-03～T-BIOME-01 |
| `scenes/chunk_world/chunk_ground.gdshader` | 四生态与地板区块地表着色器 | 主世界在顶点阶段投影，菜单以 `preprojected_ground` 接收已投影的顶点。两者共用反投影精确像素查样，以 `18×18` `biome_mask` 与 `terrain_mask` 叠加防串色活跃通道抖动混合森林/平原/雪地/沙漠 8 套地砖，支持木/石地板、程序化 `NORMAL_MAP` 与 `light()` 分档受光 | 由 `ChunkWorld._create_ground()` 传入各生态地表贴图与遮罩，`BuildSystem` 绑定地板与默认纹理 | T-WORLD-03～T-BIOME-01 |
| `scenes/chunk_world/chunk_plane_geometry.gdshader` | 调试格线与地面图元透视 | 让 F3 格线、加载边缘和玩家脚边的接触阴影与地形共用投影 | `ChunkWorld` 初始化时设置材质。实际碰撞形状保留原空间坐标 | T-WORLD-04 |
| `scenes/hotbar/hotbar.tscn`、`scenes/hotbar/hotbar.gd` | 单行物品栏与切槽名称提示 | 区块场景的 HUD 子场景，显示槽位、处理选槽并支持在栏上方淡出显示当前选中物品名称（`ItemNameLabel`，不挡地面点击）；选槽或拾取改变当前选中物品时发出 `selected_item_changed` | 持有 `ItemInventory`，收到 `changed` 后刷新图标与数量。仅 `Frame` 框体屏蔽地面点击 | T-ITEM-01、T-ITEM-02、T-ITEM-03、T-FACTORY-02 |
| `scenes/items/item_inventory.gd` | 物品栏与仓库数据 | 管理槽位与堆叠。提供 `try_insert()`、`try_consume()`、`clear_slot()`、`move_or_swap_slot()`、`transfer_slot_to()`、跨库存原子 `try_craft_combined()`、`item_inserted` / `item_consumed` 流向信号与 `serialize()` / `deserialize()` | Hotbar、基地 30 格仓库、BaseCraftPanel、ProductionStatsSystem 与 ChunkSave 共用 | T-ITEM-02～T-ECON-01 |
| `scenes/items/item_registry.gd` | 物品注册表 | 集中 `preload` 全部已定义 `.tres` 物品并提供 `get_item(item_id)` 解析入口 | `ChunkWorld` 读取 `player.save` 与 `logistics.save` 时调用 | T-BUILD-01、T-LOGISTICS-01 |
| `scenes/items/world_drops.gd` | `WorldDrops` 掉落实体数据 | 管理独立 `DropEntity`（随机弹散、自动产物定向弹出与同格合堆、漂浮、超 5 合并、朝向投出、区域吸取与邻域拾取），支持跨卸载保留内存数量 | `DropSystem` 与 `LogisticsSystem` 调用 | T-ITEM-02、T-REFACTOR-01、T-LOGISTICS-01 |
| `assets/world/enemies/` | 暗影怪物帧图 | `shadow_back_0..2.png`、`shadow_front_0..2.png`（6 帧 `36×48` 像素精灵，朝右基准） | `enemy_system.gd` 预加载渲染行走正反朝向与水平翻转 | T-ENEMY-01 |
| `assets/world/build/` | 建筑与矿脉素材 | `floor_wood.png`、`floor_stone.png`、`stone_wall.png`、`safe_gate.png`、`copper_ore.png`、`blue_crystal.png`、`basic_extractor.png`、`generator.png`、`tesla_coil.png`、`item_transporter.png`、`logistics_relay.png`、`tree_sapling.png`、`tree_farm.png`、`sub_base.png`、`bullet_factory.png`、`brick_factory.png`、`machine_gun_base.png`、`machine_gun_barrel.png`、`watchtower.png`，来源见 [SOURCE.md](../assets/world/build/SOURCE.md) | `chunk_ground.gdshader` 与 `build_system.gd` 加载使用 | T-BUILD-01～T-GATE-UI-01 |
| `assets/items/watchtower.tres`、`watchtower.png` | 哨塔物品 | 稳定 ID 为 `watchtower`，`place_category = STRUCTURE`，16×16 px 图标 | 基地工坊合成（12 木+8 石+4 铜），通电发光并监控 2×2 区块告警 | T-ENEMY-01 |
| `assets/items/safe_gate.tres`、`safe_gate.png` | 安全城门物品 | 稳定 ID 为 `safe_gate`，`place_category = STRUCTURE`，16×16 px 图标 | 基地工坊合成（12 石+3 木），须夹两墙之间，玩家可穿行、暗影只能破坏且属性同石墙 | T-GATE-UI-01 |
| `assets/items/bullet_factory.tres`、`bullet_factory.png` | 子弹工厂物品 | 稳定 ID 为 `bullet_factory`，`place_category = STRUCTURE`，24×24 px 图标 | 基地工坊合成（20 石+15 铜），需建于工厂区 4×4 地板中心 | T-FACTORY-01 |
| `assets/items/brick_factory.tres`、`brick_factory.png` | 砖厂物品 | 稳定 ID 为 `brick_factory`，`place_category = STRUCTURE`，24×24 px 图标 | 基地工坊合成（25 石+10 铜），需建于工厂区 4×4 地板中心 | T-FACTORY-01 |
| `assets/items/machine_gun.tres`、`machine_gun.png` | 机枪塔物品 | 稳定 ID 为 `machine_gun`，`place_category = STRUCTURE`，24×24 px 图标 | 基地工坊合成（10 石+12 铜），领地内可建，弹容 10 | T-FACTORY-01 |
| `assets/items/tree_seed.tres`、`tree_seed.png` | 树种物品 | 稳定 ID 为 `tree_seed`，`place_category = STRUCTURE`，24×24 px 图标 | 砍树 30% 掉落；可种于领地泥土或投入自动树场 | T-TERRITORY-01 |
| `assets/items/tree_farm.tres`、`tree_farm.png` | 自动树场物品 | 稳定 ID 为 `tree_farm`，`place_category = STRUCTURE`，24×24 px 图标 | 基地工坊合成（10 木+10 石），占 `2×2` 格通电自动循环采木 | T-TERRITORY-01 |
| `assets/items/sub_base.tres`、`sub_base.png` | 分基地物品 | 稳定 ID 为 `sub_base`，`place_category = STRUCTURE`，24×24 px 图标 | 基地工坊合成（40 木+40 铜），可建于领地外开辟独立 `3×3` 区块领地与 +5 共享仓库 | T-TERRITORY-01 |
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

后续建造拾取应使用 `ChunkWorld.world_cell_at_screen(viewport_position)`，先撤销相机画布变换，再撤销视觉透视。玩家、物件和碰撞本身的局部坐标仍用 `world_cell_at_view()`。`scenes/chunk_world/chunk_world.gd` 的 `_refresh_streaming_windows()` 依据反投影视野和裁剪余量计算近场范围，并让带缓冲的 23×23 数据窗口覆盖它。数据队列先补近场，场景额外保留一圈已经存在的实例。

哨塔放大由 `ChunkWorld.watchtower_visual_scale` 传给 `scenes/chunk_world/build_system.gd`。`_project_structure()` 计算占地南缘对应的贴图偏移，绘制节点仍以占地中心参与透视和 Y 排序。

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
