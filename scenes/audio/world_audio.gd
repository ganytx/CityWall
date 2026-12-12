extends Node2D
## 位置取世界内已经确认的动作产生点，听者随玩家脚点。场景退出或暂停时随世界处理。
## 使用固定大小的播放器池，多个机枪同时开火时也不在场景树中不断创建节点。
## 脚步播放器每次只接收一步，停步保留本步尾音，暂停及场景迁移时单独清理。

const AudioWavLoader = preload("res://scenes/audio/audio_wav_loader.gd")

enum Cue { PLACE, PICKUP, MINING, TURRET }

## 拾取物品不再发声（PICKUP 位留空占位，保持原有枚举序数兼容）。
const CUE_PATHS: Array[String] = [
	"res://assets/audio/placement.wav",
	"",
	"res://assets/audio/pickaxe_hit.wav",
	"res://assets/audio/turret_shot.wav",
]
const FOOTSTEP_PATH := "res://assets/audio/footstep.wav"
## footstep.wav 含五段等长的落脚声。只在初始化时切片，移动过程不读文件。
const FOOTSTEP_COUNT := 5
const MAX_VOICES: int = 8
const PITCH_JITTER: float = 0.05

## 以显示坐标像素计量。超出这一距离的音效直接跳过，不占用播放器。
@export_range(64.0, 1280.0, 32.0) var audible_range_px: float = 640.0
@export_range(-60.0, 6.0, 0.5) var placement_volume_db: float = -4.0
@export_range(-60.0, 6.0, 0.5) var pickup_volume_db: float = -80.0
@export_range(-60.0, 6.0, 0.5) var mining_volume_db: float = -5.0
@export_range(-60.0, 6.0, 0.5) var turret_volume_db: float = -6.5
## 脚步声在原有基础上音量再降一半（-12 dB）、以 1.5 倍速播放，并锁定单声道严禁重叠。
@export_range(-60.0, 6.0, 0.5) var footstep_volume_db: float = -12.0
@export_range(0.5, 4.0, 0.1) var footstep_pitch_scale: float = 1.5

var _listener: AudioListener2D
var _voices: Array[AudioStreamPlayer2D] = []
var _streams: Array[AudioStream] = []
var _footstep_player := AudioStreamPlayer.new()
var _steps: Array[AudioStreamWAV] = []
var _next_step := 0
var _walking: bool = false


func _ready() -> void:
	for path in CUE_PATHS:
		_streams.append(AudioWavLoader.load_wav(path) if not path.is_empty() else null)
	_prepare_steps()
	_footstep_player.name = "FootstepPlayer"
	_footstep_player.max_polyphony = 1
	_footstep_player.volume_db = footstep_volume_db
	_footstep_player.pitch_scale = footstep_pitch_scale
	_footstep_player.finished.connect(_on_footstep_finished)
	add_child(_footstep_player)

	for i in range(MAX_VOICES):
		var voice := AudioStreamPlayer2D.new()
		voice.name = "Voice%d" % i
		add_child(voice)
		_voices.append(voice)


func set_listener(listener: AudioListener2D) -> void:
	_listener = listener
	_listener.make_current()


## 保留原录音的五种音色。导入设置关闭压缩，按完整 PCM 帧而非字节均分，
## 避免在左右声道之间切断。音频格式不符时不把压缩字节误播为 PCM。
func _prepare_steps() -> void:
	var source := AudioWavLoader.load_pcm16(FOOTSTEP_PATH)
	if source == null:
		push_warning("footstep.wav 需要 16-bit PCM，请检查导入设置 compress/mode=0")
		return
	var pcm := source.data
	var frame_bytes := 4 if source.stereo else 2
	if pcm.is_empty() or pcm.size() % (FOOTSTEP_COUNT * frame_bytes) != 0:
		push_warning("footstep.wav 无法按完整采样帧等分")
		return
	@warning_ignore("integer_division")
	var step_bytes := pcm.size() / FOOTSTEP_COUNT
	for i in range(FOOTSTEP_COUNT):
		var clip := AudioStreamWAV.new()
		clip.format = source.format
		clip.mix_rate = source.mix_rate
		clip.stereo = source.stereo
		clip.loop_mode = AudioStreamWAV.LOOP_DISABLED
		clip.data = pcm.slice(i * step_bytes, (i + 1) * step_bytes)
		_steps.append(clip)


## 松键或顶墙只取消续播。短暂停步又起走时等待原声结束，避免叠音或截断。
func set_walking(active: bool) -> void:
	_walking = active
	if active:
		_play_next_step()


func _play_next_step() -> void:
	if not _walking or _steps.is_empty() or _footstep_player.playing:
		return
	_footstep_player.stream = _steps[_next_step]
	_next_step = (_next_step + 1) % _steps.size()
	_footstep_player.volume_db = footstep_volume_db
	_footstep_player.pitch_scale = footstep_pitch_scale
	_footstep_player.play()


## 暂停、开地图时立即清掉未播完的声音，避免解除暂停后才听到旧脚步。
func stop_walking() -> void:
	_walking = false
	_footstep_player.stop()


## source_view 是跟玩家碰撞一致的局部显示坐标。用同一个听者进行范围裁剪和立体声定位。
func play_at(cue: Cue, source_view: Vector2) -> void:
	var cue_idx: int = int(cue)
	if cue_idx < 0 or cue_idx >= _streams.size():
		return
	var stream: AudioStream = _streams[cue_idx]
	if stream == null:
		return
	if _listener == null or to_global(source_view).distance_squared_to(_listener.global_position) >= audible_range_px * audible_range_px:
		return
	for voice in _voices:
		if voice.playing:
			continue
		voice.position = source_view
		voice.max_distance = audible_range_px
		voice.volume_db = _volume_for(cue)
		voice.pitch_scale = randf_range(1.0 - PITCH_JITTER, 1.0 + PITCH_JITTER)
		voice.stream = stream
		voice.play()
		return


## 传送、复活或重新投影时，之前的局部坐标失效。结束这些短音效并停掉脚步声。
func stop_all() -> void:
	stop_walking()
	for voice in _voices:
		voice.stop()


func _on_footstep_finished() -> void:
	_play_next_step()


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
