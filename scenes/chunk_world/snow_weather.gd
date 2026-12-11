extends Node2D
## 雪地像素风飘雪天气系统：
## - 按玩家所在处的雪地生态权重平滑进出下雪状态（离开雪地自动休眠、零绘制开销）；
## - 雪花在当前视野矩形的世界空间中环绕飘落，角色跑动穿行自然；
## - 分三层景深绘制 1×1 与 2×2 像素雪粒，随微风斜飘与轻幅正弦摆动。

const VIEW_MARGIN: float = 48.0

var weather_enabled: bool = true
var max_particles: int = 120:
	set(value):
		var clamped := clampi(value, 16, 400)
		if max_particles != clamped:
			max_particles = clamped
			_rebuild_pool()

var _positions := PackedVector2Array()
var _layers := PackedInt32Array()
var _phases := PackedFloat32Array()
var _speeds := PackedFloat32Array()
var _alphas := PackedFloat32Array()
var _wind_x: float = -18.0
var _fall_speed: float = 36.0
var _intensity: float = 0.0
var _time: float = 0.0
var _initialized_bounds: bool = false


func _ready() -> void:
	visible = false
	_rebuild_pool()


func _rebuild_pool() -> void:
	var n := clampi(max_particles, 16, 400)
	_positions.resize(n)
	_layers.resize(n)
	_phases.resize(n)
	_speeds.resize(n)
	_alphas.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211
	for i in range(n):
		var layer := 0
		var r := rng.randf()
		if r >= 0.78:
			layer = 2
		elif r >= 0.36:
			layer = 1
		_layers[i] = layer
		_phases[i] = rng.randf_range(0.0, TAU)
		_speeds[i] = rng.randf_range(0.84, 1.18)
		_alphas[i] = rng.randf_range(0.45, 0.72) if layer == 0 else (rng.randf_range(0.65, 0.88) if layer == 1 else rng.randf_range(0.80, 0.96))
		_positions[i] = Vector2(rng.randf_range(-400.0, 400.0), rng.randf_range(-260.0, 260.0))
	_initialized_bounds = false


## 当 ChunkWorld 迁移局部显示原点时同步平移在场雪花坐标，避免边界瞬移跳帧。
func shift_origin(shift: Vector2) -> void:
	for i in range(_positions.size()):
		_positions[i] -= shift


## 重置或传送后按新镜头中心重新散布雪花位置。
func reset_around(cam_center: Vector2, view_extent: Vector2) -> void:
	var area_size := (view_extent + Vector2.ONE * (VIEW_MARGIN * 2.0)).max(Vector2(64.0, 64.0))
	var area_origin := cam_center - area_size * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 90017
	for i in range(_positions.size()):
		_positions[i] = area_origin + Vector2(rng.randf() * area_size.x, rng.randf() * area_size.y)
	_initialized_bounds = true


func advance(delta: float, cam_center: Vector2, view_extent: Vector2, snow_weight: float) -> void:
	var target := clampf((snow_weight - 0.12) / 0.68, 0.0, 1.0) if weather_enabled else 0.0
	var rate := 2.0 if target > _intensity else 1.35
	_intensity = lerpf(_intensity, target, clampf(delta * rate, 0.0, 1.0))
	if absf(_intensity - target) < 0.004:
		_intensity = target

	if _intensity <= 0.005:
		if visible:
			visible = false
		return

	if not _initialized_bounds:
		reset_around(cam_center, view_extent)

	visible = true
	_time += delta
	var area_size := (view_extent + Vector2.ONE * (VIEW_MARGIN * 2.0)).max(Vector2(64.0, 64.0))
	var area_origin := cam_center - area_size * 0.5
	for i in range(_positions.size()):
		var layer := _layers[i]
		var depth_mul := 0.68 if layer == 0 else (1.0 if layer == 1 else 1.34)
		var sway_amp := 10.0 if layer == 0 else (15.0 if layer == 1 else 20.0)
		var phase := _phases[i]
		var vx := _wind_x * depth_mul + sin(_time * 1.65 + phase) * sway_amp
		var vy := _fall_speed * _speeds[i] * depth_mul
		var p := _positions[i] + Vector2(vx, vy) * delta
		p.x = area_origin.x + fposmod(p.x - area_origin.x, area_size.x)
		p.y = area_origin.y + fposmod(p.y - area_origin.y, area_size.y)
		_positions[i] = p
	queue_redraw()


func _draw() -> void:
	if _intensity <= 0.005 or _positions.is_empty():
		return
	var fade := smoothstep(0.02, 0.78, _intensity)
	var active_count := clampi(roundi(float(_positions.size()) * (0.25 + 0.75 * fade)), 0, _positions.size())
	var col_far := Color(0.84, 0.92, 1.0, 1.0)
	var col_mid := Color(0.94, 0.97, 1.0, 1.0)
	var col_near := Color(1.0, 1.0, 1.0, 1.0)
	for i in range(active_count):
		var pos := _positions[i].round()
		var layer := _layers[i]
		var a := _alphas[i] * fade
		if layer == 0:
			draw_rect(Rect2(pos, Vector2(1.0, 1.0)), Color(col_far.r, col_far.g, col_far.b, a))
		elif layer == 1:
			var w := 2.0 if (i & 1) == 0 else 1.0
			draw_rect(Rect2(pos, Vector2(w, 2.0)), Color(col_mid.r, col_mid.g, col_mid.b, a))
		else:
			var c := Color(col_near.r, col_near.g, col_near.b, a)
			draw_rect(Rect2(pos, Vector2(2.0, 2.0)), c)
			if sin(_time * 2.4 + _phases[i]) > 0.72:
				# 偶发轻度十字雪花高光点，保持低像素轻盈质感。
				draw_rect(Rect2(pos + Vector2(0.0, -1.0), Vector2(1.0, 4.0)), Color(col_near.r, col_near.g, col_near.b, a * 0.45))
