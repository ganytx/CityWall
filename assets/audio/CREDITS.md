# 音频资产与音效说明

## 1. 程序化自制音效（二次元 / 轻奇幻风格）

以下 5 个短音效均为项目自制程序化谐波合成 WAV（44100 Hz，16-bit PCM mono，有效 RMS 已平衡至约 `-14.0 dB` 且首尾归零防爆音），替代原先的 8-bit 电子感素材（`T-AUDIO-02`）：

| 游戏内文件 | 用途 | 声学特征 |
| --- | --- | --- |
| `ui_click.wav` | 界面按钮与快捷栏点击 | 轻柔木琴机身与高频水晶泛音点按（~`90 ms`） |
| `footstep.wav` | 角色移动脚步声 | 裁去步间长空白后的 5 步均匀循环（`2.50 s`，播放降半 `-12.0 dB`、以 `1.5` 倍速单通道不重叠循环） |
| `placement.wav` | 地板与建筑设施落位 | 基于用户提供放置采样去噪裁剪并做高频清脆化润色（`165 ms`） |
| `pickaxe_hit.wav` | 镐子挖掘命中 | 基于用户提供挖掘采样截去前端 `0.6 s` 空白并做高频清脆化润色（`392 ms`） |
| `turret_shot.wav` | 机枪塔开火 | 紧致动能下扫气阀弹出与干脆空气尾音（~`110 ms`） |
| `item_pickup.wav` | （已停用） | 依设计移除掉落物自动拾取音效 |

## 升级音效

`upgrade.wav` 取自用户提供的 `878612__qvantor__coin-collect.wav`（文件名署名 qvantor）。由 24-bit PCM 转为 16-bit PCM，保留 48 kHz、双声道和约 0.697 秒时长，供后续升级事件引用。

## 2. 背景伴奏目录（`assets/audio/music/`）

| 曲池分组 | 文件名 | 适用场景 / 时段 |
| --- | --- | --- |
| `OP`（开始界面） | `Peritune_Glistening_Ripples.mp3` | 仅主菜单界面播放 |
| `A`（温带白天） | `a_quiet_forest.mp3`、`a_rainwalk.mp3`、`a_soft_day_2.mp3`、`a_wish.mp3` | 森林、平原白天（`06:00～20:00`），中等触发概率 |
| `C`（雪原白天） | `c_pale_warmth.mp3`、`c_peaceful_forest.ogg`、`c_yasashii_yuki.mp3` | 雪地白天（`06:00～20:00`），中等触发概率（`c_peaceful_forest.ogg` 为用户提供替换曲目） |
| `D`（沙漠白天） | `d_an_oasis_settlement.mp3` | 沙漠白天（`06:00～20:00`），较低触发概率 |
| `N`（夜晚共用） | `n_yoru_no_mori.mp3`、`n_ijigen_kuukan.wav` | 全部生态夜晚（`20:00～06:00`），其中夜之森权重 `4.0`（大概率）、异次元空间权重 `1.0`（小概率） |
