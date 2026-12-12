extends RefCounted
## WAV 运行时安全加载器：优先读取已导入的 Godot AudioStream 资源；
## 当新生成 .wav 尚未经过编辑器导入时，直接解析 RIFF/WAVE 头并构造 AudioStreamWAV。


static func load_wav(res_path: String, loop: bool = false) -> AudioStream:
	if ResourceLoader.exists(res_path):
		var imported: Resource = ResourceLoader.load(res_path)
		var stream: AudioStream = imported as AudioStream
		if stream != null:
			var wav_res: AudioStreamWAV = stream as AudioStreamWAV
			if wav_res != null and loop:
				_enable_wav_loop(wav_res)
			return stream
	var parsed: AudioStreamWAV = _parse_wav_file(res_path)
	if parsed != null and loop:
		_enable_wav_loop(parsed)
	return parsed


## 需要按帧切片时使用。编辑器可能仍缓存旧压缩资源，此时优先从原文件恢复 PCM。
## 导出包通常只有导入资源，仍须把源文件的压缩模式设为 Disabled。
static func load_pcm16(res_path: String) -> AudioStreamWAV:
	var wav := load_wav(res_path) as AudioStreamWAV
	if wav != null and wav.format != AudioStreamWAV.FORMAT_16_BITS and FileAccess.file_exists(res_path):
		wav = _parse_wav_file(res_path)
	if wav == null or wav.format != AudioStreamWAV.FORMAT_16_BITS:
		return null
	return wav


static func _enable_wav_loop(wav: AudioStreamWAV) -> void:
	if wav == null or wav.data.is_empty():
		return
	var bytes_per_frame: int = (2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if wav.stereo else 1)
	if bytes_per_frame <= 0:
		return
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	@warning_ignore("integer_division")
	wav.loop_end = wav.data.size() / bytes_per_frame


static func _parse_wav_file(res_path: String) -> AudioStreamWAV:
	var file: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	if file == null:
		push_warning("AudioWavLoader: 无法打开音效文件 %s" % res_path)
		return null
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	if bytes.size() < 44:
		push_warning("AudioWavLoader: WAV 文件长度异常 %s" % res_path)
		return null
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		push_warning("AudioWavLoader: 非 RIFF/WAVE 文件 %s" % res_path)
		return null

	var offset: int = 12
	var audio_format: int = 1
	var channels: int = 1
	var sample_rate: int = 44100
	var bits_per_sample: int = 16
	var pcm_data := PackedByteArray()

	while offset + 8 <= bytes.size():
		var chunk_id: String = bytes.slice(offset, offset + 4).get_string_from_ascii()
		var chunk_size: int = bytes.decode_u32(offset + 4)
		var data_start: int = offset + 8
		if data_start + chunk_size > bytes.size():
			break
		if chunk_id == "fmt " and chunk_size >= 16:
			audio_format = bytes.decode_u16(data_start)
			channels = bytes.decode_u16(data_start + 2)
			sample_rate = int(bytes.decode_u32(data_start + 4))
			bits_per_sample = bytes.decode_u16(data_start + 14)
		elif chunk_id == "data":
			pcm_data = bytes.slice(data_start, data_start + chunk_size)
		offset = data_start + chunk_size + (chunk_size & 1)

	if audio_format != 1 or pcm_data.is_empty():
		push_warning("AudioWavLoader: 仅支持未压缩 PCM WAV (%s)" % res_path)
		return null

	var wav := AudioStreamWAV.new()
	wav.mix_rate = sample_rate
	wav.stereo = channels >= 2
	wav.format = AudioStreamWAV.FORMAT_8_BITS if bits_per_sample == 8 else AudioStreamWAV.FORMAT_16_BITS
	wav.data = pcm_data
	return wav
