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
| 数据窗口 | 每跨 1 块重新居中 → 外沿 4 层触发，23×23、共 529 块 | **ChunkWorld → Streaming → Data Recenter Edge Chunks（1～10）**。出生与传送以玩家位置居中，普通移动进入外圈时重定中心。近场需求超出窗口时提前调整。`DATA_RADIUS` 为 11，回访读盘 |
| 近场场景保留 | 超出所需范围即回收 → 保留 1 层已有场景 | `chunk_world.gd` 的 `VIEW_RETENTION_CHUNKS=1`。在当前数据窗口内留一圈已创建的画面和碰撞，折返时复用 |
| 开局输入条件 | 等待全部 529 块 → 出生半径 `1`，共 `3×3` 个场景区块 | `chunk_world.gd` 的 `SPAWN_READY_RADIUS`。近处画面和碰撞就绪后开放 WASD，剩余数据继续分帧加载。开局只判断一次 |
| 加载边缘 | 无临时碰撞 → 在可走区块的外缘生成线段 | `chunk_world.gd` 的 `_update_streaming_boundary()`，`chunk_world.tscn` 的 `StreamingBoundary` 使用碰撞层 1。当前区块和北、西、西北三个可能拥有跨界树的区块均需实例就绪；满足时接通相邻可走区。按 F3 可看红色临时边缘 |
| 最小场景范围 | 整张样板实例化 → 最低半径 2、最低 5×5 | **Minimum View Radius**，范围 1～5。各轴可按视野和素材伸出范围扩大，最多 11。四倍树木下，默认视口实际为横向 5、纵向 7 区块 |
| 后台区块预载 | 主线程同步 → `threaded_streaming = true`，每世界 1 个工作线程 | `ChunkWorld → Streaming → Threaded Streaming`，重新进入世界生效。关闭或启动失败走同步回退。已投递且尚未取回的任务上限为 `data_chunks_per_frame × 2`，默认 8，含地图任务 |
| 每帧数据加载 | 屏内与普通预载合计最多 4 块 → 主线程每帧最多接收 4 份结果，另最多释放 4 份旧数据。主线程共用 `2500 μs` 软时限 | `ChunkWorld → Streaming` 的 **Data Chunks Per Frame** 1～16、**Data Budget Usec** 500～12000。限时覆盖接收、场景装卸与历史地图调度，单项可超时。后台读盘和计算独立。传送、复活的落点安全准备仍同步执行 |
| 每帧场景实例 | 之前每帧最多 2 块 → 出生准备仍按 **View Chunks Per Frame**（默认 2，1～8）处理。可移动后每帧只推进 1 块，地表与物件分帧。常规卸载仍每帧最多 1 块，与挂载同时排队时交替执行 | `chunk_world.gd` 的 `_advance_streaming()`、`_advance_mounts()`。与传送、复活的同步准备分开 |
| 移动时挂载软时限 | 之前只受总预算约束 → 新增 `mount_budget_usec = 900` μs | `ChunkWorld → Streaming → Mount Budget Usec`，250～2500，步长 50。与总预算剩余时间取较小值。地表整块、自然物逐件、矿点逐行、建筑逐格检查，单项可能超时 |
| 移动时挂载物件数 | 之前不限 → 新增 `mount_items_per_frame = 12` | 同组 **Mount Items Per Frame**，2～64。自然物与建筑根格共享名额，地板、续格、矿点不占名额。见 `_mount_objects()` 和 `build_system.gd` 的 `activate_chunk_structures()`。调低会延长待装时间 |
| 地表资源回收 | 卸载即释放 → 最多复用 `DATA_SIDE` 套（当前 23） | `chunk_world.gd` 的 `_release_view_nodes()`、`_create_ground()`。每套含地表材质及苔藓、生态、地板遮罩，复用时覆盖旧像素，不保留碰撞或建筑 |
| 历史地图与调试统计 | 历史地图原先每帧最多同步补算 8 块 → 每次调度取 1 个队首，窗口外向后台借用数据。F3 新增每秒分项峰值，含挂载中的地表、物件、完成挂载和独立的接触阴影绘制耗时 | `chunk_world.gd` 的 `_advance_map_bake()`、`_sample_streaming()`，采样周期 1000000 μs。后台生成器最多缓存 512 个宏观生态采样点，见 `chunk_generator.gd` 的 `_voronoi_weights_at()`。均不写入存档 |
| 局部显示原点 | 相对原点距离达到 `8` 区块时迁移 → `16` 区块 | **Rebase Distance Chunks** 1～32（默认 `16`）。在物理帧迁移画面、碰撞和相机，世界格不变。`WorldCamera` 在玩家移动后采样，按 `1 − exp(−Camera Follow Speed × delta)` 跟随；渲染在相邻物理帧位置之间插值 |
| 纯天然区块按需落盘与地图保存防抖 | 进入窗口即同步写盘 + `0.5 s` 存 `map.save` → 默认关闭提前落盘、`6.0 s` 地图防抖 | **ChunkWorld → Streaming → Eager Save Untouched Chunks（默认 `false`）**、`chunk_world.gd` `MAP_SAVE_DEBOUNCE = 6.0`。任何破坏/建造仍立即走原子事务落盘 |
| 群系 | 样板无群系查询 → `jungle` | `chunk_generator.gd` 的 `biome_at()`。全图单一群系，泥地和苔地为丛林内地表 |
| 世界种子 | `0` 每次抽新种子 → `0` 首次抽取 1～2147483647 后续用默认存档 | **World Seed** 非零为选定种子的存档。`chunk_generator.gd` 的 `Channel` 和 `_word()` 决定随机通道。`world.save` 记住首次创建时的 Tree Density 和 Grass Density，继续该档时沿用它们 |
| 自然地表 | 单个出生空地＋FastNoiseLite → 连续值噪声 64／16／4 格周期 | `chunk_generator.gd` 的 `_build_moss()`。基值 `0.62`，三层权重 `0.27/0.13/0.06`，截到 0～1 再量化为 0～255。噪声取世界整数格点并平滑插值 |
| 出生保护区 | 基地南侧格 `(0,3)`，保护区 7×8 → 9×8（`Rect2i(-4,-3,9,8)`） | `chunk_generator.gd` 的 `SPAWN_CELL`、`SPAWN_CLEAR` 与 `BASE_PILLAR_CELLS`。左右柱阵拉开至 `x=-4` 和 `x=3`，避开四向入口。新区块的出生空地仍由椭圆形苔量过渡生成 |
| 树候选与占地 | 样板每 3 格 → 全局每 3×3 格候选区，锚点 X/Y 各偏移 0 或 1 格 | `Layout.TREE_CANDIDATE_STEP=3`，**Tree Density=0.68**，大树 `0.42`，整块树占地苔量至少 `0.56`。小树 1×1、大树 2×2，左上角区块独占实例，其他区块登记伸入部分 |
| 草概率 | 样板概率 → 沿用概率，改用世界格独立采样 | **Grass Density=0.62**。`_place_grass()` 中以苔量 `0.52` 为界取基础值 `0.42/0.07`，叠加 `0.55 × 边缘权重`。边缘权重随苔量偏离中心 `0.52` 在 `0.30` 宽度内降至 0。草 1 格且无碰撞 |
| 地表接缝 | 单一遮罩 → 每块 18×18 带一格外沿的 R8 遮罩 | `MASK_SIDE=SIDE+2`。地面 shader 维持全图的贴图周期；抖色采样周期 1024 逻辑 px；林地阴影角相位取自绝对区块坐标 |

世界格坐标使用 `Vector2i` 表示，存在其整数范围上限。玩法不设地图围墙。远处自然查询超出当前缓存时先查存档，未探索的区块可临时采样。当前没有物流模拟需要调节的参数。

存档参数由 `chunk_save.gd` 定义。旧版无磁盘区块快照，本版保存到 `user://city_wall_worlds/`，版本 `1`，每个文件最长 4 MiB，校验部分为 32 字节 SHA-256。每个格的建设预留载荷可存最多 8 KiB，传入空数据移除该格的载荷。主文件替换前保留上一版 `.bak`，主文件缺失时优先读取备份，校验失败则停止本次加载。该存档规则只覆盖地图与每格数据，重开玩家从出生格进入。区块场景继续使用 Player 的 Camera Follow Speed（当前 `6`）、移速（当前 `200`）和原镜头构图。

## 区块世界相机透视参数

T-WORLD-04，D-15、D-16。打开 `chunk_world.tscn` 并在 Inspector 选中 **ChunkWorld → Perspective**。本节参数作用于显示和由显示范围推导的近场预载。

| 参数 | 原值 → 本轮值 | 入口与效果 |
| --- | --- | --- |
| `perspective_enabled` | 无近大远小开关 → `true` | **Perspective Enabled**；运行时 F2 临时切换，F4 关闭整套景深时也停用透视 |
| `perspective_strength` | 0 → `0.46` | **Perspective Strength**，范围 0～0.65，步进 0.01。以实际相机中心为基准，在屏幕顶端和底端的横轴倍率分别为 `1 − 强度/2` 和 `1 + 强度/2` |
| 根部立绘倍率 | 横向 `s`、纵向 `s²`，另设前景上限 `1.4` → 两轴均用根部格宽倍率 `s`，退役立绘独立上限 | `forest_sprite.gdshader` 从 `forest_perspective.gdshaderinc` 取根部深度对应的倍率。整张立绘与同深度格宽协同缩放，共用地面的分母保护 |
| 近端分母保护 | 无 → 在相机下方一整个视野高度处固定透视分母 | 公共 shader。地面和调试图元在该屏外深度截断，屏幕内保持连续的梯形投影和反投影 |
| 近场预载和裁剪 | 半视野加 192 px → 先用最远一行的比例放大半视野，再为树、影子和镜头跟随留空间 | `chunk_world.gd` 的 `PERSPECTIVE_ART_MARGIN=128`。透视开启时半视野乘 `1/(1−强度/2)`；Godot 裁剪余量取新增部分和 128 px。近场预载另受下方树木倍数影响 |

逻辑格 32×32、原画面地面 Y 比例 0.6875、移速 200、相机跟随速度 6、区块存档格式和 529 数据窗口保持原值。

## 植被素材和单行物品栏参数

本轮无新增或变更的机制参数。以下为 T-WORLD-05、T-ITEM-01 的显示参数。

| 显示参数 | 原值 → 本轮值 | 调整位置与含义 |
| --- | --- | --- |
| 大树变体编号 0～3 | 橡树、琥珀树、橡树翻转、琥珀树翻转 → 高杉、琥珀树、高榆翻转、琥珀树翻转 | `forest_preview.gd` 的 `LARGE_TREES`。高杉 58×156、高榆 82×148 px。贴图替换不改 2×2 格占地或原生成率 |
| 草变体编号 0～3 | 短草、苔草、短橄榄草、短枯草 → 短草、苔草、芦草、长枯草 | `forest_preview.gd` 的 `GRASSES`。新草为 20×32 和 24×29 px，原规则仍是一格无碰撞 |
| 槽数、位置与大小 | 无 → 底部居中 10 格，每格 30×30 px | `hotbar.tscn` 的 Hotbar → Slot Count（1～12），`hotbar.gd` 的 SLOT_SIZE。槽间 3 px、框内边距 5 px、距底边 10 px 由场景提供 |
| 木头显示 | 首版第一格静态展示 → 拾取后显示 ID `wood`、数量和 24×24 px 图标 | `assets/items/wood.tres` 与 `hotbar.gd`。悬停显示名称，开局工具见 T-ITEM-03 |

## 树木比例与掉落物测试参数

| 参数 | 原值 → 本轮值 | 调整位置和效果 |
| --- | --- | --- |
| 树的基础画面尺寸 | 曾记录为 `4.0` → 以实际运行值 `1.5` 倍为准 | 选中 **ChunkWorld → Vegetation → Tree Visual Scale**。范围 1～6，`chunk_world.gd` 默认 `1.5`。立绘和投影围绕树根同比放大，再叠加镜头透视。占格和碰撞依原种类计算 |
| 单槽最大堆叠 | 无堆叠 → 默认 `99` 件 | `assets/items/item_definition.gd` 定义。选中 `wood.tres` 可在 **Max Stack** 给该物品覆盖，范围 1～999；物品栏仍为 10 格 |
| 测试木头生成（已退役） | 原开局每秒在 `(2,3)` 掉落 1 木 → 已彻底移除 `Drop Test` 组与持续生成 | `chunk_world.gd` 已移除 `DROP_TEST_CELL`、`_update_drop_test()` 与 3 个导出字段 |
| 掉落弹散与合并 | 同格最多显示 5 张静态图标 → 独立实体随机弹散，局部超过 5 个自动合并 | `world_drops.gd` 的 `MAX_LOCAL_ENTITIES=5`、`MERGE_RADIUS_PX=48.0`、`MERGE_DURATION=0.18`、`POP_DURATION=0.36`、`SCATTER_MIN_PX=10.0`、`SCATTER_MAX_PX=24.0`、`POP_HEIGHT_MIN=12.0`、`POP_HEIGHT_MAX=18.0`、`DEFAULT_SPLIT_PIECES=5` |
| 拾取延迟与半径 | 同格即捡 → 落地延迟 `0.14 s`、半径 `24 px` | `world_drops.gd` 的 `PICKUP_DELAY` 与 `PICKUP_RADIUS_PX`；`drop_system.gd` 按玩家脚底逻辑像素收集周围 3×3 格掉落，`item_inventory.gd` 计算实际入栏件数 |
| 物品栏选择 | 无 → 默认第一格，滚轮首尾循环 | `hotbar.gd` 的 `selected_index`、`SLOT_KEYS` 和输入处理；点击可选任意存在的槽位。选中框资源位于 `hotbar.tscn` |
| 高树预载 | 依视野与旧树尺寸 → 加入最大树冠和斜影的伸出量 | `chunk_world.gd` 在树影伸出范围外预留 `64 px` 跟随空间，与旧预载余量取较大者 |

## 手持物格子交互与破坏参数

| 参数 | 原值 → 本轮值 | 调整位置和效果 |
| --- | --- | --- |
| 起始物品 | 空栏 → 1 把镐子 | `chunk_world.gd` 的 `_ready()` 调用 `try_insert(PICKAXE, 1)`，开局首格入栏 |
| 手持图标与工具尺寸 | 原统一方块/工具 15 px → 普通物品 15 px，镐子工具 `20 px` → `24 px` | **Player → Held Item Size**（4～32）、**Held Tool Size**（8～36 px，默认 **`24.0`**），按玩家脚底所在排的透视倍率缩放 |
| 物品握点 | 默认图标中心；镐子 `(0.75, 0.8)` → 镐子 `(0.8, 0.8)` | **ItemDefinition → Held Grip**，镐子覆盖值位于 `assets/items/pickaxe.tres`，归一化坐标对应木柄中线 |
| 手部姿态与挥动 | 无 → 正、背面四帧握点；旋转角从 `[-8, 55, -65, -8]` 收窄为 `[-6.0, 28.0, -34.0, -6.0]`° | `player_controller.gd` 的 `IDLE_GRIP_*`、`WALK_GRIPS_*`、`USE_GRIPS_*` 和 `USE_ANGLES`。右向镜像同一套姿态 |
| 使用动画与命中时机 | 仅素材 640 ms → 单轮 0.5 s，按原时序等比提速；进入第 3 帧命中，默认距开始约 0.227 s | **Player → Use Duration**（0.15～2 s）。`player_sprite_frames.tres` 保存原帧比例；`player_controller.gd` 的 `USE_IMPACT_FRAME=2` 指定零起算的帧索引 |
| 格框与操作距离 | 8 格 → **6 格**，含边界（D-71） | **ChunkWorld → Interaction → Interaction Range Cells**（1～20 格）。挖掘、建造、右键基地和格框提示共用 |
| 输入与镐子伤害 | 无 → 左键启动，按住重复，5 点／轮 | `chunk_world.gd` 的 `_unhandled_input()` 转交 `mining_system.gd`，数值在 **Interaction → Pickaxe Damage**（1～99） |
| 草丛、小树、大树最大血量 | 无 → 5／20／50 | **Interaction → Grass Health、Small Tree Health、Large Tree Health**（1～999） |
| 破坏掉落 | 无 → 草 0、小树 5、大树 15 木头 | **Interaction → Small Tree Wood、Large Tree Wood**（0～99）。木头在完成破坏的根格随机弹散生成 |
| 树木回血 | 无 → 最后受击后 3 s 开始，每秒 1 点 | **Interaction → Tree Regeneration Delay**（0～30 s）、**Tree Regeneration Rate**（0～10 点／s） |
| 根部血条 | 裂纹 → 根部血条 | `natural_hit_effect.gd` 的 `BAR_RECT`、`BAR_BORDER` 和 `BAR_*_COLOR`。透视前宽 24 px、高 4 px，顶部距根部 8 px，描边 1 px。仅显示仍存活且未回满的目标 |
| 局部受损颜色 | 最大压暗 0.58、伤势倍率 1.6 → 0.78、2.0 | `forest_sprite.gdshader` 的 `mining_darkness` 与片元计算。色斑半径为宽 13 px、高 12 px。`natural_hit_effect.gd` 决定各命中部位的偏移（超过 2×2 时钳制在 `[0,1]`） |
| 命中碎屑 | 一般 7 粒、击碎 12 粒、0.32 s → 12／20 粒、0.40 s | `mining_particles.gd`。横向初速 ±44 → ±65 px/s，竖向初速 −80～−23 → −94～−31 px/s，重力 240 px/s²。色调由 `mining_system.gd` 的 `get_prop_profile()` 按草、树、石头选择 |
| 石头立绘大小 | 无 → 小石头原尺，大石头 1.4 倍 | `world_visuals.gd` 的 `LARGE_ROCK_VISUAL_SCALE`（样板沿用 `forest_preview.gd`）。根部是完整立绘和落影的统一透视锚点 |
| 石头分布与补充 | 无 → 每 4×4 格的候选出现率 0.36，大石候选比例 0.28 | `chunk_generator.gd` 的 `ROCK_CANDIDATE_*` 和 `LARGE_ROCK_CHANCE`。候选组内试至多 9 个落点，旧档首次读入只在空格追加 |
| 石头血量和掉落 | 无 → 小石 15 血／3 石头，大石 40 血／10 石头 | **ChunkWorld → Interaction → Small Rock Health、Large Rock Health、Small Rock Stone、Large Rock Stone**。两种岩石有碰撞且不回血 |
| 树根偏移 | 占地中心 → 向下 0.25 格 | **ChunkWorld → Vegetation → Tree Root Lowering**。投影、血条、受击位置和树根同移，碰撞反向补回占地中心 |
| 掉落弹散 | 固定 5 点弹开 → MC 风格随机弹散、飘浮与超 5 合并 | 参见上方 `world_drops.gd` 与 `drop_system.gd` 的参数表 |
| 基地原点与占地 | 核心 2×2 + 紧贴左右柱 → 左右柱外扩 1 格且纵向错开 | `chunk_generator.gd` 的 `BASE_CENTER=(0,0)`、`BASE_FOOTPRINT=Rect2i(-1,-1,2,2)`、`BASE_PILLAR_CELLS` 与 `BASE_CHUNKS`。右键范围复用 **Interaction Range Cells** |
| 墙与安全城门显示高度 | 原图 `50 px` → 透视前 `66 px`，宽度保持 `32 px` | `ChunkWorld → Building Visuals → Wall Visual Height Px`（50～90，步长 1）。`build_system.gd` 按地面南缘固定底部，默认视角顶端在格心上方 `66 − 16 × 0.6875 = 55 px` |
| 信标底座 | 立绘额外下移 `0 → 14 px` | `spawn_base.gd` 的 `BEACON_DROP_PX`，内部除以信标倍率后写入 offset，菜单与主世界共用 |
| 基地立绘倍率 | 信标 2 倍、柱子 1.875 倍 → 信标 `1.65` 倍、柱子 `1.5` 倍 | `spawn_base.gd` 的 `SPIRE_VISUAL_SCALE` 与 `COLUMN_VISUAL_SCALE`，保持核心 2×2 与八柱各 1×1 碰撞不变 |
| 信标光柱 | HUD 层静态覆盖 → `YSorted/BeamAnchor` 参与 2.5D 遮挡的动态光柱 | **ChunkWorld → Base → Base Beam Width** 为 28 px，随根部透视缩放。色调和亮度在 `base_beam.gdshader` 的 `beam_color` 与 `beam_intensity`，显示范围取决于信标本体 |
| 初级开采器配方 | 无 → 5 石头 + 5 木头 → 1 个 | **BaseCraftPanel → Stone Cost、Wood Cost、Output Amount**。`base_craft_panel.gd` 通过 `Recipe` 结构驱动并调用混合扣料原子提交 |
| 墙与地板配方 | 无 → 石墙 4 石头→1；木制地板 1 木头→1；石制地板 1 石头→1 | **BaseCraftPanel → Stone Wall Cost、Wood Floor Cost、Stone Floor Cost**。对应物品定义在 `assets/items/stone_wall.tres`、`wood_floor.tres`、`stone_floor.tres` |
| 安全城门配方与属性 | 无 → 12 石头 + 3 木头 → 1 个；耐久与石墙共享 `80` 血，玩家无碰撞可通过，仅左右或上下两堵石墙间可放 | **BaseCraftPanel → Safe Gate Stone Cost（12）、Safe Gate Wood Cost（3）**；**ChunkWorld → Interaction → Stone Wall Health（80）**；`structure_catalog.gd` `Id.SAFE_GATE = 15` |
| 工厂立绘与投影倍率 | `1.0` → `1.25`，64×56 画布显示为 80×70 px，主体约 73 px 宽 | `ChunkWorld → Building Visuals → factory_visual_scale`（1～2）。传给 `BuildSystem` 和 `FactorySystem`，图标、2×2 占地和碰撞不变 |
| 哨塔立绘与投影倍率 | `1.0` → `1.5`，立绘基础高度 74 → 111 px | **ChunkWorld → Building Visuals → Watchtower Visual Scale（1.0～2.5）**。启动时传给 `BuildSystem`。塔脚以占地南缘为锚点，碰撞取单格占地 |
| 电力装置配方 | 无 → 发电机 5 铜+10 石+5 木→1；特斯拉装置 2 铜+4 石→1 | **BaseCraftPanel → Generator Copper/Stone/Wood Cost、Tesla Copper/Stone Cost**。物品定义在 `assets/items/generator.tres`、`tesla_coil.tres` |
| 物流装置配方 | 无 → 运输装置 2 木+2 铜→1；中继站 5 木+5 铜→1 | **BaseCraftPanel → Transporter Wood/Copper Cost、Relay Wood/Copper Cost**。物品定义在 `assets/items/item_transporter.tres`、`logistics_relay.tres` |
| 建筑与地板放置属性 | 无 → `place_category`、`requires_floor` | `assets/items/item_definition.gd`；石墙、开采器、发电机、特斯拉、运输装置、中继站均为 `STRUCTURE (2)`，地板为 `FLOOR (1)`，工厂/仓库等建筑设为 `BUILDING (3)` 且 `requires_floor = true` |
| 石墙与地板耐久 | 无 → 石墙 25 血 / 地板 10 血 | **ChunkWorld → Interaction → Stone Wall Health、Floor Health**（1～999），不回血；镐子拆除后掉落对应原物品 1 件 |
| 矿脉、电力与物流装置耐久 | 开采器 20 / 发电机 30 / 特斯拉 20 / 运输装置 15 / 中继站 20 → 分层调整：**基地最厚**（主基地 `300` / 分基地 `160`）、**城墙中等**（石墙 `80`）、**防御塔**（机枪塔 `25` / 新增哨塔 `25`）、**设施与工厂偏脆**（开采器 `12` / 发电机 `15` / 特斯拉 `10` / 运输装置 `8` / 中继站 `10` / 自动树场 `15` / 子弹与砖厂 `18`） | **ChunkWorld → Base → Main Base Max Health（50～2000）**；**ChunkWorld → Interaction → Stone Wall / Sub Base / Machine Gun / Watchtower / Extractor / Generator / Tesla Coil / Transporter / Relay / Tree Farm / Bullet Factory / Brick Factory Health** |
| 特斯拉供电指示 | 耗电端无连线 → 每台获得名额的设备显示一条白色地线。传输距离、容量、分配顺序均保持 | `power_system.gd` 的 `draw_supply_wires()`，白线宽 1.15 px、暗边底线宽 2.5 px，仅影响显示 |
| 电力传输与容量 | 传电半径 8 格 / 发电机带 5 台 / 采矿 6 秒(原必出铜) → 新增 `extractor_copper_chance = 0.3333`（2/3 石 + 1/3 铜），自动树场同占 5 台名额；移除临时参数 `tesla_max_links`，电网骨干改为全局无环 Kruskal 最小生成树（含未通电分量） | **ChunkWorld → Power → Power Range Cells、Generator Capacity、Extractor Interval、Extractor Copper Chance（0～1）** |
| 铜矿脉与蓝水晶分布 | 铜簇概率 `0.32`、蓝水晶概率 `0.25` → 铜簇 `0.16`、蓝水晶 `0.38` | `chunk_generator.gd` 的 `COPPER_GROUP_CHANCE`、`CRYSTAL_CHUNK_CHANCE`（出生保底铜矿簇与蓝水晶保持不变） |
| 基地仓库与吸收 | 固定 30 格 → 主基地 `30` + 每座分基地 `+5` 格，所有主/分基地自动吸取 3 格内掉落物 | `BASE_STORAGE_SLOTS=30`、**ChunkWorld → Territory → Sub Base Bonus Slots（1～20）**、**Logistics → Base Absorb Radius（1～8）**，存盘于 `player.save` |
| 树场和开采器出料 | 原先随机弹散 10～24 px → 有相邻节点时在收料格内偏移 5～12 px，玩家避让距离 40 → 24 px（仅定向产物） | `logistics_system.gd` 的 `pick_production_landing()` 查占地外一圈。`scenes/items/world_drops.gd` 的 `OUTPUT_SCATTER_SCALE = 0.5` 乘原弹散距离，上限为半格减 1 px。避让复用 `PICKUP_RADIUS_PX = 24`。无节点时沿用原逻辑 |
| 物流网络与容量速度 | 无 → 正交连接 `5` 格 / 运输容量 `10` / 中继容量 `20` / 线速 `2.5` 格/秒 / 发运 `0.35s` / 吸取 `0.25s` | **ChunkWorld → Logistics → Logistics Range Cells、Transporter Capacity、Relay Capacity、Logistics Travel Speed、Logistics Send Interval、Logistics Pickup Interval** |
| 树种、树场与分基地 | 无 → 掉种率 `30%` / 手种成长 `600s` / 树场成长 `180s`（已从 `60s` 调为 3 分钟，出 `5` 木） / 配方：树场 `10木+10石`、分基地 `40木+40铜` | **ChunkWorld → Interaction → Tree Seed Drop Chance、Sapling/Tree Farm/Sub Base Health**；**ChunkWorld → Farming → Sapling Grow Seconds、Tree Farm Grow Seconds（2～600s）**、`Tree Farm Wood Output`；**BaseCraftPanel → Tree Farm / Sub Base Cost** |
| 领地与工厂区尺度 | 无 → 领地 `3×3` 区块（`48×48` 格）/ 工厂区与蓝线范围 `2×2` 区块（`32×32` 格） | **ChunkWorld → Territory → Territory Chunks Side（1～8）、Factory Chunks Side（1～6）** |
| 工业与防御建筑耐久/配方 | 无 → 工厂 `2×2` 占格（需外圈 `4×4` 地板）；子弹工厂 `35 血`（`20石+15铜`）、砖厂 `35 血`（`25石+10铜`）、机枪塔 `35 血`（`10石+12铜`） | **ChunkWorld → Interaction → Bullet Factory / Brick Factory / Machine Gun Health（1～999）**；**BaseCraftPanel → Bullet Factory / Brick Factory / Machine Gun Stone & Copper Cost** |
| 子弹工厂与机枪塔参数 | 无 → 耗基地 `1` 铜／`2.0s` 产 `5` 发（上限 `30`），每 `0.4s` 蓝线补 `1` 发；机枪塔弹容 `10` 发、扫视速度 `0.65 rad/s` | **ChunkWorld → Factory → Bullet Produce Interval / Copper Cost / Batch Output / Buffer Max / Supply Interval / Machine Gun Max Ammo / Turret Sweep Speed** |
| 砖厂生产与修墙参数 | 无 → 耗基地 `1` 石／`2.5s` 产 `1` 砖（上限 `20`），每 `0.8s` 用 `1` 砖回复受损石墙 `10` 血 | **ChunkWorld → Factory → Brick Produce Interval / Stone Cost / Batch Output / Buffer Max / Repair Interval / Heal Amount** |
| 玩家、基地、物流、农业与工厂存档 | 增设工业存档 `factories.save`（存 `factories`、`turrets` 与 `unprotected_walls`） | `chunk_save.gd` 的 `read/write_player_state()`、`read/write_logistics_state()`、`read/write_farming_state()`、`read/write_factory_state()`，`user://city_wall_worlds/seed_<种子>/` |
| 主/分基地地板与右键停产/城墙保护 | 无 → 主基地 `2×2` 固定石砖；分基地需 1 格地板（领地外可铺地板）；`paused`、`unprotected_walls` 持久保存 | `build_system.gd`（`bind_chunk_ground`、`can_place_item_at`）、`factory_system.gd`（`toggle_factory_paused`、`toggle_wall_protection`） |
| 0.5s 悬停详情与物品栏名称提示 | 无 → 悬停停留 **`0.5 s`**（移动 > `8 px` 重置）；切槽显示 **`1.8 s`**（末尾 `0.6 s` 淡出） | **ChunkWorld → Interaction → Hover Tooltip Delay（0.1～2.0s）**；**Hotbar → Name Display Duration（0.5～5.0s）** |
| 小地图、大地图与基地传送 | 区块级探索 → 实际视野外扩 **`5` 格**逐格位图（`explored_masks` 入 `map.save`）；主基地柱内 `Rect2i(-4,-3,8,6)` / 分基地 `3` 格触发传送 | **ChunkWorld → Map → Map Explore Margin Cells（0～16）**、**ChunkWorld → Territory → Sub Base Teleport Radius（1～8）**、`territory_system.gd`（`MAIN_BASE_TELEPORT_RECT`）、`chunk_save.gd` `read/write_map_state()` |
| 按 Q 丢弃手持物品节拍 | 无 → 长按启动延迟 **`0.28 s`** / 连丢间隔 **`0.09 s`** / 玩家防吸回冷却 **`1.0 s`** | **ChunkWorld → Interaction → Drop Key Initial Delay / Drop Key Repeat Interval / Player Drop Pickup Delay** |
| 基地产量统计与主基地保护地板 | 无 → `60 s` 环形滑窗统计 + `stats.save`（仅基地面板内查看）；`BASE_FOOTPRINT` 2×2 石砖不可挖掘/替换 | `production_stats_system.gd`（`WINDOW_SECONDS = 60`）、`chunk_save.gd`（`read/write_production_stats()`）、`build_system.gd`（`is_protected_floor()`） |
| 24 小时昼夜时间与分档 2D 光照 | 游戏日 `24 h` 对应现实 **`24 min` → `12 min`**（D-71）（`06:00～20:00` 白天），初始 `08:00`，夜间亮度基准 `0.30`，分档级数 **`5`**、法线强度 **`0.85`**，`16` 盏 `PointLight2D` 池，热键 **`F7` 变速 / `F8` +2h**，`time.save` 存盘 | **ChunkWorld → Time → Day Length Minutes（0.5～120）、Initial Time Hours（0～23.95）、Time Scale（0～240）、Dynamic Lighting Enabled、Night Ambient Brightness（0.08～0.85）、Night Lights Enabled、Light Shade Levels（2～10）、Light Normal Strength（0～1）** |
| 夜间灯影预算 | 关闭 → 默认最多 `4` 盏。按既有光源优先级、相机距离顺序启用 `PCF5` 投影。轮廓池最多 `96` 个 | `ChunkWorld → Time → Night Shadow Light Limit`（`0～8` 盏，`0` 关闭）。轮廓池上限 `day_night_system.gd` 的 `MAX_SHADOW_OCCLUDERS` |
| 夜间遮光轮廓 | 无 → 石墙用完整占地；树根用碰撞宽高的 `0.40 × 0.48`，岩石用 `0.78 × 0.66`；跨区块物件搜索外扩 `2` 格再检查实际照明范围 | `chunk_world.gd` 的 `_collect_night_occluders()` |
| 夜间局部泛光 | 无 → 叠加强度 `0.30`、亮度阈值 `0.60`、半径为点光名义半径的 `0.30`，随本灯原有昼夜强度与脉冲变化 | `ChunkWorld → Time → Night Bloom Strength`（`0～1`，`0` 关闭）、`Night Bloom Threshold`（`0～1.5`，对最亮色通道乘灯能量后的值取阈）、`Night Bloom Radius Ratio`（`0.10～0.75`） |
| 泛光边缘与灯芯定位 | 新增 `0.45` 的亮部软过渡、`64×64` 的共享 Gaussian 纹理。哨塔灯芯位于贴图比例坐标 `(0.484, 0.142)`，主信标复用现有光柱灯口，其他灯使用已有光源高度 | `day_night_system.gd` 的 `BLOOM_SOFT_KNEE`、`BLOOM_TEX_SIZE` 与 `_make_bloom_texture()`。哨塔灯罩偏移在 `build_system.gd` 的 `collect_night_lights()` |
| 移动云影 | 覆盖 `0.20 → 0.05`，阴影强度 `0.22 → 0.33`，云场循环周期 `2048 → 6144` 逻辑像素。平铺噪声 `256×256`，频率 `0.035 → 0.028`、分形层数 `3 → 2`、细节增益 `0.50 → 0.35`。沿用 `0.46～0.73` 的原阈值基准、`12` 逻辑像素/现实秒移速和夜间淡出 | `ChunkWorld → Atmosphere → Cloud Coverage Ratio / Cloud Shadow Strength / Cloud World Period Px`。灰阶校准见 `chunk_world.gd`，噪声参数见 `chunk_world.tscn` 的 `FastNoiseLite_clouds` |
| 昼夜调色 | 无 → 启用，混合强度 `0.35`。白天至夜晚饱和度系数由 `1.05` 降到 `0.92`，对比度由 `1.07` 降到 `1.025`。色温权重采用清晨 `+0.65`、傍晚 `+0.90`、夜间 `−0.60` | `ChunkWorld → Atmosphere → Day Color Grade Enabled / Day Color Grade Strength`。日间权重见 `_update_world_atmosphere()`，调色曲线见 `world_atmosphere.gdshader` |
| 晨昏光束 | 无 → 启用，峰值强度 `0.28`。清晨 `05:45～09:30`，`07:00～07:15` 达峰。傍晚 `16:30～20:00`，`18:30～18:54` 达峰 | `ChunkWorld → Atmosphere → Sun Shafts Enabled / Sun Shaft Strength`。时段见 `_update_world_atmosphere()`，颜色、光带宽窄和衰减见 `world_atmosphere.gdshader` |
| 薄雾 | 强度 `0.13 → 0.28`，近端底雾使用峰值的 `12% → 8%`。远雾渐变扩展到角色焦点以下 `4%` 视口高度。淡灰混色比例白天 `45% → 65%`、夜间 `12% → 18%` | `ChunkWorld → Atmosphere → Distance Mist Strength`（`0～0.40`，`0` 关闭）。调色见 `_update_world_atmosphere()`，渐变见 `world_atmosphere.gdshader` |
| 远近高斯软焦 | 强度 `0.78 → 0.26`，目标半径 `3.25` 逻辑像素，以强度和失焦比例换算高斯 mip 采样层。前景峰值为远景的 `84%`，失焦权重在 `0～0.22` 时从原图渐入高斯混合，随后只显示高斯采样。焦带取角色中心上下各视口高度 `14%`，焦带外前 `82%` 的区间完成渐变。F4 同步切换雾和软化 | `ChunkWorld → Atmosphere → Depth Blur Strength`（`0～1`，`0` 关闭）与 `Depth Blur Radius Px`（`0.5～6`）。焦带与采样见 `world_atmosphere.gdshader` |
| 主基地自然恢复 | `0` → `1.0` 耐久/现实秒。受损时生效，暂停停止，回满封顶 | `ChunkWorld → Base → Main Base Regen Per Second`（`0～10`，`0` 关闭）。`_regenerate_main_base()` 跨整数耐久时复用现有 `0.5s` 战斗存档延迟 |
| 界面点击声 | `-15 dB` → **`-6.0 dB`**（随机音高 `0.98～1.03`），最多同时叠加 `2` 次点击（原 `ui_click.ogg` 替换为自制 `ui_click.wav`） | `scenes/audio/interface_audio.gd` 的 `CLICK_VOLUME_DB`、`CLICK_PITCH_MIN/MAX` 和 `_click_player.max_polyphony` |
| 单步音频 | 整轨循环、停步截断 → `FOOTSTEP_COUNT = 5` 等长段，每段原长 `0.50 s`，当前倍速约 `0.33 s`，播放结束才判断续播 | `scenes/audio/world_audio.gd`。单轨并发上限 1。`assets/audio/footstep.wav.import` 的 `compress/mode` 从 `2` 改为 `0`，保留 16 位 PCM，分段数须匹配原录音 |
| 世界操作声与脚步声 | 脚步 `-6.0 dB`/`3.0` 倍速 → **裁去步间空白（`2.50 s`/5 步无重叠）、`footstep_volume_db = -12.0 dB`（再降半）、`footstep_pitch_scale = 1.5`（1.5 倍速）、单声道防重叠**；停用拾取音（`pickup_volume_db = -80.0`）；放置 `-4.0 dB`、镐击 `-5.0 dB`、机枪 `-6.5 dB`（±5% 音高抖动），可听半径 `640` 局部显示像素 | `ChunkWorld → WorldAudio` 导出音量/倍速与 `audible_range_px`；代码入口见 `scenes/audio/world_audio.gd` |
| 物流在途外观 | 物品贴图乘 `DROP_VISUAL_SCALE = 0.72` → 白点，基准半径 2 px，透视后至少 1 px | `scenes/chunk_world/logistics_system.gd` 的 `TRANSIT_DOT_RADIUS_PX` |
| 真实移动与开始界面展示世界 | 剪影静态背景 → 专用只读展示世界 **`showcase_seed = 20260719`**、离屏视口扩至 **`1152×648`** 配合 `camera_zoom = Vector2(1.0, 1.0)` 实现 1:1 无抖动大视野、预载窗由固定 48 块改为 **至少 `8×6 = 48` 块**，与反投影视野（边缘加 `1 px`）外扩 `1` 区块取并集（`VIEW_LEFT/RIGHT/TOP/BOTTOM_CHUNKS = 3/4/3/2`、`MAX_CHUNKS_PER_FRAME = 2`）并经无 `instance uniform` 着色器零占用实例池、紧凑生态尺度 `biome_cell_side = 18` + `macro_biome_overrides` 沿途排布四群系（森林→平原→雪地→沙漠）、`pan_speed_px = 36.0` px/s 缓慢右移、巡游循环周期 `60.0 s`、首次渐亮由 1.4 s 改为 `opening_fade_seconds = 0.35 s`，循环渐黑/渐亮仍为 `1.4 s`（取消 `RESET_RELEASE_FRAMES = 2` 的固定等待和集中装入。首次与复位改为每帧最多装入、回收各 `2` 块，复用交集，首次可见区完整即渐亮，复位仍等待外围一圈）；主世界 `view_chunks_per_frame` 从 `1` 调至 **`2`** 并加 `0.5` 区块偏心余量，屏内补块计入上述共享预算；角色移动阈值 `get_real_velocity().length_squared() > 4.0` 且严格按 `_moving and is_physics_processing()` 判定 | `scenes/main_menu/main_menu.tscn`（`WorldViewport` / `WorldBackdropView`）、`scenes/main_menu/menu_world_backdrop.gd`、`scenes/main_menu/menu_showcase_sprite.gdshader`、`scenes/chunk_world/chunk_world.gd`；`scenes/player/player_controller.gd` |
| 动态背景伴奏节奏与概率 | 仅切场/昼夜/生态/覆盖层渐出 → **新增曲尾自然结束平滑渐出 `NATURAL_END_FADE_OUT_SECONDS = 3.0 s`**（预留 `0.08 s` 混音缓冲提前量，短曲按 `40%` 曲长钳制渐入/渐出）；维持菜单渐入 `2.6 s`、世界渐入 `3.2 s`、中断渐出 `2.6 s`，主菜单弹窗按 `MENU_DIALOG_VOLUME = 1.0 / 3.0` 压低音量，世界内暂停菜单或大地图按 `OVERLAY_FADE_OUT_SECONDS = 1.2 s` 渐出停播，进世界前 OP 渐出等待 `0.95 s` | `scenes/audio/music_manager.gd` 顶部常量及 `_check_natural_end_fades()` / `set_menu_dialog_open()` / `fade_out_for_overlay()` / `release_overlay_mute()` |
| 伴奏单曲响度补偿（`gain_db`） | `c_peaceful_forest.wav = +2.5` → **替换为 `c_peaceful_forest.ogg`，`gain_db = -9.542425 dB`**（`20 × log10(1/3)`，线性音量降至原曲 `1/3`，D-73）；`n_ijigen_kuukan = -14.542425 dB`、`n_yoru_no_mori = -6.0 dB`、`Peritune_Glistening_Ripples = -4.5`、`a_quiet_forest = +3.5`、`a_rainwalk = -8.5`、`a_soft_day_2 = -10.0`、`a_wish = -9.0`、`c_pale_warmth = -6.0`、`c_yasashii_yuki = -3.0`、`d_an_oasis_settlement = -3.5`，`MASTER_VOLUME_DB = 0.0` | `scenes/audio/music_manager.gd` 的 `MASTER_VOLUME_DB` 与 `TRACK_POOLS` 单曲 `gain_db` |
| UI 配色、半透明度与遮罩 | 雪白底深色字 → 深木底米白字。`paper` 为 #FFEECF，`accent` 为 #FFD473，`good` 为 #A3ED97，`bad` 为 #FF9980。面板顶梁向上外扩 5 px，快捷栏 3 px。沿用非地图样式 0.74～0.94 的透明度系数，地图框、地图角标与大地图面板保持不透明 | `assets/ui/pixel_theme.tres` 的 `CityWallSkin/colors/*`、标签变体、控件颜色和 `StyleBoxTexture`，木框取自 `assets/ui/timber.png`，图标取自 `assets/ui/pixel_atlas.png`。主菜单及暂停遮罩见 `scenes/main_menu/main_menu.tscn`、`scenes/chunk_world/chunk_world.tscn`。T-UI-WOOD-01 仅调整表现，本轮无新增或变更的机制参数 |
| 开始界面与存档元数据 | 主场景为移动测试，读档回出生格 → 主场景切换为 `scenes/main_menu/main_menu.tscn`；`world.save` 增存 `world_name` / `updated_unix`，`player.save` 增存 `player_pos`（无数值平衡参数变动） | `project.godot`（`run/main_scene`）、`scenes/main_menu/main_menu.gd`（`DEFAULT_TREE_DENSITY=0.68`、`DEFAULT_GRASS_DENSITY=0.62`）、`scenes/chunk_world/chunk_save.gd`、`scenes/chunk_world/pause_menu.gd` |
| 主基地脉冲 | 无 → 半径 `6` 格，间隔 `0.8 s`，单体伤害 `12`，无耗电或库存消耗 | `ChunkWorld → Base` 下的 `base_pulse_range_cells`（1～16）、`base_pulse_interval`（0.25～5 秒）、`base_pulse_damage`（1～100）。`enemy_system.gd` 的 `BASE_PULSE_FLIGHT_SECONDS = 0.24` 控制发射至命中的时间，短于最小发射间隔 |
| 暗影地面移速 | 固定 `shadow_move_speed = 68 px/s` → `player.move_speed × 1.2`，当前 `200 × 1.2 = 240 px/s` | `ChunkWorld → Enemies → shadow_speed_multiplier`（0.1～3），替代原速度导出项。每帧从 `scenes/player/player_controller.gd` 读取 `move_speed`，传给 `EnemySystem.shadow_move_speed` 用于追逐和行军 |
| 暗影优先追逐玩家 | 仅碰触玩家 → 以自身为中心，边长 `2` 区块（横纵距离均 ≤ `16` 格），可受击时生效 | **ChunkWorld → Enemies → Shadow Chase Chunks Side**，`shadow_chase_chunks_side` 可调 1～6 区块，独立于哨塔。由 `enemy_system.gd` 的 `advance()` 换算为逻辑像素 |
| 暗影敌人、哨塔、告警与复活 | 第 `4` 晚起生成 → 第 **`3`** 晚起生成（第 1～2 晚安全，D-71），首波延迟 `8s` / 间隔 `65s` / 基础 `4` 只（+`1`/晚，单波上限 `12`，场上上限 `40`）；暗影 **`35` 血** / 玩家基础移速的 `1.2` 倍 / `10` 伤每秒 / `18 px` 碰触秒杀玩家 / `42 px` 吞噬掉落物；机枪塔射程 **`10` 格** / `0.4s` 每发 / **`12` 伤**；哨塔 `12 木+8 石+4 铜`（通电发光并监控 **`2×2` 区块**）；死亡 **`5s`** 后主基地复活（`2s` 保护）；`combat.save` 持久化主基地耐久与击杀数 | **ChunkWorld → Enemies**（`Enemy Start Night`、`Wave *`、`Max Active Enemies`、`Shadow *`、`Watchtower Chunks Side`、`Respawn Delay Seconds`、`Respawn Invuln Seconds`）；**ChunkWorld → Factory → Turret Range Cells / Fire Interval / Bullet Damage**；**BaseCraftPanel → Watchtower Wood/Stone/Copper Cost** |
| 二/三级警报边缘红闪参数 | 无 → 二级警报 **`3`** 次（周期 `0.70 s`、峰值透明度 `0.36`）；三级警报 **`5`** 次（周期 `0.54 s`、峰值透明度 `0.56`） | **ChunkWorld → Enemies → Alert Tier2 / Tier3 Flash Count、Cycle Seconds、Peak Alpha**（同步至 `AlertVignette`） |
| 四生态生成尺度与出现权重 | 原权重 `森林 0.28 / 平原 0.28 / 雪地 0.22 / 沙漠 0.22` → **`森林 0.40 / 平原 0.36 / 雪地 0.12 / 沙漠 0.12`**（尺度 `46` 格、过渡 `5.5` 格） | **ChunkWorld → Biomes → Biome Cell Side、Biome Blend Cells、Forest/Plains/Snow/Desert Biome Weight**；同步到 `chunk_generator.gd` |
| 雪地飘雪粒子特效 | 无 → 启用 `true`，最大 **`120`** 枚三层像素雪粒，随脚下雪地权重平滑启停 | **ChunkWorld → Biomes → Snow Weather Enabled、Snow Max Particles（16～400）**；同步至 `snow_weather.gd` |
| 分生态植被与岩石概率 | 全图单一树 `0.68` / 岩石 `0.36` → **森林** 树 `0.68` / 石 `0.36`（大石 `0.28`）、**平原** 树 `0.14` / 石 `0.16`（大石 `0.15`）、**雪地** 树 `0.30` / 石 `0.28`（大石 `0.35`）、**沙漠** **树 `0.0`（零树零仙人掌）** / 石 `0.32`（大石 `0.45`） | **ChunkWorld → Biomes → Plains Tree Density、Snow Tree Density、Forest/Plains/Snow/Desert Rock Chance**（森林树密度沿用 `Tree Density = 0.68`） |
| 蓝水晶碰撞与破碎 | 无碰撞、不可破坏 → `1×1` 格碰撞，一次有效镐击永久移除，无掉落 | `build_system.gd` 的 `_spawn_deposit_view()`、`_project_deposit()` 与 `break_crystal()`，`mining_system.gd` 的 `_on_use_impact()` 直接处理，无耐久数值 |
| 分生态铜矿脉与蓝水晶分布 | 全图铜 `0.16` / 蓝水晶 `0.38` → **森林** 铜 `0.03` / 晶 `0.04`、**平原** 铜 `0.04` / 晶 `0.06`、**雪地** 铜 `0.0` / **晶 `0.58`**、**沙漠** **铜 `0.34`** / 晶 `0.0`（出生保底 `(-3,3)` 水晶与 `(4,2)..` 铜簇在新世界保底生成，铜矿与水晶均带 1×1 物理碰撞箱，破碎水晶不再生成） | **ChunkWorld → Biomes → Forest/Plains/Desert Copper Chance、Forest/Plains/Snow Crystal Chance**；同步至 `chunk_generator.gd` `deposit_at()`、`build_system.gd` |
| 岩石影子根部抬升比例 | 贴齐画布底缘 → 斜影上抬 **`0.24`**、接触阴影上抬 **`0.16`** 贴图高度 | `world_visuals.gd` `_rock_shadow_lift()` / `_rock_contact_lift()`（按贴图高 × `sprite.scale.y` 计算，仅作用于大小岩石） |
| 沙漠裂纹砂岩/浮沙混合阈值 `edge_desert` | `0.55～0.71`（约 54%） → `0.45～0.56`（约 **`20%`** 裂纹砂岩 + **`80%`** 同向浮沙） | [chunk_ground.gdshader](file:///e:/city-wall/scenes/chunk_world/chunk_ground.gdshader#L83) |
