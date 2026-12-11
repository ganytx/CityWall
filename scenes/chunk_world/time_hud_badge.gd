extends PanelContainer
## 右侧 HUD 昼夜时钟徽章：展示世界天数、24 小时制时刻、昼夜阶段与像素太阳/弯月图标。

var _day_count: int = 1
var _clock_text: String = "08:00"
var _phase_label: String = "清晨"
var _is_day: bool = true
var _hour_float: float = 8.0
var _time_scale: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_time_display(day_count: int, clock_text: String, phase_label: String, is_day: bool, hour_float: float, p_time_scale: float) -> void:
	var dirty := (
		day_count != _day_count
		or clock_text != _clock_text
		or phase_label != _phase_label
		or is_day != _is_day
		or not is_equal_approx(p_time_scale, _time_scale)
		or absf(hour_float - _hour_float) >= 0.05
	)
	if not dirty:
		return
	_day_count = day_count
	_clock_text = clock_text
	_phase_label = phase_label
	_is_day = is_day
	_hour_float = hour_float
	_time_scale = p_time_scale
	queue_redraw()


func _draw() -> void:
	var cx := 12.0
	var cy := 10.5
	if _is_day:
		var near_horizon := _hour_float < 7.5 or _hour_float > 18.0
		var sun_core := Color(1.0, 0.72, 0.34, 1.0) if near_horizon else Color(1.0, 0.90, 0.36, 1.0)
		var ray_c := Color(1.0, 0.62, 0.28, 0.90) if near_horizon else Color(1.0, 0.86, 0.42, 0.85)
		draw_rect(Rect2(cx - 3.0, cy - 3.0, 6.0, 6.0), sun_core)
		draw_rect(Rect2(cx - 1.0, cy - 5.5, 2.0, 2.0), ray_c)
		draw_rect(Rect2(cx - 1.0, cy + 3.5, 2.0, 2.0), ray_c)
		draw_rect(Rect2(cx - 5.5, cy - 1.0, 2.0, 2.0), ray_c)
		draw_rect(Rect2(cx + 3.5, cy - 1.0, 2.0, 2.0), ray_c)
	else:
		# 弯月与微星图标。
		draw_circle(Vector2(cx, cy), 4.4, Color(0.74, 0.86, 1.0, 1.0))
		draw_circle(Vector2(cx + 2.2, cy - 1.4), 3.6, Color(0.075, 0.108, 0.125, 1.0))
		draw_rect(Rect2(cx + 3.2, cy - 4.5, 1.5, 1.5), Color(0.88, 0.94, 1.0, 0.92))

	var font := ThemeDB.fallback_font
	if font == null:
		return
	var clock_color := Color(0.98, 0.94, 0.78, 1.0) if _is_day else Color(0.74, 0.88, 1.0, 1.0)
	draw_string(font, Vector2(22.0, 14.5), _clock_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, clock_color)

	if not is_equal_approx(_time_scale, 1.0):
		var speed_text := "×%d" % int(round(_time_scale))
		var speed_w := font.get_string_size(speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		draw_string(font, Vector2(size.x - speed_w - 5.0, 13.5), speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.96, 0.78, 0.36, 1.0))

	var sub_text := "第%d天 · %s(%s)" % [_day_count, _phase_label, "昼" if _is_day else "夜"]
	var sub_color := Color(0.84, 0.88, 0.78, 0.95) if _is_day else Color(0.64, 0.78, 0.94, 0.95)
	draw_string(font, Vector2(6.0, 28.0), sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, sub_color)
