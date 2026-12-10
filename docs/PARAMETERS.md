# 机制参数清单

当前已明确管道的容量与运输速度可升级。下表登记待核对的参数和规则。所有列出的具体取值、单位、限制与生效位置均待确认或待工程登记。实现时选择与当步相关的条目，并把实际配置写入下方登记表。

## 待确认的参数和规则

| 编号 | 机制 | 需确认的内容 | 对应任务 |
| --- | --- | --- | --- |
| MAP-01 | 地图与观察 | 地图尺寸和边界，建造坐标单位（如适用），镜头缩放或移动范围（如适用） | T1、T2 |
| BIO-01 | 生物群系 | 群系种类与分布方式。若纳入生成或玩法，登记权重、边界及规则修正 | T1 |
| RES-01 | 矿脉与树林 | 资源种类、分布、初始存量、采集速率和是否再生，按已确认规则启用 | T1、T4 |
| WALL-01 | 放置 | 占地、对齐、允许放置与连接的条件，建造成本及支付时机（如适用） | T2 |
| WALL-02 | 城墙状态 | 耐久、阻挡条件、摧毁与拆除行为，以及修复规则和代价（如适用） | T2、T5 |
| PIPE-01 | 管道容量 | 容量的统计范围及上限。确认按管段、设施、线路或其它单位计算，以及何时拒绝接收 | T3、T6 |
| PIPE-02 | 管道速度 | 运输速度的含义、单位及计算方式。确认是否另有吞吐量、派发间隔或到达延迟字段 | T3、T6 |
| PIPE-03 | 连通与异常 | 允许的端点、方向、分流顺序、堵塞与断线时的行为，以及在途资源的去向 | T3 |
| LOG-01 | 存储与消耗 | 设施容量、初始库存、输出或消耗速率，资源不足和满仓处理 | T4 |
| UP-01 | 管道升级 | 等级、解锁条件、代价、每级容量与速度、升级是否影响在途物品 | T6 |
| VOID-01 | 虚空传送 | 解锁、端点、可用条件、有效距离、速率或延迟、容量与代价是否适用 | T7 |
| MOB-01 | 虚构怪物 | 出现条件，数量、间隔、移动、目标选择和与城墙交互所用的参数 | T5 |
| DEF-01 | 防御结果 | 演示触发方式、成功与失败条件、判定阈值及角色或设施的状态变化 | T5 |

容量和运输速度独立登记。有数值含义交叉时，先问用户，再写明单位与测量办法。例如，若把容量定义为可同时在途的最大数量，容量变化就应通过同时在途的数量来验收。若速度定义为单位距离移动速率，就需要在相同路线下测量到达时间。这些是写法示例，实际含义由用户确定。

## 已实现参数登记

已实现参数按以下功能分节登记；上表保留尚未进入当前开发步的机制问题。素材、移动和森林参数均有实际生效位置。

| 机制编号与字段名 | 含义、类型和单位 | 默认值及生效值 | 合法范围或可选值 | 实际配置路径与编辑步骤 | 生效范围、时机和影响 | 关联决策或任务 |
| --- | --- | --- | --- | --- | --- | --- |
| 待登记 | — | — | — | — | — | — |

- 把数值、比例、阈值、时间间隔、开关、枚举和影响玩法的公式常量纳入登记。规则本身用 [游戏设计](GAME_DESIGN.md) 说明。
- 配置位置写到文件和字段。若用 Inspector，写清场景、节点或资源、属性分组和名称。若脚本默认值、共享资源和场景实例都能设置同一个值，注明覆盖关系与本轮对应场景的实际生效值。
- 用 `待确认` 表示还需用户决定。对用户明确授权的临时试验值注明用途和有效范围。用户确认数值前先保留待定状态。
- 汇报每项新增、变更、迁移和退役的机制参数。提供变更前后值、调整位置、预计影响及可观察的复验差异。若本轮未改变参数，交付时写清楚。验收见 [手动验收](ACCEPTANCE.md)。

## 角色待机素材参数

T-CHAR-01 **本轮无新增或变更的机制参数**。帧尺寸与时长来自 `citywall-character-front-idle.aseprite`，眨眼画面已同步用户对图集的修订，待用户复验。

动画导出源为 `assets/characters/player/source/character_idle.aseprite`。在 Aseprite 时间轴修改帧画面或帧时长后，保存并运行 `python tools/export_character_idle.py`（需要 Python 与 Pillow）重建所有派生文件。手改 PNG 图集的画面须先同步回 Aseprite。JSON 记录实际帧时长。

| 编号 | 参数与单位 | 原值 → 本轮值 | 调整位置与影响 |
| --- | --- | --- | --- |
| ART-IDLE-01 | 帧尺寸与帧数 | 32×64 px、8 帧 → 保持 | Aseprite 画布与时间轴。当前不裁剪帧边界；修改会影响图集切分及后续角色定位 |
| ART-IDLE-02 | 每帧停留时间，ms | `[920,160,410,55,80,65,510,170]` → 保持 | Aseprite 时间轴 Frame Properties；导出为 JSON 的 `frames[].duration`。延长某帧会增加该姿态停留时间 |
| ART-IDLE-03 | 循环标签与周期 | `Idle`、第1～8帧、顺序循环；2370 ms → 保持 | 标签覆盖整个动画；周期为帧时长之和。后续 Godot 接入须保留不等长帧时序，不能直接统一为固定帧时长 |
| ART-IDLE-04 | 呼吸、发梢与眨眼画面 | 上次修复后的眼部画面 → 按用户修改的图集同步第4～6帧的8个像素 | 在 `source/character_idle.aseprite` 的第4～6帧 cel 调整。第5帧闭眼80 ms，其他动作沿用原帧 |
| ART-IDLE-05 | GIF 预览放大倍数 | 无工程预览 → 6倍，192×384 px | `tools/export_character_idle.py` 的 `PREVIEW_SCALE`；最近邻整数放大，仅影响预览尺寸 |
| ART-IDLE-06 | GIF 预览时序，ms | 原素材无工程 GIF → `[920,160,410,60,80,60,510,170]` | GIF 以10 ms计时，导出工具对累计边界取整，循环总长仍为2370 ms。Aseprite、PNG时序JSON保留原始55／65 ms |

## 背面待机素材参数

T-CHAR-01B 从偏侧背面截图新增待机动画。本轮无新增或变更的机制参数。以下参数仅控制素材表现，可在 `assets/characters/player/source/character_idle_back.aseprite` 编辑。保存后运行 `python tools/export_character_idle.py --back` 更新图集、逐帧图、JSON 与预览。

| 参数 | 原值 → 本轮值 | 调整位置与影响 |
| --- | --- | --- |
| 画布与脚底 | 98×190 px 截图 → 32×64 px 透明画布，着地行 y=55（从0开始） | 基准立绘在 `source/character_back.aseprite`。按 3 倍网格取色，浅灰底转透明，角色使用 18 种不透明颜色 |
| 帧数、标签与周期 | 单张参考 → 8 帧，顺序循环 `Idle`，共 2370 ms | Aseprite 时间轴标签，256×64 图集从左至右播放 |
| 逐帧时长 | `[480,220,220,280,500,240,220,210]` ms → 沿用 | Aseprite 的 Frame Properties。GIF 合并相邻同画面为三段，各为 700、1000、670 ms，周期仍为 2370 ms |
| 呼吸与发梢 | 发梢左右摆动至多 1 px → 0 px 独立横摆，头发随头部起伏 | 第3～5帧上半身仍下移 1 px。编辑 Aseprite cel，第46行起的衣摆和脚部像素固定（从0开始） |
| 预览倍率 | 无 → GIF 最近邻6倍，帧检查图4倍 | 导出工具。仅影响预览尺寸 |

## 移动动画素材参数

两张 2048×512 的原图各有 8 个姿势。按原 8 倍像素网格从左到右取样，背景转透明，每帧 32×64，横排图集 256×64。两组均用 `Walk` 标签。以下是本轮素材调整，游戏中的移动速度待定。

| 参数 | 原值 → 本轮值 | 调整位置及效果 |
| --- | --- | --- |
| 每帧时长、循环周期 | 100 ms、800 ms → 150 ms、1200 ms | Aseprite 的 Frame Properties。本轮两方向各 8 帧 |
| 上半身起伏 | 头顶 y=5～6，幅度 1 px → y=5～7，幅度 2 px | 修改较低姿态的 cel，使上半身额外下移 1 px，画布 y≥45 的像素保持原位置 |

帧时长在 `assets/characters/player/source/character_walk_front.aseprite` 或 `character_walk_back.aseprite` 的 Frame Properties 中可调，保存后运行 `python tools/export_character_idle.py --walk front` 或 `--walk back`。PNG 配套 JSON 的 `frames[].duration` 记录各帧时长。

## 放置／使用动画素材参数

| 参数 | 原值 → 本轮值 | 调整位置及效果 |
| --- | --- | --- |
| 帧与排列 | 1024×1024 参考图 → 正、背面各 4 张透明 32×64 帧 | 上排正面，下排背面，均从左到右。各方向输出 128×64 图集，脚底对齐 y=55 |
| 播放节奏 | 原图无时序 → `[130,160,200,150]` ms，合计 640 ms | `source/character_use_front.aseprite` 和 `character_use_back.aseprite` 的 Frame Properties，使伸手的第 3 帧停留 200 ms |
| 播放模式 | 原图无时序 → `Use` 标签单次 | Aseprite 标签重复次数为 1。时序 JSON 的 `meta.loop` 为 `false`，GIF 无循环 |

修改后运行 `python tools/export_character_idle.py --use front` 或 `--use back` 更新派生文件。素材时长不决定物品的实际放置或生效时间。本轮无新增或变更的机制参数。

## 在 Godot 中微调

选中 PNG 后可在 Import 面板调导入设置并点 Reimport。要改眼睛、轮廓或已经画在帧里的起伏，请编辑 `.aseprite` 并按上述命令重新导出。Godot 会在 PNG 文件内容更新时重新导入。

要在 Godot 内试播放节奏，可给 `AnimatedSprite2D` 新建 `SpriteFrames`，通过 Add frames from a Sprite Sheet 选择图集。待机、移动按 8 列 1 行切分，放置／使用按 4 列 1 行切分。在底部 SpriteFrames 面板改 FPS、帧顺序、相对时长及循环。移动使用约 6.67 FPS、相对时长 1 即对应每帧 150 ms。使用动作可用 10 FPS 和相对时长 `[1.3,1.6,2.0,1.5]`，关闭循环。

## 角色移动与相机参数

以下为 T-CHAR-04 的试用值。运行时的待机与移动时序由 `assets/characters/player/player_sprite_frames.tres` 决定，基于现有 JSON 的帧时长初始化。可直接在 Godot 的 SpriteFrames 面板改速，资源以 10 FPS 为基准，移动帧相对时长 1.5 对应 150 ms。

| 参数 | 原值 → 本轮值 | 生效来源与调整位置 |
| --- | --- | --- |
| 按键与死区 | 无 → 物理 W、A、S、D；死区 0.2 | `project.godot` 的 `move_up/left/down/right`。在 Project Settings → Input Map 调整 |
| 地面移速 | 初版 96 px/s → 用户设为 200 px/s，本轮保留 | `scenes/player/player_controller.gd` 的 `move_speed`。选中 Player 在 Inspector 调整。对角线向量长度限制为 1 |
| 脚部碰撞半径与层 | 无 → 半径 6 px，Player 层 2、检测层 1 | `scenes/player/player.tscn` 的 `FeetCollision` 与 Player 碰撞层。测试边界位于层 1 |
| 相机位置平滑 | 开启，速度 7.0 → 12.0，用户随后改为 6.0 | 在场景选中 Player，Inspector → **Camera → Camera Follow Speed**。`player_controller.gd` 把该值应用到 Camera2D 的 `position_smoothing_speed`。移动和森林样板都保留用户的 6.0 |
| 相机构图 | Zoom `(2, 2)` → `(1, 1)`；位置保持 `(0, -20)` px | `player.tscn` 的 Camera2D。默认窗口用 2 倍整数显示，保持原有视野范围 |
| 图像与脚底对齐 | 无 → Sprite 位置 `(0, -24)` px，Nearest | Player 的 AnimatedSprite2D。横排图集每格 32×64，脚底所在行 55 对齐节点原点 |
| 逻辑视口与显示缩放 | 基础视口 1152×648、分数缩放 → 逻辑视口 576×324、整数缩放；默认窗口仍为 1152×648 | `project.godot` 的 Display → Window → Size / Stretch。整数缩放保持像素大小均匀，窗口尺寸不成整数倍时可能有留边 |
| 位置插值 | 关闭，Camera2D Idle 更新 → 开启物理插值，Camera2D Physics 更新 | `project.godot` 的 Physics → Common → Physics Interpolation；`player.tscn` 的 Camera2D → Process Callback。显示帧在物理帧之间补位置 |
| 测试场地 | 1536×1024 px，网格 32 px | 场地外轮廓在 `movement_test.tscn` 的 Boundary，网格在 `test_ground.gd` 的 `GRID_SIZE` |

## 森林样板参数

以下为 T-WORLD-01 的首版参数。场景入口为 `scenes/forest_preview/forest_preview.tscn`。

| 参数 | 原值 → 本轮值 | 调整位置与作用 |
| --- | --- | --- |
| 格大小与地图范围 | 无森林地图 → 32×32 px 一格，40×30 格（1280×960 px） | `forest_layout.gd` 的 `CELL_SIZE`、`DIMENSIONS`。角色按足部所在的一格显示，仍可在格内连续移动 |
| 树草占地与碰撞 | 无 → 草 1×1（无）；小树 1×1（32×32 px）；大树 2×2（64×64 px） | `forest_layout.gd` 的占地规则。固体矩形从占地尺寸计算，覆盖完整地面格 |
| 种子 | 无 → 默认 0，每次启动抽取并显示一个非零种子 | 选中 ForestPreview，Inspector → World Seed。固定种子可重新生成同一布局 |
| 出生区域 | 无 → 出生格 `(20,15)`，周围预留 5×5 格 | `forest_layout.gd` 的 `SPAWN_CELL`、`SPAWN_CLEAR`。这个范围不生成树或草 |
| 林缘与空地 | 无 → 空地半径约 6×4.2 格，噪声频率 0.16、3 层，扰动幅度 0.48 | `forest_layout.gd` 的 `CLEARING_RADII` 与 `generate()`。噪声改变边缘的形状 |
| 植被密度 | 无 → 树 0.68、草 0.62 | 选中 ForestPreview，Inspector → Tree Density / Grass Density。树按每 3 格一个候选位尝试放置，大树候选比例 0.42。草在林缘较密 |
| 格子调试层 | 无 → 默认关闭，F3 切换 | ForestPreview 的 Show Grid 可设初始状态。绿框是草，橙框是树的碰撞占地，蓝框是脚底所在格 |

## 森林景深参数

T-WORLD-02，D-11。以下是本轮用于验收的视觉试用值。打开 `scenes/forest_preview/forest_preview.tscn`，选中 **ForestPreview**，在 Inspector 的 **Depth / Shadows** 调整并重新按 F6。默认来源为 `forest_preview.gd` 的导出字段；场景保存的 Inspector 覆盖值优先。显示脚本统一将值传入 shader，因此 shader 内同名默认值不作为调参入口。

| 字段（Inspector） | 原值 → 本轮默认值 | 含义与调整效果 |
| --- | --- | --- |
| `depth_enabled`（Depth Enabled） | 无开关 → `true` | 启用投影与景深效果。运行中 F4 切换；同种子、同逻辑位置，不重抽布局 |
| `ground_y_scale`（Ground Y Scale） | 地面比例 `1.0` → `0.6875` | 范围 0.5～1，步长 1/32。逻辑格 32×32 → 显示 32×22；地图逻辑 1280×960 → 显示 1280×660。值越小，地面纵深越压缩 |
| `haze_strength`（Haze Strength） | 无 → `0.28` | 范围 0～0.5。远景最大混色比例，并用该值的一半控制降饱和；越大越淡 |
| `haze_color`（Haze Color） | 无 → RGBA `(0.38,0.48,0.52,1)` | 远景冷灰蓝色；只使用 RGB，alpha 不参与 |
| `near_shade`（Near Shade） | 无 → `0.10` | 范围 0～0.3。近景最多压暗 10%，增加前后层次 |
| `form_shading`（Form Shading） | 无额外明暗 → `0.18` | 范围 0～0.4。树草左上偏暖、右下偏冷；不作用于角色原有面部明暗 |
| `woodland_shade`（Woodland Shade） | 无 → `0.18` | 范围 0～0.4。苔地最多压暗 18%，与泥地空地分层；变化固定于地面坐标 |
| `shadow_length`（Shadow Length） | 固定画面 Y 投影 `0.30` → 逻辑地面 `0.65` | 范围 0.1～1.2。每 1 px 立绘高度对应的地面纵向影长，之后乘 Ground Y Scale。默认画面比例 0.446875 |
| `shadow_slant`（Shadow Slant） | 固定向右 `0.58` → `0.55` | 范围 -1～1。每 1 px 高度向右投影 0.55 px，负数为向左。树与人物共用方向 |
| `shadow_opacity`（Shadow Opacity） | 树影 alpha `0.30`、无人物长投影 → `0.38` | 范围 0～0.7。根部最浓，影梢衰减到该值的 48% |
| `shadow_color`（Shadow Color） | 树贴图 RGB × `(0.13,0.20,0.33)` → 固定 RGB `(0.10,0.16,0.24)` | 新投影只读取素材 alpha；不再将叶色乘入投影。alpha 由 Shadow Opacity 管理 |
| `contact_shadow_opacity`（Contact Shadow Opacity） | 无树根接触阴影 → `0.30` | 范围 0～0.6。控制树根 3 圈接触阴影的基础透明度 |

关联坐标与表现细节：

- `player_controller.gd` 的 `_ground_y_scale` 是场景配置的派生值，普通 F5 场景为 1，森林为上述投影值；不另设第二个 Inspector 配置。WASD 先归一化，再将 Y 乘投影值，移速仍为用户设置的 200 逻辑 px/s。默认水平显示 200 px/s，纵向显示 137.5 px/s；每秒跨过的逻辑格距离相同。
- 脚部半径仍来自 `player.tscn` 的 6 px。投影时生成 16 顶点凸椭圆，半轴为 6×4.125 px；关闭效果恢复原 CircleShape2D。树碰撞显示为 32×22 或 64×44，逻辑占格仍为 1 或 4；各物理节点 Scale 保持 1。
- `forest_depth.gdshaderinc` 使用相机可视高度归一化距离：远景衰减区间为相机上方 `-0.05～0.48` 个视野高度，近景为下方 `0.10～0.55`。空气透视随实际相机中心变化，地面明暗固定在世界坐标。
- `forest_sprite.gdshader` 的明暗分 6 级，颜色乘数从 `(0.70,0.82,0.92)` 到 `(1.20,1.10,0.90)`，强度由 Form Shading 统一控制；树冠和树根共用根部距离，避免同一棵树上下被误判为远近两层。
- `forest_preview.gd` 的投影横宽保持原来的 0.90；接触阴影半径为占地尺寸的 `(0.46,0.28)` 再投影，3 圈半径比例为 `1/0.73/0.46`，alpha 权重 `0.25/0.35/0.60`，轮廓 16 点。只画阴影，无碰撞。
- `forest_shadow.gdshader` 的 `silhouette_height` 来自贴图高度或角色帧与脚底位置；`root_local_y` 为树 0、角色脚底在精灵局部坐标的 Y（当前为 24）。接触阴影材质设 `height_fade=false`、shader 的 `shadow_opacity=1`，透明度直接采用上面各圈的 alpha；长投影使用高度衰减。以上为派生实现值，不另设调参入口。
- `forest_ground.gdshader` 的固定林地明暗变化为 `0.75 + 0.25*sin(x*0.031+y*0.019)`，坐标使用逻辑像素。保留原最近邻地表采样与边缘混合。
- 素材、逻辑地图尺寸、随机种子和密度规则、玩家相机跟随速度 6、F5 主场景均保持原值。F4 基础显示关闭本轮景深并恢复原树影变换和颜色。

## 无限区块参数

T-WORLD-03，D-12，作用于 `scenes/chunk_world/chunk_world.tscn`。在编辑器选择 **ChunkWorld** 节点，**World Seed / Tree Density / Grass Density / Show Grid** 与 **Depth / Shadows** 来自原森林样板脚本，**Streaming** 来自 `chunk_world.gd`。保存场景属性后重新按 F6 生效。

| 参数 | 原值 → 本轮值 | 生效入口与影响 |
| --- | --- | --- |
| 地图与区块坐标 | 40×30 固定样板 → 按区块随玩家移动，16×16 格／块 | `chunk_generator.gd` 的 `SIDE`。每格沿用 `forest_layout.gd` 的 `CELL_SIZE=32`，每区块 512×512 逻辑 px，默认投影 512×352 px |
| 数据窗口 | 半径 11，23×23、共 529 块 → 范围保持，允许边加载边移动 | `chunk_world.gd` 的 `DATA_RADIUS`。以玩家区块为中心的正方形，移动时改为补齐当前窗口。远处仅回收 RAM，返回从磁盘读取 |
| 开局输入条件 | 等待全部 529 块 → 出生半径 `1`，共 `3×3` 个场景区块 | `chunk_world.gd` 的 `SPAWN_READY_RADIUS`。近处画面和碰撞就绪后开放 WASD，剩余数据继续分帧加载。开局只判断一次 |
| 加载边缘 | 无临时碰撞 → 在可走区块的外缘生成线段 | `chunk_world.gd` 的 `_update_streaming_boundary()`，`chunk_world.tscn` 的 `StreamingBoundary` 使用碰撞层 1。当前区块和北、西、西北三个可能拥有跨界树的区块均需实例就绪；满足时接通相邻可走区。按 F3 可看红色临时边缘 |
| 最小场景范围 | 整张样板实例化 → 半径 2、默认 5×5 | **Minimum View Radius**，范围 1～5。可视半径各轴为 `ceil((半视野尺寸 + 192 px) / 区块显示尺寸)`，至少取本值，最多 11。192 px 由 `VIEW_MARGIN_PX` 提供，给树冠、投影和相机跟随留余量 |
| 每帧数据加载 | 生成最多 `4` 块，目标 `2500 μs` → 值保持，预算包含读写 | **Data Chunks Per Frame** 1～16，**Data Budget Usec** 500～12000。每帧至少做一个排队区块，达到预算后暂停加做。实际单块耗时由设备决定 |
| 每帧场景实例 | 无 → 最多 `2` 块 | **View Chunks Per Frame** 1～8。与数据预算分开，控制树、草、地面与碰撞物的接入批次 |
| 局部显示原点 | 相对原点距离达到 `8` 区块时迁移 → 阈值保持，迁移镜头历史坐标 | **Rebase Distance Chunks** 1～32，按轴向最大距离判断。在物理帧迁移画面、碰撞和相机，世界格不变。`WorldCamera` 在玩家移动后采样，按 `1 − exp(−Camera Follow Speed × delta)` 跟随；渲染在相邻物理帧位置之间插值 |
| 群系 | 样板无群系查询 → `jungle` | `chunk_generator.gd` 的 `biome_at()`。全图单一群系，泥地和苔地为丛林内地表 |
| 世界种子 | `0` 每次抽新种子 → `0` 首次抽取 1～2147483647 后续用默认存档 | **World Seed** 非零为选定种子的存档。`chunk_generator.gd` 的 `Channel` 和 `_word()` 决定随机通道。`world.save` 记住首次创建时的 Tree Density 和 Grass Density，继续该档时沿用它们 |
| 自然地表 | 单个出生空地＋FastNoiseLite → 连续值噪声 64／16／4 格周期 | `chunk_generator.gd` 的 `_build_moss()`。基值 `0.62`，三层权重 `0.27/0.13/0.06`，截到 0～1 再量化为 0～255。噪声取世界整数格点并平滑插值 |
| 出生 | 样板 `(20,15)` → 世界格 `(8,8)` 中心 | `SPAWN_CELL`、`SPAWN_CLEAR`，5×5 内无自然植被；保留 `forest_layout.gd` 椭圆半径 `(6.0,4.2)` 格，按细噪声 `0.48` 扰动，在椭圆归一距离 1～2 间混回基础地表 |
| 树候选与占地 | 样板每 3 格 → 全局每 3×3 格候选区，锚点 X/Y 各偏移 0 或 1 格 | `Layout.TREE_CANDIDATE_STEP=3`，**Tree Density=0.68**，大树 `0.42`，整块树占地苔量至少 `0.56`。小树 1×1、大树 2×2，左上角区块独占实例，其他区块登记伸入部分 |
| 草概率 | 样板概率 → 沿用概率，改用世界格独立采样 | **Grass Density=0.62**。`_place_grass()` 中以苔量 `0.52` 为界取基础值 `0.42/0.07`，叠加 `0.55 × 边缘权重`。边缘权重随苔量偏离中心 `0.52` 在 `0.30` 宽度内降至 0。草 1 格且无碰撞 |
| 地表接缝 | 单一遮罩 → 每块 18×18 带一格外沿的 R8 遮罩 | `MASK_SIDE=SIDE+2`。地面 shader 维持全图的贴图周期；抖色采样周期 1024 逻辑 px；林地阴影角相位取自绝对区块坐标 |

世界格坐标使用 `Vector2i` 表示，存在其整数范围上限。玩法不设地图围墙。远处自然查询超出当前缓存时先查存档，未探索的区块可临时采样。当前没有物流模拟需要调节的参数。

存档参数由 `chunk_save.gd` 定义。旧版无磁盘区块快照，本版保存到 `user://city_wall_worlds/`，版本 `1`，每个文件最长 4 MiB，校验部分为 32 字节 SHA-256。每个格的建设预留载荷可存最多 8 KiB，传入空数据移除该格的载荷。主文件替换前保留上一版 `.bak`，主文件缺失时优先读取备份，校验失败则停止本次加载。该存档规则只覆盖地图与每格数据，重开玩家从出生格进入。区块场景继续使用 Player 的 Camera Follow Speed（当前 `6`）、移速（当前 `200`）和原镜头构图。
