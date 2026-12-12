# 建造贴图素材

- `floor_wood.png`（32×32 px）：四向无缝铺装木制地板贴图，参考《八方旅人》暖棕木板与 Minecraft 铁钉木纹结构。
- `floor_stone.png`（32×32 px）：四向无缝铺装石制地板贴图，切割青石板配错缝灰缝与点缀青苔。
- `stone_wall.png`（32×50 px）取自用户的 `四角石垛的像素灰塔.png`。去掉浅色背景后保留四角石垛和石砖细节。后沿先由 26 px 加宽至 28 px，最终为 30 px。前沿宽 32 px，与安全城门立绘共用 30:32 的远近边比例。
- `safe_gate.png`（32×50 px）取自用户提供的新版安全城门源图（图一）：按 6×6 逻辑网格还原透明背景，并通过双色棋盘格透射方程反解石拱门窗与青蓝能量屏障的精确 Alpha 通道，尺寸与石墙严格对齐。
- `copper_ore.png`（32×26 px）取自用户的 `codex-clipboard-c7e4cc81-4991-4c68-94c2-3a3457d71981.png`。沿主体透明轮廓裁切后贴进原有画布，矿堆贴地段最宽 32 px，底边贴齐地格南缘。
- `blue_crystal.png`（32×36 px）：发光青蓝水晶簇立绘，供建造发电机。
- `basic_extractor.png`（32×44 px）：初级开采器世界立绘。
- `generator.png`（32×46 px）：蓝水晶发电机世界立绘。
- `tesla_coil.png`（32×100 px）：黑色细杆式特斯拉装置世界立绘（约两倍角色身高）。
- `item_transporter.png`（32×36 px）：深铁支架、暖铜导槽配顶部黑线夹头的物品运输装置世界立绘。
- `logistics_relay.png`（32×44 px）：四向接口暗钢黑铁主体配中央琥珀核心的物流中继站世界立绘。
- `tree_sapling.png`（32×26 px）：泥土坑中生长的嫩绿树苗立绘。
- `tree_farm.png`（64×54 px）：`2×2` 围栏泥土苗床配角落电力接线柱的自动树场世界立绘。
- `sub_base.png`（32×52 px）：石铁基座配悬浮发光青蓝水晶芯的分基地世界立绘（无柱子、比主基地小）。
- `bullet_factory.png`（64×56 px）：来自用户附件 `codex-clipboard-1f7a1629-0246-4781-bc75-3a54caf74c86.png`，保留黑色厂房和白色发光入口。
- `brick_factory.png`（64×56 px）：来自用户附件 `codex-clipboard-65505ac0-9d03-454e-bba4-f6fc22d0ee96.png`，保留白色砖墙、烟囱和橙色炉火。
- 两张工厂附件均为 2048×2048 px，按每 16 px 对应一格的网格还原，清理透明杂点后按主体分段重采样。两张立绘使用同一画布、主体宽度、屋檐高度和底边，砖厂烟囱与烟气利用上方留白。复用原有 2×2 格占地与绘制锚点。
- `machine_gun_base.png`（32×36 px）：1×1 八角装甲炮座（带顶部旋转轴承环，无枪管），参考 *Rusted Warfare* 风格。
- `machine_gun_barrel.png`（32×32 px）：以中心 `(16,16)` 为轴、朝向 `+X` 的独立双联重机枪旋转炮头贴图。
- `watchtower.png`（32×74 px）取自用户的 `1b50873a-e5f8-443c-8339-4d5a083653a4.webp`。以透明底、最近邻缩放和居中方式导出，保留塔尖与灯室，底边对齐地格南缘。

## 石墙去底提示词

Background extraction for a Godot pixel-art game sprite. Use the supplied four-corner gray stone-wall segment as the exact edit target. Remove only the off-white backdrop and make the exterior genuinely transparent with clean pixel-sharp edges. Preserve the front-on 2.5D angle, all four square crenellations, pale gray rooftop pavers, the row of supports, cool purple-gray front bricks, flat bottom, symmetry, silhouette, aspect ratio, and colors from the supplied artwork. Keep the whole silhouette inside the canvas without clipping the tips or feet. A single isolated sprite. The deep gray outline is part of the wall. No scene, new bricks, perspective change, drop shadow, white border, text, or labels.

## 石墙后沿微调提示词

用内建 ImageGen 微调后顶面，再按目标像素宽度合入原来贴图的顶部 8 行。

Precisely edit the supplied original grey four-corner stone wall on a transparent background. At the top of the image are the two rear crenellations, both visibly inset from the nearer crenellations. Make only a tiny correction: move each rear post outwards about 20 pixels in this 941px-wide source. Keep the front as clearly the widest edge; the rear roof span increases slightly from about 81% to 87.5% of the front, equivalent to 26 pixels becoming 28 in a 32-pixel game sprite. Leave two pixels of visible shoulder inset on both sides in the 32px sprite. Preserve all four post shapes and sizes, transparent gaps, stone colors, roof height, central axis, near corners, front masonry, straight feet, and original overall framing. Keep all pixels below the first front roof corner as close as possible to the source. Single isolated asset. No new details, shadow, letters or scenery.
