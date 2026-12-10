# 森林样板素材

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

