extends Node
## 菜单和世界界面使用同一声道。暂停时界面仍能响应，因此这个播放器始终处理。

const CLICK := preload("res://assets/audio/ui_click.ogg")
const CLICK_VOLUME_DB: float = -15.0

var _click_player := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_click_player.stream = CLICK
	_click_player.volume_db = CLICK_VOLUME_DB
	_click_player.max_polyphony = 2
	add_child(_click_player)
	# 主场景在自动加载之后进入树。背包及配方临时生成的按钮也走这条入口。
	get_tree().node_added.connect(_watch_button)


func _watch_button(node: Node) -> void:
	var button := node as BaseButton
	if button != null and not button.pressed.is_connected(play_click):
		button.pressed.connect(play_click)


## 普通按钮和手工处理鼠标的快捷栏共用这条入口。
func play_click() -> void:
	_click_player.play()
