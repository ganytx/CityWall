extends Node
## project.godot 的字体同时作为控件默认字体与 ThemeDB.fallback_font，
## 时钟和地图手动绘制的文字也使用它。BMFont 导入默认关闭系统字体补字。
## 首个场景加载前开启补字，让玩家存档名中的生僻字和表情继续可用。


func _ready() -> void:
	var game_font := ThemeDB.fallback_font as FontFile
	if game_font != null and game_font.fixed_size > 0:
		game_font.allow_system_fallback = true
