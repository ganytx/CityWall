extends StaticBody2D
## 原点区块生成的固定基地。核心拥有 2×2 碰撞，八根柱子各自占一格。

const SPIRE = preload("res://assets/world/forest/spawn_beacon.png")
const COLUMN_ATLAS = preload("res://assets/world/forest/base_column_atlas.png")
## 只显示附件里的信标本体，光柱由世界依据视口实时绘制。
const SPIRE_BODY_REGION := Rect2(0, 74, 29, 39)
const SPIRE_VISUAL_SCALE: float = 1.65
## 只平移贴图的局部绘制矩形，保持核心节点、透视根、八柱和碰撞位置不变。
## 放大后底座中心距原贴图底边约 14 px，向下补回这段距离。
const BEACON_DROP_PX := 14.0
const COLUMN_VISUAL_SCALE: float = 1.5
const COLUMN_REGIONS := [
	Rect2(1, 1, 15, 57), Rect2(19, 1, 15, 57),
	Rect2(1, 61, 15, 58), Rect2(19, 61, 15, 58),
]
const COLUMN_VARIANTS := [0, 1, 2, 3, 0, 2, 1, 3]

## 静态缓存信标和四种柱子 AtlasTexture，避免区块 (0,0) 反复卸载重进时持续分配新贴图并泄漏材质。
static var _spire_body_texture: AtlasTexture
static var _column_textures: Array[AtlasTexture] = []

var beacon: Sprite2D
var visuals: Array[Sprite2D] = []
var _pillar_offsets := PackedVector2Array()
var _pillar_collisions: Array[CollisionShape2D] = []
var _core_shape := RectangleShape2D.new()
var _pillar_shape := RectangleShape2D.new()
var _footprint: Rect2i
var _cell_size: float


func _init(footprint: Rect2i, pillar_cells: Array, cell_size: float, make_sprite: Callable) -> void:
	name = "SpawnBase"
	_footprint = footprint
	_cell_size = cell_size
	y_sort_enabled = true
	collision_layer = 1
	collision_mask = 0
	var collision := CollisionShape2D.new()
	collision.shape = _core_shape
	add_child(collision)

	_ensure_cached_textures()
	beacon = _add_decoration(make_sprite, _spire_body_texture, SPIRE_VISUAL_SCALE)
	# offset 会随立绘倍率一起缩放。菜单与主世界的光柱、夜间辉光、点击测试
	# 均从 get_rect() 读取同一绘制矩形，避免移位后光口或热区留在原处。
	beacon.offset.y += BEACON_DROP_PX / SPIRE_VISUAL_SCALE
	var beacon_material := beacon.material as ShaderMaterial
	if beacon_material != null:
		var rect := beacon.get_rect()
		beacon_material.set_shader_parameter("sprite_rect", Vector4(
			rect.position.x, rect.position.y, rect.size.x, rect.size.y))

	var center := Vector2(footprint.position) + Vector2(footprint.size) * 0.5
	for i in range(pillar_cells.size()):
		var variant: int = COLUMN_VARIANTS[i]
		var texture: AtlasTexture = _column_textures[variant]
		_add_decoration(make_sprite, texture, COLUMN_VISUAL_SCALE)
		# 柱子立绘与碰撞使用同一格心。它们是独立的节点，不用原图左右两组重叠柱。
		_pillar_offsets.append((Vector2(pillar_cells[i]) + Vector2(0.5, 0.5) - center) * cell_size)
		var pillar_collision := CollisionShape2D.new()
		pillar_collision.shape = _pillar_shape
		add_child(pillar_collision)
		_pillar_collisions.append(pillar_collision)


static func _ensure_cached_textures() -> void:
	if _spire_body_texture == null:
		_spire_body_texture = AtlasTexture.new()
		_spire_body_texture.atlas = SPIRE
		_spire_body_texture.region = SPIRE_BODY_REGION
		_spire_body_texture.filter_clip = true
	if _column_textures.is_empty():
		for region: Rect2 in COLUMN_REGIONS:
			var texture := AtlasTexture.new()
			texture.atlas = COLUMN_ATLAS
			texture.region = region
			texture.filter_clip = true
			_column_textures.append(texture)


func _add_decoration(make_sprite: Callable, texture: Texture2D, visual_scale: float) -> Sprite2D:
	var sprite: Sprite2D = make_sprite.call(texture)
	sprite.scale = Vector2.ONE * visual_scale
	add_child(sprite)
	visuals.append(sprite)
	return sprite


func position_in_view(origin: Vector2, ground_y_scale: float) -> void:
	# 世界传入已经投影的原点和纵向比例。逻辑碰撞矩形随地面压缩，立绘保持直立。
	position = origin
	var ground_scale := Vector2(1.0, ground_y_scale)
	_core_shape.size = Vector2(_footprint.size) * _cell_size * ground_scale
	_pillar_shape.size = Vector2.ONE * _cell_size * ground_scale
	for i in range(_pillar_collisions.size()):
		var pillar_anchor := _pillar_offsets[i] * ground_scale
		visuals[i + 1].position = pillar_anchor
		_pillar_collisions[i].position = pillar_anchor
	reset_physics_interpolation()
