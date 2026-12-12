extends Node
## 全局动态伴奏管理器：
## - 按场景（开始界面 / 世界）、昼夜时段与脚下生态映射曲池：
##   OP = 开始界面；A = 森林/平原白天；C = 雪原白天；D = 沙漠白天；N = 全部生态夜晚。
## - 采用「长段留白 + 低/中等概率触发 + 平滑渐入 + 播完回静 + 切换平滑渐弱」机制。
## - 单曲均配置独立 gain_db 补偿（基于实测响度），保证不同来源曲目响度大致统一。

enum Context {
	NONE,
	MENU,
	DAY_TEMPERATE,
	DAY_SNOW,
	DAY_DESERT,
	NIGHT,
}

## 全局伴奏总微调（dB）。想整体调大或调小全部背景音乐时只需改这一个值。
const MASTER_VOLUME_DB: float = 0.0
const SILENT_DB: float = -80.0

## 淡入淡出与生态切换防抖时长（秒）。
const MENU_INITIAL_SILENCE_SECONDS: float = 1.2
const MENU_POST_SILENCE_MIN: float = 30.0
const MENU_POST_SILENCE_MAX: float = 55.0
const MENU_FADE_IN_SECONDS: float = 2.6

const INITIAL_WORLD_SILENCE_MIN: float = 22.0
const INITIAL_WORLD_SILENCE_MAX: float = 48.0
const POST_TRACK_SILENCE_MIN: float = 65.0
const POST_TRACK_SILENCE_MAX: float = 125.0
const POST_INTERRUPT_SILENCE_MIN: float = 24.0
const POST_INTERRUPT_SILENCE_MAX: float = 50.0
const ROLL_INTERVAL_MIN: float = 18.0
const ROLL_INTERVAL_MAX: float = 30.0

const FADE_IN_SECONDS: float = 3.2
const FADE_OUT_SECONDS: float = 2.6
const NATURAL_END_FADE_OUT_SECONDS: float = 3.0
## 预留混音缓冲提前量，确保自然曲尾渐出在最后一个采样点前已完整归静到 SILENT_DB。
const NATURAL_END_BUFFER_LEAD_SECONDS: float = 0.08
const SCENE_FADE_OUT_SECONDS: float = 1.8
const OVERLAY_FADE_OUT_SECONDS: float = 1.2
## 开始菜单弹窗只压低当前 OP 的线性振幅，过渡时间沿用覆盖层的 1.2 秒。
const MENU_DIALOG_VOLUME: float = 1.0 / 3.0
const ENTER_WORLD_FADE_OUT_SECONDS: float = 0.95
## 单帧最大步进时间，避免切换场景或读盘瞬间单帧耗时过长导致渐入/渐出被直接跳过。
const MAX_FADE_STEP_SECONDS: float = 0.05
## 在森林/雪地/沙漠边界来回迈步时防抖，避免短时误切导致刚响起的音乐立即淡出。
const BIOME_DEBOUNCE_SECONDS: float = 2.0
const DAY_NIGHT_DEBOUNCE_SECONDS: float = 0.4

## 与 ChunkGenerator.BiomeId 对应，避免 MusicManager 强耦合 ChunkGenerator 脚本加载顺序。
const BIOME_FOREST: int = 0
const BIOME_PLAINS: int = 1
const BIOME_SNOW: int = 2
const BIOME_DESERT: int = 3

## 各个上下文触发一首伴奏的概率（安静留白期过后每次判定间隔抽选一次）。
const CONTEXT_TRIGGER_CHANCE := {
	Context.MENU: 0.70,
	Context.DAY_TEMPERATE: 0.38, # 平原 / 森林白天：中等概率
	Context.DAY_SNOW: 0.38,      # 雪原白天：中等概率
	Context.DAY_DESERT: 0.15,    # 沙漠白天：低概率
	Context.NIGHT: 0.45,         # 夜晚整体偏安静，触发后主要播夜之森，极少进入异次元空间
}

## 全曲库定义与单曲音量补偿（gain_db）：
## 以 ~ -21 dB 有效响度为统一听感基准，压低偏响曲目、适当抬高轻柔曲目，避免炸耳或听不见。
const TRACK_POOLS := {
	Context.MENU: [
		{"path": "res://assets/audio/music/Peritune_Glistening_Ripples.mp3", "gain_db": -4.5, "weight": 1.0},
	],
	Context.DAY_TEMPERATE: [
		{"path": "res://assets/audio/music/a_quiet_forest.mp3", "gain_db": 3.5, "weight": 1.0},
		{"path": "res://assets/audio/music/a_rainwalk.mp3", "gain_db": -8.5, "weight": 1.0},
		{"path": "res://assets/audio/music/a_soft_day_2.mp3", "gain_db": -10.0, "weight": 1.0},
		{"path": "res://assets/audio/music/a_wish.mp3", "gain_db": -9.0, "weight": 1.0},
	],
	Context.DAY_SNOW: [
		{"path": "res://assets/audio/music/c_pale_warmth.mp3", "gain_db": -6.0, "weight": 1.0},
		{"path": "res://assets/audio/music/c_peaceful_forest.ogg", "gain_db": -9.542425, "weight": 1.0},  # 替换曲目并加上 20 × log10(1/3)，线性音量降至原曲的三分之一。
		{"path": "res://assets/audio/music/c_yasashii_yuki.mp3", "gain_db": -3.0, "weight": 1.0},
	],
	Context.DAY_DESERT: [
		{"path": "res://assets/audio/music/d_an_oasis_settlement.mp3", "gain_db": -3.5, "weight": 1.0},
	],
	Context.NIGHT: [
		{"path": "res://assets/audio/music/n_yoru_no_mori.mp3", "gain_db": -6.0, "weight": 4.0},    # 夜之森：大概率 (~80%)，再降 -3 dB 保持夜晚轻柔
		{"path": "res://assets/audio/music/n_ijigen_kuukan.wav", "gain_db": -14.542425, "weight": 1.0},  # 异次元空间沿用约 20% 权重，原 -5 dB 加上 20 × log10(1/3)，线性音量降至原来的三分之一。
	],
}

class MusicChannel:
	extends RefCounted
	var player: AudioStreamPlayer
	var base_gain_db: float = 0.0
	# 单独保存弹窗倍率，切场时旧曲保持当前倍率淡出，下一首不会继承。
	var dialog_amp: float = 1.0
	var fade_amp: float = 0.0
	var fade_start_amp: float = 0.0
	var fade_target_amp: float = 0.0
	var fade_elapsed: float = 0.0
	var fade_duration: float = 0.0
	var fading: bool = false
	var track_path: String = ""
	var track_length: float = 0.0
	var natural_end_fading: bool = false

var _channels: Array[MusicChannel] = []
var _active_index: int = -1
var _stream_cache: Dictionary[String, AudioStream] = {}
var _rng := RandomNumberGenerator.new()

var _context: Context = Context.NONE
var _pending_context: Context = Context.NONE
var _pending_context_timer: float = -1.0
var _in_world: bool = false

var _silence_timer: float = -1.0
var _menu_first_play_pending: bool = false
var _overlay_muted: bool = false
var _menu_dialog_open := false
var _last_track_by_context: Dictionary[int, String] = {}


func _ready() -> void:
	# 切场景或游戏暂停时保持运行，确保淡出动画不会中途冻结或被跳过。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for i in range(2):
		var ch := MusicChannel.new()
		ch.player = AudioStreamPlayer.new()
		ch.player.name = "MusicChannel%d" % i
		ch.player.volume_db = SILENT_DB
		ch.player.finished.connect(_on_channel_finished.bind(i))
		add_child(ch.player)
		_channels.append(ch)


func _process(delta: float) -> void:
	_check_natural_end_fades()
	_step_fades(delta)

	if _context == Context.NONE:
		return

	# 处理生态/昼夜防抖切换（菜单上下文不做防抖；世界暂停时冻结防抖倒计时）。
	var world_paused: bool = _in_world and get_tree().paused
	if _pending_context_timer >= 0.0 and not world_paused:
		_pending_context_timer -= delta
		if _pending_context_timer <= 0.0:
			_pending_context_timer = -1.0
			_apply_context_transition(_pending_context)

	# 已有曲目正在播放或渐入时，不做留白抽选（渐弱退场结束后自然恢复抽选计时）。
	if _is_active_channel_busy():
		return

	if world_paused or _overlay_muted:
		return

	if _silence_timer > 0.0:
		_silence_timer -= delta
		return

	# 首次进入开始界面：短暂停顿后直接淡入主题曲；其余时刻按概率抽选，留白与随机感更自然。
	if _context == Context.MENU and _menu_first_play_pending:
		_menu_first_play_pending = false
		if not _start_random_track_for_context(_context, MENU_FADE_IN_SECONDS):
			_schedule_roll_interval()
		return

	var trigger_chance: float = float(CONTEXT_TRIGGER_CHANCE.get(_context, 0.0))
	if trigger_chance > 0.0 and _rng.randf() <= trigger_chance:
		var fade_in: float = MENU_FADE_IN_SECONDS if _context == Context.MENU else FADE_IN_SECONDS
		if _start_random_track_for_context(_context, fade_in):
			return

	_schedule_roll_interval()


## 进入开始界面时调用：淡出原有世界伴奏，随后在短停顿后渐入 OP 伴奏。
func enter_menu() -> void:
	_menu_dialog_open = false
	_in_world = false
	_overlay_muted = false
	_pending_context = Context.MENU
	_pending_context_timer = -1.0
	if _context == Context.MENU and _is_active_channel_busy():
		return
	if _active_index >= 0 and _channels[_active_index].player.playing:
		_fade_out_channel(_active_index, SCENE_FADE_OUT_SECONDS)
		_active_index = -1
	_context = Context.MENU
	_menu_first_play_pending = true
	_silence_timer = MENU_INITIAL_SILENCE_SECONDS


## 进入区块世界时调用：淡出 OP 伴奏，开始一段安静的探索留白。
func enter_world() -> void:
	_in_world = true
	_overlay_muted = false
	_menu_first_play_pending = false
	_pending_context = Context.NONE
	_pending_context_timer = -1.0
	if _active_index >= 0 and _channels[_active_index].player.playing:
		_fade_out_channel(_active_index, SCENE_FADE_OUT_SECONDS)
		_active_index = -1
	_context = Context.DAY_TEMPERATE
	_silence_timer = _rng.randf_range(INITIAL_WORLD_SILENCE_MIN, INITIAL_WORLD_SILENCE_MAX)


## 世界每帧根据玩家脚下生态与昼夜阶段同步曲池上下文。
func update_world_context(biome_id: int, is_daytime: bool) -> void:
	if not _in_world:
		return
	var desired: Context = _context_for_world(biome_id, is_daytime)
	if desired == _context:
		_pending_context = Context.NONE
		_pending_context_timer = -1.0
		return
	if desired != _pending_context:
		_pending_context = desired
		var was_night: bool = (_context == Context.NIGHT)
		var will_night: bool = (desired == Context.NIGHT)
		_pending_context_timer = DAY_NIGHT_DEBOUNCE_SECONDS if was_night != will_night else BIOME_DEBOUNCE_SECONDS


## 检查当前是否仍有任意通道处于播放中。
func has_playing_audio() -> bool:
	for ch in _channels:
		if ch.player.playing:
			return true
	return false


## 切换场景或重载世界前调用：立即平滑淡出所有在播伴奏并挂起新抽选。
func fade_out_for_transition(duration: float = SCENE_FADE_OUT_SECONDS) -> void:
	_overlay_muted = false
	_pending_context = Context.NONE
	_pending_context_timer = -1.0
	_context = Context.NONE
	_in_world = false
	_silence_timer = 999.0
	fade_out_current(duration)


## 菜单弹窗保留播放位置和原来的抽曲时钟。切场、暂停和世界地图仍走各自的淡出入口。
func set_menu_dialog_open(opened: bool) -> void:
	if _context == Context.MENU:
		_menu_dialog_open = opened


## 打开暂停菜单或世界大地图时，平滑淡出伴奏并冻结留白开播。
func fade_out_for_overlay(duration: float = OVERLAY_FADE_OUT_SECONDS) -> void:
	_overlay_muted = true
	_menu_first_play_pending = false
	fade_out_current(duration)


## 关闭暂停菜单或世界大地图时，解除静音锁定并保留一段温和留白后恢复抽选。
func release_overlay_mute() -> void:
	if not _overlay_muted:
		return
	_overlay_muted = false
	if _context == Context.MENU:
		_silence_timer = _rng.randf_range(MENU_POST_SILENCE_MIN * 0.4, MENU_POST_SILENCE_MIN)
	elif _context != Context.NONE:
		_silence_timer = _rng.randf_range(POST_INTERRUPT_SILENCE_MIN, POST_INTERRUPT_SILENCE_MAX)


## 等待正在播放的伴奏平滑渐出完全归静后再继续（用于开始界面切入世界前平滑切断 OP）。
func fade_out_for_transition_and_wait(duration: float = ENTER_WORLD_FADE_OUT_SECONDS) -> void:
	var had_audio: bool = has_playing_audio()
	fade_out_for_transition(duration)
	if not had_audio:
		return
	var timeout_ms: int = int(ceilf((maxf(duration, 0.05) + 0.5) * 1000.0))
	var start_ms: int = Time.get_ticks_msec()
	while has_playing_audio():
		if Time.get_ticks_msec() - start_ms >= timeout_ms:
			for i in range(_channels.size()):
				_channels[i].fading = false
				_channels[i].fade_amp = 0.0
				_channels[i].player.stop()
				_channels[i].player.volume_db = SILENT_DB
			_active_index = -1
			break
		if not is_inside_tree():
			break
		await get_tree().process_frame


## 仅淡出当前正在播放的伴奏（例如主基地被毁触发 Game Over 时）。
func fade_out_current(duration: float = FADE_OUT_SECONDS) -> void:
	for i in range(_channels.size()):
		if _channels[i].player.playing:
			_fade_out_channel(i, duration)
	_active_index = -1


static func _context_for_world(biome_id: int, is_daytime: bool) -> Context:
	if not is_daytime:
		return Context.NIGHT
	match biome_id:
		BIOME_SNOW:
			return Context.DAY_SNOW
		BIOME_DESERT:
			return Context.DAY_DESERT
		_:
			return Context.DAY_TEMPERATE


func _apply_context_transition(next_context: Context) -> void:
	if next_context == Context.NONE or next_context == _context:
		return
	_context = next_context
	if _active_index >= 0 and _channels[_active_index].player.playing:
		# 旧曲目属于另一曲池（如白天切夜晚或进入不同生态）：渐弱退场后留白，再重新偶发新曲。
		_fade_out_channel(_active_index, FADE_OUT_SECONDS)
		_active_index = -1
		_silence_timer = _rng.randf_range(POST_INTERRUPT_SILENCE_MIN, POST_INTERRUPT_SILENCE_MAX)
	elif _silence_timer > POST_INTERRUPT_SILENCE_MAX:
		# 刚进入新氛围时适当缩短过长的余下留白，保持"换区域偶遇新曲"的新鲜感。
		_silence_timer = _rng.randf_range(POST_INTERRUPT_SILENCE_MIN, POST_INTERRUPT_SILENCE_MAX)


func _is_active_channel_busy() -> bool:
	if _active_index < 0 or _active_index >= _channels.size():
		return false
	var ch: MusicChannel = _channels[_active_index]
	return ch.player.playing or (ch.fading and ch.fade_target_amp > 0.0)


func _schedule_roll_interval() -> void:
	_silence_timer = _rng.randf_range(ROLL_INTERVAL_MIN, ROLL_INTERVAL_MAX)


func _start_random_track_for_context(ctx: Context, fade_in_seconds: float) -> bool:
	var pool: Array = TRACK_POOLS.get(ctx, [])
	if pool.is_empty():
		return false
	var chosen: Dictionary = _pick_weighted_track(ctx, pool)
	var track_path: String = String(chosen.get("path", ""))
	if track_path.is_empty():
		return false
	var stream: AudioStream = _get_or_load_stream(track_path)
	if stream == null:
		return false

	var length: float = maxf(stream.get_length(), 0.0)
	var effective_fade_in: float = fade_in_seconds
	if length > 0.0:
		effective_fade_in = minf(fade_in_seconds, maxf(length * 0.4, 0.05))

	var ch_idx: int = _pick_free_channel_index()
	var ch: MusicChannel = _channels[ch_idx]
	ch.player.stop()
	ch.player.stream = stream
	ch.track_path = track_path
	ch.track_length = length
	ch.natural_end_fading = false
	ch.dialog_amp = MENU_DIALOG_VOLUME if ctx == Context.MENU and _menu_dialog_open else 1.0
	ch.base_gain_db = float(chosen.get("gain_db", 0.0)) + MASTER_VOLUME_DB
	ch.fade_amp = 0.0001
	ch.fade_start_amp = 0.0001
	ch.fade_target_amp = 1.0
	ch.fade_elapsed = 0.0
	ch.fade_duration = maxf(effective_fade_in, 0.05)
	ch.fading = true
	ch.player.volume_db = SILENT_DB
	ch.player.play()

	_active_index = ch_idx
	_last_track_by_context[int(ctx)] = track_path
	return true


func _pick_weighted_track(ctx: Context, pool: Array) -> Dictionary:
	if pool.size() == 1:
		return pool[0] as Dictionary

	var has_skewed_weights: bool = false
	var first_weight: float = float((pool[0] as Dictionary).get("weight", 1.0))
	for item in pool:
		var entry: Dictionary = item as Dictionary
		if not is_equal_approx(float(entry.get("weight", 1.0)), first_weight):
			has_skewed_weights = true
			break

	var last_path: String = String(_last_track_by_context.get(int(ctx), ""))
	var candidates: Array = []
	for item in pool:
		var entry: Dictionary = item as Dictionary
		# 权重均等的曲池（如 A/C）避免连续两首相同；存在大小概率区分的曲池（如 N 夜景）严格按原权重抽选。
		if has_skewed_weights or String(entry.get("path", "")) != last_path:
			candidates.append(entry)
	if candidates.is_empty():
		candidates = pool

	var total_weight: float = 0.0
	for item in candidates:
		var entry: Dictionary = item as Dictionary
		total_weight += maxf(float(entry.get("weight", 0.0)), 0.0)
	if total_weight <= 0.0:
		return candidates[0] as Dictionary

	var roll: float = _rng.randf() * total_weight
	var acc: float = 0.0
	for item in candidates:
		var entry: Dictionary = item as Dictionary
		acc += maxf(float(entry.get("weight", 0.0)), 0.0)
		if roll <= acc:
			return entry
	return candidates[candidates.size() - 1] as Dictionary


func _pick_free_channel_index() -> int:
	for i in range(_channels.size()):
		if i != _active_index and not _channels[i].player.playing:
			return i
	return 0 if _active_index != 0 else 1


func _get_or_load_stream(res_path: String) -> AudioStream:
	if _stream_cache.has(res_path):
		return _stream_cache[res_path]
	var stream: AudioStream = null
	if ResourceLoader.exists(res_path):
		stream = ResourceLoader.load(res_path) as AudioStream
	# 兼容新替换但尚未由编辑器生成 .import 的 .ogg 资源，避免首次启动缺播。
	if stream == null and res_path.to_lower().ends_with(".ogg"):
		stream = AudioStreamOggVorbis.load_from_file(res_path)
		if stream == null:
			stream = AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(res_path))
	if stream == null:
		push_warning("MusicManager: 无法加载伴奏资源 %s" % res_path)
		return null
	_stream_cache[res_path] = stream
	return stream


## 在任何在播曲目接近曲尾时提前启动平滑渐出，确保自然播完同样柔和收尾。
func _check_natural_end_fades() -> void:
	for i in range(_channels.size()):
		var ch: MusicChannel = _channels[i]
		if not ch.player.playing or ch.track_length <= 0.0 or ch.natural_end_fading:
			continue
		if ch.fading and ch.fade_target_amp <= 0.0002:
			continue
		var remaining: float = ch.track_length - ch.player.get_playback_position()
		var end_fade: float = minf(NATURAL_END_FADE_OUT_SECONDS, maxf(ch.track_length * 0.4, 0.15))
		if remaining <= end_fade:
			ch.natural_end_fading = true
			_fade_out_channel(i, maxf(remaining - NATURAL_END_BUFFER_LEAD_SECONDS, 0.15))


func _fade_out_channel(idx: int, duration: float) -> void:
	if idx < 0 or idx >= _channels.size():
		return
	var ch: MusicChannel = _channels[idx]
	if not ch.player.playing:
		ch.fading = false
		ch.fade_amp = 0.0
		ch.natural_end_fading = false
		ch.track_length = 0.0
		return
	ch.fade_start_amp = maxf(ch.fade_amp, 0.0001)
	ch.fade_target_amp = 0.0
	ch.fade_elapsed = 0.0
	ch.fade_duration = maxf(duration, 0.05)
	ch.fading = true


func _step_fades(delta: float) -> void:
	for i in range(_channels.size()):
		var ch: MusicChannel = _channels[i]
		# 只让菜单当前轨跟随弹窗。快速反向开关从现值折返，不能反复乘 1/3。
		var previous_amp := ch.dialog_amp
		if _context == Context.MENU and i == _active_index:
			var target_amp := MENU_DIALOG_VOLUME if _menu_dialog_open else 1.0
			var step := minf(delta, MAX_FADE_STEP_SECONDS) * (1.0 - MENU_DIALOG_VOLUME) / OVERLAY_FADE_OUT_SECONDS
			ch.dialog_amp = move_toward(ch.dialog_amp, target_amp, step)
		if not ch.fading:
			if previous_amp != ch.dialog_amp and ch.player.playing:
				_apply_channel_volume(ch)
			continue
		ch.fade_elapsed += minf(delta, MAX_FADE_STEP_SECONDS)
		var t: float = clampf(ch.fade_elapsed / maxf(ch.fade_duration, 0.001), 0.0, 1.0)
		# 使用平滑曲线使人耳听到的音量过渡更柔和自然。
		var eased: float = t * t * (3.0 - 2.0 * t)
		ch.fade_amp = lerpf(ch.fade_start_amp, ch.fade_target_amp, eased)
		_apply_channel_volume(ch)
		if t >= 1.0:
			ch.fading = false
			if ch.fade_target_amp <= 0.0002:
				var was_natural_end: bool = ch.natural_end_fading
				ch.natural_end_fading = false
				ch.track_length = 0.0
				ch.player.stop()
				ch.player.volume_db = SILENT_DB
				ch.fade_amp = 0.0
				if _active_index == i:
					_active_index = -1
					if was_natural_end:
						_schedule_post_track_silence()


## 淡入淡出和弹窗衰减相互独立，统一换算到 Godot 的分贝属性。
func _apply_channel_volume(ch: MusicChannel) -> void:
	if ch.fade_amp <= 0.0002:
		ch.player.volume_db = SILENT_DB
	else:
		ch.player.volume_db = ch.base_gain_db + linear_to_db(ch.fade_amp * ch.dialog_amp)


func _schedule_post_track_silence() -> void:
	if _context == Context.MENU:
		_silence_timer = _rng.randf_range(MENU_POST_SILENCE_MIN, MENU_POST_SILENCE_MAX)
	elif _context != Context.NONE:
		_silence_timer = _rng.randf_range(POST_TRACK_SILENCE_MIN, POST_TRACK_SILENCE_MAX)


func _on_channel_finished(idx: int) -> void:
	if idx < 0 or idx >= _channels.size():
		return
	var ch: MusicChannel = _channels[idx]
	ch.fading = false
	ch.natural_end_fading = false
	ch.track_length = 0.0
	ch.fade_amp = 0.0
	ch.player.volume_db = SILENT_DB
	if _active_index == idx:
		_active_index = -1
		_schedule_post_track_silence()
