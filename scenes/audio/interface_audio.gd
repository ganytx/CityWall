extends Node
## 菜单和世界界面使用同一声道。暂停时界面仍能响应，因此这个播放器始终处理。

const AudioWavLoader = preload("res://scenes/audio/audio_wav_loader.gd")
const CLICK_PATH := "res://assets/audio/ui_click.wav"
## 二次元短音效已归一化至约 -12.7 dB 有效 RMS，-6 dB 后与伴奏响度接近且保留清脆不刺耳。
const CLICK_VOLUME_DB: float = -6.0
const CLICK_PITCH_MIN: float = 0.98
const CLICK_PITCH_MAX: float = 1.03

const UPGRADE_PATH := "res://assets/audio/upgrade.wav"
const UPGRADE_VOLUME_DB := -6.0
var _upgrade_player := AudioStreamPlayer.new()
var _click_player := AudioStreamPlayer.new()
var _click_stream: AudioStream


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_click_stream = AudioWavLoader.load_wav(CLICK_PATH)
	_click_player.stream = _click_stream
	_click_player.volume_db = CLICK_VOLUME_DB
	_click_player.max_polyphony = 2
	add_child(_click_player)
	_upgrade_player.stream = AudioWavLoader.load_wav(UPGRADE_PATH)
	_upgrade_player.volume_db = UPGRADE_VOLUME_DB
	add_child(_upgrade_player)
	# 主场景在自动加载之后进入树。背包及配方临时生成的按钮也走这条入口。
	get_tree().node_added.connect(_watch_button)


## 只有等级和库存一起提交成功才播放。失败时保留普通按钮音。
func play_upgrade() -> void:
	if _upgrade_player.stream != null:
		_upgrade_player.play()


func _watch_button(node: Node) -> void:
	var button := node as BaseButton
	if button != null and not button.pressed.is_connected(play_click):
		button.pressed.connect(play_click)


## 普通按钮和手工处理鼠标的快捷栏共用这条入口。
func play_click() -> void:
	if _click_player.stream == null:
		return
	_click_player.pitch_scale = randf_range(CLICK_PITCH_MIN, CLICK_PITCH_MAX)
	_click_player.play()
