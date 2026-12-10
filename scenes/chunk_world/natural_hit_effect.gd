extends Node2D
## 按根格保存受伤期间的血量，并在占地中心绘制血条。破坏判定和存档由区块世界负责。
## 这里的尺寸使用透视缩放前的画面像素。四周留一像素描边，让血条在树根与地表上都清晰。
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const BAR_RECT := Rect2(-12, -8, 24, 4)
const BAR_BORDER: float = 1.0
const BAR_FRAME_COLOR := Color(0.12, 0.09, 0.09)
const BAR_TRACK_COLOR := Color(0.31, 0.16, 0.14)
const BAR_FILL_COLOR := Color(0.91, 0.38, 0.28)
# 以下偏移相对占地中心，单位为透视前像素。2×2 占地各格对应一块局部色斑。
const SMALL_HIT_CENTER := Vector2(0, -8)
const LARGE_HIT_AREA := Rect2(-7, -17, 14, 12)

var placement: Layout.Placement
var max_health: int
var _health_after_hit: float
var _regeneration_delay: float
var _regeneration_rate: float
var _age: float = 0.0
var _last_hit: float = 0.0
var _fill_width: int = 0
var _wear_after_hit := Vector4.ZERO


func _init(target: Layout.Placement, health: int, delay: float, rate: float) -> void:
	placement = target
	max_health = health
	_health_after_hit = float(max_health)
	_regeneration_delay = delay
	_regeneration_rate = rate


func get_health() -> float:
	# 从最近一次命中重新计等待时间。致命一击由区块世界处理并移除血条。
	var healing_time := maxf(0.0, _age - _last_hit - _regeneration_delay)
	return minf(max_health, _health_after_hit + healing_time * _regeneration_rate)


## 四个分量按左上、右上、左下、右下排列。回血时让已有色斑按剩余伤势同比变淡。
func get_wear() -> Vector4:
	var previous_loss := max_health - _health_after_hit
	if previous_loss <= 0.0:
		return Vector4.ZERO
	return _wear_after_hit * ((max_health - get_health()) / previous_loss)


func apply_hit(damage: int, hit_cell: Vector2i) -> void:
	var wear := get_wear()
	var local := hit_cell - placement.cells.position
	# 色斑参数采用 2×2 四象限编码；对超过 2×2 的未来占地限制索引避免 Vector4 越界。
	var index := clampi(local.y, 0, 1) * 2 + clampi(local.x, 0, 1)
	_health_after_hit = maxf(0.0, get_health() - damage)
	_last_hit = _age
	wear[index] += float(damage) / max_health
	_wear_after_hit = wear
	_refresh_bar(_health_after_hit)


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


## 离开近场也继续回血。回满时由区块世界回收节点，下次受击从满血重新开始。
func advance(delta: float) -> bool:
	_age += delta
	var health := get_health()
	_refresh_bar(health)
	return health >= max_health


func _refresh_bar(health: float) -> void:
	# 量化到整像素。受伤期间两端留出至少一像素，避免剩余少量血时看成空或满。
	var inner_width := int(BAR_RECT.size.x - 2.0 * BAR_BORDER)
	var width := clampi(roundi(health / max_health * inner_width), 1, inner_width - 1)
	if width != _fill_width:
		_fill_width = width
		queue_redraw()


func _draw() -> void:
	var track := BAR_RECT.grow(-BAR_BORDER)
	draw_rect(BAR_RECT, BAR_FRAME_COLOR)
	draw_rect(track, BAR_TRACK_COLOR)
	draw_rect(Rect2(track.position, Vector2(_fill_width, track.size.y)), BAR_FILL_COLOR)
