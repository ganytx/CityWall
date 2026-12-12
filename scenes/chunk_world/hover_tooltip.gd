extends PanelContainer
## 鼠标停留提示窗：在任意游戏对象上静止/停留达到 hover_delay（默认 0.5 秒）后弹出详细信息面板，
## 并自动避让屏幕右/下边缘且持续刷新动态数值。

@export_range(0.1, 2.0, 0.05) var hover_delay: float = 0.5

var _title_label: Label
var _body_label: Label
var _current_key: String = ""
var _elapsed: float = 0.0
var _anchor_mouse := Vector2(-9999.0, -9999.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 20

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 7)
	margin.add_theme_constant_override("margin_right", 7)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	margin.add_child(vbox)

	# 悬停窗由脚本创建，标题和说明直接读取全局木框主题，和地图中的同类提示保持一致。
	_title_label = Label.new()
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", 11)
	_title_label.add_theme_color_override("font_color", get_theme_color(&"accent", &"CityWallSkin"))
	vbox.add_child(_title_label)

	_body_label = Label.new()
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_label.add_theme_font_size_override("font_size", 10)
	_body_label.add_theme_color_override("font_color", get_theme_color(&"paper", &"CityWallSkin"))
	vbox.add_child(_body_label)


func clear_hover() -> void:
	_current_key = ""
	_elapsed = 0.0
	visible = false


func update_hover(
	delta: float,
	mouse_pos: Vector2,
	viewport_size: Vector2,
	target_key: String,
	title: String,
	body: String
) -> void:
	if target_key.is_empty():
		clear_hover()
		return
	if target_key != _current_key:
		_current_key = target_key
		_elapsed = 0.0
		_anchor_mouse = mouse_pos
		visible = false
	elif not visible and mouse_pos.distance_squared_to(_anchor_mouse) > 64.0:
		# 未弹出前鼠标大幅滑动时重新计 0.5 s，保证只有在真正“停留”时出现。
		_elapsed = 0.0
		_anchor_mouse = mouse_pos

	_elapsed += delta
	if _elapsed < hover_delay:
		return

	if _title_label.text != title:
		_title_label.text = title
	if _body_label.text != body:
		_body_label.text = body
	_body_label.visible = not body.is_empty()

	reset_size()
	var panel_size := get_combined_minimum_size()
	var pos := mouse_pos + Vector2(12.0, 12.0)
	if pos.x + panel_size.x > viewport_size.x - 6.0:
		pos.x = maxf(6.0, mouse_pos.x - panel_size.x - 10.0)
	if pos.y + panel_size.y > viewport_size.y - 6.0:
		pos.y = maxf(6.0, mouse_pos.y - panel_size.y - 10.0)
	position = pos.round()
	visible = true
