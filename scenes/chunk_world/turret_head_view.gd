extends Node2D
## 机枪塔可旋转炮头与弹药指示条视图：挂于 1×1 机枪塔底座下方，与底座共用透视根点实现零漂移旋转与紧凑弹药显示。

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
	var border_color := Color(0.10, 0.14, 0.18, 0.92) if powered else Color(0.72, 0.25, 0.22, 0.95)
	draw_rect(AMMO_BAR_RECT, border_color)
	var inner := AMMO_BAR_RECT.grow(-0.5)
	draw_rect(inner, Color(0.13, 0.18, 0.24, 0.92))
	if ammo > 0 and max_ammo > 0:
		var ratio := clampf(float(ammo) / float(max_ammo), 0.0, 1.0)
		var fill_color := Color(0.32, 0.84, 0.98, 0.96) if powered else Color(0.92, 0.72, 0.28, 0.88)
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * ratio, inner.size.y)), fill_color)
