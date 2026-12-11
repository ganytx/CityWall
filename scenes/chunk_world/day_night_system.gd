extends RefCounted
## 昼夜时间与 2.5D 光影系统：
## - 默认 24 游戏小时 = 24 现实分钟（即 1 现实秒 = 1 游戏分钟）；
## - 06:00 ～ 20:00 为白天，20:00 ～ 次日 06:00 为黑夜；
## - 计算连续周期光色（ambient_light / ambient_tint_add / 雾色）、日/月太阳高度与方向斜影、以及夜间 ADD 光晕绘制。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")

const HOURS_PER_DAY: float = 24.0
const DAY_START_HOUR: float = 6.0
const DAY_END_HOUR: float = 20.0
const SAVE_INTERVAL_SECONDS: float = 10.0
## Godot 4 单个 CanvasItem 默认最多受 16 盏 PointLight2D 同时照射；池化复用视野内优先级最高的 16 盏光源。
const MAX_POINT_LIGHTS: int = 16
const LIGHT_TEX_SIZE: int = 128

## 12 组周期关键帧（按小时升序覆盖 00:00～24:00 闭环）。
const KEYFRAMES: Array[Dictionary] = [
	{
		"h": 0.0,
		"ambient": Color(0.29, 0.36, 0.56, 1.0),
		"add": Color(0.015, 0.025, 0.060, 0.0),
		"haze": Color(0.11, 0.16, 0.28, 1.0),
		"haze_str": 0.34,
		"hi": Color(0.84, 0.92, 1.12, 1.0),
		"sh": Color(0.55, 0.65, 0.85, 1.0),
		"glow": 1.00,
	},
	{
		"h": 4.5,
		"ambient": Color(0.32, 0.39, 0.58, 1.0),
		"add": Color(0.015, 0.025, 0.055, 0.0),
		"haze": Color(0.14, 0.19, 0.31, 1.0),
		"haze_str": 0.34,
		"hi": Color(0.86, 0.93, 1.10, 1.0),
		"sh": Color(0.58, 0.68, 0.86, 1.0),
		"glow": 0.94,
	},
	{
		"h": 5.5,
		"ambient": Color(0.56, 0.54, 0.68, 1.0),
		"add": Color(0.045, 0.025, 0.035, 0.0),
		"haze": Color(0.42, 0.38, 0.48, 1.0),
		"haze_str": 0.32,
		"hi": Color(1.06, 0.94, 0.92, 1.0),
		"sh": Color(0.66, 0.72, 0.86, 1.0),
		"glow": 0.55,
	},
	{
		"h": 6.25,
		"ambient": Color(0.92, 0.74, 0.58, 1.0),
		"add": Color(0.055, 0.025, 0.008, 0.0),
		"haze": Color(0.64, 0.52, 0.44, 1.0),
		"haze_str": 0.30,
		"hi": Color(1.25, 1.04, 0.82, 1.0),
		"sh": Color(0.72, 0.76, 0.88, 1.0),
		"glow": 0.18,
	},
	{
		"h": 7.5,
		"ambient": Color(1.00, 0.94, 0.85, 1.0),
		"add": Color(0.012, 0.008, 0.000, 0.0),
		"haze": Color(0.46, 0.52, 0.52, 1.0),
		"haze_str": 0.27,
		"hi": Color(1.22, 1.11, 0.92, 1.0),
		"sh": Color(0.72, 0.82, 0.92, 1.0),
		"glow": 0.0,
	},
	{
		"h": 10.0,
		"ambient": Color(1.02, 1.01, 0.98, 1.0),
		"add": Color(0.0, 0.0, 0.0, 0.0),
		"haze": Color(0.38, 0.48, 0.52, 1.0),
		"haze_str": 0.26,
		"hi": Color(1.20, 1.12, 0.95, 1.0),
		"sh": Color(0.74, 0.84, 0.94, 1.0),
		"glow": 0.0,
	},
	{
		"h": 13.0,
		"ambient": Color(1.04, 1.02, 0.97, 1.0),
		"add": Color(0.0, 0.0, 0.0, 0.0),
		"haze": Color(0.39, 0.49, 0.53, 1.0),
		"haze_str": 0.24,
		"hi": Color(1.20, 1.14, 0.98, 1.0),
		"sh": Color(0.76, 0.85, 0.94, 1.0),
		"glow": 0.0,
	},
	{
		"h": 16.5,
		"ambient": Color(1.01, 0.95, 0.85, 1.0),
		"add": Color(0.015, 0.008, 0.000, 0.0),
		"haze": Color(0.48, 0.50, 0.48, 1.0),
		"haze_str": 0.28,
		"hi": Color(1.22, 1.08, 0.88, 1.0),
		"sh": Color(0.72, 0.78, 0.88, 1.0),
		"glow": 0.0,
	},
	{
		"h": 18.5,
		"ambient": Color(0.95, 0.72, 0.54, 1.0),
		"add": Color(0.060, 0.022, 0.006, 0.0),
		"haze": Color(0.62, 0.42, 0.36, 1.0),
		"haze_str": 0.31,
		"hi": Color(1.26, 0.96, 0.74, 1.0),
		"sh": Color(0.66, 0.68, 0.84, 1.0),
		"glow": 0.14,
	},
	{
		"h": 19.75,
		"ambient": Color(0.62, 0.50, 0.62, 1.0),
		"add": Color(0.032, 0.018, 0.042, 0.0),
		"haze": Color(0.32, 0.29, 0.40, 1.0),
		"haze_str": 0.33,
		"hi": Color(1.02, 0.88, 0.92, 1.0),
		"sh": Color(0.58, 0.64, 0.82, 1.0),
		"glow": 0.62,
	},
	{
		"h": 20.5,
		"ambient": Color(0.38, 0.42, 0.60, 1.0),
		"add": Color(0.018, 0.024, 0.056, 0.0),
		"haze": Color(0.16, 0.21, 0.33, 1.0),
		"haze_str": 0.34,
		"hi": Color(0.88, 0.92, 1.08, 1.0),
		"sh": Color(0.56, 0.65, 0.85, 1.0),
		"glow": 0.90,
	},
	{
		"h": 21.5,
		"ambient": Color(0.29, 0.36, 0.56, 1.0),
		"add": Color(0.015, 0.025, 0.060, 0.0),
		"haze": Color(0.11, 0.16, 0.28, 1.0),
		"haze_str": 0.34,
		"hi": Color(0.84, 0.92, 1.12, 1.0),
		"sh": Color(0.55, 0.65, 0.85, 1.0),
		"glow": 1.00,
	},
]

var day_length_minutes: float = 24.0
var time_scale: float = 1.0
var dynamic_lighting_enabled: bool = true
var night_ambient_brightness: float = 0.30
var night_lights_enabled: bool = true

var day_count: int = 1
var time_hours: float = 8.0

var _save_dirty: bool = false
var _save_elapsed: float = 0.0
var _pulse_time: float = 0.0
var _radial_light_tex: ImageTexture
var _light_pool: Array[PointLight2D] = []


func advance(delta: float) -> void:
	_pulse_time += delta
	var hours_per_real_sec := HOURS_PER_DAY / (maxf(0.1, day_length_minutes) * 60.0)
	var step_hours := delta * hours_per_real_sec * maxf(0.0, time_scale)
	if step_hours > 0.0:
		time_hours += step_hours
		while time_hours >= HOURS_PER_DAY:
			time_hours -= HOURS_PER_DAY
			day_count += 1
			_save_dirty = true
		_save_elapsed += delta
		if _save_elapsed >= SAVE_INTERVAL_SECONDS:
			_save_elapsed = 0.0
			_save_dirty = true


## 调试快跳指定小时数并立即标记存档待刷新。
func add_hours(delta_hours: float) -> void:
	var next := time_hours + delta_hours
	while next >= HOURS_PER_DAY:
		next -= HOURS_PER_DAY
		day_count += 1
	while next < 0.0:
		next += HOURS_PER_DAY
		day_count = maxi(1, day_count - 1)
	time_hours = next
	_save_dirty = true


func is_daytime() -> bool:
	return time_hours >= DAY_START_HOUR and time_hours < DAY_END_HOUR


func get_phase_label() -> String:
	var h := fposmod(time_hours, HOURS_PER_DAY)
	if h >= 5.0 and h < 6.0:
		return "拂晓"
	if h >= 6.0 and h < 8.5:
		return "清晨"
	if h >= 8.5 and h < 11.5:
		return "上午"
	if h >= 11.5 and h < 14.5:
		return "正午"
	if h >= 14.5 and h < 17.5:
		return "午后"
	if h >= 17.5 and h < 20.0:
		return "黄昏"
	if h >= 20.0 and h < 21.5:
		return "入夜"
	return "深夜"


func format_clock() -> String:
	var total_minutes := int(floor(fposmod(time_hours, HOURS_PER_DAY) * 60.0)) % 1440
	@warning_ignore("integer_division")
	var hh := total_minutes / 60
	var mm := total_minutes % 60
	return "%02d:%02d" % [hh, mm]


func pop_save_dirty() -> bool:
	var dirty := _save_dirty
	_save_dirty = false
	return dirty


## 计算当前时间对应的全局光色、雾色、日照方向与斜影几何参数。
func sample_lighting() -> Dictionary:
	if not dynamic_lighting_enabled:
		return {
			"ambient_light": Color(1.0, 1.0, 1.0, 1.0),
			"ambient_tint_add": Color(0.0, 0.0, 0.0, 0.0),
			"haze_color": Color(0.38, 0.48, 0.52, 1.0),
			"haze_color_shader": Color(0.38, 0.48, 0.52, 1.0),
			"haze_strength": 0.28,
			"light_highlight_tint": Color(1.20, 1.10, 0.90, 1.0),
			"light_shade_tint": Color(0.70, 0.82, 0.92, 1.0),
			"sun_side": -1.0,
			"shadow_slant": 0.55,
			"shadow_length": 0.65,
			"shadow_opacity": 0.38,
			"shadow_color": Color(0.10, 0.16, 0.24, 1.0),
			"contact_shadow_opacity": 0.30,
			"night_glow": 0.0,
			"beam_intensity": 0.83,
		}

	var h := fposmod(time_hours, HOURS_PER_DAY)
	var k0 := KEYFRAMES[KEYFRAMES.size() - 1]
	var k1 := KEYFRAMES[0]
	var span := HOURS_PER_DAY - float(k0["h"]) + float(k1["h"])
	var pos := h - float(k0["h"]) if h >= float(k0["h"]) else (HOURS_PER_DAY - float(k0["h"]) + h)
	for i in range(KEYFRAMES.size() - 1):
		var cur := KEYFRAMES[i]
		var nxt := KEYFRAMES[i + 1]
		if h >= float(cur["h"]) and h < float(nxt["h"]):
			k0 = cur
			k1 = nxt
			span = maxf(0.001, float(nxt["h"]) - float(cur["h"]))
			pos = h - float(cur["h"])
			break

	var raw_t := clampf(pos / span, 0.0, 1.0)
	var t := 0.5 - 0.5 * cos(raw_t * PI)

	var ambient_light: Color = (k0["ambient"] as Color).lerp(k1["ambient"] as Color, t)
	var ambient_add: Color = (k0["add"] as Color).lerp(k1["add"] as Color, t)
	var haze_col: Color = (k0["haze"] as Color).lerp(k1["haze"] as Color, t)
	var haze_str: float = lerpf(float(k0["haze_str"]), float(k1["haze_str"]), t)
	var hi_tint: Color = (k0["hi"] as Color).lerp(k1["hi"] as Color, t)
	var sh_tint: Color = (k0["sh"] as Color).lerp(k1["sh"] as Color, t)
	var night_glow: float = lerpf(float(k0["glow"]), float(k1["glow"]), t)

	# 若用户调高或调低了 night_ambient_brightness（默认 0.30），按 night_glow 权重平滑缩放夜间基色。
	var night_scale := clampf(night_ambient_brightness / 0.30, 0.25, 2.2)
	var target_night_rgb := Color(
		clampf(ambient_light.r * night_scale, 0.08, 1.0),
		clampf(ambient_light.g * night_scale, 0.10, 1.0),
		clampf(ambient_light.b * night_scale, 0.16, 1.0),
		1.0
	)
	ambient_light = ambient_light.lerp(target_night_rgb, night_glow)

	var shadow_slant := 0.0
	var shadow_length := 0.55
	var shadow_opacity := 0.0
	var sun_side := 0.0
	var shadow_col := Color(0.10, 0.16, 0.24, 1.0)
	var contact_opacity := 0.24

	if h >= DAY_START_HOUR and h < DAY_END_HOUR:
		var u := (h - DAY_START_HOUR) / (DAY_END_HOUR - DAY_START_HOUR)
		var elev := maxf(0.0, sin(u * PI))
		var fade := _smoothstep(0.0, 0.12, u) * _smoothstep(1.0, 0.88, u)
		var horizon := _smoothstep(0.0, 0.08, u) * _smoothstep(1.0, 0.92, u)
		shadow_slant = -cos(u * PI) * 1.05
		shadow_length = lerpf(0.90, 0.32, pow(elev, 0.75))
		shadow_opacity = 0.44 * fade
		sun_side = cos(u * PI) * horizon
		shadow_col = Color(0.17, 0.14, 0.28, 1.0).lerp(Color(0.09, 0.15, 0.23, 1.0), elev)
		contact_opacity = lerpf(0.22, 0.32, elev)
	else:
		var night_span := HOURS_PER_DAY - DAY_END_HOUR + DAY_START_HOUR
		var v := fposmod(h - DAY_END_HOUR, HOURS_PER_DAY) / night_span
		var m_elev := maxf(0.0, sin(v * PI))
		var m_fade := _smoothstep(0.0, 0.15, v) * _smoothstep(1.0, 0.85, v)
		var m_horizon := _smoothstep(0.0, 0.12, v) * _smoothstep(1.0, 0.88, v)
		shadow_slant = -cos(v * PI) * 0.78
		shadow_length = lerpf(0.74, 0.42, pow(m_elev, 0.75))
		shadow_opacity = 0.20 * m_fade
		sun_side = cos(v * PI) * 0.65 * m_horizon
		shadow_col = Color(0.04, 0.07, 0.15, 1.0)
		contact_opacity = 0.18

	# 预补偿远景雾色，抵消 CanvasModulate 整屏乘法压暗，使夜间远景保持真实雾色温而不被二次压黑。
	var haze_shader := Color(
		clampf(haze_col.r / maxf(ambient_light.r, 0.22), 0.0, 1.0),
		clampf(haze_col.g / maxf(ambient_light.g, 0.22), 0.0, 1.0),
		clampf(haze_col.b / maxf(ambient_light.b, 0.22), 0.0, 1.0),
		1.0
	)

	return {
		"ambient_light": ambient_light,
		"ambient_tint_add": ambient_add,
		"haze_color": haze_col,
		"haze_color_shader": haze_shader,
		"haze_strength": haze_str,
		"light_highlight_tint": hi_tint,
		"light_shade_tint": sh_tint,
		"sun_side": sun_side,
		"shadow_slant": shadow_slant,
		"shadow_length": shadow_length,
		"shadow_opacity": shadow_opacity,
		"shadow_color": shadow_col,
		"contact_shadow_opacity": contact_opacity,
		"night_glow": night_glow,
		"beam_intensity": lerpf(0.83, 1.00, night_glow),
	}


## 初始化 16 盏可复用 PointLight2D 光源池（挂于 NightLights 容器节点下）。
func configure_light_pool(container: Node2D) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	_light_pool.clear()
	var tex := _get_radial_light_texture()
	for i in range(MAX_POINT_LIGHTS):
		var p_light := PointLight2D.new()
		p_light.name = "PoolLight%d" % i
		p_light.visible = false
		p_light.blend_mode = Light2D.BLEND_MODE_ADD
		p_light.range_z_min = -4
		p_light.range_z_max = 0
		p_light.shadow_enabled = false
		p_light.texture = tex
		p_light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		container.add_child(p_light)
		_light_pool.append(p_light)


## 按 2.5D 透视位置/倍率与相机视野裁剪排序，每帧更新至多 16 盏夜间真点光源。
func update_point_lights(projection: WorldProjection, y_scale: float, camera_center: Vector2, view_extent: Vector2, lights: Array[Dictionary], night_glow: float) -> void:
	if _light_pool.is_empty():
		return
	if not night_lights_enabled or night_glow <= 0.01 or lights.is_empty():
		for p_light: PointLight2D in _light_pool:
			if p_light.visible:
				p_light.visible = false
		return

	var half_view := view_extent * 0.56
	var candidates: Array[Dictionary] = []
	for entry: Dictionary in lights:
		var view_pos: Vector2 = entry["view_pos"]
		var weight := projection.drawn_scale_at(view_pos.y)
		var base_radius: float = float(entry["radius"])
		var phase: float = float(entry.get("phase", 0.0))
		var pulse: float = 0.94 + 0.06 * sin(_pulse_time * 2.6 + phase)
		var drawn_pos := projection.project_drawn(view_pos)
		var margin := base_radius * weight * 1.15
		if absf(drawn_pos.x - camera_center.x) > half_view.x + margin:
			continue
		if absf(drawn_pos.y - camera_center.y) > half_view.y + margin:
			continue
		candidates.append({
			"drawn_pos": drawn_pos,
			"weight": weight,
			"radius": base_radius,
			"height": float(entry.get("height", 24.0)),
			"energy": float(entry.get("energy", 1.0)),
			"color": entry["color"],
			"pulse": pulse,
			"priority": int(entry.get("priority", 10)),
			"dist_sq": drawn_pos.distance_squared_to(camera_center),
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a["priority"])
		var pb: int = int(b["priority"])
		if pa != pb:
			return pa > pb
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)

	var active_count := mini(candidates.size(), _light_pool.size())
	var squash_y := clampf(y_scale * 1.15, 0.72, 1.0)
	for i in range(_light_pool.size()):
		var p_light := _light_pool[i]
		if i >= active_count:
			if p_light.visible:
				p_light.visible = false
			continue
		var item := candidates[i]
		var w := float(item["weight"])
		var pulse := float(item["pulse"])
		var col: Color = item["color"]
		p_light.visible = true
		p_light.position = item["drawn_pos"]
		p_light.scale = Vector2(1.0, squash_y)
		p_light.texture_scale = (float(item["radius"]) * 2.0 / float(LIGHT_TEX_SIZE)) * w * pulse
		p_light.height = float(item["height"]) * w
		p_light.color = Color(col.r, col.g, col.b, 1.0)
		p_light.energy = float(item["energy"]) * night_glow * pulse
		p_light.reset_physics_interpolation()


func serialize() -> Dictionary:
	return {
		"day_count": day_count,
		"time_hours": time_hours,
	}


func deserialize(data: Dictionary) -> bool:
	var saved_day: Variant = data.get("day_count")
	var saved_hour: Variant = data.get("time_hours")
	if not saved_day is int or int(saved_day) < 1:
		return false
	if not (saved_hour is float or saved_hour is int):
		return false
	var hr := float(saved_hour)
	if not is_finite(hr) or hr < 0.0 or hr >= HOURS_PER_DAY:
		return false
	day_count = int(saved_day)
	time_hours = hr
	_save_dirty = false
	_save_elapsed = 0.0
	return true


func _get_radial_light_texture() -> ImageTexture:
	if _radial_light_tex != null:
		return _radial_light_tex
	var dim := LIGHT_TEX_SIZE
	var img := Image.create_empty(dim, dim, false, Image.FORMAT_RGBA8)
	var half := float(dim) * 0.5
	for y in range(dim):
		for x in range(dim):
			var d := Vector2((float(x) + 0.5 - half) / half, (float(y) + 0.5 - half) / half).length()
			var falloff := pow(clampf(1.0 - d, 0.0, 1.0), 1.65)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, falloff))
	_radial_light_tex = ImageTexture.create_from_image(img)
	return _radial_light_tex


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
