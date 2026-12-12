# 任务计划

## T-AUDIO-05：替换 `c_peaceful_forest` 并将其音量降至 1/3

2026-12-12，**待用户验收**。将用户上传的 OGG 音频写入 [c_peaceful_forest.ogg](file:///e:/city-wall/assets/audio/music/c_peaceful_forest.ogg) 并清理旧的 `c_peaceful_forest.wav` 与 `.import`；在 [music_manager.gd](file:///e:/city-wall/scenes/audio/music_manager.gd) 将雪原白天曲池中的对应条目更新为 `.ogg` 路径、单曲 `gain_db` 设为 `-9.542425 dB`（线性音量 `1/3`），并在 `_get_or_load_stream()` 为未生成 `.import` 的 `.ogg` 提供 `AudioStreamOggVorbis.load_from_file()` 兜底加载。见 D-73 与 [A-AUDIO-05](ACCEPTANCE.md#a-audio-05替换-c_peaceful_forest-并降为三分之一音量)。

## T-PLAY-07：移动时后台预载、分批装卸与耗时统计

2026-12-12，**待用户验收**。用户反馈走路仍会间歇卡顿，指定同时做后台预载、场景分批装卸和耗时统计。已将日常流送的文件读取、区块生成、生态遮罩与矿点采样交给独立线程。场景挂载、碰撞发布和写盘保留在主线程。历史地图使用同一有界队列，远离工厂寻路范围的预载不再让全网线路失效。F3 展示队列与分项峰值。实际卡顿来源及改善幅度待实机对照，见 [A-PLAY-07](ACCEPTANCE.md#a-play-07移动与区块流送)。

同日复验反馈，出现「待装」时仍卡顿。继续修复 T-PLAY-07，**待用户验收**。移动时错开常规卸载、地表上传与物件挂载，限制每帧创建量，回收地表资源。接触阴影由全场重绘改为按区块维护，F3 增加挂载分项。暂未取得实机帧时间，不能据此认定唯一瓶颈。

## T-PLAY-06：自动产物收料、工厂显示与暗影移速

2026-12-12，**待用户验收**。按 D-72 处理树场、开采器产物落到收料区外的问题，保留玩家拾取优先。暗影的追逐和行军速度都改为玩家基础移速的 1.2 倍。工厂调整归 T-ASSET-01，主菜单音乐路径修复归 T-AUDIO-UI-01。见 [A-PLAY-06](ACCEPTANCE.md#a-play-06自动产物收料工厂显示与暗影移速)。

## T-ASSET-01：两座工厂换图和升级音效入库

2026-12-12，**待用户验收**。以用户提供的黑色子弹厂和白色砖厂替换对应立绘与图标，沿用 64×56 px 立绘、24×24 px 图标和 2×2 格占地。按用户复验反馈，世界立绘与斜影放大 25%，主体约 73 px 宽，图标和碰撞不变。将升级音效存入 `assets/audio/upgrade.wav`，供后续升级事件使用。见 [A-ASSET-01](ACCEPTANCE.md#a-asset-01工厂素材与升级音效)。

## T-PLAY-05：昼夜、玩家交互与暗影首夜微调

2026-12-12，**待用户验收**。按 D-71 将完整游戏日调为 12 现实分钟、玩家交互半径调为 6 格、暗影首夜提前到第 3 晚。主基地和分基地的右键提示读取相同交互参数。见 [A-PLAY-05](ACCEPTANCE.md#a-play-05昼夜交互与暗影首夜)。

## T-PLAY-04：开屏提前与运输白点

2026-12-12，**待用户验收**。优先装入完整可见区并缩短首次渐亮，外围继续分帧预载。普通物流线与中继输出线的在途物品改为白点。见 D-70、A-PLAY-04。

## T-PLAY-03：主基地白色脉冲与特斯拉地面白线

2026-12-12，**待用户验收**。仅主基地信标自动防守，发射半径 6 格、间隔 0.8 秒、命中伤害 12。保留电网骨干电弧，按实际供电关系在特斯拉与用电设备之间绘制地面白色直线。升级机制仍为讨论方案。见 D-69、[A-PLAY-03](ACCEPTANCE.md#a-play-03主基地脉冲与供电白线)。

## T-PLAY-02：主菜单伴奏、蓝水晶与暗影追逐

2026-12-12，**待用户验收**。补齐上一轮三项要求。保留 T-AUDIO-04 的夜曲增益调整。

- 主菜单弹窗期间 OP 连续播放，压到原线性音量的三分之一，退出弹窗后恢复。
- 蓝水晶占一格碰撞。镐子一次命中永久移除，存档、照明、地图及发电机建造资格同步。
- 暗影在自身周围 32×32 格优先追逐可受击玩家，脱离后回到基地目标。详见 D-68、[A-PLAY-02](ACCEPTANCE.md#a-play-02菜单水晶与暗影)。

## T-AUDIO-04：夜曲《异次元空间》音量调整

2026-12-12，**待用户验收**。仅将 `n_ijigen_kuukan` 的线性音量调到本轮修改前的三分之一。保留曲池权重、主音量和淡入淡出。见 D-67、A-AUDIO-04。

## T-PLAY-01：菜单上沿、材质、脚步、建筑与审查问题 4、7、8、9

2026-12-12，**待用户验收**。用户追加要求本轮一起处理四项审查问题，取消 D-65 中先等 UI 通过的顺序。深木框 UI 仍单独待验收。其余审查项暂不处理。详见 D-66 与 [A-PLAY-01](ACCEPTANCE.md#a-play-01菜单与世界回归)。

- 菜单按投影后地面轮廓裁剪。首次加载与巡游复位分帧执行，复用已有区块（7）。主世界屏内优先与常规加载共用帧预算（8）。替代 T-POLISH-02 中的同步直装。
- 受损物件独立使用磨损材质，避免着色器实例参数耗尽。普通停步播放完当前一步。开地图时死亡释放音乐静音（4）。
- 石墙与安全城门按同格中心对比角色，信标底座对齐四格交点。物流在途物品按发货格分组写档（9）。

## T-UI-WOOD-01：接入半透明深木框像素界面

2026-12-12，**待用户验收**。按用户样张改造全局主题、运行时控件和自绘文字。保留各页面布局、数据、快捷键与打开条件。外观以 D-65 和 [A-UI-WOOD-01](ACCEPTANCE.md#a-ui-wood-01深木框像素界面) 为准，T-POLISH-02 的区块验收仍单独保留。

## T-AUDIO-03：所有背景音乐开播与自然曲尾/切换结束统一渐入渐出

2026-12-12，**待用户验收**。在 [music_manager.gd](file:///e:/city-wall/scenes/audio/music_manager.gd) 中补充自然曲尾主动平滑渐出与短曲时长保护：
- 所有上下文（`MENU`、`DAY_TEMPERATE`、`DAY_SNOW`、`DAY_DESERT`、`NIGHT`）的每首曲目从 `SILENT_DB` 平滑渐入（开始界面 `2.6 s`，世界内 `3.2 s`，短曲不超过曲长 `40%`）；
- 新增 `_check_natural_end_fades()` 在距曲尾 `NATURAL_END_FADE_OUT_SECONDS = 3.0 s`（提前 `0.08 s` 缓冲归静，短曲不超过曲长 `40%`）自动发起平滑渐出并停止播放器，随即调用 `_schedule_post_track_silence()` 衔接下段安静留白；切场景、切昼夜/生态、暂停/大地图、主基地被毁等中断维持各自平滑渐出不变。见 D-65 与 [A-AUDIO-03](ACCEPTANCE.md#a-audio-03全音乐开播与自然结束平滑渐入渐出)。

## T-POLISH-02：修复未加载区块空洞与全局白色像素 UI 主题

2026-12-12，**待用户验收**。完成以下两项：
1. **消除展示世界与主世界未加载区块（[menu_showcase_sprite.gdshader](file:///e:/city-wall/scenes/main_menu/menu_showcase_sprite.gdshader)、[menu_world_backdrop.gd](file:///e:/city-wall/scenes/main_menu/menu_world_backdrop.gd)、[chunk_world.gd](file:///e:/city-wall/scenes/chunk_world/chunk_world.gd)）**：
   - 新建无 `instance uniform` 的展示精灵着色器 `menu_showcase_sprite.gdshader`（`0` 全局实例缓冲占用），将展示窗口扩至 `8×6 = 48` 块（`VIEW_LEFT/RIGHT/TOP/BOTTOM_CHUNKS = 3/4/3/2`、`MAX_CHUNKS_PER_FRAME = 2`）、放大 CPU 裁剪余量、核心可见区缺失块同步直装并在首帧/复位帧后再次刷新投影与 `reset_physics_interpolation()`；
   - `ChunkWorld` 调整默认 `view_chunks_per_frame = 2`，计算预载半径时补入 `0.5` 区块玩家偏心余量，并新增 `_screen_chunk_rect()` 对屏幕可见区未就绪区块执行优先级紧急直装（解除单块数据未就绪造成的队列阻塞）与进档完备判定。
2. **全 UI 统一雪白像素主题与深墨高对比字色（[pixel_atlas.png](file:///e:/city-wall/assets/ui/pixel_atlas.png)、[pixel_theme.tres](file:///e:/city-wall/assets/ui/pixel_theme.tres)、[main_menu.tscn](file:///e:/city-wall/scenes/main_menu/main_menu.tscn)、[main_menu.gd](file:///e:/city-wall/scenes/main_menu/main_menu.gd)、[chunk_world.tscn](file:///e:/city-wall/scenes/chunk_world/chunk_world.tscn)、[base_craft_panel.tscn](file:///e:/city-wall/scenes/chunk_world/base_craft_panel.tscn)、[base_craft_panel.gd](file:///e:/city-wall/scenes/chunk_world/base_craft_panel.gd)、[hotbar.tscn](file:///e:/city-wall/scenes/hotbar/hotbar.tscn)、[hotbar.gd](file:///e:/city-wall/scenes/hotbar/hotbar.gd)、[pause_menu.gd](file:///e:/city-wall/scenes/chunk_world/pause_menu.gd)、[hover_tooltip.gd](file:///e:/city-wall/scenes/chunk_world/hover_tooltip.gd)、[alert_banner.gd](file:///e:/city-wall/scenes/chunk_world/alert_banner.gd)、[time_hud_badge.gd](file:///e:/city-wall/scenes/chunk_world/time_hud_badge.gd)、[world_map_ui.gd](file:///e:/city-wall/scenes/chunk_world/world_map_ui.gd)、[trash_drop_zone.gd](file:///e:/city-wall/scenes/chunk_world/trash_drop_zone.gd)、[inventory_slot_button.gd](file:///e:/city-wall/scenes/chunk_world/inventory_slot_button.gd)）**：
   - 将包括底部物品栏第 7 行在内的全部界面图集重绘为雪白/珍珠白配深炭灰像素边框（主操作保持冰白配深海蓝描边，危险/警报保持浅红/琥珀白配语义深框，小/大地图维持完全不透明）；将白底面板上的浅色字体与分隔线统一改为深墨灰/高对比深色语义色，浮于画面的标题与物品名/数字保持纯白配深描边。见 D-64 与 [A-POLISH-02](ACCEPTANCE.md#a-polish-02未加载区块修复与全局白色像素-ui)。

## T-MENU-WORLD-01：脚步声 1.5× 精修防重叠、真实移动判定、重导玩家动画与开始界面巡游展示世界

2026-12-11，**待用户验收**。完成以下四项：
1. **脚步声精修与禁止重叠（[footstep.wav](file:///e:/city-wall/assets/audio/footstep.wav)、[world_audio.gd](file:///e:/city-wall/scenes/audio/world_audio.gd)）**：
   - 将原 5 步 `footstep.wav` 中步间长空白段裁剪至紧密均匀的 `0.50 s`/步（共 `2.50 s` 无重叠），`WorldAudio` 改以 `footstep_pitch_scale = 1.5` 倍速、`footstep_volume_db = -12.0 dB`（音压再降一半）播放，并设 `max_polyphony = 1` 与播放前状态检查严禁重叠。
2. **真实物理位移判定移动（[player_controller.gd](file:///e:/city-wall/scenes/player/player_controller.gd)）**：
   - `_moving` 须同时满足有方向输入与 `get_real_velocity().length_squared() > 4.0`，且 `is_moving()` 严格返回 `_moving and is_physics_processing()`，顶墙原地阻挡或停物理帧时不播脚步、不阻断挖掘。
3. **重导全部玩家 `.aseprite` 动画（[tools/export_character_idle.py](file:///e:/city-wall/tools/export_character_idle.py)、[assets/characters/player/](file:///e:/city-wall/assets/characters/player/player_sprite_frames.tres)）**：
   - 依据 `source/*.aseprite` 最新修改全量导出 `idle`、`idle_back`、`walk_front`、`walk_back`、`use_front`、`use_back` 6 套图集、单帧 PNG、JSON 元数据与预览图。
4. **开始界面接入全新四群系展示世界缓慢右移背景、60s 防溢出渐黑循环与 1:1 抗抖动视口（[chunk_generator.gd](file:///e:/city-wall/scenes/chunk_world/chunk_generator.gd)、[menu_world_backdrop.gd](file:///e:/city-wall/scenes/main_menu/menu_world_backdrop.gd)、[main_menu.gd](file:///e:/city-wall/scenes/main_menu/main_menu.gd)、[main_menu.tscn](file:///e:/city-wall/scenes/main_menu/main_menu.tscn)、[audio_wav_loader.gd](file:///e:/city-wall/scenes/audio/audio_wav_loader.gd)）**：
   - 将展示世界离屏视口扩大为 `1152×648` 原生 `1:1` 渲染（`camera_zoom = Vector2(1.0, 1.0)`、`MAX_CHUNKS_PER_FRAME = 1` 并经 `LINEAR` `TextureRect` 显示），保留 4 倍大视野同时彻底消除非整数缩放像素闪烁抖动；
   - 在 `ChunkGenerator` 增加零侵入的 `macro_biome_overrides`，于新展示种子 `20260719` 下以紧凑尺度 `18`、速度 `36 px/s` 在 `60 s` 内连续巡游经过 **森林（主基地光柱）→ 平原 → 雪地（蓝水晶与飘雪）→ 沙漠（铜矿脉与浮沙砂岩）** 全部四个群系；
   - 精简窗口至 `7×4 = 28` 块并在 60 秒黑屏期等待 `2` 帧先彻底释放旧 GPU 实例再分配重建，解决 `global_shader_parameters_instance_allocate` 缓冲溢出报错与截图中的报错/警告。见 D-63 与 [A-MENU-WORLD-01](ACCEPTANCE.md#a-menu-world-01脚步声精修真实移动重导玩家素材与开始界面展示世界)。

## T-POLISH-01：清零调试警告、蓝色 UI（物品栏不变）、用户三段音效与多弹窗 BGM 淡出

2026-12-11，**待用户验收**。完成以下四项：
1. **清零全部 Godot 调试警告（[chunk_world.gd](file:///e:/city-wall/scenes/chunk_world/chunk_world.gd)、[build_system.gd](file:///e:/city-wall/scenes/chunk_world/build_system.gd)、[logistics_system.gd](file:///e:/city-wall/scenes/chunk_world/logistics_system.gd)、[mining_damage_state.gd](file:///e:/city-wall/scenes/chunk_world/mining_damage_state.gd)、[world_map_system.gd](file:///e:/city-wall/scenes/chunk_world/world_map_system.gd)）**：
   - 修复变量遮蔽（`tr`、`owner`、`new_structure_id`）、`DamageState.apply_hit` 参数拓宽为 `float` 修复精度收窄、`world_map_system.gd:257` 整数除注解，以及 `_fit_status_readout()` 改用 `offset_bottom` 消除非等锚点 `size` 修改警告。
2. **UI 配色改为蓝色，底部物品栏保持原色（[pixel_atlas.png](file:///e:/city-wall/assets/ui/pixel_atlas.png)、[pixel_theme.tres](file:///e:/city-wall/assets/ui/pixel_theme.tres)、[hotbar.gd](file:///e:/city-wall/scenes/hotbar/hotbar.gd)、[base_craft_panel.tscn](file:///e:/city-wall/scenes/chunk_world/base_craft_panel.tscn)、[time_hud_badge.gd](file:///e:/city-wall/scenes/chunk_world/time_hud_badge.gd)）**：
   - 扩展 `pixel_atlas.png` 至 `120×140`，将物品栏原装 3 块九宫格复制到第 7 行供 `HotbarFrame` / `HotbarSlot` / `SelectedHotbarSlot` 独立引用；其余常规界面框体与字体改为深海蓝/天青蓝半透明配色（保持危险/警报红橙与小/大地图不透明不变）。
3. **接入用户三段音频与去掉拾取音（[world_audio.gd](file:///e:/city-wall/scenes/audio/world_audio.gd)、[audio_wav_loader.gd](file:///e:/city-wall/scenes/audio/audio_wav_loader.gd)、[chunk_world.gd](file:///e:/city-wall/scenes/chunk_world/chunk_world.gd)）**：
   - 停用掉落物自动拾取音效；将用户音频 1 制为均匀 5 步循环 `footstep.wav`，在 `WorldAudio` 以 `-6.0 dB` 降低一倍音量、3.0 倍速随角色真实移动循环播放；将用户音频 2、3 解码去空白并高频清脆润色为 `pickaxe_hit.wav` 与 `placement.wav`。
4. **完善 BGM 淡出入口与再微降夜曲（[music_manager.gd](file:///e:/city-wall/scenes/audio/music_manager.gd)、[main_menu.gd](file:///e:/city-wall/scenes/main_menu/main_menu.gd)、[chunk_world.gd](file:///e:/city-wall/scenes/chunk_world/chunk_world.gd)）**：
   - 开始界面打开「新世界」或「加载存档」弹窗、世界内打开暂停菜单或大地图时均先平滑淡出 BGM（关闭或继续游戏后恢复留白抽选）；夜晚伴奏再微降 `-3 dB`（`-6.0`/`-5.0`）。见 D-62 与 [A-POLISH-01](ACCEPTANCE.md#a-polish-01调试警告清零蓝色-ui三段新音效与弹窗-bgm-淡出)。

## T-AUDIO-UI-01：夜晚伴奏减半、更换 OP 与平滑渐出、非地图 UI 半透明化

2026-12-11，**待用户验收**。完成以下调整：
1. **夜晚伴奏音量减半与更换 OP（[music_manager.gd](file:///e:/city-wall/scenes/audio/music_manager.gd)、[main_menu.gd](file:///e:/city-wall/scenes/main_menu/main_menu.gd)）**：
   - 将 `Context.NIGHT` 两首曲目 `gain_db` 各自下调 `6.0 dB`（`n_yoru_no_mori = -3.0`、`n_ijigen_kuukan = -2.0`）；
   - `Context.MENU` 改为播放 `Peritune_Glistening_Ripples.mp3`（`gain_db = -4.5`，2026-12-12 根据缺失资源报错修正文件名，见 A-AUDIO-UI-01）；
   - 在 `MusicManager` 新增单帧渐变步长上限 `MAX_FADE_STEP_SECONDS = 0.05` 与 `fade_out_for_transition_and_wait(0.95)`，`MainMenu` 创建新世界或加载存档进入世界时先锁定按钮等待 OP 平滑渐出归静再切换至区块世界。
2. **所有非地图 UI 改为半透明，小地图与大地图保持不透明（[pixel_theme.tres](file:///e:/city-wall/assets/ui/pixel_theme.tres)、[chunk_world.tscn](file:///e:/city-wall/scenes/chunk_world/chunk_world.tscn)、[main_menu.tscn](file:///e:/city-wall/scenes/main_menu/main_menu.tscn)）**：
   - 在 `pixel_theme.tres` 为 46 个非地图 `StyleBoxTexture` 配置分级半透明 `modulate_color`（外框 `0.68`、提示框 `0.74`、快捷栏 `0.58`、内板与槽位 `0.54`、按钮 `0.70/0.82`），文字与物品图标保持 `1.0` 清晰不透明；
   - 新增不透明 `MapDialogCard` 变体给大地图窗口 `FullMapOverlay/Card` 使用，连同 `MapFrame`、`MapChip` 与地图画布维持完全不透明；同步减淡各全屏模态遮罩透明度。见 D-61 与 [A-AUDIO-UI-01](ACCEPTANCE.md#a-audio-ui-01夜晚伴奏op-渐出与-ui-半透明)。

## T-AUDIO-02：动态生态昼夜伴奏系统与二次元风格音效重构

2026-12-11，**待用户验收**。完成以下两项：
1. **全局动态伴奏管理器（[music_manager.gd](file:///e:/city-wall/scenes/audio/music_manager.gd)、[project.godot](file:///e:/city-wall/project.godot)、[main_menu.gd](file:///e:/city-wall/scenes/main_menu/main_menu.gd)、[chunk_world.gd](file:///e:/city-wall/scenes/chunk_world/chunk_world.gd)）**：
   - 新增 `MusicManager` Autoload（`PROCESS_MODE_ALWAYS` + 双轨池平滑渐入渐出），按场景/昼夜/脚下生态路由 `OP`（仅开始界面）、`A`（森林/平原白天，中概率）、`C`（雪原白天，中概率）、`D`（沙漠白天，低概率）、`N`（全部生态夜晚，`n_yoru_no_mori` 权重 80% / `n_ijigen_kuukan` 权重 20%）。
   - 加入较长安静留白 + 偶发渐入（`3.2 s`）+ 播完回静，以及切场景（`1.8 s`）/切昼夜或跨曲池生态（`2.6 s`，含边界 2s 防抖）/主基地失守（`2.2 s`）平滑渐弱机制；集中配置单曲 `gain_db`（压低 `a_rainwalk`、`a_soft_day_2`、`a_wish`、`c_pale_warmth`、`d_an_oasis_settlement` 等响度偏高曲目）统一整体响度。
2. **二次元风格音效重构与伴奏音量匹配（[assets/audio/](file:///e:/city-wall/assets/audio/CREDITS.md)、[audio_wav_loader.gd](file:///e:/city-wall/scenes/audio/audio_wav_loader.gd)、[interface_audio.gd](file:///e:/city-wall/scenes/audio/interface_audio.gd)、[world_audio.gd](file:///e:/city-wall/scenes/audio/world_audio.gd)）**：
   - 用木琴/钢片琴/风铃/有机击打/晶能弹射谐波自制 5 个 `.wav` 替换原电子 8-bit 音效并删除废弃 `.ogg`；增加 `AudioWavLoader` RIFF/WAVE 安全加载兜底（未重导也能直接播放），将 `InterfaceAudio` 调至 `-6.0 dB`、`WorldAudio` 调至 `-4.0～-6.5 dB` 并加入轻微随机音高起伏以与伴奏听感对齐。见 D-60 与 [A-AUDIO-02](ACCEPTANCE.md#a-audio-02动态生态昼夜伴奏与二次元音效)。

## T-UI-PIXEL-01：全局像素界面重绘

**待用户验收**。主菜单、存档与输入框、暂停与失败界面、基地三页、快捷栏、地图、时钟、悬停提示、世界状态栏和警报共用《城墙》像素主题。原尺寸像素图集提供切角边框和图标。游戏场景中的血条与弹药条改用共用状态条画法。见 D-59 与 [A-UI-PIXEL-01](ACCEPTANCE.md#a-ui-pixel-01全局像素界面)。

## T-AUDIO-01：首批界面与世界操作音效

**待用户验收**。接入界面点击、放置、拾取、镐击与机枪开火五种 CC0 音效，来源见 [音效来源](../assets/audio/CREDITS.md)。界面按钮与手动点击的快捷栏共用 `InterfaceAudio`，暂停菜单可继续播放点击。世界短音走 `WorldAudio` 的位置声池，响度随玩家距离衰减。放置、挖掘、拾取和开火使用实际结算事件。见 D-58 与 [A-AUDIO-01](ACCEPTANCE.md#a-audio-01首批界面与世界操作音效)。

## T-UI-FONT-01：全游戏界面改用文泉驿点阵宋体

**待用户验收**。用文泉驿原始 12 px 点阵字形生成 BMFont，在 `project.godot` 配置为全局默认字体。主菜单、游戏 HUD、工坊、地图与脚本自绘文字使用同一资源，各场景保留字号。BMP 字库之外的存档名称字符走系统字体补字。见 D-57 与 [A-UI-FONT-01](ACCEPTANCE.md#a-ui-font-01全游戏界面字体)。

## T-LIGHT-03：稀疏云影、轻雾与双侧景深

2026-12-11，**待用户验收**。按用户实机反馈，云影覆盖由 `0.20` 降为 `0.05`，阴影强度由 `0.22` 加深为 `0.33`，云场周期由 `2048` 扩到 `6144` 逻辑像素，并减少高频云纹。薄雾延伸至中景。根据参考截图和上一版离散采样出现像素格的反馈，远近软化改为在屏幕副本的高斯模糊层之间连续混合，焦带仍取角色所在横带。参数见 `ChunkWorld → Atmosphere`，薄雾与软化随 F4 景深开关关闭。见 D-53～D-55 与 [A-LIGHT-03](ACCEPTANCE.md#a-light-03稀疏云影轻雾与双侧景深)。

修复用户实机反馈的 `world_atmosphere.gdshader:23` 编译错误。逻辑像素跨度的 uniform 默认使用字面量，正式采样跨度仍由当前视口尺寸决定。

用户要求减轻高斯软焦，将 `Depth Blur Strength` 从 `0.78` 降至 `0.26`。见 D-56。

## T-LIGHT-02：移动云影、昼夜调色与晨昏光束

2026-12-11，**待用户验收**。用户选定三项，并要求各自保留开关。新的 `WorldAtmosphere` 层在世界之后、HUD 之前合成一次。云影根据反投影后的地面坐标和循环风向相位采样，昼夜调色复用时钟，光束从清晨的右上和傍晚的左上淡入淡出。三项在 `ChunkWorld → Atmosphere` 独立控制。见 D-51 与 [A-LIGHT-02](ACCEPTANCE.md#a-light-02移动云影昼夜调色与晨昏光束)。

## T-ENEMY-02：主基地自然恢复耐久

2026-12-11，**待用户验收**。世界模拟开启时，主基地按真实秒数恢复 `1` 点耐久，续用上限和归零结算。回复走现有 `combat.save`。初始解释为主基地信标，分基地继续采用各自的耐久机制。见 D-52 与 [A-ENEMY-02](ACCEPTANCE.md#a-enemy-02主基地自然恢复耐久)。

## T-LIGHT-01：夜间灯影与局部泛光

2026-12-11，**待用户验收**。沿用现有昼夜、分档漫反射和 `PointLight2D` 光源池。参考 [SDV-Radiance 的灯光着色器](https://github.com/PHUICMT/SDV-Radiance/blob/main/shaders/lighting.fx) 与 [泛光着色器](https://github.com/PHUICMT/SDV-Radiance/blob/main/shaders/bloom.fx)。

1. `chunk_world.gd` 从投影灯范围涉及的活跃区块收集石墙、树根、岩石底座。 `day_night_system.gd` 将遮光轮廓投影到当前相机画面，交给 Godot 的逐灯阴影，默认最多 4 盏投影灯。
2. 灯芯的亮度过阈值后，使用预生成的 Gaussian 衰减纹理局部叠加泛光。主基地和哨塔分别用信标光口与灯罩定位，其他灯沿用现有光源高度作为立绘偏移。
3. 在 `ChunkWorld → Time` 调整投影灯数、泛光强度、阈值和半径比例。见 D-50 与 [A-LIGHT-01](ACCEPTANCE.md#a-light-01夜间灯影与局部泛光)。

## T-BIOME-03：降低沙漠与雪地出现频率，并新增雪地下雪粒子特效

2026-12-11，**待用户验收**。完成以下两项：
1. **降低沙漠与雪地出现频率（[chunk_generator.gd](file:///e:/city-wall/scenes/chunk_world/chunk_generator.gd)、[chunk_world.gd](file:///e:/city-wall/scenes/chunk_world/chunk_world.gd)）**：
   - 将四生态出现权重调整为 `forest_biome_weight = 0.40`、`plains_biome_weight = 0.36`、`snow_biome_weight = 0.12`、`desert_biome_weight = 0.12`（雪地与沙漠由各 `22%` 降至 `12%`），并在 `ChunkWorld → Biomes` 公开可调导出属性；
   - 调整出生圈两圈分配：`4` 个正交近邻使用温带组合 `[森林, 平原, 平原, 森林]`，`4` 个对角近邻（约 4 区块外）按种子洗牌必含 `[雪地, 沙漠, 森林, 平原]`，降低占比同时保证每张地图仍可找到全部生态与矿产。
2. **雪地像素风飘雪粒子特效（[snow_weather.gd](file:///e:/city-wall/scenes/chunk_world/snow_weather.gd)、[chunk_world.tscn](file:///e:/city-wall/scenes/chunk_world/chunk_world.tscn)、[chunk_world.gd](file:///e:/city-wall/scenes/chunk_world/chunk_world.gd)）**：
   - 新建 `SnowWeather`（`z_index = 2`，位于玩家/建筑之上、调试格与 HUD 之下），维护默认 `120` 枚三层景深像素雪粒在视野世界空间环绕斜飘与正弦摆动，同步响应 `_shift_origin()` 与传送重置；根据玩家脚下雪地生态权重平滑淡入淡出，离开雪地后自动隐藏并零绘制消耗。见 D-49。

## T-MINING-01：跑动中禁止挖掘、收窄挥镐角度与略放大镐子

2026-12-11，**待用户验收**。完成以下三项调整：
1. **跑动中不得挖掘（[player_controller.gd](file:///e:/city-wall/scenes/player/player_controller.gd)、[mining_system.gd](file:///e:/city-wall/scenes/chunk_world/mining_system.gd)）**：
   - `PlayerController` 新增 `is_moving()`（`_moving or not velocity.is_zero_approx()`）与 `cancel_use()`；
   - `MiningSystem` 新增 `_is_player_running()` 并在 `_try_start_swing()`、`_on_use_impact()` 及 `advance()` 中拦截并即时打断跑动中的挥镐与伤害结算（持镐跑动时光标框同步暗化提示，停下若仍按住左键可自动起手继续；放置建筑/地板与按 `Q` 丢物不受影响）。
2. **减少镐子挥动角度（[player_controller.gd](file:///e:/city-wall/scenes/player/player_controller.gd#L24)）**：
   - `USE_ANGLES` 从 `[-8.0, 55.0, -65.0, -8.0]`（120° 大摆幅）收敛为 `[-6.0, 28.0, -34.0, -6.0]`（62° 紧凑挥砍弧度）。
3. **略放大手持镐子（[player_controller.gd](file:///e:/city-wall/scenes/player/player_controller.gd#L34)）**：
   - `held_tool_size` 从 `20.0` 上调至 `24.0` px（默认物品仍为 `15.0` px）。见 D-48。

## T-BIOME-02：沙漠同向无缝地表、铜矿碰撞箱、石头根部影子与移动卡顿优化

2026-12-11，**待用户验收**。根据用户反馈完成四项问题定位与修复：
1. **沙漠砂岩展示不足与条纹方向翻转修复（`ground_sand.png`、`ground_sandstone.png`、[chunk_ground.gdshader](file:///e:/city-wall/scenes/chunk_world/chunk_ground.gdshader)）**：
   - 从原版沙漠素材通过最小误差动态规划切缝还原四边无缝、同向浮沙 [ground_sand.png](file:///e:/city-wall/assets/world/biomes/desert/ground_sand.png) 与有机碎裂砂岩 [ground_sandstone.png](file:///e:/city-wall/assets/world/biomes/desert/ground_sandstone.png)（`152×76`）；
   - 将 `chunk_ground.gdshader` 中的 `desert_a`/`desert_b` 改为 `repeat_enable` + 非镜像 `fract()` 循环 UV 保证风蚀沙纹方向全图一致，并将沙漠混合阈值定为 `edge_desert = smoothstep(0.45, 0.56, ...)`（对应 `terrain_mask` 20% 分位，精确呈现约 `20%` 裂纹砂岩 + `80%` 浮沙）。
2. **铜矿脉物理碰撞箱与避障（[build_system.gd](file:///e:/city-wall/scenes/chunk_world/build_system.gd)）**：
   - 为 `COPPER_ORE` 实例创建 `1×1` `StaticBody2D` + `RectangleShape2D`（`collision_layer = 1`，保留 `sprite.z_index = -1` 防覆盖开采器时 Z 冲突），蓝水晶保持无碰撞；同步纳入 `is_cell_blocked()` 与 `is_cell_blocked_cached()`，防止传送/复活落入铜矿且让地面蓝线自动绕行铜矿，不影响在铜矿上放置初级开采器。
3. **石头斜影与接触阴影浮空修复（[world_visuals.gd](file:///e:/city-wall/scenes/chunk_world/world_visuals.gd)）**：
   - 针对底边呈孤/菱形的天然岩石立绘（`SMALL_ROCK` / `LARGE_ROCK`），在 `update_prop_shadow_transform()` 将斜影根点抬入岩石底座 `height * 0.24 * scale.y`，在 `draw_contacts()` 将接触阴影圆心抬入 `height * 0.16 * scale.y`，使影子紧密衔接于石块底部边缘而不漂浮。
4. **移动期间歇卡顿优化（[world_map_system.gd](file:///e:/city-wall/scenes/chunk_world/world_map_system.gd)、[chunk_world.gd](file:///e:/city-wall/scenes/chunk_world/chunk_world.gd)、[chunk_save.gd](file:///e:/city-wall/scenes/chunk_world/chunk_save.gd)、[world_visuals.gd](file:///e:/city-wall/scenes/chunk_world/world_visuals.gd)）**：
   - `WorldMapSystem.reveal_cell_rect()` 改为仅对本帧新点亮格做增量像素烘焙（已有缩略图区块不再全块重算 256 格）；移除 `_add_view()` 冗余 `mark_chunk_dirty()`；
   - `ChunkWorld` 新增 `MAP_SAVE_DEBOUNCE = 6.0` 降低 `map.save` 频繁写盘与 SHA-256 刷盘卡顿，新增 `eager_save_untouched_chunks = false`（配合 `ChunkSave.commit_build_transaction()` 首次建造自动补写初始基线，纯天然未修改区块不再阻塞移动流送同步写盘，一切破坏/建造仍立即走原子事务写盘），并将默认 `view_chunks_per_frame` 调为 `1`、`rebase_distance_chunks` 调为 `16`；
   - `ChunkWorld._apply_day_night_lighting()` 阴影遍历收窄至 `solid_props`（跳过草丛），`WorldVisuals.apply_time_lighting()` 增加变化阈值缓存跳过静止/微变帧全材质冗余 uniform 上传。见 D-47。

## T-BIOME-01：四生态（森林 / 平原 / 雪地 / 沙漠）主世界正式接入

2026-12-11，**待用户验收**。将已在 `T-BIOME-PREVIEW-01` 完成美术素材与样板验证的四套生态（森林、平原、雪地、沙漠）正式接入无限区块主世界：
1. **无状态确定性四生态与平滑区边界（[chunk_generator.gd](file:///e:/city-wall/scenes/chunk_world/chunk_generator.gd)）**：
   - 新增 `BiomeId`（`FOREST=0 / PLAINS=1 / SNOW=2 / DESERT=3`）、平滑域扭曲 + Jittered Voronoi 生态算法（默认 `biome_cell_side = 46` 格，平均约 `8.3` 区块/片，`biome_blend_cells = 5.5` 格过渡）；固定 `(0,0)` 出生格区为森林（完整保留 `SPAWN_BLUE_CRYSTAL` 与 `SPAWN_COPPER_CELLS` 保底），四个正交近邻种子洗牌分配 `平原/雪地/沙漠/平原` 保证任何种子出生 `2～3` 区块内可达全部 4 种生态；新增 `18×18` 含 1 格边界余量的 `build_biome_mask()`，且保持二进制区块存档格式与旧档零破坏兼容。
   - 按生态差分化生成规则：**森林**大量树 (`0.68`)/中等石头 (`0.36`)/极少野生铜矿 (`0.03`) 与蓝水晶 (`0.04`)；**平原**少量橡木/白桦 (`0.14`)/少量石块 (`0.16`)/极少双矿 (`0.04`/`0.06`)；**雪地**中少量覆雪云杉/寒松 (`0.30`)/雪岩 (`0.28`)/零铜矿/蓝水晶主产区 (`0.58`)；**沙漠**严格零树木零仙人掌 (`0.0`)/砂岩露头 (`0.32`)/枯枝灌/旱草/漂木/铜矿主产区 (`0.34`)/零蓝水晶。
2. **四生态无缝地表混合与自然立绘切换（[chunk_ground.gdshader](file:///e:/city-wall/scenes/chunk_world/chunk_ground.gdshader)、[world_visuals.gd](file:///e:/city-wall/scenes/chunk_world/world_visuals.gd)）**：
   - `chunk_ground.gdshader` 扩充至 `13` 张采样（安全低于 16 上限），读取 `18×18` `biome_mask` 与 `terrain_mask` 叠加防跨生态串色边界 `2×2` 像素抖动，并保留木/石地板、`NORMAL_MAP` 与 2D 分档光照 `light()`。
   - `WorldVisuals` 经 `ItemDefinition.load_texture_from_res()` 安全加载全部 `18` 张新自然立绘（支持未生成 `.import` 直接运行），按 `(biome_id, kind, variant)` 选图与缩放对齐，并更新 `tree_art_extent()` 树冠预载边界。
3. **主世界、大小地图与挖掘联动（[chunk_world.gd](file:///e:/city-wall/scenes/chunk_world/chunk_world.gd)、[world_map_system.gd](file:///e:/city-wall/scenes/chunk_world/world_map_system.gd)、[mining_system.gd](file:///e:/city-wall/scenes/chunk_world/mining_system.gd)）**：
   - `ChunkWorld` 新增 `@export_group("Biomes")` 参数组、绑定地表贴图与每区块 `biome_mask`、白天按脚下生态权重柔调远景雾色、顶部 HUD/F3 显示当前生态与分生态悬停名称；`WorldMapSystem` 烘焙小地图与大地图（`M`）呈现四生态特征地貌颜色与悬停信息；`MiningSystem` 按生态匹配岩石/树木/灌草碎屑色调。见 D-46。

## T-GATE-UI-01：安全城门建筑与基地工坊分类排序 UI

2026-12-11，**待用户验收**。完成以下两项：
1. **新增「安全城门」(`safe_gate`, `StructureCatalog.Id.SAFE_GATE = 15`)**：
   - 采用用户图一贴图无损提取 `32×50` RGBA 建筑立绘（保留青蓝力场半透明通道）与 `16×16` 物品图标，接入 [safe_gate.tres](file:///e:/city-wall/assets/items/safe_gate.tres)、[item_registry.gd](file:///e:/city-wall/scenes/items/item_registry.gd) 与 [base_craft_panel.gd](file:///e:/city-wall/scenes/chunk_world/base_craft_panel.gd)（配方：`12` 石头 + `3` 木头）。
   - **放置与通行/防御逻辑**：`BuildSystem` 取消其物理碰撞体并开放与角色同格放置，新增 `_has_opposing_walls_for_gate()` 限定仅左右或上下均为石墙时可放置于两者之间；经 `StructureCatalog.is_wall_like()` 复用 `stone_wall_health (80)`、砖厂绿粒保护与自动回血、右键切换保护、暗影阻挡强攻及哨塔告警/大地图 `!` 标注。
2. **改善制作 UI（[base_craft_panel.tscn](file:///e:/city-wall/scenes/chunk_world/base_craft_panel.tscn)、[base_craft_panel.gd](file:///e:/city-wall/scenes/chunk_world/base_craft_panel.gd)）**：
   - 「工坊合成」首页重构为 5 个分类模块卡片（`基础建设 / 电力能源 / 采矿物流 / 工业农业 / 防御领地`），点击进入模块详情后展示双栏合成与顶部模块快切栏，并按 **「是否可制作（可制优先）→ 配方需要物品总数量升序 → 原料种类数 → 原始顺序」** 自动动态排序。见 D-45。

## T-BIOME-PREVIEW-01：多生态美术素材制作与独立展示样板（待确认参数后接入主世界）

2026-12-11，**待用户验收与参数定案**。完成以下四项（暂未改动 `chunk_world` 与主世界生成器）：
1. **低像素写实四生态扩展素材（`assets/world/biomes/`）**：按「较低像素、偏现实低饱和画风」生成并切出 `plains/`（草甸/土径、橡树/白桦、野草/矮灌/原石）、`snow/`（风雪/冻土、覆雪云杉/寒松、花岗岩/寒灌/冻草）与 `desert/`（沙地/裂纹砂岩、层状砂岩露头/大石/小石、枯枝灌/旱草/漂木；按用户要求**不含仙人掌**）共 `6` 组地表图块（`152×76`）与 `18` 个植被岩石贴图，编写 [SOURCE.md](../assets/world/biomes/SOURCE.md)。
2. **四生态风格合集图（`docs/previews/biomes_showcase.png`）**：离线按游戏同款 `0.6875` 地面纵深与投影比例合成森林/平原/雪地/沙漠四象限对比图，展示角色比例、树石疏密与裸露铜矿/蓝水晶分布。
3. **可运行生态展示场景（`scenes/biome_preview/biome_preview.tscn`）**：新建独立场景与 `biome_ground.gdshader`、`biome_layout.gd`、`biome_preview.gd`，支持 `1～5` 键或顶部按钮切换「全景四生态交界 / 平原 / 雪地 / 沙漠 / 森林」，含 `R` 换种、`F3` 格线、实时生态名与 `F4` 景深切换（自带未导入图片运行时回退加载）。
4. **生态面积（约 8～9 区块）与资源参数分析待确认**：向用户提交 4 生态生成面积与资源概率建议表，待确认具体数值后再推进后续主世界接入步。

## T-ART-03：城墙与安全城门统一透视比例

2026-12-11，**待用户验收**。城墙立绘后沿从 28 px 调到 30 px，前沿为 32 px。安全城门素材采用相同的 32×50 px 画布和 30:32 远近边比例，蓝色光体的外面使用连续半透明填色。

本轮无新增或变更的机制参数。见 [A-ART-03](ACCEPTANCE.md#a-art-03城墙与安全城门统一透视比例)。

## T-ART-02：石墙后沿微调与铜矿脉贴图

2026-12-11，**待用户验收**。在现有石墙贴图的顶部 8 行微调后顶面，后沿由 26 px 加宽至 28 px，前沿宽 32 px。用户提供的铜矿脉按透明主体裁切，使用 32×26 px 画布，贴地段宽约一格。

本轮无新增或变更的机制参数。详见 [素材来源](../assets/world/build/SOURCE.md) 与 [A-ART-02](ACCEPTANCE.md#a-art-02石墙后沿微调与铜矿脉贴图)。

## T-WORLD-06：哨塔放大与区块缓冲

2026-12-11，**待用户验收**。哨塔立绘和投影采用 `1.5` 倍试用值，立绘底边取占地南缘。石墙沿用 T-ART-01 的贴图，远端加宽的预览已撤回。

`ChunkWorld` 在玩家进入数据窗口外侧 `4` 层区块时重定中心，保留新旧窗口的交集。按原有预算优先补齐当前近场缺失的数据，额外保留 `1` 层已激活场景供折返复用。视口需要更大覆盖范围时可提前重定中心，传送和复活以落点所在块为中心。F3 展示数据窗口中心。见 D-45、[参数清单](PARAMETERS.md#无限区块参数)与 [A-WORLD-06](ACCEPTANCE.md#a-world-06哨塔放大与区块缓冲)。

## T-ART-01：哨塔与石墙贴图更换

2026-12-11，**待用户验收**。用用户提供的灯塔和四角石垛图更新哨塔与石墙立绘，同时更新物品图标。两个建筑沿用现有画布尺寸、根点和资源路径，已放置的建筑也会显示新贴图。立绘底边对齐地格南缘。

本轮无新增或变更的机制参数。手动步骤见 [A-ART-01](ACCEPTANCE.md#a-art-01哨塔与石墙贴图)。

## T-FACTORY-03：地面避障蓝线、无电暂停与闪电标志、警报红闪与取消大退保存

2026-12-11，**待用户验收**。完成以下五项：
1. **取消特斯拉对工厂/装置电弧（`power_system.gd`）**：`_rebuild_network()` 仅在发电机↔特斯拉骨干节点之间绘制亮蓝电弧与未通电暗青灰最小生成树连线，无线供电覆盖范围内的开采器、树场、工厂、机枪塔与哨塔不再拉出电弧线段；新增 `network_rebuilt` 信号以即时同步工厂通电视觉。
2. **工厂无电自动暂停与供电闪电标志（`factory_system.gd`）**：工厂失电或配额不足时同步进入暂停状态（本体压暗、停止消耗原料与补给、保留当前库存与计时并在接电后自动继续）；所有通电工厂上方绘制发光像素风闪电图标（手动右键暂停但仍有电时同时保留小闪电标记）。
3. **取消空中斜向蓝线、改为地面避障横平竖直蓝线（`factory_system.gd`、`build_system.gd`、`chunk_world.tscn`）**：移除 `FactoryLines` 上所有直连空中蓝线与脉冲，新增位于 `z_index = -1` 的地面图层 `FactoryGroundWires`；经 `BuildSystem.is_cell_blocked_cached()` 与优先保持直行的正交 BFS 为子弹工厂→机枪塔、砖厂→受保护连续墙段生成横平竖直绕开占地物体（基地、柱阵、树石、设备、墙等）的地面蓝色电线与沿线补给脉冲。
4. **二/三级警报屏幕四周红闪氛围（`alert_vignette.gd`、`chunk_world.gd`）**：新建 `HUD/AlertVignette` 边缘渐变遮罩，在二级警报（`3` 次）与三级警报（`5` 次，期间不被二级覆盖）触发时于屏幕四周呈现柔和/强对比红色氛围闪烁（新增 `alert_tier2_*` / `alert_tier3_*` 可调参数）。
5. **取消点击窗口关闭（大退）的自动保存（`chunk_world.gd`）**：调整 `_notification(NOTIFICATION_WM_CLOSE_REQUEST)` 仅恢复 `SceneTree` 并退出而不自动调用 `save_all_state()`；手动保存与正常退出保存继续通过暂停菜单「保存」「退出」完成。见 D-44。

## T-ENEMY-01：暗影敌人、哨塔警戒与防御战斗闭环

2026-12-11，**待用户验收**。完成以下五项：
1. **暗影美术与逻辑系统（`enemy_system.gd`）**：导入 `6` 帧 `36×48` 暗影像素图并接入 `2.5D` 直立着色器，实现第 `1～3` 晚安全期、第 `4` 晚起（`20:00～06:00`）于领地外随机点分波生成、按到各基地距离平方反比加权随机锁敌行军、幽灵态穿树石、吞噬地面掉落物（`clear_drops_near_ground()`）、停步摧毁沿途设施（不毁植物且不爆物资）、遇石墙强攻、碰触秒杀玩家与天亮飘散。
2. **哨塔 `watchtower` 与夜间照明/监控**：生成 `watchtower.png`（`32×74` 与 `16×16` 图标）与 `watchtower.tres`，接入 `StructureCatalog`（`Id.WATCHTOWER = 14`）、`ItemRegistry`、`BaseCraftPanel`（`12 木+8 石+4 铜`）、`PowerSystem`、`TerritorySystem`、`WorldMapSystem` 与 `NightLights`（通电后发出 `175px` 暖金光照并监控周边 `2×2` 区块）。
3. **三级防线告警与大地图受击城墙感叹号**：新建 `alert_banner.gd` 实现优先级告警横幅（一级：哨塔内设备受击或分领土破墙；二级：分基地受击/摧毁或哨塔内主领土破墙；三级：主基地受击）；`WorldMapUI` 仅在大地图上绘制通电哨塔 `2×2` 监控框及受击城墙闪烁 `!` 标注。
4. **分层耐久与机枪塔防线**：调整耐久体系（`主基地 300 > 分基地 160 > 石墙 80 > 哨塔/机枪塔 25 > 工厂/设施 8～18`），在 `MiningSystem` 新增 `apply_enemy_structure_damage()` 复用持久伤势与裂痕；在 `FactorySystem` 实现 `advance_turret_combat()`（射程 `10` 格、单发 `12` 伤、消耗弹药、金色弹道与紫烟消散），并用 `combat.save` 持久化主基地剩余血量与击杀计数。
5. **5 秒复活与游戏结束界面**：玩家被秒杀后非工具随身物品掉于死亡处（保留镐子防卡死），显示倒计时并于 `5.0s` 后在主基地复活（附 `2.0s` 保护）；主基地归零弹出 `game_over_menu.gd`（支持重载上次存档或返回主菜单，不覆写原档）。见 D-43。

## T-STABILITY-01：存档、远处设施、伤势与传送修复

**待用户验收**。保留退出清空地面掉落物的规则（D-41）。暂停退出和关窗都先检查保存结果，写入失败时可在暂停菜单重试。跨区块建造把占地、清草和放置扣料一起写盘，未提交的事务可以回滚。替换地板时按覆盖前的类型返还。

电力逻辑按绝对格运行，分帧恢复旧档后继续为远处生产设备供电。工厂、炮塔和树场视觉更新只访问当前实例。挖掘伤势留在逻辑层，离屏仍按原规则回血或接受砖厂修复。基地传送先验空格和相邻区块，失败时留在原处。建筑编号、物品和占地集中到 `structure_catalog.gd`，各可选子系统共用读档故障处理。

本轮无新增或变更的机制参数。手动步骤见 [A-STABILITY-01](ACCEPTANCE.md#a-stability-01存档远处设施伤势与传送)。未运行 Godot，解析、导入和运行错误待用户验收。

## T-MENU-01：开始界面、多存档管理、暂停菜单与退出自动保存

2026-12-11，**待用户验收**。完成以下四项：
1. **开始界面与默认入口**：新建 `scenes/main_menu/main_menu.tscn`、`main_menu.gd`、`menu_backdrop.gd`，提供「新世界」「加载存档」「退出」三个主选项，并将 `project.godot` 主场景切换至 `main_menu.tscn`（F5 直达）。
2. **新世界创建与多存档列表管理**：扩展 `chunk_save.gd` 在 `world.save` 中记录 `world_name` 与 `updated_unix`，新增 `list_worlds()`、`world_exists()`、`draw_unused_seed()` 与 `delete_world()`；「新世界」支持输入自定义存档名与正整数种子（查重防覆盖），「加载存档」按最近保存时间列出全部世界（显示名称、种子、天数/时刻、探索区块数、分基地数与上次游玩标识）并支持进入或二次确认删除。
3. **游戏中 `ESC` 暂停菜单**：新建 `pause_menu.gd` 并在 `chunk_world.tscn` 添加 `PauseLayer`（`PROCESS_MODE_ALWAYS`）/ `PauseOverlay`，按 `ESC`（关闭已打开面板后）暂停游戏并弹出「继续」「保存」「退出」。
4. **退出自动保存与玩家站位保存**：`player.save` 读写 `player_pos`（旧档兼容回退出生格 `(0,3)`）；`ChunkWorld` 集中提供 `save_all_state()`，并在暂停「保存」、暂停「退出返回开始界面」以及系统关闭窗口（`NOTIFICATION_WM_CLOSE_REQUEST`）时自动全量保存后退出。

## T-TIME-01：24 小时昼夜时间系统与 2.5D 动态光影

2026-12-11，**待用户验收**。完成以下四项：
1. **24h/24min 昼夜节律与存档**：新建 `day_night_system.gd` 按 24 现实分钟 = 24 游戏小时（1 现实秒 = 1 游戏分钟）推进世界天数与时刻，明确 `06:00～20:00` 为白天、其余为黑夜，经 `chunk_save.gd` 持久化至 `time.save`。
2. **分档像素 2D 光照与程序化法线**：新增 `forest_light.gdshaderinc` 像素阶梯漫反射 `light()`，去掉 `chunk_ground.gdshader` 与 `forest_sprite.gdshader` 的 `unshaded` 并接入程序化法线（`NORMAL_MAP`），新增 `WorldModulate`（`CanvasModulate`）统一承载全局昼夜色温（对远景雾色自动预补偿，并为电弧、蓝线、绿粒、物流线、血条和碎屑挂载 `LIGHT_MODE_UNSHADED` 保持夜间高亮）。
3. **16 盏动态 `PointLight2D` 夜间光源池**：`DayNightSystem` 管理按 2.5D 透视投影、像素高度与距镜头优先级复用的 `16` 盏 `PointLight2D`，入夜后主/分基地、蓝水晶、发电机、通电特斯拉、运行中子弹/砖厂与机枪塔同时照亮地面砖缝及周围树木/城墙/角色朝向光源的立体侧面（角色自身不加光圈）。
4. **时钟徽章与时间调试快捷键**：新建 `time_hud_badge.gd` 在右栏下方常驻显示太阳/弯月图标、时刻、天数与昼夜阶段；支持 `F7` 切换 `×1 / ×30 / ×120` 倍速、`F8` 单次推进 `+2h`，F3 同步输出日照方向与影斜/影长参数。见 D-40，验收见 [A-TIME-01](ACCEPTANCE.md#a-time-0124-小时昼夜时间与-25d-动态光影)。

## T-ECON-01：移除测试木头、保护主基地石砖、产量统计面板与仓库垃圾桶

2026-12-11，**待用户验收**。完成以下四项：
1. **移除一直生成的木头**：清理 `chunk_world.gd` 中 `(2,3)` 出生测试木头生成器、`DROP_TEST_CELL`、3 个 `Drop Test` 导出参数以及 HUD/F3 中的测试格残留。
2. **主基地下方地板不可挖掘**：`build_system.gd` 新增 `is_protected_floor(cell)` 保护 `BASE_FOOTPRINT`（`2×2`），禁止挖掘拆除或铺设覆盖；`mining_system.gd` 同步阻止镐子针对主基地石砖起手与受伤。
3. **基地产量统计面板与 `stats.save`**：`item_inventory.gd` 新增 `item_inserted` / `item_consumed` 信号，新建 `production_stats_system.gd` 按全周期入库总量 + 最近 `60s` 环形滑窗每分钟进入量/消耗量/净速率统计，经 `chunk_save.gd` 存入 `stats.save`；在 `base_craft_panel` 内新增「产量统计」页签（仅限在基地处右键打开查看，离开基地自动隐藏，且面板向右避让右侧常驻 HUD 零遮挡）。
4. **基地仓库拖拽垃圾桶**：新建 `inventory_slot_button.gd` 与 `trash_drop_zone.gd`，在「基地仓库」页右下角加入像素垃圾桶销毁区，支持从基地仓库或随身栏拖动整格物品丢入销毁（不计为消耗），并支持槽位拖拽整理与原单击存取。见 D-39，验收见 [A-ECON-01](ACCEPTANCE.md#a-econ-01移除木头测试保护主基地石砖产量统计与仓库垃圾桶)。

## T-MAP-01：小地图、探索迷雾大地图、基地柱内传送与按 Q 丢弃物品

2026-12-10，**待用户验收**。完成以下四项：
1. **相机视野外扩 `5` 格逐格探索与 `map.save`**：`world_map_system.gd` 采用每区块 `32` 字节 `16×16` 位图（`explored_masks`）与透明未探索像素逐格记录探索并持久化到 `map.save`，由 `ChunkWorld._update_map_exploration()` 按当前帧相机视口四角反投影格矩形外扩 `map_explore_margin_cells = 5` 格揭示（不再按大块预加载区块全亮）。
2. **右上角小地图、大地图与有意义像素停留悬停提示**：新增 `world_map_ui.gd` 并挂入 `chunk_world.tscn` 的 `MinimapPanel`（右上角跟随玩家、左下 `"M 地图"` 角标、传送区内亮青 `"可传送"` 徽章，将「新世界」按钮移至其正下方）与 `FullMapOverlay`（按 `M` 或点击小地图弹出，仅显示视野外扩探索过的网格、拖拽/缩放/定位玩家，并在鼠标停留在已探索矿脉、树石、基地、玩家设施与地板上有意义像素 `0.5 s` 后高亮对应格且弹出详细提示，空地与迷雾不触发）。
3. **基地间安全传送**：`territory_system.gd` 划定主基地八柱内圈 `MAIN_BASE_TELEPORT_RECT`（`Rect2i(-4,-3,8,6)`）与分基地外扩 `3` 格触发区；处于区内打开大地图点击他座基地即可同步预载 `3×3` 邻区并传送至安全空位，附青色双圈光环特效。
4. **按住 `Q` 连续丢弃物品**：`item_inventory.gd` 新增 `try_consume_at()`、`world_drops.gd` / `drop_system.gd` 新增 `spawn_player_drop()`（含 `player_pickup_delay = 1.0s` 防原地立即吸回，物流与基地正常收料）；单击 `Q` 立刻丢 1 个，按住 `0.28s` 后每 `0.09s` 连续逐个丢出。见 D-38，验收见 [A-MAP-01](ACCEPTANCE.md#a-map-01小地图大地图基地传送与按-q-丢弃物品)。

## T-FACTORY-02：蓝线修复、基地地板、工厂/城墙右键特效、0.5s 悬停详情与切槽提示

2026-12-10，**待用户验收**。完成以下六项：
1. **子弹工厂蓝线渲染修复**：`factory_system.gd` 改为 6 段透视插值绘制蓝线与脉冲，且只要存在工业或石墙可视化实体即每帧重绘 `FactoryLines`，消除相机移动时的连线偏移与跨行斜率失真。
2. **主基地下方 `2×2` 石砖 + 分基地需铺 `1` 格地板**：`build_system.gd` 在 `bind_chunk_ground()` 中为主基地 `BASE_FOOTPRINT`（2×2）铺满石制地板；开放领地外铺设木/石地板，`can_place_item_at()` 校验分基地脚下必须已铺设 `1` 格地板。
3. **工厂右键暂停与特效**：8 格内右键子弹工厂/砖厂切换停产（停止耗料生产/补给/修墙，本体略暗 + 顶部红框双竖杠呼吸微粒，暂停蓝线呈灰暗蓝），存盘至 `factories.save`。
4. **城墙受保护绿色粒子与右键取消保护**：受通电运行中砖厂 `32×32` 覆盖的石墙默认飘升 3 颗循环上升翠绿发光粒子；8 格内右键石墙切换保护状态，未保护石墙不飘绿粒且砖厂跳过不修，记录随 `factories.save` 持久化。
5. **鼠标停留 0.5 秒详情浮窗**：新增 `hover_tooltip.gd` 与 `DropSystem.find_drop_near_ground()`，鼠标停留任意掉落物、主/分基地、玩家建筑、植被岩石、矿脉或地板 `0.5s` 自动弹出实时详情面板。
6. **切换物品栏显示物品名称**：`hotbar.tscn`/`.gd` 新增 `ItemNameLabel` 在快捷栏上方居中短暂显示（`1.8s` 后淡出）当前手持物名称。见 D-37，验收见 [A-FACTORY-02](ACCEPTANCE.md#a-factory-02蓝线修复地板与右键交互体验)。

## T-FACTORY-01：树场渲染与 3 分钟调速 + 步 2 工业设施与防御机枪塔

2026-12-10，**待用户验收**（分步推进之「步 2」）。完成以下三项：
1. **树场修复与调速**：修复 `build_system.gd` 中 `TREE_FARM.stage_sprite` 未挂 `SPRITE_SHADER` 且 `centered = true` 导致随人物移动漂移的 Bug；将 `tree_farm_grow_seconds` 默认值由 `60.0` 调慢至 `180.0`（3 分钟）。
2. **工业设施（子弹工厂 & 砖厂）**：新增 `bullet_factory`（20 石+15 铜，`2×2` 占地）与 `brick_factory`（25 石+10 铜，`2×2` 占地），强制位于主/分基地 `2×2` 区块工厂区（`32×32` 格）且外圈 `4×4` 格铺满地板并通电（各占 1 名额）。前者每 `2.0s` 耗基地仓库 `1` 铜产 `5` 发子弹并沿常驻蓝线每 `0.4s` 向 `32×32` 格内机枪塔轮询装填；后者每 `2.5s` 耗基地仓库 `1` 石产 `1` 砖并每 `0.8s` 为 `32×32` 格内受损石墙回复 `10` 血（修墙期间点亮蓝线，同时强化 `MiningDamageState.apply_heal()` 自动消除裂痕）。
3. **机枪塔防线**：新增 `machine_gun`（10 石+12 铜，`1×1` 占地，弹容量 `10` 发，领地内免地板可建且须通电），配备 *Rusted Warfare* 风格独立可旋转双联炮头 `TurretHeadView` 与紧凑弹药指示条，并随 `factories.save` 持久化。见 D-36，验收见 [A-FACTORY-01](ACCEPTANCE.md#a-factory-01树场修复与步-2-工业防御系统)。

## T-TERRITORY-01：树种树场、分基地多中心领地与步 1 微调（步 2 工厂预备）

2026-12-10，**待用户验收**（分步推进之「步 1」）。完成红线去箭头、开采器 `2/3 石 + 1/3 铜`、砍树 `30%` 掉树种与 `600s` 成树、`2×2` 通电自动树场、无柱子分基地（40 木+40 铜，共享仓库 +5 格与物流多终点）以及 `3×3` 区块领地建设约束；同步铺通 `2×2` 多格 `part_index` 存盘与 `2×2` 区块工厂区校验接口供步 2（子弹工厂、砖厂、机枪塔）直接复用。见 D-35，验收见 [A-TERRITORY-01](ACCEPTANCE.md#a-territory-01树种树场分基地领地与开采概率步-1)。

## T-LOGISTICS-01：微调、基地 30 格仓库与物品运输物流网络

2026-12-10，**待用户验收**。根据用户对资源频率/尺寸微调及物流系统的完整设计完成：
1. **4 项微调**：`chunk_generator.gd` 铜簇概率 `0.32 → 0.16`、蓝水晶概率 `0.25 → 0.38`；`spawn_base.gd` 信标倍率 `2.0 → 1.65`、柱子倍率 `1.875 → 1.5`；`player_controller.gd` 新增 `held_tool_size = 20.0` 仅放大手持镐子。
2. **基地 30 格自动仓库与共享合成**：`chunk_world.gd` 持有 30 格 `_base_inventory` 持久化到 `player.save`（`base_slots`），自动吸收基地核心外扩 3 格内掉落物；`base_craft_panel.tscn`/`.gd` 新增「基地仓库 (0/30)」页签支持点击存取与「一键存料」，工坊合成通过 `ItemInventory.try_craft_combined()` 优先扣除基地仓库、不足再扣玩家背包。
3. **运输装置与物流中继站**：新增 `item_transporter`（2 木+2 铜，2 连/10 容）与 `logistics_relay`（5 木+5 铜，4 连/20 容）贴图、物品资源及工坊配方；`logistics_system.gd` 实现横平竖直 ≤ 5 格顺时针（左→上→右→下）自动匹配、压线重配、基地跳数 BFS、中继站加粗输出端与方向箭头、含在途件数上限控制、沿黑线掉落物移动渲染、近基地 3 格直接投出以及 `logistics.save` 独立持久化。见 D-34，验收见 [A-LOGISTICS-01](ACCEPTANCE.md#a-logistics-01微调基地-30-格仓库与物品运输物流)。

## T-POWER-01：铜矿脉、蓝水晶与特斯拉无线电力网络

2026-12-10，**待用户验收**。根据用户对矿脉采集与电力网络的设计完成：
1. **铜矿脉与蓝水晶**：`chunk_generator.gd` 新增 `deposit_at()` 无状态生成铜矿簇（3～5 格）与稀有蓝水晶（1 格），并在出生点附近保底放置蓝水晶 `(-3,3)` 与铜矿簇 `(4,2),(4,3),(4,4),(3,4)`。铜矿脉无穷无尽，镐子手挖每 4 下（20 进度）掉落 1 铜矿；蓝水晶不可破坏。
2. **电力装置与工坊升级**：新增 `copper`、`generator`（5 铜+10 石+5 木→1）、`tesla_coil`（2 铜+4 石→1）图标、世界立绘与资源；`basic_extractor` 设为可放于铜矿脉的 `STRUCTURE`；`base_craft_panel.tscn` 左栏改用 `ScrollContainer` 展示全部 6 项配方。
3. **电网图与电流特效**：`power_system.gd` 以 8 格欧氏距离建立 `发电机 ↔ 特斯拉 ↔ 特斯拉 ↔ 开采器` 连通图，特斯拉不占名额，每台发电机供电 5 台耗电装置（多发电机联网容量叠加，超限装置无电流且不工作）；在 `PowerArcs` 图层绘制随视角透视的动态锯齿电弧；通电开采器每 6 秒向旁格弹出 1 铜矿。见 D-32，验收见 [A-POWER-01](ACCEPTANCE.md#a-power-01铜矿脉蓝水晶与电力网络)。

## T-BUILD-01：物品栏存档、石墙与地板建造及建筑地板限制

2026-12-10，**已通过**（用户反馈「功能可以」）。修复物品栏不存盘问题，并接入石墙与地板的可放置、可拆除、材质替换与持久化：
1. **物品栏持久化**：`chunk_save.gd` 按种子读写 `user://city_wall_worlds/seed_<种子>/player.save`（保存槽位、数量与选中格）；`item_inventory.gd` 提供序列化与校验恢复；`item_registry.gd` 按 `item_id` 集中解析资源。
2. **地板与石墙建造**：`assets/world/build/` 绘制 `floor_wood.png`（32×32）、`floor_stone.png`（32×32）与 `stone_wall.png`（32×50 约一人高）；`chunk_ground.gdshader` 通过 16×16 `floor_mask` 在地表直接渲染已铺地板；`build_system.gd` 与 `mining_system.gd` 接入左键放置（自动清草、覆盖旧地板返还、墙体碰撞防压脚底）及镐子左键先墙后地板拆除，数据编码存入 `chunk.cell_payloads`。
3. **建筑地板校验接口**：`item_definition.gd` 新增 `place_category` 与 `requires_floor`，`build_system.gd` / `chunk_world.gd` 提供 `can_place_building(footprint, requires_floor)`，为后续工厂/仓库等建筑强制要求铺设地板（石墙、管道、矿脉开采器保持无地板限制）。验收见 [A-BUILD-01](ACCEPTANCE.md#a-build-01物品栏存档与石墙地板建造)。

## T-REFACTOR-01：掉落物重构、基地柱距调整与区块世界模块化

2026-12-10，**待用户验收**。根据用户对掉落物、基地柱阵及代码“史山”重构的指令完成：
1. **MC 风格掉落物系统**：`world_drops.gd` 与 `drop_system.gd` 将掉落改为独立实体，每次生成随机弹出到周围落点并轻微漂浮，已有掉落保持原地不回弹；当局部 1.5 格邻域内掉落实体超过 5 个时，同类多余实体平滑滑行合并为主堆，支持 `0.14s` 后半径 `24 px` 自动拾取。`item_inventory.gd` 新增 `try_consume()`。
2. **基地柱阵与稳定性修复**：`chunk_generator.gd` 将左右两对柱子各向外拉开 1 格且纵向错开（`(-4,-2), (-4,1), (3,-2), (3,1)`），同步扩大 `SPAWN_CLEAR` 与增加 `BASE_CHUNKS` 4 区块流送边界校验；`spawn_base.gd` 静态缓存 `AtlasTexture` 消除卸载重进材质泄漏；`chunk_world.tscn` 将信标光柱移入 `YSorted/BeamAnchor` 正确参与 2.5D 遮挡。
3. **模块化拆分与参数对齐**：确认树木缩放以游戏中实际 `1.5` 倍为准（见 D-28）。`chunk_world.gd` 解除对 `forest_preview.gd` 的继承，拆出 `world_projection.gd`、`world_visuals.gd`、`drop_system.gd`、`mining_system.gd`；同时修复掉帧漏判命中、`natural_hit_effect.gd` 越界风险、`base_craft_panel.gd` 配方数据化，并优化 O(1) 区块卸载、预计算接触阴影圆与事件驱动视窗更新。
4. **解析修复与手动新生成世界**：2026-12-10 复修用户反馈的 `base_craft_panel.gd` 缺少 `ItemDefinition` 声明错误，并统一移除新增脚本的 `class_name` 改为显式 `preload`；在区块世界 HUD 右上角新增「新世界」按钮与确认弹窗（`scenes/chunk_world/chunk_world.tscn` / `scenes/chunk_world/chunk_save.gd`），支持在游戏内一键生成新种子世界并更新默认世界指针（保留旧种子存档目录）。见 D-29，验收见 [A-REFACTOR-01](ACCEPTANCE.md#a-refactor-01mc-风格掉落基地柱距与模块化重构)。
5. **掉落合并 Bug 修复与工坊界面升级**：2026-12-10 修复 `WorldDrops._schedule_merges_near()` 先写 `merge_target_id` 导致从 `(0,0)` 左上方飞入的 Bug；将 `base_craft_panel.tscn`/`.gd` 升级为深青金铜双栏工坊面板，新增 `stone_wall`（4 石头→1）、`wood_floor`（1 木头→1）、`stone_floor`（1 石头→1）物品资源与 24×24 像素图标。见 D-30，验收见 [A-REFACTOR-01](ACCEPTANCE.md#a-refactor-01mc-风格掉落基地柱距与模块化重构)。

柱子立绘复调：核对重构后由 `spawn_base.gd` 创建并设置倍率，按用户要求将现有尺寸乘 1.5（`1.25 → 1.875`）。碰撞仍以逻辑格计算，**待用户验收**。

## T-ITEM-05：原点基地与合成

2026-12-10，**待用户验收**。世界生成用绝对坐标 `(0,0)` 放置信标，核心占 2×2 格。玩家在南侧格 `(0,3)` 出生。用右键点信标或核心格打开合成，5 石头和 5 木头可合成 1 个初级开采器。配方扣料和成品入栏一次提交。

用户反馈 `position_in_view()` 的投影参数类型错误。基地投影接口已改收坐标和纵向比例。信标本体放大，八根白柱各占 1 格并带独立碰撞，南侧留入口。光柱改为每帧从信标顶端绘制到视口上沿，本体离屏即隐藏。见 D-26。

同轮将树根在画面中下移四分之一格，碰撞仍覆盖原占地。命中碎屑加密，挖掘部位加深，掉落物从生成格中心弹散并留在同一拾取格。玩法定案见 D-25，验收见 [A-ITEM-05](ACCEPTANCE.md#a-item-05原点基地与开采器合成)。

## T-ITEM-04：受击变暗、碎屑与石头

2026-12-10，**待用户验收**。受击部位随伤势变暗，命中时飞出碎屑。石头按种子在每个 4×4 格组中取样，整块留在归属区块。旧区块首次读入时在空格补石，避开原有植被、建设记录和基地保护区。小石 1 格、15 血、掉 3 石头，大石 2×2 格、40 血、掉 10 石头。两种均有碰撞，石头不回血。石头的破坏记录沿用区块持久保存。见 D-24。

## T-ITEM-03：手持物与格子破坏

2026-12-10，**待用户验收**。区块场景开局向首格发放一把镐子。选槽或拾取改变当前物品时同步手持图标，走路和转向时握点跟随对应动画。正背面使用动画每轮 0.5 秒，在第三帧发出一次命中信号。鼠标格框贴合透视，距玩家脚底 8 格内可操作，超出后变暗。手长由 10 改为 8，见 D-33。

左键按住连续挥动，单击可清草。镐子每轮伤害 5。草丛、小树、大树分别为 5／20／50 血量，破坏分别掉落 0／5／15 木头。树木自末次受击 3 秒后每秒恢复 1 点。根格记录写盘成功后移除物件和碰撞，跨区块大树共用左上根格的记录。见 D-22、[参数](PARAMETERS.md#手持物格子交互与破坏参数)、[A-ITEM-03](ACCEPTANCE.md#a-item-03手持物格框与挖掘)。

用户在 Output 截图中报告 `CanvasItem.material` 命名遮蔽警告。已修正森林样板与区块世界脚本中的 11 处声明，**待用户复验**。

用户报告 `CRACK_STROKES` 初始化解析错误，曾将裂纹坐标改用数组字面量。随后用户要求用根部血条替代裂纹与碎屑，并重绘镐子。受伤时显示 24×4 px 根部血条，回满或打掉时消失。镐子图标已替换为双尖镐头，握点调到木柄中线。见 D-23，**待用户验收**。

## T-ITEM-02：掉落物与拾取测试

2026-12-10，**待用户验收**。用户要求物品有地面掉落与物品栏两个状态，默认每堆 99 件。出生点右侧两格每秒生成 1 件木头，T-ITEM-05 后该格为 `(2,3)`。玩家脚底进入同一格时自动拾取，先补同种旧堆，再占空格，余量留地。掉落数量和物品栏内容按本次运行计。

同轮将所有树立绘与投影的基础尺寸乘 4，原树根、1×1／2×2 占格和碰撞按旧存档保留。按树高和影子范围扩大近场预载。见 D-19、D-20、[参数](PARAMETERS.md#四倍树木与掉落物测试参数)和 [A-ITEM-02](ACCEPTANCE.md#a-item-02掉落物拾取与堆叠)。

2026-12-10，D-21 补充。每个地面格最多显示 5 个掉落图标，实际数量继续累积。物品栏默认选中第一格，支持数字键、滚轮和左键选槽。补充复验见 [掉落显示与选槽](ACCEPTANCE.md#掉落显示与选槽复验)。

## T-WORLD-05：有高度物件的缩放与丛林植被更新

2026-12-10，**待用户验收**。用户明确整张立绘的根部等比规则适用于所有地图中有高度的物件。将草树的立绘创建统一到 `_upright_sprite()`，角色继续使用同一 shader 并对齐动画脚底。新增高杉、高榆、芦草和高枯草；`tree_oak` 退出显示映射。旧存档变体编号、种子、占格及碰撞按原值处理。见 D-17、[A-WORLD-05](ACCEPTANCE.md#a-world-05高植被与根部统一缩放)。

## T-ITEM-01：单行物品栏和木头展示

首版在区块场景添加底部居中的 10 格物品栏，第一格曾用于静态展示木头。布局与物品定义由 T-ITEM-02 沿用，第一格示例改为实际拾取后显示。见 D-18、[A-ITEM-01](ACCEPTANCE.md#a-item-01单行物品栏与木头展示)。

## T-WORLD-04：地面格与物件的相机透视

2026-12-10，**待用户验收**。用户要求核对远处加载是否影响移动，并在区块场景加入近大远小，格子和占地物件共用透视。已核实流送代码不会为远处补块停用移动，阻挡只来自碰撞尚未齐备的近处边缘。读盘、生成和实例提交仍分帧在主线程执行，单块耗时可能表现为掉帧。

在区块世界的固定纵向压缩之后增加相机透视。地表、投影、接触阴影和 F3 格线按同一地面变换绘制。按用户复修要求，树、草和玩家用占地中心或脚底作锚点，以同排格宽算出一个倍率，整张立绘等比缩放。通过反投影按原坐标读地表贴图，并提供鼠标视口坐标转换接口。格尺寸、移动、占地、存档和物流使用的绝对坐标仍按原规则计算。

在旧区块入口按 F6，F2 单独开关透视，F3 看格线，F4 比较整套景深。Inspector 的默认透视强度是 0.46。见 D-15、[参数表](PARAMETERS.md#区块世界相机透视参数)、[A-WORLD-04](ACCEPTANCE.md#a-world-04地面格与物件的相机透视)。

## T-WORLD-03：无限区块与丛林生成

状态为 **待用户验收**，本轮为复验。用户指定 16×16 格区块、出生时加载 23×23 区块、按种子随玩家移动扩展以及首个群系为现有丛林，并确认方案 A。全部 529 个区块保留地表、植被和占格数据，按需启用近处画面与碰撞。用户要求考虑后续远处物流。固定世界格坐标与自然地表查询独立于显示流送，未来管道及在途状态由独立物流系统持有。

2026-12-10 复修。用户反馈走路时相机突然跳位，并要求所有加载过的区块首次入档、重访从档读取，为建设保留数据。区块场景改用独立 WorldCamera，平移原点时同步迁移镜头的两帧位置。区块数据加磁盘存储，按种子和区块坐标索引。已存快照优先，首次区块写成功后才进入缓存。未来建设可通过世界格读写持久字段，物流时钟仍由未来系统独立管理。复验见 [原点迁移与区块存档](ACCEPTANCE.md#原点迁移与区块存档复验)。

2026-12-10，用户要求加载期间可以移动，并要求代码使用详尽的中文注释。出生点附近 3×3 区块画面和必要碰撞就绪后开放移动，其他区块继续分帧加载；只有碰撞尚未到齐的边缘临时阻挡。现有存档路径已核对，区块生成、存档和流送模块补上中文注释。相关规则见 D-14，复验见 [加载期间移动](ACCEPTANCE.md#加载期间移动复验)。

1. **坐标和种子**。地面保持 32 px 一格，区块保持 16 格一边。原点区块为 `(0,0)`；首版出生格为 `(8,8)`，T-ITEM-05 后移到基地南侧格 `(0,3)`。区块坐标按世界格坐标除以 16 向下取整，局部格号为正余数 0～15，例如 `-1 → 区块 -1 / 局部格 15`。`World Seed=0` 首次抽取并记录正整数种子，后续继续该默认世界；非零种子打开对应存档。地表、树、草使用不同的随机用途编号，基于种子及整数坐标混合，加载顺序不参与计算。
2. **群系和地表**。按世界格查询群系，目前只返回 `JUNGLE`，使用现有泥地、苔地和草树素材。丛林内部的泥地和苔地是同一群系内的地表变化。用 64／16／4 格三层连续值噪声控制大块疏密、中型空地与局部边缘；格点随机值取 `[-1,1]`，相邻格点平滑插值。苔量为 `clamp(0.62 + 0.27×大尺度 + 0.13×中尺度 + 0.06×小尺度, 0, 1)`。出生处沿用约 6×4.2 格的椭圆空地，再平滑混回自然地表；中心 5×5 格留空。群系数据和地表值分开查询，添加第二种群系时可独立制定选择规则。
3. **树和草**。按全图每 3×3 格一个树候选区，用种子给候选起点两个轴各偏移 0 或 1 格。候选生成概率沿用 `0.68`，通过后大树候选比例 `0.42`。小树 1 格，大树 2×2 格，树占地的每格苔量至少 `0.56` 且不得碰出生保护区。相邻候选起点最少相距 2 格，一株最多占 2 格，因此树之间不会占到同一格。较小的松树和两种大树按固定种子选变体和翻转。登记全部树占地后，对出生保护区外的空格采样草丛。概率沿用 `0.62 × (基础权重 + 0.55 × 边缘权重)`，基础权重在苔量大于 `0.52` 时取 `0.42`，其余取 `0.07`。边缘权重由苔量 `0.52` 向两侧线性降低，距 `0.52` 达 `0.30` 时归零。沿用苔地偏绿、裸泥偏干草的变体选择。草占 1 格，无碰撞。
4. **边界连续性**。大树可跨区块，以占地左上角所在区块为唯一归属；其他区块计算边缘占用时，会按种子查询外侧一格可伸入的树并登记到自己的占格数据，因此不会重复建树或在树下生成草。每个区块的地表遮罩额外采样外侧一格，着色器按世界格的纹理相位延续地表，避免出现 16 格宽的方形接缝。近场实例化时，保留能跨边界伸到可视区域的树、投影和碰撞所需的相邻区块。
5. **加载与卸载**。以玩家脚底所在区块为中心，两个轴各取 ±11，起始目标 529 区块，共 135,424 格。近处优先、分帧读取或生成并显示进度。出生点周围 3×3 区块就绪后开放移动，剩余数据随滚动窗口继续补齐。窗口达到 529 块后，沿一个轴跨一块时补 23 个，两个轴各跨一块时补 45 个。保留重叠区，离开范围时回收内存与场景，返回时读取存档。可视与碰撞实例以玩家附近 5×5 区块为起点，并随视野和边缘裕量扩展。
6. **长距离与显示**。逻辑坐标使用整数，着色和物理使用相对于附近区块的局部坐标。距局部原点达到 8 区块时，在物理帧迁移显示原点。世界相机、玩家和地形使用同一位移，逻辑坐标、占地和噪声采样保持原位置。F3 显示当前种子、世界格和区块坐标、群系、数据和实例数量、读档和新建次数以及区块边界。

参考 [simplex-chunk-generator](https://github.com/ig-moreno/simplex-chunk-generator) 的生成器、区块数据和显示拆分，以及 [RapidWorldGen](https://github.com/TNTGuerrilla/RapidWorldGen) 的加载范围与渲染范围分离、按帧提交。两者的 `TileMapLayer` 展示方式与本项目的斜俯视着色器及跨格树碰撞不同，适合参考架构并接入现有显示方式。

2026-12-10 已交付 `scenes/chunk_world/chunk_world.tscn`。调参见[无限区块参数](PARAMETERS.md#无限区块参数)，复验见 [A-WORLD-03](ACCEPTANCE.md#a-world-03无限区块与丛林生成)。独立语法解析、资源引用和离线规则算例通过。未运行 Godot，解析、导入和运行错误待用户验收。

## 已交付的森林景深任务

**T-WORLD-02：森林景深与立体感**，状态为 **待用户验收**。用户反馈上一版“效果还行，但是还不够2.5D，没有立体感”，并明确授权说明做法后执行。上一版占格、碰撞和种子复现没有收到明确通过结论，保留待复验。

## 森林景深与立体感

依据 D-11，继续使用同一组森林和角色素材，在现有 2D 场景上实现斜俯视地面投影与直立精灵。逻辑格保持 32×32，试用显示比例 0.6875（32×22）；地面、树木位置、碰撞、脚部形状、移动和格框共同转换。草树原始贴图尺寸保持不变。

增加远景冷色空气透视、前景压暗、树冠明暗、林地遮阴、渐淡的统一方向投影和树根接触阴影。F4 在同一种子及逻辑位置切换景深版／基础显示；F3 继续检查占格。入口仍为 `scenes/forest_preview/forest_preview.tscn`（F6）。用户的移速 200 和相机跟随速度 6 保留。

实现与参数入口见 [架构](ARCHITECTURE.md)、[景深参数](PARAMETERS.md#森林景深参数)。验收见 [A-WORLD-02](ACCEPTANCE.md#a-world-02森林景深与立体感)。这一轮为可调的视觉试用值，视觉效果待用户在 Godot 中确认。

2026-12-10：代码与文档已交付。独立 GDScript 语法解析、资源及节点引用检查通过；投影坐标、占地尺寸和逻辑移速完成静态算例核对。未运行 Godot，解析、导入和运行错误待用户验收。

## 格子森林样板

依据 D-10，先在独立场景验证平坦地面、草和树。脚本用种子生成泥地空地与苔地林缘，再按占地随机放置植被。按 F6 运行 `scenes/forest_preview/forest_preview.tscn`，用 WASD 行走，F3 检查占格和碰撞。样板不改变原 F5 移动入口。画风、种子和占格见 [A-WORLD-01](ACCEPTANCE.md#a-world-01格子森林样板)。

## WASD 移动与相机跟随

根据 D-08 接入角色控制。用 `Input.get_vector()` 将 WASD 合成长度不大于 1 的方向向量，在物理帧用 `CharacterBody2D.move_and_slide()` 移动。正背面待机和移动素材接入可编辑的 `SpriteFrames`，子节点 `Camera2D` 平滑追随角色。项目入口是带固定参照地砖的移动测试场景。调参位置见[机制参数清单](PARAMETERS.md#角色移动与相机参数)，手动检查见 [A-CHAR-04](ACCEPTANCE.md#a-char-04角色移动与相机跟随)。

按反馈保留用户设置的 `200 px/s`，加快相机追赶并在 Player Inspector 提供调节入口。启用物理插值和整数倍窗口缩放，待复验移动清晰度与追随表现。

## 正面与背面移动动画素材

已将用户提供的两张移动图按原顺序加入工程，每个方向各 8 帧，每帧 32×64，透明背景。正面眼部完成复修后，按反馈将两组移动减慢至每帧 150 ms，并使头顶高低差从 1 px 增至 2 px。源文件、导出与调参见[参数清单](PARAMETERS.md#移动动画素材参数)，复验见 [A-CHAR-02](ACCEPTANCE.md#a-char-02正面与背面移动动画素材)。

## 正面与背面放置／使用素材

按用户给的两行图从左到右拆出正面、背面各 4 帧。转换为透明 32×64 素材并对齐脚底；`Use` 动作暂为单次 640 ms，待用户验收。入口见 [A-CHAR-03](ACCEPTANCE.md#a-char-03放置物品使用动画素材)。

## 背面待机动画素材

偏侧背面截图已转换成透明 `32×64` 立绘。待机沿用 8 帧的 `Idle` 循环，按用户反馈取消发梢横摆，保留轻微呼吸。等待 [A-CHAR-01B](ACCEPTANCE.md#a-char-01b背面待机动画素材) 复验。

## 正面待机动画素材

| 项目 | 记录 |
| --- | --- |
| 更新日期 | 2026-12-10 |
| 用户要求 | 使用指定的 `character.aseprite` 角色，先完成待机动画，然后扩展走路 |
| 规则与范围 | D-05；保持原造型、配色、32×64 画布，正面呼吸、眨眼和轻微发梢变化 |
| 实际处理 | 以用户修改的 `character_idle.png` 为准，将第4～6帧的8个眼部像素写回 Aseprite 并重新导出。按修订前的透明区域恢复背景 |
| 结果 | 可编辑源文件、横排 PNG 图集、8 张逐帧 PNG、逐帧时长 JSON、GIF 预览与帧检查图 |
| 文件位置 | `assets/characters/player/`、`docs/previews/`、`tools/export_character_idle.py`；职责见 [架构](ARCHITECTURE.md) |
| 参数 | 素材参数 ART-IDLE-01～06，见 [参数清单](PARAMETERS.md#角色待机素材参数)；本轮无新增或变更的机制参数 |
| 原理 | 按原时长顺序显示 8 帧并循环；变化集中在上半身，画布下部 y≥36 的像素保持一致 |
| 检查 | 源文件、图集、逐帧 PNG 和 GIF 的画面一致。保留8帧、原帧时长和 `Idle` 标签 |
| 验收 | [A-CHAR-01](ACCEPTANCE.md#a-char-01正面待机动画素材) 已同步用户修订的图集，待用户复验并确认 Godot 重新导入结果 |

## 后续步骤

| 编号 | 内容 | 前置条件与状态 |
| --- | --- | --- |
| 待指定 | 角色与正式地图或设施交互 | 待移动验收后由用户指定 |

早期文档中的 T0～T7 是候选模块编号，完整里程碑尚未定案；本轮没有扩展其范围。

## 任务状态

| 状态 | 含义 |
| --- | --- |
| 候选 | 已列入计划，当前未启用 |
| 待澄清 | 有影响当前工作的设计问题需回答 |
| 待指令 | 本轮方案已汇报，等待用户点名开始 |
| 开发中 | 获准执行，相关设计已清楚 |
| 待用户验收 | 已交付静态检查结果和验收步骤 |
| 待修复 | 用户报告与当前交付相关的问题 |
| 受阻 | 当前执行或验收缺少必要条件，已记录影响与继续所需条件 |
| 已通过 | 用户明确确认通过并留有记录 |

用户已明确要求实施，且设计清楚时，汇报后直接从当前状态进入「开发中」。本轮通过后，由用户指定下一项。

## 当前任务记录模板

```text
任务编号与标题
玩家可见的结果
用户指令与范围
已确认规则及决策编号
待用户回答的问题
依赖与实施步骤
预计改动路径，交付时更新为实际路径
涉及参数及参数编号
验收入口、操作、预期
当前状态与更新时间
实际结果、验收记录编号及后续指令
```

状态、依赖或范围变化时同步更新本页。验收证据见 [手动验收](ACCEPTANCE.md)，定案见 [决策记录](DECISIONS.md)，变更的真实位置见 [架构与文件索引](ARCHITECTURE.md)。
