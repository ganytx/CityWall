extends Node2D
## 在占地中心绘制 MiningSystem 提供的血量比例。随近场区块回收，独立于真实血量。
## 这里的尺寸使用透视缩放前的画面像素。四周留一像素描边，让血条在树根与地表上都清晰。
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const StatusMeter = preload("res://scenes/chunk_world/world_status_meter.gd")
const BAR_RECT := Rect2(-12, -8, 24, 4)
const BAR_BORDER: float = 1.0
# 以下偏移相对占地中心，单位为透视前像素。2×2 占地各格对应一块局部色斑。
const SMALL_HIT_CENTER := Vector2(0, -8)
const LARGE_HIT_AREA := Rect2(-7, -17, 14, 12)

var placement: Layout.Placement
var _fill_width: int = 0


func _init(target: Layout.Placement) -> void:
	placement = target


## 着色器使用左 X、右 X、上 Y、下 Y。单格物件的各角合并为同一个命中中心。
static func hit_anchors(footprint: Rect2i) -> Vector4:
	if footprint.size == Vector2i.ONE:
		return Vector4(SMALL_HIT_CENTER.x, SMALL_HIT_CENTER.x, SMALL_HIT_CENTER.y, SMALL_HIT_CENTER.y)
	return Vector4(LARGE_HIT_AREA.position.x, LARGE_HIT_AREA.end.x,
		LARGE_HIT_AREA.position.y, LARGE_HIT_AREA.end.y)


static func hit_offset(footprint: Rect2i, hit_cell: Vector2i) -> Vector2:
	var anchors := hit_anchors(footprint)
	var local := hit_cell - footprint.position
	return Vector2(anchors[clampi(local.x, 0, 1)], anchors[2 + clampi(local.y, 0, 1)])


func set_health_fraction(fraction: float) -> void:
	# 量化到整像素。受伤期间两端留出至少一像素，避免剩余少量血时看成空或满。
	var inner_width := int(BAR_RECT.size.x - 2.0 * BAR_BORDER)
	var width := clampi(roundi(fraction * inner_width), 1, inner_width - 1)
	if width != _fill_width:
		_fill_width = width
		queue_redraw()


func _draw() -> void:
	var fraction := _fill_width / (BAR_RECT.size.x - 2.0 * BAR_BORDER)
	StatusMeter.draw_meter(self, BAR_RECT, fraction, Color("#dc7052"))
