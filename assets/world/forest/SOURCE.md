# 森林样板素材

## 基地素材

原点基地采用用户最终附件 `codex-clipboard-e225a263-df7b-4350-bff5-ebdd95649dae.png`。按透明主体分离，最近邻按约 1∶12 还原成逻辑像素。中央青蓝信标保存为 29×113 px 的 `spawn_beacon.png`；四根独立柱与左右两组重叠柱保存在 74×120 px 的 `base_column_atlas.png`。场景按原图柱脚坐标布置，保留左右对称构图。

## 石头素材

四款石头来自用户附件 `codex-clipboard-5179930c-58be-4f20-9aee-f60c9b031154.png`。按原图的 100×100 逻辑像素网格取样，分离四个区域并给白色背景置透明。

| 文件 | 来源与尺寸 |
| --- | --- |
| `rock_small_gray.png` | 原图左上，25×15 px |
| `rock_small_moss.png` | 原图右上，20×18 px |
| `rock_large_gray.png` | 原图左下，40×33 px |
| `rock_large_brown.png` | 原图右下，40×33 px |

## 地面与植被

地表、树、草均以用户所附截图为氛围与配色参考，通过 Codex 内建 ImageGen 制作原创素材。截图未作为游戏贴图。

先对比了 [Pixel Forest Tileset](https://judgemon21.itch.io/painterly-forest-tileset-ground-trees-and-camp-32x32-top-down)、[BumpyTable 森林素材](https://bumpytable.itch.io/forest-asset-pack-32x32) 和 [OpenGameArt 的森林图集](https://opengameart.org/content/32x32-rpg-tiles-forest-and-some-interior-tiles)。前者限制分发源素材，BumpyTable 的完整地表在付费版，OpenGameArt 的图集以森林树木和林下植被为主且需署名。样板采用同一组生成素材，未复制或下载上述素材包。

| 游戏素材 | 处理 |
| --- | --- |
| `ground_dirt.png`、`ground_moss.png` | 从地表图的上下两块取样，最近邻缩放为各 152×76 px |
| `tree_oak.png`、`tree_amber.png`、`tree_pine.png` | 分切透明树木图，保留轮廓和透明度，最近邻缩放为 113、117、89 px 高 |
| `grass_thin.png`、`grass_moss.png`、`grass_olive.png`、`grass_straw.png` | 分切透明草丛图，最近邻缩放为 13、18、17、16 px 高 |

## 生成提示词

### trees

Original pixel-art assets for a flat oblique 2D Godot forest, a fairly top-down 60 degree downward view (not isometric). Use the attached game screenshot only as a reference for warm dirt versus cool blue-green foliage, restrained warm light and woodland atmosphere. Create new designs. Do not reproduce the screenshot composition, characters, UI, buildings or any game-specific artwork. Crisp 16-bit pixel clusters with square texels, no smooth gradients, no antialias look, no text, no watermark. Deliver a transparent horizontal sprite asset sheet with three separated original trees, one in each equal-width column. Left: a full old oak, softly crooked broad trunk rising rightwards into uneven joined dark pine-green canopy clusters with sparing ochre high edges. Center: slender amber-leaf deciduous tree with asymmetric tiers. Right: triangular deep teal spruce silhouette with stepped branches and visible bare rooted trunk. Show canopy tops and front trunks with moderate top-down foreshortening suitable for a 51-pixel-high game character. Each full tree and the lowest root must be visible, visually centered in its column with wide transparent gaps on all sides, no touching, no ground, no cast shadow. Strong navy-teal shadow areas, mid spruce greens and a few muted gold pixels. Artwork should read beautifully when reduced to approximately 96x112 game pixels per sprite.

### grass

Original pixel-art assets for a flat oblique 2D Godot forest, a fairly top-down 60 degree downward view (not isometric). Use the attached game screenshot only as a reference for warm dirt versus cool blue-green foliage, restrained warm light and woodland atmosphere. Create new designs. Do not reproduce the screenshot composition, characters, UI, buildings or any game-specific artwork. Crisp 16-bit pixel clusters with square texels, no smooth gradients, no antialias look, no text, no watermark. Deliver a transparent sprite sheet showing four single short grass clumps evenly spaced horizontally, each centered in its own quarter with wide blank separation and no ground patch. Shapes: thin tuft with three blades; dense cool moss-green tuft, mixed olive tuft with dry yellow tips, light dry straw tuft. Maximum 4 to 8 leaves per tuft. Top-down oblique with upright blades, crisp geometric blade shapes and strong readability at 18 to 26 game pixels wide. No flowers, stones, characters, ground tiles, shadows or props.

### terrain

Original pixel-art assets for a flat oblique 2D Godot forest, a fairly top-down 60 degree downward view (not isometric). Use the attached game screenshot only as a reference for warm dirt versus cool blue-green foliage, restrained warm light and woodland atmosphere. Create new designs. Do not reproduce the screenshot composition, characters, UI, buildings or any game-specific artwork. Crisp 16-bit pixel clusters with square texels, no smooth gradients, no antialias look, no text, no watermark. Deliver one square non-transparent pixel-art texture material sheet, two rectangular swatches stacked precisely at the vertical midpoint, each occupying an entire half, without border, margin, text, symbols, or division stroke. Top half ochre warm compacted forest clearing dirt, clean quiet walking surface with tiny pebbles and a few sparse horizontal muted dark leaf flecks. Bottom half shadowed deep olive-blue green mossy forest floor, small irregular moss clusters with a few amber leaf specks. Flat top-down with no perspective, no vegetation blades or stones beyond tiny pebble flecks. No source of light inside the texture, no large features or gradients. Broad quiet patches with detailed pixel clusters rendered as if at 128 game pixels per swatch. Cohesive mid dark palette, not high contrast or oversaturated.

## 高树与长草

使用 Codex 内建 ImageGen 分别生成四张透明源图。按主体 alpha 边界裁切，最近邻缩放，适当补透明边让根部对齐贴图中心。数值为逻辑像素。`tree_oak.png` 为弃用源素材，`grass_olive.png` 和 `grass_straw.png` 为历史短草素材。

| 新素材 | 尺寸 |
| --- | --- |
| `tree_tall_fir.png` | 58×156 |
| `tree_tall_elm.png` | 82×148 |
| `grass_tall_reed.png` | 20×32 |
| `grass_tall_straw.png` | 24×29 |

### 本轮生成提示词

**tree_tall_fir**

Use case: stylized-concept. Single original cutout sprite for a 2.5D Godot pixel-art forest. Render deliberate square-pixel clusters on a consistent grid, 16-bit dark woodland feel, readable silhouette with small sharp stepped clusters, no anti-aliased painting, white outline, smooth gradients or vibrant neon colors. Lighting comes from upper left; muted bronze rim highlights, cool dark shadows, cohesive with dark teal pine, ochre deciduous tree and forest moss. Open transparent background and wide empty margins all around, no ground, no cast shadow, no text, no frame. Show complete object and its lowest point. One unusually tall slender silver fir, roughly 0.47 width-to-height ratio. Tall tapering shape with overlapping flat sagging needle boughs, distinct dark slate-green layers and olive highlights, deep navy shadows. Irregular asymmetry and bare warm dark trunk visible in lower quarter, trunk base in middle horizontally. Forest game sprite seen from elevated oblique front (not isometric). Designed to be reduced to about 82×156 logical pixels. Single tree, no extra plants.

**tree_tall_elm**

Use case: stylized-concept. Single original cutout sprite for a 2.5D Godot pixel-art forest. Render deliberate square-pixel clusters on a consistent grid, 16-bit dark woodland feel, readable silhouette with small sharp stepped clusters, no anti-aliased painting, white outline, smooth gradients or vibrant neon colors. Lighting comes from upper left; muted bronze rim highlights, cool dark shadows, cohesive with dark teal pine, ochre deciduous tree and forest moss. Open transparent background and wide empty margins all around, no ground, no cast shadow, no text, no frame. Show complete object and its lowest point. One very tall and slender woodland elm, roughly 0.62 width-to-height ratio. Long visible muted brown and charcoal trunk which forks upward, irregular airy clumps of muted blue-green and light olive leaves across its upper part; darker foliage against the trunk, an asymmetric crown with a few separated negative spaces. Clear roots around trunk at bottom center. Elevated oblique front suitable for a game, not isometric. Designed to be reduced to about 96×152 logical pixels. Single tree, no extra plants.

**grass_tall_reed**

Use case: stylized-concept. Single original cutout sprite for a 2.5D Godot pixel-art forest. Render deliberate square-pixel clusters on a consistent grid, 16-bit dark woodland feel, readable silhouette with small sharp stepped clusters, no anti-aliased painting, white outline, smooth gradients or vibrant neon colors. Lighting comes from upper left; muted bronze rim highlights, cool dark shadows, cohesive with dark teal pine, ochre deciduous tree and forest moss. Open transparent background and wide empty margins all around, no ground, no cast shadow, no text, no frame. Show complete object and its lowest point. One isolated elegant medium-tall clump of woodland grass, thin upright and gently bending forest green blades, 5–7 broad readable blades with several olive-gold tips, narrower top and a tight group at the rooted bottom center. Mostly cool olive, deep moss-green base. No flowers, no ground. The finished sprite will be only about 22×33 logical pixels, so each blade is clear and formed from solid stair-step clusters. Elevated oblique front.

**grass_tall_straw**

Use case: stylized-concept. Single original cutout sprite for a 2.5D Godot pixel-art forest. Render deliberate square-pixel clusters on a consistent grid, 16-bit dark woodland feel, readable silhouette with small sharp stepped clusters, no anti-aliased painting, white outline, smooth gradients or vibrant neon colors. Lighting comes from upper left; muted bronze rim highlights, cool dark shadows, cohesive with dark teal pine, ochre deciduous tree and forest moss. Open transparent background and wide empty margins all around, no ground, no cast shadow, no text, no frame. Show complete object and its lowest point. One isolated long dry meadow grass clump growing from a tight central foot, 4–6 gently fanning thin gold ochre and straw-brown blades, a few darker olive blades at the base, distinct pointed tips, warm subdued gold rather than bright yellow. No flowers, no ground. Designed for about 23×29 logical pixels, clean shapes on a pixel grid, no small noisy detail. Elevated oblique front.
