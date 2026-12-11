extends Resource
## 物品定义由物品栏和地面掉落物共用。显示、堆叠和放到地面的状态都保留同一物品 ID。

## 使用稳定 ID。改中文显示名或更换图标时，仍用同一个 ID 识别木头。
@export var item_id: StringName
@export var display_name: String
@export var icon: Texture2D:
	get:
		if icon != null:
			return icon
		if _cached_fallback_icon == null and not fallback_icon_path.is_empty():
			_cached_fallback_icon = load_texture_from_res(fallback_icon_path)
		return _cached_fallback_icon
## 可给物品单独设置地面立绘。留空时沿用物品栏图标。
@export var drop_icon: Texture2D
## 尚未经过编辑器生成 .import 的新增 PNG 图标路径；运行期自动用 PNG 字节解码兜底，避免无法进世界。
@export var fallback_icon_path: String = ""
## 手握住图标的归一化坐标。默认握在物品中央，镐子之类的工具可以把握点移到柄上。
@export var held_grip: Vector2 = Vector2(0.5, 0.5)
@export_range(1, 999, 1) var max_stack: int = 99

enum PlaceCategory { NONE, FLOOR, STRUCTURE, BUILDING }
@export_group("Placement")
@export var place_category: PlaceCategory = PlaceCategory.NONE
## 工厂、仓库等建筑可开启此项，放置时校验占地全部已铺设地板；石墙、管道与矿脉开采器保持 false。
@export var requires_floor: bool = false

var _cached_fallback_icon: Texture2D


func get_drop_texture() -> Texture2D:
	return drop_icon if drop_icon != null else icon


## 安全加载贴图：若已被编辑器导入为 Texture2D 则优先走 ResourceLoader，否则读取原始 PNG 字节即时解码。
static func load_texture_from_res(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if ResourceLoader.exists(res_path, "Texture2D"):
		var imported := ResourceLoader.load(res_path) as Texture2D
		if imported != null:
			return imported
	var bytes := FileAccess.get_file_as_bytes(res_path)
	if bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return null
	return ImageTexture.create_from_image(img)
