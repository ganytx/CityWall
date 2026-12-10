# 物品图标

## 初级开采器图标

`basic_extractor.png` 是为基地成品绘制的 24×24 px 像素图。物品 ID 为 `basic_extractor`，由 `basic_extractor.tres` 提供。

## 石墙、木制地板与石制地板图标

`stone_wall.png`、`wood_floor.png`、`stone_floor.png` 均为手绘像素网格生成的 24×24 px 透明背景 RGBA 图标（参考《八方旅人》冷暖石木质感与 Minecraft 错缝砖板结构，带 1 px 深色轮廓线）。分别由 `stone_wall.tres`（ID `stone_wall`）、`wood_floor.tres`（ID `wood_floor`）、`stone_floor.tres`（ID `stone_floor`）提供。

## 铜矿、发电机、特斯拉装置与物流设施图标

`copper.png`、`generator.png`、`tesla_coil.png`、`item_transporter.png`、`logistics_relay.png` 均为 24×24 px 透明背景 RGBA 像素图标。分别由 `copper.tres`（ID `copper`）、`generator.tres`（ID `generator`）、`tesla_coil.tres`（ID `tesla_coil`）、`item_transporter.tres`（ID `item_transporter`）、`logistics_relay.tres`（ID `logistics_relay`）提供。

## 石头图标

`stone.png` 取自用户石头附件的左上灰石。最近邻缩放为 20×12 px，放入 24×24 px 透明画布。`stone.tres` 的物品 ID 为 `stone`，默认在掉落、物品栏与手持复用这张图。

## 木头素材

`wood.png` 由 Codex 内建 ImageGen 生成。按主体 alpha 边界裁切并最近邻缩放到 22×18 px，居中放入 24×24 px 透明画布。`wood.tres` 用它显示木头。

生成提示词

Use case: stylized-concept. Generate one original game inventory icon on a genuinely transparent background: a short cut log, lying diagonally from lower left to upper right, in a crisp low-resolution pixel-art style. Warm light copper end grain facing lower left with two simple dark concentric marks, cocoa brown bark with a few zigzag dark facets, one small broken branch nub. A tiny asymmetrical cutout easily read at 24×24 logical pixels, square pixel clusters, restrained color ramp, clear outline built from dark bark. Fill the middle 72 percent with white-space-sized transparent margins. No grass, cast shadow, ground, frame, numbers, characters, labels or text. Original design for a muted dark teal and bronze game interface.

## 镐子图标

`pickaxe.png` 由 Codex 内建 ImageGen 生成，按主体透明边界裁切，最近邻缩放至 18×18 px 后放入 20×20 px 透明画布。`pickaxe.tres` 将同一图标用于物品栏、掉落和手持，手持握点位于木柄。采用 [《泰拉瑞亚》镐类工具](https://terraria.wiki.gg/wiki/Pickaxes) 作为像素工具风格参考。

生成提示词

Use case: stylized-concept. Draw one original starter pickaxe as a pixel-art game inventory sprite for CityWall. Square transparent background and one clean silhouette, centered. Design a perfectly bilateral dark blue-gray steel crescent head: both ends are separate pointed horns of equal width, length, and curvature, mirrored around the straight wooden shaft. The head has a clearly visible dark hammered band at the joint and a cool steel bevel. The warm medium-brown wooden shaft is straight and comes out of the center of the head, with a 2-pixel sienna grip band near the bottom. Compose the shaft on the upper-left to lower-right diagonal, roughly 45 degrees. Place the head center near (35%,35%) and the end of the handle near (84%,84%). Visualize the silhouette on a true 20 by 20 logical square pixel grid, enlarged with nearest neighbor so each logical pixel is a crisp solid square. Use a limited cool gray and warm brown palette with a dark one-pixel outer border, absolutely no antialiasing, soft edges or 3D lighting. Clear at 20x20, metal head short enough that neither horn gets clipped. No scenery, drop shadow, background pixels, checkerboard, lettering or frames. Unique handmade design, no copy of existing game sprites.

