extends RefCounted
## 管理区块世界的自然物件图集、直立精灵着色、斜投影、接触阴影与大气景深参数。
## 通过组合方式服务 ChunkWorld，使区块世界不再继承独立样板 ForestPreview。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const SPRITE_SHADER = preload("res://scenes/forest_preview/forest_sprite.gdshader")
const SHADOW_SHADER = preload("res://scenes/forest_preview/forest_shadow.gdshader")
const TREE_PINE = preload("res://assets/world/forest/tree_pine.png")
# 下标对应已存区块的变体编号。只更新素材映射，旧存档里的树占地和树的位置可直接沿用。
const LARGE_TREES := [
	preload("res://assets/world/forest/tree_tall_fir.png"),
	preload("res://assets/world/forest/tree_amber.png"),
	preload("res://assets/world/forest/tree_tall_elm.png"),
	preload("res://assets/world/forest/tree_amber.png"),
]
const GRASSES := [
	preload("res://assets/world/forest/grass_thin.png"),
	preload("res://assets/world/forest/grass_moss.png"),
	preload("res://assets/world/forest/grass_tall_reed.png"),
	preload("res://assets/world/forest/grass_tall_straw.png"),
]
const SMALL_ROCKS := [
	preload("res://assets/world/forest/rock_small_gray.png"),
	preload("res://assets/world/forest/rock_small_moss.png"),
]
const LARGE_ROCKS := [
	preload("res://assets/world/forest/rock_large_gray.png"),
	preload("res://assets/world/forest/rock_large_brown.png"),
]
const LARGE_ROCK_VISUAL_SCALE: float = 1.4
const CONTACT_RING_FACTORS := [1.0, 0.73, 0.46]
const CONTACT_RING_OPACITIES := [0.25, 0.35, 0.60]
const CONTACT_SEGMENTS: int = 16

class PropView:
	var placement: Layout.Placement
	var biome_id: int = 0
	var node: Node2D
	# 物件脚底节点可能承载碰撞。单独记录精灵，区块场景可调整绘制范围而不碰物理节点。
	var sprite: Sprite2D
	var shadow: Sprite2D
	var collider: CollisionShape2D


var depth_enabled: bool = true
var haze_strength: float = 0.28
var haze_color := Color(0.38, 0.48, 0.52, 1.0)
var near_shade: float = 0.10
var form_shading: float = 0.18
var shadow_length: float = 0.65
var shadow_slant: float = 0.55
var shadow_opacity: float = 0.38
var shadow_color := Color(0.10, 0.16, 0.24, 1.0)
var contact_shadow_opacity: float = 0.30
var ambient_light := Color(1.0, 1.0, 1.0, 1.0)
var ambient_tint_add := Color(0.0, 0.0, 0.0, 0.0)
var sun_side: float = -1.0
var light_highlight_tint := Color(1.20, 1.10, 0.90, 1.0)
var light_shade_tint := Color(0.70, 0.82, 0.92, 1.0)
var light_shade_levels: float = 5.0
var light_normal_strength: float = 0.85
var tree_visual_scale: float = 1.5
var tree_root_lowering: float = 0.25

var _depth_materials: Array[ShaderMaterial] = []
var _all_lit_materials: Array[ShaderMaterial] = []
var _all_sprite_materials: Array[ShaderMaterial] = []
var _all_shadow_materials: Array[ShaderMaterial] = []
var _sprite_materials: Dictionary = {}
var _shadow_materials: Dictionary = {}
var _contact_unit_circle := PackedVector2Array()
var _lighting_cache_ready: bool = false
var _last_tint_add := Color.BLACK
var _last_haze_col := Color.BLACK
var _last_haze_str: float = -1.0
var _last_sun: float = 999.0
var _last_hi_tint := Color.BLACK
var _last_sh_tint := Color.BLACK
var _last_sh_col := Color.BLACK
var _last_sh_op: float = -1.0
var _last_shade_levels: float = -1.0
var _last_normal_str: float = -1.0
var _plains_trees: Array[Texture2D] = []
var _plains_grass: Array[Texture2D] = []
var _plains_small_rocks: Array[Texture2D] = []
var _snow_trees: Array[Texture2D] = []
var _snow_grass: Array[Texture2D] = []
var _snow_small_rocks: Array[Texture2D] = []
var _snow_large_rocks: Array[Texture2D] = []
var _desert_grass: Array[Texture2D] = []
var _desert_small_rocks: Array[Texture2D] = []
var _desert_large_rocks: Array[Texture2D] = []


func _init() -> void:
	# 预计算单位圆顶点，避免每次重绘接触阴影时对所有树重复执行三角函数。
	_contact_unit_circle.resize(CONTACT_SEGMENTS)
	for i in range(CONTACT_SEGMENTS):
		var angle := TAU * float(i) / float(CONTACT_SEGMENTS)
		_contact_unit_circle[i] = Vector2(cos(angle), sin(angle))
	_load_biome_textures()


static func _load_biome_tex(res_path: String, fallback: Texture2D) -> Texture2D:
	var tex := ItemDefinition.load_texture_from_res(res_path)
	return tex if tex != null else fallback


func _load_biome_textures() -> void:
	var p_oak := _load_biome_tex("res://assets/world/biomes/plains/tree_oak.png", TREE_PINE)
	var p_birch := _load_biome_tex("res://assets/world/biomes/plains/tree_birch.png", LARGE_TREES[2])
	_plains_trees = [p_oak, p_birch, p_oak, p_birch]
	var p_g0 := _load_biome_tex("res://assets/world/biomes/plains/grass_meadow.png", GRASSES[0])
	var p_g1 := _load_biome_tex("res://assets/world/biomes/plains/grass_reed.png", GRASSES[2])
	var p_g2 := _load_biome_tex("res://assets/world/biomes/plains/plains_shrub.png", GRASSES[1])
	_plains_grass = [p_g0, p_g1, p_g2, p_g0]
	var p_rs := _load_biome_tex("res://assets/world/biomes/plains/rock_plains_small.png", SMALL_ROCKS[0])
	_plains_small_rocks = [p_rs, p_rs]

	var s_spruce := _load_biome_tex("res://assets/world/biomes/snow/tree_snow_spruce.png", LARGE_TREES[0])
	var s_pine := _load_biome_tex("res://assets/world/biomes/snow/tree_frost_pine.png", TREE_PINE)
	_snow_trees = [s_spruce, s_pine, s_spruce, s_pine]
	var s_g0 := _load_biome_tex("res://assets/world/biomes/snow/snow_grass.png", GRASSES[0])
	var s_g1 := _load_biome_tex("res://assets/world/biomes/snow/snow_shrub.png", GRASSES[1])
	_snow_grass = [s_g0, s_g1, s_g0, s_g1]
	var s_rs := _load_biome_tex("res://assets/world/biomes/snow/rock_snow_small.png", SMALL_ROCKS[0])
	var s_rl := _load_biome_tex("res://assets/world/biomes/snow/rock_snow_large.png", LARGE_ROCKS[0])
	_snow_small_rocks = [s_rs, s_rs]
	_snow_large_rocks = [s_rl, s_rl]

	var d_g0 := _load_biome_tex("res://assets/world/biomes/desert/desert_grass.png", GRASSES[3])
	var d_g1 := _load_biome_tex("res://assets/world/biomes/desert/desert_bush.png", GRASSES[1])
	var d_g2 := _load_biome_tex("res://assets/world/biomes/desert/desert_snag.png", GRASSES[3])
	_desert_grass = [d_g0, d_g0, d_g1, d_g2]
	var d_rs := _load_biome_tex("res://assets/world/biomes/desert/rock_sand_small.png", SMALL_ROCKS[0])
	var d_rl0 := _load_biome_tex("res://assets/world/biomes/desert/rock_sand_outcrop.png", LARGE_ROCKS[1])
	var d_rl1 := _load_biome_tex("res://assets/world/biomes/desert/rock_sand_large.png", LARGE_ROCKS[1])
	_desert_small_rocks = [d_rs, d_rs]
	_desert_large_rocks = [d_rl0, d_rl1]


static func kind_name(kind: Layout.Kind) -> StringName:
	match kind:
		Layout.Kind.GRASS:
			return &"grass"
		Layout.Kind.SMALL_TREE:
			return &"small_tree"
		Layout.Kind.LARGE_TREE:
			return &"large_tree"
		Layout.Kind.SMALL_ROCK:
			return &"small_rock"
		Layout.Kind.LARGE_ROCK:
			return &"large_rock"
		_:
			return &"empty"


func register_depth_material(shader_material: ShaderMaterial, perspective_rate: float) -> void:
	set_depth_uniforms(shader_material, perspective_rate)
	if not _depth_materials.has(shader_material):
		_depth_materials.append(shader_material)
	if not _all_lit_materials.has(shader_material):
		_all_lit_materials.append(shader_material)
	shader_material.set_shader_parameter("light_shade_levels", light_shade_levels)
	shader_material.set_shader_parameter("normal_strength", light_normal_strength)


func register_sprite_material(shader_material: ShaderMaterial, perspective_rate: float) -> void:
	register_depth_material(shader_material, perspective_rate)
	_set_sprite_light_uniforms(shader_material)
	if not _all_sprite_materials.has(shader_material):
		_all_sprite_materials.append(shader_material)


func unregister_depth_material(shader_material: ShaderMaterial) -> void:
	_depth_materials.erase(shader_material)
	_all_lit_materials.erase(shader_material)
	_all_sprite_materials.erase(shader_material)
	_all_shadow_materials.erase(shader_material)


func set_depth_uniforms(shader_material: ShaderMaterial, perspective_rate: float) -> void:
	shader_material.set_shader_parameter("depth_enabled", depth_enabled)
	shader_material.set_shader_parameter("haze_strength", haze_strength)
	shader_material.set_shader_parameter("haze_color", haze_color)
	shader_material.set_shader_parameter("near_shade", near_shade)
	shader_material.set_shader_parameter("perspective_strength", perspective_rate)
	shader_material.set_shader_parameter("ambient_light", Color.WHITE)
	shader_material.set_shader_parameter("ambient_tint_add", ambient_tint_add)
	shader_material.set_shader_parameter("light_shade_levels", light_shade_levels)
	shader_material.set_shader_parameter("normal_strength", light_normal_strength)


func _set_sprite_light_uniforms(shader_material: ShaderMaterial) -> void:
	shader_material.set_shader_parameter("sun_side", sun_side)
	shader_material.set_shader_parameter("light_highlight_tint", light_highlight_tint)
	shader_material.set_shader_parameter("light_shade_tint", light_shade_tint)


## 将昼夜系统当前采样到的雾色、日照方向、分档光参数与斜影强度同步到在场材质（全局暗化由 WorldModulate 承担）。
func apply_time_lighting(sample: Dictionary, force_refresh: bool = false) -> void:
	ambient_light = sample["ambient_light"]
	ambient_tint_add = sample["ambient_tint_add"]
	var next_haze: Color = sample.get("haze_color_shader", sample["haze_color"])
	var next_haze_str := float(sample["haze_strength"])
	var next_sun := float(sample["sun_side"])
	var next_hi: Color = sample["light_highlight_tint"]
	var next_sh: Color = sample["light_shade_tint"]
	var next_sh_col: Color = sample["shadow_color"]
	var next_sh_op := float(sample["shadow_opacity"])

	haze_color = next_haze
	haze_strength = next_haze_str
	sun_side = next_sun
	light_highlight_tint = next_hi
	light_shade_tint = next_sh
	shadow_slant = float(sample["shadow_slant"])
	shadow_length = float(sample["shadow_length"])
	shadow_opacity = next_sh_op
	shadow_color = next_sh_col
	contact_shadow_opacity = float(sample["contact_shadow_opacity"])

	var depth_dirty := force_refresh or not _lighting_cache_ready or (
		not _color_close(ambient_tint_add, _last_tint_add)
		or not _color_close(haze_color, _last_haze_col)
		or absf(haze_strength - _last_haze_str) > 0.0008
	)
	var lit_dirty := force_refresh or not _lighting_cache_ready or (
		absf(light_shade_levels - _last_shade_levels) > 0.0008
		or absf(light_normal_strength - _last_normal_str) > 0.0008
	)
	var sprite_dirty := force_refresh or not _lighting_cache_ready or (
		absf(sun_side - _last_sun) > 0.0008
		or not _color_close(light_highlight_tint, _last_hi_tint)
		or not _color_close(light_shade_tint, _last_sh_tint)
	)
	var shadow_dirty := force_refresh or not _lighting_cache_ready or (
		not _color_close(shadow_color, _last_sh_col)
		or absf(shadow_opacity - _last_sh_op) > 0.0008
	)

	if depth_dirty:
		_last_tint_add = ambient_tint_add
		_last_haze_col = haze_color
		_last_haze_str = haze_strength
		for depth_material in _depth_materials:
			if depth_material == null:
				continue
			depth_material.set_shader_parameter("ambient_light", Color.WHITE)
			depth_material.set_shader_parameter("ambient_tint_add", ambient_tint_add)
			depth_material.set_shader_parameter("haze_color", haze_color)
			depth_material.set_shader_parameter("haze_strength", haze_strength)

	if lit_dirty:
		_last_shade_levels = light_shade_levels
		_last_normal_str = light_normal_strength
		for lit_material in _all_lit_materials:
			if lit_material == null:
				continue
			lit_material.set_shader_parameter("light_shade_levels", light_shade_levels)
			lit_material.set_shader_parameter("normal_strength", light_normal_strength)

	if sprite_dirty:
		_last_sun = sun_side
		_last_hi_tint = light_highlight_tint
		_last_sh_tint = light_shade_tint
		for sprite_material in _all_sprite_materials:
			if sprite_material == null:
				continue
			_set_sprite_light_uniforms(sprite_material)

	if shadow_dirty:
		_last_sh_col = shadow_color
		_last_sh_op = shadow_opacity
		for shadow_material in _all_shadow_materials:
			if shadow_material == null:
				continue
			shadow_material.set_shader_parameter("shadow_color", shadow_color)
			shadow_material.set_shader_parameter("shadow_opacity", shadow_opacity)
	_lighting_cache_ready = true


static func _color_close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) <= 0.0008 and absf(a.g - b.g) <= 0.0008 and absf(a.b - b.b) <= 0.0008


func apply_depth_materials(perspective_rate: float) -> void:
	for depth_material in _depth_materials:
		set_depth_uniforms(depth_material, perspective_rate)


func set_perspective_rate(perspective_rate: float) -> void:
	for depth_material in _depth_materials:
		depth_material.set_shader_parameter("perspective_strength", perspective_rate)


func update_atmosphere(center: Vector2, height: float) -> void:
	for depth_material in _depth_materials:
		depth_material.set_shader_parameter("view_center", center)
		depth_material.set_shader_parameter("view_height", height)


## 计算所有生态树贴图可能达到的宽与高，区块场景据此预载远处树根和落影。
func tree_art_extent() -> Vector2:
	var size := TREE_PINE.get_size()
	for texture: Texture2D in LARGE_TREES:
		size = size.max(texture.get_size())
	for texture: Texture2D in _plains_trees:
		size = size.max(texture.get_size() * 1.22)
	for texture: Texture2D in _snow_trees:
		size = size.max(texture.get_size() * 1.22)
	return size * tree_visual_scale


func rooted_sprite(texture: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.offset = Vector2(-floorf(texture.get_width() * 0.5), -texture.get_height())
	return sprite


## 静态立绘统一入口：局部原点为树根或脚底，整张贴图按同一材质共享并跟随根部透视缩放。
func upright_sprite(texture: Texture2D, perspective_rate: float = 0.0) -> Sprite2D:
	var sprite := rooted_sprite(texture)
	sprite.material = _get_sprite_material(texture, perspective_rate)
	return sprite


func _get_sprite_material(texture: Texture2D, perspective_rate: float) -> ShaderMaterial:
	if _sprite_materials.has(texture):
		return _sprite_materials[texture] as ShaderMaterial
	var sprite_material := ShaderMaterial.new()
	sprite_material.shader = SPRITE_SHADER
	sprite_material.set_shader_parameter("sprite_rect", Vector4(
		-floorf(texture.get_width() * 0.5), -texture.get_height(),
		texture.get_width(), texture.get_height()))
	sprite_material.set_shader_parameter("form_shading", form_shading)
	register_sprite_material(sprite_material, perspective_rate)
	_sprite_materials[texture] = sprite_material
	return sprite_material


func make_shadow_material(height: float, perspective_rate: float, track_dynamic: bool = true) -> ShaderMaterial:
	var shadow_material := ShaderMaterial.new()
	shadow_material.shader = SHADOW_SHADER
	shadow_material.set_shader_parameter("silhouette_height", height)
	shadow_material.set_shader_parameter("shadow_color", shadow_color)
	shadow_material.set_shader_parameter("shadow_opacity", shadow_opacity)
	register_depth_material(shadow_material, perspective_rate)
	if track_dynamic and not _all_shadow_materials.has(shadow_material):
		_all_shadow_materials.append(shadow_material)
	return shadow_material


func shadow_transform(root: Vector2, y_scale: float) -> Transform2D:
	return Transform2D(Vector2(0.90, 0.0),
		Vector2(-shadow_slant, -shadow_length * y_scale), root)


## 立绘、投影、景深排序和受击反馈都从这一处取得显示根点。
func prop_root_at(placement: Layout.Placement, ground_corner: Vector2, projection: WorldProjection) -> Vector2:
	var center := ground_corner + Vector2(placement.cells.size) * Layout.CELL_SIZE * 0.5
	if placement.is_tree():
		center.y += Layout.CELL_SIZE * tree_root_lowering
	return projection.ground_to_view(center)


func _resolve_prop_texture(placement: Layout.Placement, biome_id: int) -> Texture2D:
	var v := maxi(0, placement.variant)
	match placement.kind:
		Layout.Kind.GRASS:
			match biome_id:
				Generator.BiomeId.PLAINS:
					return _plains_grass[v % _plains_grass.size()]
				Generator.BiomeId.SNOW:
					return _snow_grass[v % _snow_grass.size()]
				Generator.BiomeId.DESERT:
					return _desert_grass[v % _desert_grass.size()]
				_:
					return GRASSES[v % GRASSES.size()]
		Layout.Kind.SMALL_TREE:
			match biome_id:
				Generator.BiomeId.PLAINS:
					return _plains_trees[v % _plains_trees.size()]
				Generator.BiomeId.SNOW:
					return _snow_trees[v % _snow_trees.size()]
				_:
					return TREE_PINE
		Layout.Kind.LARGE_TREE:
			match biome_id:
				Generator.BiomeId.PLAINS:
					return _plains_trees[v % _plains_trees.size()]
				Generator.BiomeId.SNOW:
					return _snow_trees[v % _snow_trees.size()]
				_:
					return LARGE_TREES[v % LARGE_TREES.size()]
		Layout.Kind.SMALL_ROCK:
			match biome_id:
				Generator.BiomeId.PLAINS:
					return _plains_small_rocks[v % _plains_small_rocks.size()]
				Generator.BiomeId.SNOW:
					return _snow_small_rocks[v % _snow_small_rocks.size()]
				Generator.BiomeId.DESERT:
					return _desert_small_rocks[v % _desert_small_rocks.size()]
				_:
					return SMALL_ROCKS[v % SMALL_ROCKS.size()]
		Layout.Kind.LARGE_ROCK:
			match biome_id:
				Generator.BiomeId.SNOW:
					return _snow_large_rocks[v % _snow_large_rocks.size()]
				Generator.BiomeId.DESERT:
					return _desert_large_rocks[v % _desert_large_rocks.size()]
				_:
					return LARGE_ROCKS[v % LARGE_ROCKS.size()]
		_:
			return TREE_PINE


func create_prop(placement: Layout.Placement, objects_layer: Node2D, shadows_layer: Node2D, perspective_rate: float, biome_id: int = 0) -> PropView:
	var view := PropView.new()
	view.placement = placement
	view.biome_id = biome_id
	var texture: Texture2D = _resolve_prop_texture(placement, biome_id)
	var sprite := upright_sprite(texture, perspective_rate)
	view.sprite = sprite
	if not placement.is_solid():
		if biome_id != Generator.BiomeId.FOREST:
			sprite.flip_h = (placement.variant & 1) == 1
		objects_layer.add_child(sprite)
		view.node = sprite
		return view

	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	# 放大立绘和影子时保持根部不动，碰撞尺寸仍由逻辑占地决定。
	if placement.is_tree():
		var scale_factor := tree_visual_scale
		if biome_id == Generator.BiomeId.PLAINS or biome_id == Generator.BiomeId.SNOW:
			scale_factor = tree_visual_scale * (1.22 if placement.kind == Layout.Kind.LARGE_TREE else 0.92)
		sprite.scale = Vector2.ONE * scale_factor
		sprite.flip_h = placement.variant >= 2
	elif placement.kind == Layout.Kind.LARGE_ROCK:
		sprite.scale = Vector2.ONE * (1.25 if biome_id == Generator.BiomeId.DESERT else LARGE_ROCK_VISUAL_SCALE)
		if biome_id != Generator.BiomeId.FOREST:
			sprite.flip_h = (placement.variant & 1) == 1
	elif placement.kind == Layout.Kind.SMALL_ROCK and biome_id != Generator.BiomeId.FOREST:
		sprite.flip_h = (placement.variant & 1) == 1
	body.add_child(sprite)
	view.collider = CollisionShape2D.new()
	view.collider.shape = RectangleShape2D.new()
	body.add_child(view.collider)
	objects_layer.add_child(body)
	view.node = body

	view.shadow = rooted_sprite(texture)
	view.shadow.flip_h = sprite.flip_h
	shadows_layer.add_child(view.shadow)
	if not _shadow_materials.has(texture):
		var shadow_material := make_shadow_material(texture.get_height(), perspective_rate)
		shadow_material.set_shader_parameter("clip_tree_shadow", true)
		_shadow_materials[texture] = shadow_material
	return view


func project_prop(view: PropView, grounding: Vector2, projection: WorldProjection) -> void:
	view.node.position = prop_root_at(view.placement, grounding, projection)
	view.node.reset_physics_interpolation()
	if view.collider == null:
		return
	# 节点原点跟着立绘根部排序，子碰撞形状偏移回占地中心，圆形玩家仍撞到原格边。
	var extent := Vector2(view.placement.cells.size * Layout.CELL_SIZE)
	var collision_center := projection.ground_to_view(grounding + extent * 0.5)
	view.collider.position = collision_center - view.node.position
	var collision_shape := view.collider.shape as RectangleShape2D
	collision_shape.size = projection.ground_to_view(extent)
	update_prop_shadow_transform(view, projection.y_scale)


static func _is_rock_kind(kind: Layout.Kind) -> bool:
	return kind == Layout.Kind.SMALL_ROCK or kind == Layout.Kind.LARGE_ROCK


static func _rock_shadow_lift(view: PropView) -> float:
	if view == null or view.placement == null or not _is_rock_kind(view.placement.kind):
		return 0.0
	if view.sprite == null or view.sprite.texture == null:
		return 0.0
	return float(view.sprite.texture.get_height()) * 0.24 * view.sprite.scale.y


static func _rock_contact_lift(view: PropView) -> float:
	if view == null or view.placement == null or not _is_rock_kind(view.placement.kind):
		return 0.0
	if view.sprite == null or view.sprite.texture == null:
		return 0.0
	return float(view.sprite.texture.get_height()) * 0.16 * view.sprite.scale.y


## 仅更新实体物件（树/石）的地面斜影矩阵，用于昼夜日影平滑扫动而不重建节点。
func update_prop_shadow_transform(view: PropView, y_scale: float) -> void:
	if view.shadow == null:
		return
	var shadow_anchor := view.node.position - Vector2(0.0, _rock_shadow_lift(view))
	if depth_enabled:
		view.shadow.material = _shadow_materials[view.shadow.texture]
		view.shadow.self_modulate = Color.WHITE
		view.shadow.transform = shadow_transform(shadow_anchor, y_scale)
	else:
		view.shadow.material = null
		view.shadow.self_modulate = Color(0.13, 0.20, 0.33, 0.30)
		view.shadow.transform = Transform2D(
			Vector2(0.90, 0.0), Vector2(-0.58, -0.30), shadow_anchor)
	# 用局部缩放保留投影根点，只增大影子的基向量。
	view.shadow.transform = view.shadow.transform.scaled_local(view.sprite.scale)
	view.shadow.reset_physics_interpolation()


func remove_prop(prop: PropView, objects_layer: Node2D, shadows_layer: Node2D) -> void:
	objects_layer.remove_child(prop.node)
	prop.node.queue_free()
	if prop.shadow != null:
		shadows_layer.remove_child(prop.shadow)
		prop.shadow.queue_free()


## 仅对有实体碰撞的树/石绘制 3 圈接触阴影，复用预计算单位圆顶点减少每帧 CPU 开销。
## 正式世界将顶点保存在每块的局部坐标，透明度交给共享材质。菜单沿用原先的整层绘制。
func draw_contacts(contacts_node: Node2D, solid_props: Array[PropView], projection: WorldProjection, per_chunk: bool = false) -> void:
	var origin := contacts_node.position if per_chunk else Vector2.ZERO
	var base_opacity := 1.0 if per_chunk else contact_shadow_opacity
	var polygon := PackedVector2Array()
	polygon.resize(CONTACT_SEGMENTS)
	for view in solid_props:
		if view.collider == null:
			continue
		var extent := Vector2(view.placement.cells.size * Layout.CELL_SIZE)
		var radii := projection.ground_to_view(extent * Vector2(0.46, 0.28))
		var root_pos := view.node.position - origin - Vector2(0.0, _rock_contact_lift(view))
		for ring in range(3):
			var ring_radii: Vector2 = radii * float(CONTACT_RING_FACTORS[ring])
			var opacity: float = base_opacity * float(CONTACT_RING_OPACITIES[ring])
			for vertex in range(CONTACT_SEGMENTS):
				polygon[vertex] = (root_pos + _contact_unit_circle[vertex] * ring_radii).round()
			contacts_node.draw_colored_polygon(polygon, Color(
				shadow_color.r, shadow_color.g, shadow_color.b, opacity))
