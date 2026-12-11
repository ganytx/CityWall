extends Control
## 主基地被暗影摧毁后弹出的「游戏结束」界面：展示生存天数与击杀数，支持重载上次存档或返回主菜单。

signal reload_save_requested
signal exit_to_menu_requested

@onready var stats_label: Label = $Center/Card/Content/StatsLabel
@onready var reload_btn: Button = $Center/Card/Content/ReloadBtn
@onready var exit_btn: Button = $Center/Card/Content/ExitBtn


func _ready() -> void:
	reload_btn.pressed.connect(func() -> void: reload_save_requested.emit())
	exit_btn.pressed.connect(func() -> void: exit_to_menu_requested.emit())


func open_game_over(world_title: String, day_count: int, clock_str: String, enemies_killed: int) -> void:
	stats_label.text = "%s · 坚守至第 %d 天 %s\n共消灭暗影 %d 只 · 基地核心已陷落" % [world_title, day_count, clock_str, enemies_killed]
	show()
	reload_btn.grab_focus()


func close_game_over() -> void:
	hide()
