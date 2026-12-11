extends Node2D
## 机枪塔可旋转炮头与弹药指示条视图：挂于 1×1 机枪塔底座下方，与底座共用透视根点实现零漂移旋转与紧凑弹药显示。

const StatusMeter = preload("res://scenes/chunk_world/world_status_meter.gd")
const BARREL_PIVOT := Vector2(0.0, -14.0)
const BOUNDS := Rect2(-24.0, -38.0, 48.0, 48.0)
const AMMO_BAR_RECT := Rect2(-10.0, -31.0, 20.0, 3.0)

var barrel_texture: Texture2D
var aim_angle: float = 0.0
var ammo: int = 0
var max_ammo: int = 10
var powered: bool = false


func set_state(p_angle: float, p_ammo: int, p_max_ammo: int, p_powered: bool) -> void:
	var changed := (
		not is_equal_approx(aim_angle, p_angle)
		or ammo != p_ammo
		or max_ammo != p_max_ammo
		or powered != p_powered
	)
	if not changed:
		return
	aim_angle = p_angle
	ammo = p_ammo
	max_ammo = maxi(1, p_max_ammo)
	powered = p_powered
	queue_redraw()


func _draw() -> void:
	if barrel_texture != null:
		draw_set_transform(BARREL_PIVOT, aim_angle, Vector2.ONE)
		draw_texture(barrel_texture, -barrel_texture.get_size() * 0.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 供电时用信标青，停电时保留暖色警示。弹药上限由 set_state 保证至少为 1。
	var frame := Color("#142330") if powered else Color("#a34c47")
	var tint := Color("#69d7e1") if powered else Color("#e2b66d")
	StatusMeter.draw_meter(self, AMMO_BAR_RECT, float(ammo) / max_ammo, tint, frame)
