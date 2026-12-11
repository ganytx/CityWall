extends Node2D
## 位置取世界内已经确认的动作产生点，听者随玩家脚点。场景退出或暂停时随世界处理。
## 使用固定大小的播放器池，多个机枪同时开火时也不在场景树中不断创建节点。

enum Cue { PLACE, PICKUP, MINING, TURRET }

const STREAMS: Array[AudioStream] = [
	preload("res://assets/audio/placement.ogg"),
	preload("res://assets/audio/item_pickup.wav"),
	preload("res://assets/audio/pickaxe_hit.wav"),
	preload("res://assets/audio/turret_shot.wav"),
]
const MAX_VOICES: int = 8

## 以显示坐标像素计量。超出这一距离的音效直接跳过，不占用播放器。
@export_range(64.0, 1280.0, 32.0) var audible_range_px: float = 640.0
@export_range(-60.0, 0.0, 1.0) var placement_volume_db: float = -12.0
@export_range(-60.0, 0.0, 1.0) var pickup_volume_db: float = -16.0
@export_range(-60.0, 0.0, 1.0) var mining_volume_db: float = -15.0
@export_range(-60.0, 0.0, 1.0) var turret_volume_db: float = -18.0

var _listener: AudioListener2D
var _voices: Array[AudioStreamPlayer2D] = []


func _ready() -> void:
	for i in range(MAX_VOICES):
		var voice := AudioStreamPlayer2D.new()
		voice.name = "Voice%d" % i
		add_child(voice)
		_voices.append(voice)


func set_listener(listener: AudioListener2D) -> void:
	_listener = listener
	_listener.make_current()


## source_view 是跟玩家碰撞一致的局部显示坐标。用同一个听者进行范围裁剪和立体声定位。
func play_at(cue: Cue, source_view: Vector2) -> void:
	if _listener == null or to_global(source_view).distance_squared_to(_listener.global_position) >= audible_range_px * audible_range_px:
		return
	for voice in _voices:
		if voice.playing:
			continue
		voice.position = source_view
		voice.max_distance = audible_range_px
		voice.volume_db = _volume_for(cue)
		voice.stream = STREAMS[cue]
		voice.play()
		return


## 传送、复活或重新投影时，之前的局部坐标失效。结束这些短音效，避免它们跳到错误的位置。
func stop_all() -> void:
	for voice in _voices:
		voice.stop()


func _volume_for(cue: Cue) -> float:
	match cue:
		Cue.PLACE:
			return placement_volume_db
		Cue.PICKUP:
			return pickup_volume_db
		Cue.MINING:
			return mining_volume_db
		_:
			return turret_volume_db
