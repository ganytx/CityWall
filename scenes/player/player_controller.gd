extends CharacterBody2D

const ItemDefinition = preload("res://assets/items/item_definition.gd")
const IDLE_FRONT: StringName = &"idle_front"
const IDLE_BACK: StringName = &"idle_back"
const WALK_FRONT: StringName = &"walk_front"
const WALK_BACK: StringName = &"walk_back"
const USE_FRONT: StringName = &"use_front"
const USE_BACK: StringName = &"use_back"
# 帧索引从 0 开始。动作第 3 张图伸手最远，世界在进入这帧时才执行一次命中。
const USE_IMPACT_FRAME: int = 2
const IDLE_GRIP_FRONT := Vector2(-9, -15)
const IDLE_GRIP_BACK := Vector2(-8, -13)
const WALK_GRIPS_FRONT := [
	Vector2(-11, -16), Vector2(-9, -14), Vector2(-9, -17), Vector2(-12, -19),
	Vector2(-9, -16), Vector2(-9, -13), Vector2(-9, -16), Vector2(-9, -17),
]
const WALK_GRIPS_BACK := [
	Vector2(-12, -15), Vector2(-10, -14), Vector2(-12, -20), Vector2(-13, -20),
	Vector2(-13, -18), Vector2(-10, -13), Vector2(-13, -18), Vector2(-12, -15),
]
const USE_GRIPS_FRONT := [IDLE_GRIP_FRONT, Vector2(-11, -15), Vector2(-12, -15), IDLE_GRIP_FRONT]
const USE_GRIPS_BACK := [IDLE_GRIP_BACK, Vector2(-11, -15), Vector2(-12, -14), IDLE_GRIP_BACK]
const USE_ANGLES := [-6.0, 28.0, -34.0, -6.0]

## 玩家负责播动画并报告出手时机。目标是否合法、实际扣多少由世界负责。
signal use_impact

## 平地上的移动速度，单位 px/s。
@export var move_speed: float = 200.0
## 手里普通物品/方块的最长边，单位为未经透视缩放的像素。
@export_range(4.0, 32.0, 1.0) var held_item_size: float = 15.0
## 手持镐子等工具时的最长边（略大于普通手持方块），单位为未经透视缩放的像素。
@export_range(8.0, 36.0, 1.0) var held_tool_size: float = 24.0
## 使用动作播放一整轮的时间。SpriteFrames 的每帧比例保持不变。
@export_range(0.15, 2.0, 0.05) var use_duration: float = 0.5

@export_group("Camera")
## 相机追赶角色的速度。值越大，起步和停下时的滞后越短。
@export_range(1.0, 30.0, 0.5) var camera_follow_speed: float = 6:
	set(value):
		camera_follow_speed = value
		if is_instance_valid(camera):
			camera.position_smoothing_speed = value

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var held_visual: Node2D = $HeldItem
@onready var camera: Camera2D = $Camera2D

var facing_back: bool = false
var _held_item: ItemDefinition
var _using: bool = false
var _impact_emitted: bool = false
var _moving: bool = false
var _ground_y_scale: float = 1.0
var _original_feet_shape: Shape2D


func _ready() -> void:
	held_visual.draw.connect(_draw_held_item)
	sprite.animation_changed.connect(held_visual.queue_redraw)
	sprite.frame_changed.connect(_on_sprite_frame_changed)
	sprite.animation_finished.connect(_on_sprite_animation_finished)
	sprite.play(IDLE_FRONT)
	camera.position_smoothing_speed = camera_follow_speed
	camera.reset_smoothing()


func _physics_process(_delta: float) -> void:
	var input_direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	velocity = input_direction * move_speed * Vector2(1.0, _ground_y_scale)
	move_and_slide()
	# 仅当存在方向输入且实际发生有效位移时才判定为移动（顶墙原地卡住不算跑动）。
	_moving = not input_direction.is_zero_approx() and get_real_velocity().length_squared() > 4.0

	# 动作期间维持瞄准时的方向，脚底仍照常移动。动作收尾或取消后恢复走路／待机。
	if not _using:
		_face_direction(input_direction)
		_update_animation(_moving)


func _face_direction(direction: Vector2) -> void:
	if not is_zero_approx(direction.y):
		facing_back = direction.y < 0.0
	if not is_zero_approx(direction.x):
		# 原图侧身朝左，向右时水平翻转。手的握点和贴图也镜像。
		var flip := direction.x > 0.0
		if sprite.flip_h != flip:
			sprite.flip_h = flip
			held_visual.queue_redraw()


## 选槽改变会马上换手。旧道具尚未到命中帧时，直接取消而不结算旧道具的命中。
func set_held_item(item: ItemDefinition) -> void:
	if item != _held_item:
		_held_item = item
		_cancel_use()
		held_visual.queue_redraw()


func play_use(direction: Vector2) -> bool:
	if _using or _held_item == null:
		return false
	_face_direction(direction)
	_using = true
	_impact_emitted = false
	var animation := USE_BACK if facing_back else USE_FRONT
	var frames := sprite.sprite_frames
	var duration_units := 0.0
	for i in range(frames.get_frame_count(animation)):
		duration_units += frames.get_frame_duration(animation, i)
	var speed := duration_units / (frames.get_animation_speed(animation) * use_duration)
	sprite.play(animation, speed)
	held_visual.queue_redraw()
	return true


func _on_sprite_frame_changed() -> void:
	if _held_item != null:
		held_visual.queue_redraw()
	# 使用 >= 防止加载卡顿跳帧时跳过精确帧号而吞掉本轮命中。
	if _using and not _impact_emitted and sprite.frame >= USE_IMPACT_FRAME:
		_impact_emitted = true
		use_impact.emit()


func _on_sprite_animation_finished() -> void:
	if _using:
		if not _impact_emitted:
			_impact_emitted = true
			use_impact.emit()
		_cancel_use()


func is_moving() -> bool:
	return _moving and is_physics_processing()


func cancel_use() -> void:
	_cancel_use()


func _cancel_use() -> void:
	if _using:
		_using = false
		_impact_emitted = false
		_update_animation(_moving)


func _draw_held_item() -> void:
	if _held_item == null or _held_item.icon == null:
		return
	var grip := IDLE_GRIP_BACK if facing_back else IDLE_GRIP_FRONT
	var angle: float = USE_ANGLES[0]
	if _using:
		var use_frame := mini(sprite.frame, USE_ANGLES.size() - 1)
		grip = USE_GRIPS_BACK[use_frame] if facing_back else USE_GRIPS_FRONT[use_frame]
		angle = USE_ANGLES[use_frame]
	elif sprite.animation == WALK_FRONT or sprite.animation == WALK_BACK:
		var walk_frame := mini(sprite.frame, WALK_GRIPS_FRONT.size() - 1)
		grip = WALK_GRIPS_BACK[walk_frame] if facing_back else WALK_GRIPS_FRONT[walk_frame]
	# 以握点旋转四个顶点，再按角色朝向镜像。HeldItem 节点本身留在脚底，
	# 林地材质可以用它的原点计算与角色完全相同的透视倍率。
	var texture := _held_item.icon
	var texture_size := texture.get_size()
	var target_size := held_tool_size if _is_tool_item(_held_item) else held_item_size
	var draw_size := texture_size * (target_size / maxf(texture_size.x, texture_size.y))
	var mirror := Vector2(-1, 1) if sprite.flip_h else Vector2.ONE
	var uvs := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	var corners := PackedVector2Array()
	for uv in uvs:
		var point: Vector2 = ((uv - _held_item.held_grip) * draw_size).rotated(deg_to_rad(angle))
		corners.append((grip + point) * mirror)
	held_visual.draw_colored_polygon(corners, Color.WHITE, uvs, texture)


func _is_tool_item(item: ItemDefinition) -> bool:
	return item != null and item.item_id == &"pickaxe"


## Used by an oblique scene. Standalone movement keeps the default 1:1 plane.
func configure_ground_projection(y_scale: float) -> void:
	_ground_y_scale = clampf(y_scale, 0.5, 1.0)
	var feet := $FeetCollision as CollisionShape2D
	if _original_feet_shape == null:
		_original_feet_shape = feet.shape
	if is_equal_approx(_ground_y_scale, 1.0):
		feet.shape = _original_feet_shape
		return
	var circle := _original_feet_shape as CircleShape2D
	if circle == null:
		return
	# Project the existing foot radius into a convex ellipse. Do not scale
	# CharacterBody2D or CollisionShape2D, which would distort physics scaling.
	var points := PackedVector2Array()
	for i in range(16):
		var angle := TAU * float(i) / 16.0
		points.append(Vector2(cos(angle), sin(angle) * _ground_y_scale) * circle.radius)
	var projected_feet := ConvexPolygonShape2D.new()
	projected_feet.points = points
	feet.shape = projected_feet


func _update_animation(moving: bool) -> void:
	var next_animation := IDLE_BACK if facing_back else IDLE_FRONT
	if moving:
		next_animation = WALK_BACK if facing_back else WALK_FRONT
	if sprite.animation == next_animation:
		return

	var was_walking := sprite.animation == WALK_FRONT or sprite.animation == WALK_BACK
	var previous_frame := sprite.frame
	var previous_progress := sprite.frame_progress
	sprite.play(next_animation)
	# 行走中切换正背面时延续步态，不从第一帧重新起步。
	if moving and was_walking:
		var last_frame := sprite.sprite_frames.get_frame_count(next_animation) - 1
		sprite.set_frame_and_progress(mini(previous_frame, last_frame), previous_progress)
