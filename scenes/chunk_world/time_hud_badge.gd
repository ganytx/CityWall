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
	# 昼夜各取一张原尺寸像素图。日出和日落使用较暖的同形图标，半像素圆形会使边缘发虚。
	var icon_name := &"moon"
	if _is_day:
		icon_name = &"sunset" if _hour_float < 7.5 or _hour_float > 18.0 else &"sun"
	draw_texture(get_theme_icon(icon_name, &"CityWallSkin"), Vector2(6, 5))
	draw_rect(Rect2(6, 19, maxf(size.x - 12, 0), 1), get_theme_color(&"divider", &"CityWallSkin"))

	var font := ThemeDB.fallback_font
	if font == null:
		return
	var clock_color := get_theme_color(&"accent", &"CityWallSkin") if _is_day else get_theme_color(&"night", &"CityWallSkin")
	draw_string(font, Vector2(22, 15), _clock_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, clock_color)

	if not is_equal_approx(_time_scale, 1.0):
		var speed_text := "×%d" % int(round(_time_scale))
		var speed_w := font.get_string_size(speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		draw_string(font, Vector2(floorf(size.x - speed_w - 5.0), 14), speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, get_theme_color(&"ember", &"CityWallSkin"))

	var sub_text := "第%d天 · %s(%s)" % [_day_count, _phase_label, "昼" if _is_day else "夜"]
	# 表盘以金色标示白昼、浅蓝标示夜晚，下行保留天数和时段。
	var sub_color := get_theme_color(&"paper", &"CityWallSkin") if _is_day else get_theme_color(&"night", &"CityWallSkin")
	draw_string(font, Vector2(6.0, 28.0), sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, sub_color)
