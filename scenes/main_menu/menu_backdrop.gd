extends Control
## 开始界面像素风夜景背景绘制：绘制深青夜空、微烁星点、基地青蓝光柱剪影与城墙垛口剪影。

var _time: float = 0.0
var _stars: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211
	for i in range(42):
		_stars.append({
			"x": rng.randf(),
			"y": rng.randf_range(0.04, 0.62),
			"size": 1.0 if i % 4 != 0 else 2.0,
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.8, 2.2),
			"warm": i % 5 == 0,
		})


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var vp := size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return

	# 分层像素夜空条带，形成低饱和深青暗底以衬托暖金主卡片。
	var bands := [
		Color(0.045, 0.068, 0.088, 1.0),
		Color(0.055, 0.082, 0.104, 1.0),
		Color(0.068, 0.100, 0.122, 1.0),
		Color(0.082, 0.120, 0.140, 1.0),
		Color(0.098, 0.138, 0.155, 1.0),
	]
	var sky_h := vp.y * 0.78
	var band_h := sky_h / float(bands.size())
	for i in range(bands.size()):
		draw_rect(Rect2(0.0, float(i) * band_h, vp.x, ceilf(band_h) + 1.0), bands[i])

	draw_rect(Rect2(0.0, sky_h, vp.x, vp.y - sky_h), Color(0.038, 0.056, 0.068, 1.0))

	# 远方信标光柱剪影，呼应世界主基地。
	var beam_x := floorf(vp.x * 0.5)
	var pulse := 0.88 + 0.12 * sin(_time * 1.9)
	draw_rect(Rect2(beam_x - 22.0, 0.0, 44.0, sky_h), Color(0.16, 0.78, 0.92, 0.045 * pulse))
	draw_rect(Rect2(beam_x - 10.0, 0.0, 20.0, sky_h), Color(0.24, 0.86, 0.98, 0.08 * pulse))
	draw_rect(Rect2(beam_x - 3.0, 0.0, 6.0, sky_h), Color(0.45, 0.94, 1.0, 0.13 * pulse))

	# 微烁像素星点。
	for star: Dictionary in _stars:
		var sx := floorf(float(star["x"]) * vp.x)
		var sy := floorf(float(star["y"]) * vp.y)
		var sz := float(star["size"])
		var tw := 0.45 + 0.55 * (0.5 + 0.5 * sin(_time * float(star["speed"]) + float(star["phase"])))
		var base_col := Color(0.95, 0.84, 0.58, 0.65 * tw) if bool(star["warm"]) else Color(0.68, 0.86, 0.96, 0.60 * tw)
		draw_rect(Rect2(sx, sy, sz, sz), base_col)

	# 远景城墙与垛口剪影。
	var wall_top := floorf(vp.y * 0.72)
	var wall_col := Color(0.032, 0.046, 0.058, 1.0)
	var rim_col := Color(0.16, 0.24, 0.28, 0.55)
	draw_rect(Rect2(0.0, wall_top, vp.x, vp.y - wall_top), wall_col)
	draw_rect(Rect2(0.0, wall_top, vp.x, 1.0), rim_col)
	var tooth_step := 20.0
	var x := 0.0
	while x < vp.x:
		var w := 10.0
		var h := 7.0
		# 中段保留城门凹槽，显露基地光柱底端。
		if absf(x + w * 0.5 - beam_x) > 34.0:
			draw_rect(Rect2(x, wall_top - h, w, h), wall_col)
			draw_rect(Rect2(x, wall_top - h, w, 1.0), rim_col)
		x += tooth_step
