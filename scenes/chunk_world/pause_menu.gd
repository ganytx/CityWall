extends Control
## 游戏中暂停菜单控制器：提供继续、保存与退出（自动保存并返回开始界面）三个操作。
## 所在的 PauseLayer 设置为 PROCESS_MODE_ALWAYS，确保游戏树暂停后按钮与 ESC 仍可正常响应。

signal resume_requested
signal save_requested
signal exit_to_menu_requested

@onready var world_info_label: Label = $Center/Card/Content/WorldInfoLabel
@onready var status_label: Label = $Center/Card/Content/StatusLabel
@onready var resume_btn: Button = $Center/Card/Content/ResumeBtn
@onready var save_btn: Button = $Center/Card/Content/SaveBtn
@onready var exit_btn: Button = $Center/Card/Content/ExitBtn


func _ready() -> void:
	resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	save_btn.pressed.connect(func() -> void: save_requested.emit())
	exit_btn.pressed.connect(func() -> void: exit_to_menu_requested.emit())
	status_label.hide()


## 打开暂停菜单并显示当前世界名、种子与游戏时刻，同时聚焦「继续」按钮。
func open_menu(world_title: String, world_detail: String) -> void:
	world_info_label.text = "%s\n%s" % [world_title, world_detail]
	status_label.text = ""
	status_label.hide()
	show()
	resume_btn.grab_focus()


## 隐藏暂停菜单并清理状态提示。
func close_menu() -> void:
	status_label.text = ""
	status_label.hide()
	hide()


## 在卡片内反馈手动保存或错误信息；is_error 为 true 时用暖红色提醒。
func show_status(message: String, is_error: bool = false) -> void:
	status_label.text = message
	# 保存结果覆盖默认标签色，成功和失败分别沿用工坊的绿色和红色。
	var col := get_theme_color(&"bad", &"CityWallSkin") if is_error else get_theme_color(&"good", &"CityWallSkin")
	status_label.add_theme_color_override("font_color", col)
	status_label.visible = not message.is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		resume_requested.emit()
