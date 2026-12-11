extends Node2D
## 一次命中的碎屑，按原物件的根部定位。区块世界推进时间并在散尽后移除节点。

const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const LIFETIME: float = 0.40
const GRAVITY: float = 240.0
const BOUNDS := Rect2(-38, -45, 76, 58)

var placement: Layout.Placement
var _offset: Vector2
var _tint: Color
var _age: float = 0.0
var _velocities := PackedVector2Array()
var _sizes := PackedByteArray()

static var _unshaded_mat: CanvasItemMaterial


func _init(target: Layout.Placement, impact_offset: Vector2, tint: Color, broken: bool) -> void:
	placement = target
	_offset = impact_offset
	_tint = tint
	if _unshaded_mat == null:
		_unshaded_mat = CanvasItemMaterial.new()
		_unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = _unshaded_mat
	# 碎屑只用画面的随机，不会改变世界种子、物件位置或掉落件数。
	var count := 20 if broken else 12
	for i in range(count):
		_velocities.append(Vector2(randf_range(-65.0, 65.0), randf_range(-94.0, -31.0)))
		_sizes.append(randi_range(1, 3))


func advance(delta: float) -> bool:
	_age += delta
	if _age >= LIFETIME:
		return true
	queue_redraw()
	return false


func _draw() -> void:
	var fall := Vector2.DOWN * (0.5 * GRAVITY * _age * _age)
	for i in range(_velocities.size()):
		var point := _offset + _velocities[i] * _age + fall
		var color := _tint.lightened(0.20) if i % 2 == 0 else _tint
		color.a = clampf(1.0 - _age / LIFETIME, 0.0, 1.0)
		draw_rect(Rect2(point.round(), Vector2.ONE * _sizes[i]), color)
