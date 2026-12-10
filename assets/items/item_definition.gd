extends Resource
## 物品定义由物品栏和地面掉落物共用。显示、堆叠和放到地面的状态都保留同一物品 ID。

## 使用稳定 ID。改中文显示名或更换图标时，仍用同一个 ID 识别木头。
@export var item_id: StringName
@export var display_name: String
@export var icon: Texture2D
## 可给物品单独设置地面立绘。留空时沿用物品栏图标。
@export var drop_icon: Texture2D
## 手握住图标的归一化坐标。默认握在物品中央，镐子之类的工具可以把握点移到柄上。
@export var held_grip: Vector2 = Vector2(0.5, 0.5)
@export_range(1, 999, 1) var max_stack: int = 99

enum PlaceCategory { NONE, FLOOR, STRUCTURE, BUILDING }
@export_group("Placement")
@export var place_category: PlaceCategory = PlaceCategory.NONE
## 工厂、仓库等建筑可开启此项，放置时校验占地全部已铺设地板；石墙、管道与矿脉开采器保持 false。
@export var requires_floor: bool = false


func get_drop_texture() -> Texture2D:
	return drop_icon if drop_icon != null else icon
