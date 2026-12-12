extends RefCounted
## 一个世界独享一个后台读取器。主线程只投递坐标、取走完成包和取消同格旧读。
## 工作线程不持有 ChunkWorld，不访问场景、物理、纹理或玩家正在修改的区块。

const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const ChunkSave = preload("res://scenes/chunk_world/chunk_save.gd")

class Request:
	var coord: Vector2i
	var for_map: bool
	var cancelled := false
	var data: Generator.Chunk
	var generated := false
	var retrofit := false
	var code: Error = OK
	var message := ""
	var elapsed_usec := 0


var _thread := Thread.new()
var _wake := Semaphore.new()
var _queue_lock := Mutex.new()
var _read_lock := Mutex.new()
var _stopping := false
var _waiting: Array[Request] = []
var _finished: Array[Request] = []
# 该表只由主线程访问。任务从提交到取走全程计入上限，暂停时不会无限堆积结果。
var _pending: Dictionary[Vector2i, Request] = {}
var _reader := ChunkSave.new()
var _generator: Generator


func start(generator: Generator) -> Error:
	_generator = generator
	_generator.cache_macro_samples = true
	_reader.configure_reader(generator.seed_value)
	return _thread.start(_run)


func count() -> int:
	return _pending.size()


func has(coord: Vector2i) -> bool:
	return _pending.has(coord)


func submit(coord: Vector2i, for_map: bool = false) -> void:
	if has(coord):
		return
	var job := Request.new()
	job.coord = coord
	job.for_map = for_map
	_pending[coord] = job
	_queue_lock.lock()
	_waiting.append(job)
	_queue_lock.unlock()
	_wake.post()


## 只有确实要写入同一区块时才与读盘互斥。即使文件刚读完，也会丢弃旧结果。
## 锁不覆盖地形生成，正常移动和轮询从不等待磁盘。
func cancel_read(coord: Vector2i) -> void:
	var job: Request = _pending.get(coord)
	if job == null:
		return
	_read_lock.lock()
	job.cancelled = true
	_read_lock.unlock()


func take_ready() -> Request:
	var job: Request
	_queue_lock.lock()
	if not _finished.is_empty():
		job = _finished.pop_front()
	_queue_lock.unlock()
	if job != null:
		_pending.erase(job.coord)
	return job


## 退出时唤醒休眠线程，只等正在计算的一块结束，不继续清空排队任务。
func stop() -> void:
	if not _thread.is_started():
		return
	_queue_lock.lock()
	_stopping = true
	_queue_lock.unlock()
	_wake.post()
	_thread.wait_to_finish()
	_waiting.clear()
	_finished.clear()
	_pending.clear()


func _run() -> void:
	while true:
		_wake.wait()
		_queue_lock.lock()
		if _stopping:
			_queue_lock.unlock()
			return
		var job: Request = _waiting.pop_front()
		_queue_lock.unlock()

		var started := Time.get_ticks_usec()
		_read_lock.lock()
		var skip := job.cancelled
		if not skip:
			job.data = _reader.read_chunk(job.coord)
			job.code = _reader.last_code
			job.message = _reader.last_error
		_read_lock.unlock()
		# 只有明确没有区块文件时才生成。主线程按原规则处理坏档、补石写回和存档重试。
		if not skip and job.code == OK:
			if job.data == null:
				job.data = _generator.generate_chunk(job.coord)
				job.generated = true
			elif not job.data.rocks_initialized and not job.for_map:
				_generator.place_rocks(job.data)
				job.retrofit = true
			_generator.prepare_stream_data(job.data)
		job.elapsed_usec = Time.get_ticks_usec() - started
		_queue_lock.lock()
		_finished.append(job)
		_queue_lock.unlock()
