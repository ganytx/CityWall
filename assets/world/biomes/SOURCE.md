# 四生态扩展素材（平原 / 雪地 / 沙漠）

## 风格说明

沿用 [森林样板](../forest/SOURCE.md) 的「较低像素、写实低饱和、左上方来光与冷暖分明阴影」统一美术方向，并结合《Minecraft》（带光影质感）与《Terraria》对各生态地貌特征的区分：

- **平原 (`plains/`)**：克制的温带干草与苔绿草甸、泥砾土径、自然形态橡树与白桦、野草与零星矮灌/原石（非卡通高饱和花丛）。
- **雪地 (`snow/`)**：阴天压暗色调的风塑粉雪与冻土碎石地、覆雪云杉与寒风松、风雪花岗岩与冻原枯枝寒草（避免刺眼纯白）。
- **沙漠 (`desert/`)**：去饱和沙黄风纹沙地与裂纹红褐硬砂岩盘、层状砂岩露头/岩块、干枯灌木、旱草与风化漂木枝（按用户定案**不使用仙人掌**）。

全部素材经全局品红背景清理、边缘去溢色与最近邻缩放到与森林素材一致的逻辑像素尺度（树木约 `58～100 px` 高，大岩块约 `30～38 px` 高，矮草与小石约 `15～24 px` 高，地表图块统一为 `152×76 px` RGB）。

## 素材清单与逻辑像素尺寸

| 目录 / 文件 | 尺寸 | 用途说明 |
| --- | --- | --- |
| `plains/ground_meadow.png`、`ground_path.png` | `152×76` | 平原草甸与泥砾小径地表图块 |
| `plains/tree_oak.png`、`tree_birch.png` | `71×86`、`61×96` | 平原稀疏树木（橡树、白桦） |
| `plains/grass_meadow.png`、`grass_reed.png`、`plains_shrub.png`、`rock_plains_small.png` | `20×16`、`20×22`、`26×18`、`22×15` | 平原野草、芦苇穗、野生灌木与零星小石 |
| `snow/ground_snow.png`、`ground_frost.png` | `152×76` | 雪地风塑粉雪与冻土碎石地表图块 |
| `snow/tree_snow_spruce.png`、`tree_frost_pine.png` | `62×100`、`58×87` | 寒带覆雪云杉与风蚀寒松 |
| `snow/rock_snow_large.png`、`rock_snow_small.png`、`snow_shrub.png`、`snow_grass.png` | `35×30`、`22×16`、`21×18`、`15×16` | 覆雪岩块、寒带冻石、枯枝灌木与冰霜草 |
| `desert/ground_sand.png`、`ground_sandstone.png` | `152×76` | 沙漠风纹沙地与龟裂砂岩硬地 |
| `desert/rock_sand_outcrop.png`、`rock_sand_large.png`、`rock_sand_small.png` | `55×38`、`48×30`、`24×16` | 层状砂岩露头、风化砂岩大石与角砾小石 |
| `desert/desert_bush.png`、`desert_grass.png`、`desert_snag.png` | `27×24`、`16×17`、`29×19` | 干枯灌木、旱草簇与风化枯木根桩 |

## 开源/外部 CC0 补充查找关键词（备用参考）

若后续需继续扩充生态细节（例如冰面裂隙、沙丘骨骸、特殊遗迹或矿脉变体），可在以下免费/CC0 社区按对应规格检索：
- **OpenGameArt (`CC0 / CC-BY`)**：搜索 `"LPC" terrain desert snow` 或 `"top down" 32x32 tileset`（标准化 32×32 俯视像素规范，适合平铺扩展）。
- **itch.io (`Free / Game Assets`)**：搜索 `top-down 32x32 pixel art biome tileset` / `realistic dark fantasy pixel tileset`（检索时注意筛选 Free 授权协议，避免带非商用限制的打包素材）。
