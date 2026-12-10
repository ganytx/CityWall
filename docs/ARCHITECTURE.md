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
| `scenes/player/player.tscn` | 角色场景 | `Player` 以脚底为原点，包含脚部碰撞、`AnimatedSprite2D` 和平滑跟随的 `Camera2D` | 被移动测试场景实例化 | T-CHAR-04 |
| `scenes/player/player_controller.gd` | 角色控制脚本 | 读取 WASD、移动车身并切换动画，向相机应用跟随速度；`configure_ground_projection()` 同步移动向量与脚部碰撞的地面投影 | 挂在 `Player`。普通移动场景投影为 1，森林场景显式配置。移速和相机值保持用户设定 | T-CHAR-04、T-WORLD-02 |
| `scenes/forest_preview/forest_preview.tscn` | 独立森林样板场景 | 地面、投影层、ContactShadows 接触阴影层、边界、Y 排序、玩家及调试层 | 打开后按 F6，复用 `player.tscn` | T-WORLD-01、T-WORLD-02 |
| `scenes/forest_preview/forest_layout.gd` | 森林布局 | 保存格尺寸、地表值和占格表，按种子放置草和树。大树全部占地格共享同一物件 | `generate()` 生成数据，`get_occupant()` 查询格内容 | T-WORLD-01 |
| `scenes/forest_preview/forest_preview.gd` | 样板显示脚本兼区块显示基类 | 组装布局，提供角色与物件投影、视觉材质、阴影与 F3/F4 输入的共享方法 | `forest_preview.tscn` 使用固定布局；`chunk_world.gd` 继承显示方法并提供流送布局 | T-WORLD-01～03 |
| `scenes/forest_preview/forest_projection.gd` | 坐标转换 | `ground_to_view()`、`view_to_ground()`、`rect_to_view()` 在逻辑地面与画面平面间转换 | `forest_preview.gd` 持有实例；原始布局和占格表保持逻辑格 | T-WORLD-02 |
| `scenes/forest_preview/forest_ground.gdshader` | 地面过渡着色器 | 按地表遮罩混合泥地和苔地；增加林地遮阴与地面空气透视 | Ground 的 ShaderMaterial，由显示脚本传入遮罩、视觉参数及相机中心 | T-WORLD-01、T-WORLD-02 |
| `scenes/forest_preview/forest_depth.gdshaderinc` | 公共景深函数 | 相对相机距离控制远景褪色、降饱和与前景压暗 | 被地面、精灵及阴影 shader include；无模糊采样 | T-WORLD-02 |
| `scenes/forest_preview/forest_sprite.gdshader` | 直立精灵着色 | 按根部 Y 统一衰减同一精灵，树草加分级明暗；玩家仅加空气透视 | 草树按贴图共享材质，玩家单独材质；不修改 PNG | T-WORLD-02 |
| `scenes/forest_preview/forest_shadow.gdshader` | 投影着色 | 从精灵 alpha 生成固定色投影，离根越远越淡；接触阴影复用此着色器并关闭高度衰减 | 树影、ContactShadows 和运行时 Player/ProjectedShadow 均参与空气透视；人物影子同步动画帧和翻转 | T-WORLD-02 |
| `assets/world/forest/` | 森林美术 | `ground_dirt.png` 与 `ground_moss.png`；`tree_oak.png`、`tree_amber.png`、`tree_pine.png`；四张 `grass_*.png` 及 `SOURCE.md` | 地面材质使用地表贴图，显示脚本实例化草与树；来源见 [SOURCE.md](../assets/world/forest/SOURCE.md) | T-WORLD-01 |
| `docs/previews/forest_style.png` | 画风示意 | 用同组素材离线合成的空地画面 | 审阅素材比例与配色 | T-WORLD-01 |
| `scenes/chunk_world/chunk_world.tscn` | 可运行的区块世界场景 | 近处地表、阴影、Y 排序、玩家、独立 WorldCamera、区块调试层、加载进度和 StreamingBoundary 临时碰撞 | 在编辑器打开后按 F6，复用 `player.tscn` | T-WORLD-03 |
| `scenes/chunk_world/chunk_world.gd` | 区块流送与显示 | 对已存区块读档，首次生成后落盘；优先就绪出生区，随近场实例更新可走边界；相机在局部原点迁移时与地形同步平移 | `world_cell_at_view()`、`view_at_world_cell()` 转换坐标；`get_natural_cell()` 查询天然格；`read_cell_payload()`、`write_cell_payload()` 读写每格持久数据 | T-WORLD-03 |
| `scenes/chunk_world/chunk_save.gd` | 区块存档 | 按种子保存生成参数，每块写地表、草树、占格和每格持久字段；校验格式与内容，并用临时文件和上一版备份提交 | `ChunkWorld` 在数据进入缓存前调用。路径为 `user://city_wall_worlds/seed_<种子>/chunks/<x>_<y>.save` | T-WORLD-03、D-13 |
| `scenes/chunk_world/chunk_generator.gd` | 自然地图生成器 | `generate_chunk()` 通过种子与绝对区块坐标计算 18×18 苔量遮罩、16×16 植被占地及跨界树 | 返回 `RefCounted` 数据，可脱离场景批量生成。`biome_at()` 是群系查询入口 | T-WORLD-03 |
| `scenes/chunk_world/chunk_ground.gdshader` | 按区块绘制泥苔地表 | 从带相邻采样的遮罩内插地表，按世界纹理相位铺地表贴图，共享森林空气透视 | 只在渲染区给每块地面设置对应遮罩 | T-WORLD-03 |
| `assets/characters/player/player_sprite_frames.tres` | Godot 动画资源 | 引用四张现有的正背面待机、走路图集；应用素材时序，可在 SpriteFrames 面板编辑 | 由 `Player/AnimatedSprite2D` 读取 | T-CHAR-04 |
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
| `assets/characters/player/character_use_front.png`、`character_use_back.png` | 放置／使用图集 | 每张 128×64，横排 4 个透明帧 | 供后续 Godot 场景使用 | T-CHAR-03 |
| `assets/characters/player/frames/use_front/`、`frames/use_back/` | 放置／使用逐帧 PNG | 每个目录的 `use_00.png`～`use_03.png` 与对应图集一致 | 对应 JSON 中的 `frames[].filename` | T-CHAR-03 |
| `assets/characters/player/character_use_front.json`、`character_use_back.json` | 放置／使用时序 | 帧区间、帧时长、源文件校验值与单次播放设定 | 供后续接入时读取 | T-CHAR-03 |
| `docs/previews/character_use_front.gif`、`character_use_back.gif` 及两个同名前缀的 `_frames.png` | 放置／使用预览 | 单次播放的 GIF 与静态帧检查图 | 用户验收 | T-CHAR-03 |
| `tools/export_character_idle.py` | 离线素材工具 | 从 RGBA Aseprite 源动画导出 PNG、JSON 和 GIF | Python 与 Pillow。默认正面待机，`--back` 背面待机，`--walk front/back` 移动，`--use front/back` 放置／使用。方向参数任选其一 | T-CHAR-01、T-CHAR-01B、T-CHAR-02、T-CHAR-03 |
| 角色图集、逐帧图和帧检查图旁的 `.png.import` 文件 | Godot 导入描述 | Godot 为 PNG 生成的导入设置 | Godot 资源系统 | 素材导入 |

素材从 Aseprite 源文件导出为 PNG 图集、逐帧 PNG、时序 JSON 和 GIF。手改 PNG 图集后，须按帧把画面同步到源文件再运行导出工具，以免旧帧覆盖图集。帧时长在 Aseprite 时间轴调整。工具支持普通 RGBA 图层、正常混合和完全不透明的 cel。复杂分组、混合或 tilemap 应使用 Aseprite 原生导出。

先登记实际的 `project.godot` 路径及其项目入口。之后，每次新增或改动功能都要更新真实路径和职责。资源路径可记录为 `res://` 路径，仓库外层文件使用仓库相对路径。场景补充关键节点，脚本补充入口方法或信号，资源补充被引用位置及对应参数编号。文件移动时同步更新入口和使用方，删除时清理对应索引行及交叉引用。

## 从功能找文件

远处物流接线预留在坐标与数据层。`ChunkWorld._data` 为存档数据的内存缓存，`_active` 是可回收的近场实例。未来物流系统独立用绝对世界格或区块＋局部格记录状态并管理运行时钟。`get_natural_cell()` 优先使用缓存或区块文件，未探索的区块可临时采样；所有查询均不扩展加载范围。若要扫描多格，从 `ChunkSave.read_chunk()` 一次取得已有快照，未探索的区域再调用 `generate_chunk()`。`write_cell_payload()` 在提交成功后更新内存，空字节串移除该格字段；此接口用于单格建设数据写入。多格设施的一致性和物流批量持久化由相应模块负责。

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
