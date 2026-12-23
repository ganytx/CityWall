# 城墙 (City Wall)

<img width="1145" height="641" alt="menu" src="https://github.com/user-attachments/assets/cacaf51a-da12-43f8-a33e-719a6023c833" />

计算思维导论课程期末项目。本项目是一款基于 Godot 4.7，由 Gemini Neon4 与 ChatGPT 6.2Sol 协作辅助开发的 **2.5D 像素风生存建造游戏**：玩家在无限生成的世界里采集资源、搭建电力与物流网络、修筑城墙，在每个夜晚抵御暗影的袭击，守住主基地。

- **引擎与语言**：Godot 4.7（Forward+，GDScript，已启用 Mono 版编辑器）
- **主入口**：[scenes/main_menu/main_menu.tscn](scenes/main_menu/main_menu.tscn)
- **画布**：逻辑分辨率 576×324，整数倍缩放，像素风 + 文泉驿点阵宋体

运行方式：用 Godot 4.7 打开 `project.godot`，按 `F5` 即可从开始界面进入游戏。

游戏下载：release 中可下载游戏 v1.0 版本。

---

## 1. 游戏玩法一览

### 核心玩法

由采集、合成、自动化后勤、守夜、升级、扩张构成的游戏循环。

- 采集：用镐子砍树、敲石、挖铜矿，砍树有概率掉树种；蓝水晶是发电机的能量来源
- 合成：靠近主基地/分基地按 `E` 打开工坊，分五类配方：基础建设、电力能源、采矿物流、工业农业、防御领地
- 电力：发电机与特斯拉装置组成供电骨干；每台发电机供电名额有限，超额设备不运转
- 物流：运输装置与中继站沿横平竖直方向连线，自动吸取地面掉落物送入基地仓库；中继站按「到基地的跳数」决定输出方向
- 生产：自动树场、初级开采器、子弹工厂、砖厂。
- 防御：石墙、安全城门、机枪塔、哨塔、主基地自带白色脉冲
- 成长：击杀与领土扩张获得经验，手动升级主基地与五类建筑（墙门 / 运输 / 生产 / 电力 / 机枪塔）
- 敌袭：第 3 晚起暗影从领地外刷出，按距离概率锁定某座基地，沿途拆毁设施、遇墙强攻、碰到玩家即秒杀；天亮自行散去。主基地被毁则游戏结束

### 时间与生态

四种生物群系，由确定性算法按种子划分，每片约 8～9 个区块：森林适合树木生长，多石头。平原少量树木与石头，少量矿脉。雪地大量蓝水晶。沙漠大量铜矿脉，无树木。
游戏内 12 现实分钟 = 1 个游戏日，06:00～20:00 为白天，夜晚有点光源、灯影与局部泛光。

---

## 2. 算法与实现

### 世界生成与加载

- 哈希算法生成世界：把世界种子、格子坐标和用途编号混合成一个伪随机数。每格都能独立算出树木、矿石等生成结果，所以同一个种子，不同的区块加载顺序与玩家操作，都能得到相同的初始地图。[地图生成](scenes/chunk_world/chunk_generator.gd)
- Voronoi 群系划分：先用两种尺度的连续噪声偏移采样位置，再计算它到附近 9 个群系中心的距离。越近的中心权重越大，距离相近时平滑混合地表，让边界自然弯曲。[群系计算](scenes/chunk_world/chunk_generator.gd)
- 滑动窗口与异步加载：每个区块有 16×16 格。玩家接近 23×23 区块数据窗口的边缘时，保留重叠部分，只补齐新区域。后台线程优先读档，缺失时才生成，主线程分多帧创建画面和碰撞，减少移动时的卡顿。[窗口调度](scenes/chunk_world/chunk_world.gd) · [后台线程]

### 物流、电力与领土

- BFS 算法：把运输装置看作顶点，管道看作边。从所有能直接投递到基地的节点同时出发，逐层标记最少跳数。货物只沿跳数递减的方向前进。网络稳定时，跳数严格递减，货物就无法绕回原点。[物流路由](scenes/chunk_world/logistics_system.gd)。从工厂占用的四格同时出发，向上下左右逐层搜索，跳过障碍并记录每格的来路。首次到达目标后沿来路回溯，就能画出步数最少的电线。[工厂布线](scenes/chunk_world/factory_system.gd)
- Kruskal 最小生成树算法：将发电机与特斯拉装置之间可连接的线路按长度从短到长排序。用并查集判断两端是否已经连通，只连接不同的组，便能在每个连通区域内以最短总线长连接所有骨干节点。[电力网络](scenes/chunk_world/power_system.gd)
- 区间合并算法：把各基地的矩形领土按左边界排序，逐行记录已覆盖的最右端。每遇到一段新区间，只累加它超出已有覆盖的部分，重叠领土就只计一次。[领土面积](scenes/chunk_world/territory_system.gd)

### 画面渲染

- 透视与逆投影：先压缩地面的纵向距离，再根据物体根部相对镜头的深度计算缩放倍率。整棵树共用树根的倍率，树冠就不会变形。点击时反向计算，把屏幕位置还原为地面格子。[坐标变换](scenes/chunk_world/world_projection.gd)
- 浮动原点：用绝对坐标记录物体的位置，显示时计算 `局部坐标 = 绝对坐标 − 显示原点`。玩家走远后同步平移场景和相机，让局部坐标保持较小，减少浮点精度损失引起的抖动。[原点迁移](scenes/chunk_world/chunk_world.gd)
- 灯影与景深：夜间用树木和墙体的轮廓遮挡灯光。景深着色器按像素到角色清晰区域的纵向距离，在不同模糊程度的画面之间插值，使近景和远景逐渐变柔和。[灯影](scenes/chunk_world/day_night_system.gd) · [景深](scenes/chunk_world/world_atmosphere.gdshader)

## 3. 目录结构

```text
city-wall/
├─ project.godot            工程配置（主场景、Autoload、输入、渲染）
├─ scenes/
│  ├─ main_menu/            开始界面与只读「展示世界」背景
│  ├─ chunk_world/          核心玩法：世界、建造、电力、物流、敌人、存档…
│  ├─ player/               角色场景与控制
│  ├─ hotbar/               物品栏
│  ├─ items/                物品栏数据、掉落实体、物品注册表
│  ├─ audio/                音乐管理、音效、WAV 加载器
│  └─ forest_preview/、biome_preview/、movement_test/   独立样板与测试场景
├─ assets/                  美术、物品定义、音频、字体、UI 主题
├─ docs/                    设计边界、架构约定、调参入口、素材来源
├─ tools/                   离线素材导出脚本（Aseprite → PNG/JSON/GIF）
└─ AGENTS.md                人机协作约定
```

### 关键模块

| 文件                                                         | 职责                                              |
| ------------------------------------------------------------ | ------------------------------------------------- |
| [chunk_world.gd](scenes/chunk_world/chunk_world.gd)          | 世界主控：连接各子系统、输入、HUD、暂停与游戏结束 |
| [chunk_generator.gd](scenes/chunk_world/chunk_generator.gd)  | 无状态区块与生态生成                              |
| [chunk_stream_worker.gd](scenes/chunk_world/chunk_stream_worker.gd) | 后台线程读盘与生成                                |
| [chunk_save.gd](scenes/chunk_world/chunk_save.gd)            | 区块与各子系统存档、建造事务                      |
| [build_system.gd](scenes/chunk_world/build_system.gd) / [structure_catalog.gd](scenes/chunk_world/structure_catalog.gd) | 建造、占格、建筑目录                              |
| [power_system.gd](scenes/chunk_world/power_system.gd)        | 电网（最小生成树 + 名额分配）                     |
| [logistics_system.gd](scenes/chunk_world/logistics_system.gd) | 物流匹配、跳数、在途物品                          |
| [factory_system.gd](scenes/chunk_world/factory_system.gd)    | 工厂、机枪塔、避障电线                            |
| [enemy_system.gd](scenes/chunk_world/enemy_system.gd)        | 暗影波次、目标选择、告警                          |
| [progression_system.gd](scenes/chunk_world/progression_system.gd) | 经验、等级、升级费用                              |
| [territory_system.gd](scenes/chunk_world/territory_system.gd) | 领地与基地集合                                    |
| [world_map_system.gd](scenes/chunk_world/world_map_system.gd) | 探索位图与大地图                                  |
| [day_night_system.gd](scenes/chunk_world/day_night_system.gd) | 昼夜、点光源、灯影                                |
| [music_manager.gd](scenes/audio/music_manager.gd)            | 动态背景音乐（留白、渐入渐出、按生态与昼夜选曲）  |

---

## 4. 游戏资源

大部分美术资源由我提供照片与草图后使用 banana3 生成，少部分动画使用 Aseprite 像素绘画软件手工制作。

所有音乐均来自免费音乐网站 [peritune](https://peritune.com/)，音效来自免费音效网站 [freesound](https://freesound.org) 。


