extends CharacterBody2D

const IDLE_FRONT: StringName = &"idle_front"
const IDLE_BACK: StringName = &"idle_back"
const WALK_FRONT: StringName = &"walk_front"
const WALK_BACK: StringName = &"walk_back"

## 平地上的移动速度，单位 px/s。
@export var move_speed: float = 200.0

@export_group("Camera")
## 相机追赶角色的速度。值越大，起步和停下时的滞后越短。
@export_range(1.0, 30.0, 0.5) var camera_follow_speed: float = 6:
	set(value):
		camera_follow_speed = value
		if is_instance_valid(camera):
			camera.position_smoothing_speed = value

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var camera: Camera2D = $Camera2D

var facing_back: bool = false
var _ground_y_scale: float = 1.0
var _original_feet_shape: Shape2D


func _ready() -> void:
	sprite.play(IDLE_FRONT)
	camera.position_smoothing_speed = camera_follow_speed
	camera.reset_smoothing()


func _physics_process(_delta: float) -> void:
	var input_direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	velocity = input_direction * move_speed * Vector2(1.0, _ground_y_scale)
	move_and_slide()

	if not is_zero_approx(input_direction.y):
		facing_back = input_direction.y < 0.0
	if not is_zero_approx(input_direction.x):
		# 原图侧身朝左，向右时水平翻转。
		sprite.flip_h = input_direction.x > 0.0

	var moving := not input_direction.is_zero_approx() and not get_real_velocity().is_zero_approx()
	_update_animation(moving)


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
