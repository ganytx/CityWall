extends Control
## 二级与三级防线警报触发时在屏幕四周绘制全向红色危险氛围渐变闪烁（不阻挡鼠标操作）。
## 二级警报：偏柔和红晕闪烁 3 次；三级警报：高强度正红闪烁 5 次且不被二级警报降级覆盖。

var tier2_flash_count: int = 3
var tier2_cycle_seconds: float = 0.70
var tier2_peak_alpha: float = 0.36
var tier2_edge_ratio: float = 0.14

var tier3_flash_count: int = 5
var tier3_cycle_seconds: float = 0.54
var tier3_peak_alpha: float = 0.56
var tier3_edge_ratio: float = 0.18

var _active_tier: int = 0
var _flashes_total: int = 0
var _cycle_seconds: float = 0.70
var _peak_alpha: float = 0.36
var _edge_ratio: float = 0.14
var _elapsed: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


## 触发指定等级的屏幕边缘红闪（仅响应二级 2 与三级 3；三级活跃期间忽略二级触发）。
func trigger_alert(tier: int) -> void:
	if tier < 2:
		return
	if _active_tier >= 3 and tier < 3 and visible:
		return
	_active_tier = mini(tier, 3)
	if _active_tier == 3:
		_flashes_total = maxi(1, tier3_flash_count)
		_cycle_seconds = maxf(0.18, tier3_cycle_seconds)
		_peak_alpha = clampf(tier3_peak_alpha, 0.05, 0.90)
		_edge_ratio = clampf(tier3_edge_ratio, 0.05, 0.35)
	else:
		_flashes_total = maxi(1, tier2_flash_count)
		_cycle_seconds = maxf(0.18, tier2_cycle_seconds)
		_peak_alpha = clampf(tier2_peak_alpha, 0.05, 0.90)
		_edge_ratio = clampf(tier2_edge_ratio, 0.05, 0.35)
	_elapsed = 0.0
	show()
	queue_redraw()


func clear() -> void:
	_active_tier = 0
	_flashes_total = 0
	_elapsed = 0.0
	hide()


func advance(delta: float) -> void:
	if _active_tier < 2 or not visible:
		return
	_elapsed += delta
	var total_duration := float(_flashes_total) * _cycle_seconds
	if _elapsed >= total_duration:
		clear()
		return
	queue_redraw()


func _draw() -> void:
	if _active_tier < 2 or _cycle_seconds <= 0.0:
		return
	var sz := size
	if sz.x <= 4.0 or sz.y <= 4.0:
		return
	var phase := fmod(_elapsed, _cycle_seconds) / _cycle_seconds
	var pulse := pow(sin(phase * PI), 1.35)
	var alpha := _peak_alpha * pulse
	if alpha <= 0.005:
		return

	var base_rgb := Color(0.96, 0.10, 0.14, alpha) if _active_tier >= 3 else Color(0.92, 0.18, 0.16, alpha)
	var clear_col := Color(base_rgb.r, base_rgb.g, base_rgb.b, 0.0)
	var band := clampf(minf(sz.x, sz.y) * _edge_ratio, 36.0, minf(sz.x, sz.y) * 0.42)
	var w := sz.x
	var h := sz.y

	# 四条梯形渐变边缘包绕全屏（外沿实色半透、内沿渐隐至 0），并叠加少量外框亮线烘托紧张氛围。
	_draw_edge_band(
		PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w - band, band), Vector2(band, band)]),
		base_rgb, clear_col
	)
	_draw_edge_band(
		PackedVector2Array([Vector2(0.0, h), Vector2(w, h), Vector2(w - band, h - band), Vector2(band, h - band)]),
		base_rgb, clear_col
	)
	_draw_edge_band(
		PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0, h), Vector2(band, h - band), Vector2(band, band)]),
		base_rgb, clear_col
	)
	_draw_edge_band(
		PackedVector2Array([Vector2(w, 0.0), Vector2(w, h), Vector2(w - band, h - band), Vector2(w - band, band)]),
		base_rgb, clear_col
	)
	var rim_col := Color(base_rgb.r, base_rgb.g, base_rgb.b, alpha * 0.65)
	draw_rect(Rect2(Vector2.ZERO, sz), rim_col, false, 3.0)


func _draw_edge_band(pts: PackedVector2Array, outer_col: Color, inner_col: Color) -> void:
	draw_polygon(pts, PackedColorArray([outer_col, outer_col, inner_col, inner_col]))
