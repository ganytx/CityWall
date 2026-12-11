extends Node2D
## 独立四生态样板展示场景（森林 / 平原 / 雪地 / 沙漠），复用 Player 与 2.5D 透视阴影管线，
## 便于直观检查新素材风格、色调融合度与低像素细节密度，不修改主世界生成器。

const Layout = preload("res://scenes/biome_preview/biome_layout.gd")
const GroundProjection = preload("res://scenes/forest_preview/forest_projection.gd")
const PlayerController = preload("res://scenes/player/player_controller.gd")
const SPRITE_SHADER = preload("res://scenes/forest_preview/forest_sprite.gdshader")
const SHADOW_SHADER = preload("res://scenes/forest_preview/forest_shadow.gdshader")

const LARGE_ROCK_VISUAL_SCALE: float = 1.4

@export var world_seed: int = 20261211
@export_enum("全景四生态", "平原", "雪地", "沙漠", "森林") var start_mode: int = Layout.ViewMode.ALL_FOUR
@export var show_grid: bool = false

@export_group("Vegetation")
@export_range(1.0, 6.0, 0.25) var tree_visual_scale: float = 1.5
@export_range(0.0, 0.45, 0.01) var tree_root_lowering: float = 0.25

@export_group("Depth")
@export var depth_enabled: bool = true
@export_range(0.5, 1.0, 0.03125) var ground_y_scale: float = 0.6875
@export_range(0.0, 0.5, 0.01) var haze_strength: float = 0.26
@export var haze_color := Color(0.38, 0.48, 0.52, 1.0)
@export_range(0.0, 0.3, 0.01) var near_shade: float = 0.10
@export_range(0.0, 0.4, 0.01) var form_shading: float = 0.18
@export_range(0.0, 0.4, 0.01) var woodland_shade: float = 0.16

@export_group("Shadows")
@export_range(0.1, 1.2, 0.05) var shadow_length: float = 0.62
@export_range(-1.0, 1.0, 0.05) var shadow_slant: float = 0.55
@export_range(0.0, 0.7, 0.01) var shadow_opacity: float = 0.36
@export var shadow_color := Color(0.10, 0.16, 0.24, 1.0)
@export_range(0.0, 0.6, 0.01) var contact_shadow_opacity: float = 0.30

@onready var ground: ColorRect = $Ground
@onready var boundary: CollisionPolygon2D = $Boundary/Outline
@onready var shadows: Node2D = $Shadows
@onready var contacts: Node2D = $ContactShadows
@onready var objects: Node2D = $YSorted
@onready var player: PlayerController = $YSorted/Player
@onready var camera: Camera2D = $YSorted/Player/Camera2D
@onready var player_sprite: AnimatedSprite2D = $YSorted/Player/AnimatedSprite2D
@onready var grid_overlay: Node2D = $GridOverlay
@onready var seed_label: Label = $HUD/TopBar/SeedLabel
@onready var mode_buttons: HBoxContainer = $HUD/TopBar/ModeButtons

var layout := Layout.new()
var projection := GroundProjection.new()
var current_mode: int = Layout.ViewMode.ALL_FOUR
var highlighted_cell := Vector2i(-1, -1)
var seed_value: int = 0
var _depth_toggle_queued: bool = false
var _views: Array[PropView] = []
var _depth_materials: Array[ShaderMaterial] = []
var _sprite_materials: Dictionary = {}
var _shadow_materials: Dictionary = {}
var _tex_cache: Dictionary[String, Texture2D] = {}
var _player_shadow: AnimatedSprite2D
var _player_shadow_material: ShaderMaterial
var _player_contact_polygon := PackedVector2Array()
var _live_haze_color := Color(0.38, 0.48, 0.52, 1.0)

var _forest_trees_large: Array[Texture2D] = []
var _forest_tree_small: Texture2D
var _forest_rocks_large: Array[Texture2D] = []
var _forest_rocks_small: Array[Texture2D] = []
var _forest_floras: Array[Texture2D] = []

var _plains_trees: Array[Texture2D] = []
var _plains_rock_small: Texture2D
var _plains_floras: Array[Texture2D] = []

var _snow_trees: Array[Texture2D] = []
var _snow_rock_large: Texture2D
var _snow_rock_small: Texture2D
var _snow_floras: Array[Texture2D] = []

var _desert_rocks_large: Array[Texture2D] = []
var _desert_rock_small: Texture2D
var _desert_floras: Array[Texture2D] = []

var _copper_tex: Texture2D
var _crystal_tex: Texture2D


class PropView:
	var placement: Layout.Placement
	var node: Node2D
	var sprite: Sprite2D
	var shadow: Sprite2D
	var collider: CollisionShape2D


func _ready() -> void:
	current_mode = start_mode
	seed_value = world_seed if world_seed != 0 else _draw_seed()
	_load_all_textures()
	_bind_ground_textures()
	_setup_mode_buttons()
	_setup_view_layers()
	_rebuild_world(true)


## 兼容新生成尚未经编辑器扫描 .import 的贴图路径：优先 load()，缺失时回退 Image.load_from_file()。
func _load_tex(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	assert(tex != null, "Missing biome texture: " + res_path)
	_tex_cache[res_path] = tex
	return tex


func _load_all_textures() -> void:
	_forest_trees_large = [
		_load_tex("res://assets/world/forest/tree_tall_fir.png"),
		_load_tex("res://assets/world/forest/tree_amber.png"),
		_load_tex("res://assets/world/forest/tree_tall_elm.png"),
	]
	_forest_tree_small = _load_tex("res://assets/world/forest/tree_pine.png")
	_forest_rocks_large = [
		_load_tex("res://assets/world/forest/rock_large_gray.png"),
		_load_tex("res://assets/world/forest/rock_large_brown.png"),
	]
	_forest_rocks_small = [
		_load_tex("res://assets/world/forest/rock_small_gray.png"),
		_load_tex("res://assets/world/forest/rock_small_moss.png"),
	]
	_forest_floras = [
		_load_tex("res://assets/world/forest/grass_thin.png"),
		_load_tex("res://assets/world/forest/grass_moss.png"),
		_load_tex("res://assets/world/forest/grass_tall_reed.png"),
		_load_tex("res://assets/world/forest/grass_tall_straw.png"),
	]

	_plains_trees = [
		_load_tex("res://assets/world/biomes/plains/tree_oak.png"),
		_load_tex("res://assets/world/biomes/plains/tree_birch.png"),
	]
	_plains_rock_small = _load_tex("res://assets/world/biomes/plains/rock_plains_small.png")
	_plains_floras = [
		_load_tex("res://assets/world/biomes/plains/grass_meadow.png"),
		_load_tex("res://assets/world/biomes/plains/grass_reed.png"),
		_load_tex("res://assets/world/biomes/plains/plains_shrub.png"),
	]

	_snow_trees = [
		_load_tex("res://assets/world/biomes/snow/tree_snow_spruce.png"),
		_load_tex("res://assets/world/biomes/snow/tree_frost_pine.png"),
	]
	_snow_rock_large = _load_tex("res://assets/world/biomes/snow/rock_snow_large.png")
	_snow_rock_small = _load_tex("res://assets/world/biomes/snow/rock_snow_small.png")
	_snow_floras = [
		_load_tex("res://assets/world/biomes/snow/snow_shrub.png"),
		_load_tex("res://assets/world/biomes/snow/snow_grass.png"),
	]

	_desert_rocks_large = [
		_load_tex("res://assets/world/biomes/desert/rock_sand_outcrop.png"),
		_load_tex("res://assets/world/biomes/desert/rock_sand_large.png"),
	]
	_desert_rock_small = _load_tex("res://assets/world/biomes/desert/rock_sand_small.png")
	_desert_floras = [
		_load_tex("res://assets/world/biomes/desert/desert_bush.png"),
		_load_tex("res://assets/world/biomes/desert/desert_grass.png"),
		_load_tex("res://assets/world/biomes/desert/desert_snag.png"),
	]

	_copper_tex = _load_tex("res://assets/world/build/copper_ore.png")
	_crystal_tex = _load_tex("res://assets/world/build/blue_crystal.png")


func _bind_ground_textures() -> void:
	var mat := ground.material as ShaderMaterial
	mat.set_shader_parameter("forest_a", _load_tex("res://assets/world/forest/ground_dirt.png"))
	mat.set_shader_parameter("forest_b", _load_tex("res://assets/world/forest/ground_moss.png"))
	mat.set_shader_parameter("plains_a", _load_tex("res://assets/world/biomes/plains/ground_meadow.png"))
	mat.set_shader_parameter("plains_b", _load_tex("res://assets/world/biomes/plains/ground_path.png"))
	mat.set_shader_parameter("snow_a", _load_tex("res://assets/world/biomes/snow/ground_snow.png"))
	mat.set_shader_parameter("snow_b", _load_tex("res://assets/world/biomes/snow/ground_frost.png"))
	mat.set_shader_parameter("desert_a", _load_tex("res://assets/world/biomes/desert/ground_sand.png"))
	mat.set_shader_parameter("desert_b", _load_tex("res://assets/world/biomes/desert/ground_sandstone.png"))
	mat.set_shader_parameter("world_size", Layout.WORLD_SIZE)
	mat.set_shader_parameter("woodland_shade", woodland_shade)
	_depth_materials.append(mat)


func _setup_mode_buttons() -> void:
	var specs: Array = [
		{"mode": Layout.ViewMode.ALL_FOUR, "label": "1 全景四生态"},
		{"mode": Layout.ViewMode.PLAINS, "label": "2 平原"},
		{"mode": Layout.ViewMode.SNOW, "label": "3 雪地"},
		{"mode": Layout.ViewMode.DESERT, "label": "4 沙漠"},
		{"mode": Layout.ViewMode.FOREST, "label": "5 森林"},
	]
	for spec_v: Variant in specs:
		var spec := spec_v as Dictionary
		var btn := Button.new()
		btn.text = String(spec["label"])
		btn.focus_mode = Control.FOCUS_NONE
		var m := int(spec["mode"])
		btn.pressed.connect(func() -> void: _switch_mode(m))
		mode_buttons.add_child(btn)
	var reroll := Button.new()
	reroll.text = "R 换种子"
	reroll.focus_mode = Control.FOCUS_NONE
	reroll.pressed.connect(func() -> void:
		seed_value = _draw_seed()
		_rebuild_world(false)
	)
	mode_buttons.add_child(reroll)


func _switch_mode(new_mode: int) -> void:
	if current_mode == new_mode:
		return
	current_mode = new_mode
	_rebuild_world(true)


func _rebuild_world(reset_player: bool) -> void:
	for view in _views:
		if is_instance_valid(view.node):
			view.node.queue_free()
		if view.shadow != null and is_instance_valid(view.shadow):
			view.shadow.queue_free()
	_views.clear()

	layout.generate(seed_value, current_mode)
	_upload_ground_masks()
	for placement in layout.placements:
		_add_placement(placement)
	if reset_player:
		player.position = projection.ground_to_view(Layout.cell_to_world(Layout.SPAWN_CELL) + Vector2.ONE * Layout.CELL_SIZE * 0.5)
	_live_haze_color = _target_haze_for_player()
	_apply_depth_mode()
	_update_status_text()


func _upload_ground_masks() -> void:
	var b_img := Image.create_empty(Layout.DIMENSIONS.x, Layout.DIMENSIONS.y, false, Image.FORMAT_RGBA8)
	var d_img := Image.create_empty(Layout.DIMENSIONS.x, Layout.DIMENSIONS.y, false, Image.FORMAT_R8)
	for y in range(Layout.DIMENSIONS.y):
		for x in range(Layout.DIMENSIONS.x):
			var idx := y * Layout.DIMENSIONS.x + x
			b_img.set_pixel(x, y, layout.biome_weights[idx])
			d_img.set_pixel(x, y, Color(layout.detail_field[idx], 0.0, 0.0))
	var mat := ground.material as ShaderMaterial
	mat.set_shader_parameter("biome_mask", ImageTexture.create_from_image(b_img))
	mat.set_shader_parameter("detail_mask", ImageTexture.create_from_image(d_img))


func _pick_texture(placement: Layout.Placement) -> Texture2D:
	match placement.kind:
		Layout.Kind.COPPER:
			return _copper_tex
		Layout.Kind.CRYSTAL:
			return _crystal_tex
		Layout.Kind.TREE_LARGE, Layout.Kind.TREE_SMALL:
			match placement.biome:
				Layout.Biome.FOREST:
					return _forest_trees_large[placement.variant % _forest_trees_large.size()] if placement.kind == Layout.Kind.TREE_LARGE else _forest_tree_small
				Layout.Biome.PLAINS:
					return _plains_trees[placement.variant % _plains_trees.size()]
				Layout.Biome.SNOW:
					return _snow_trees[0] if placement.kind == Layout.Kind.TREE_LARGE else _snow_trees[1]
				_:
					return _forest_tree_small
		Layout.Kind.ROCK_LARGE:
			match placement.biome:
				Layout.Biome.FOREST:
					return _forest_rocks_large[placement.variant % _forest_rocks_large.size()]
				Layout.Biome.SNOW:
					return _snow_rock_large
				Layout.Biome.DESERT:
					return _desert_rocks_large[placement.variant % _desert_rocks_large.size()]
				_:
					return _plains_rock_small
		Layout.Kind.ROCK_SMALL:
			match placement.biome:
				Layout.Biome.FOREST:
					return _forest_rocks_small[placement.variant % _forest_rocks_small.size()]
				Layout.Biome.SNOW:
					return _snow_rock_small
				Layout.Biome.DESERT:
					return _desert_rock_small
				_:
					return _plains_rock_small
		_:
			match placement.biome:
				Layout.Biome.FOREST:
					return _forest_floras[placement.variant % _forest_floras.size()]
				Layout.Biome.PLAINS:
					return _plains_floras[placement.variant % _plains_floras.size()]
				Layout.Biome.SNOW:
					return _snow_floras[placement.variant % _snow_floras.size()]
				_:
					return _desert_floras[placement.variant % _desert_floras.size()]


func _add_placement(placement: Layout.Placement) -> PropView:
	var view := PropView.new()
	view.placement = placement
	_views.append(view)
	var texture := _pick_texture(placement)
	var sprite := _upright_sprite(texture)
	view.sprite = sprite
	if not placement.is_solid():
		objects.add_child(sprite)
		view.node = sprite
		return view

	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	if placement.is_tree():
		sprite.scale = Vector2.ONE * tree_visual_scale
		sprite.flip_h = placement.variant >= 2
	elif placement.kind == Layout.Kind.ROCK_LARGE:
		sprite.scale = Vector2.ONE * LARGE_ROCK_VISUAL_SCALE
	body.add_child(sprite)
	view.collider = CollisionShape2D.new()
	view.collider.shape = RectangleShape2D.new()
	body.add_child(view.collider)
	objects.add_child(body)
	view.node = body

	view.shadow = _rooted_sprite(texture)
	view.shadow.flip_h = sprite.flip_h
	shadows.add_child(view.shadow)
	if not _shadow_materials.has(texture):
		var shadow_material := _make_shadow_material(texture.get_height())
		shadow_material.set_shader_parameter("clip_tree_shadow", true)
		_shadow_materials[texture] = shadow_material
	return view


func _draw_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(1, 2147483647)


func _setup_view_layers() -> void:
	_build_player_effects()
	var contact_material := _make_shadow_material(1.0)
	contact_material.set_shader_parameter("height_fade", false)
	contact_material.set_shader_parameter("shadow_opacity", 1.0)
	contacts.material = contact_material
	contacts.draw.connect(_draw_contacts)
	grid_overlay.draw.connect(_draw_grid)
	grid_overlay.visible = show_grid


func _rooted_sprite(texture: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.offset = Vector2(-floorf(texture.get_width() * 0.5), -texture.get_height())
	return sprite


func _upright_sprite(texture: Texture2D) -> Sprite2D:
	var sprite := _rooted_sprite(texture)
	sprite.material = _sprite_material(texture)
	return sprite


func _sprite_material(texture: Texture2D) -> ShaderMaterial:
	if _sprite_materials.has(texture):
		return _sprite_materials[texture] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = SPRITE_SHADER
	mat.set_shader_parameter("sprite_rect", Vector4(
		-floorf(texture.get_width() * 0.5), -texture.get_height(),
		texture.get_width(), texture.get_height()))
	mat.set_shader_parameter("form_shading", form_shading)
	_set_depth_uniforms(mat)
	_sprite_materials[texture] = mat
	_depth_materials.append(mat)
	return mat


func _make_shadow_material(height: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADOW_SHADER
	mat.set_shader_parameter("silhouette_height", height)
	mat.set_shader_parameter("shadow_color", shadow_color)
	mat.set_shader_parameter("shadow_opacity", shadow_opacity)
	_set_depth_uniforms(mat)
	_depth_materials.append(mat)
	return mat


func _build_player_effects() -> void:
	var player_material := ShaderMaterial.new()
	player_material.shader = SPRITE_SHADER
	player_material.set_shader_parameter("root_offset_y", -player_sprite.position.y)
	player_material.set_shader_parameter("form_shading", 0.0)
	player_sprite.material = player_material
	_depth_materials.append(player_material)

	var held_material := ShaderMaterial.new()
	held_material.shader = SPRITE_SHADER
	held_material.set_shader_parameter("form_shading", 0.0)
	player.held_visual.material = held_material
	_depth_materials.append(held_material)

	_player_shadow = AnimatedSprite2D.new()
	_player_shadow.name = "ProjectedShadow"
	_player_shadow.sprite_frames = player_sprite.sprite_frames
	_player_shadow.centered = player_sprite.centered
	_player_shadow.offset = player_sprite.offset
	_player_shadow.z_as_relative = false
	_player_shadow.z_index = -2
	var frame_texture := player_sprite.sprite_frames.get_frame_texture(player_sprite.animation, 0)
	var root_local_y := -player_sprite.position.y
	var sprite_top := player_sprite.offset.y
	if player_sprite.centered:
		sprite_top -= frame_texture.get_height() * 0.5
	_player_shadow_material = _make_shadow_material(root_local_y - sprite_top)
	_player_shadow_material.set_shader_parameter("root_local_y", root_local_y)
	_player_shadow.material = _player_shadow_material
	player.add_child(_player_shadow)
	var contact := player.get_node("Shadow") as Polygon2D
	_player_contact_polygon = contact.polygon
	contact.z_as_relative = false
	contact.z_index = -1
	_sync_player_shadow()


func _shadow_transform(root: Vector2) -> Transform2D:
	return Transform2D(Vector2(0.90, 0.0),
		Vector2(-shadow_slant, -shadow_length * projection.y_scale), root)


func _apply_depth_mode() -> void:
	var logical_player := projection.view_to_ground(player.position)
	_project_player(logical_player)
	for view in _views:
		_project_prop(view, Layout.cell_to_world(view.placement.cells.position))
	var area := projection.rect_to_view(Rect2(Layout.WORLD_ORIGIN, Layout.WORLD_SIZE))
	ground.position = area.position
	ground.size = area.size
	boundary.polygon = PackedVector2Array([
		area.position, Vector2(area.end.x, area.position.y),
		area.end, Vector2(area.position.x, area.end.y),
	])
	camera.limit_left = int(area.position.x)
	camera.limit_top = int(area.position.y)
	camera.limit_right = int(area.end.x)
	camera.limit_bottom = int(area.end.y)
	camera.reset_smoothing()
	camera.force_update_scroll()
	_apply_depth_materials()
	highlighted_cell = Layout.world_to_cell(logical_player)
	grid_overlay.queue_redraw()
	_update_status_text()


func _prop_root_at(placement: Layout.Placement, ground_corner: Vector2) -> Vector2:
	var center := ground_corner + Vector2(placement.cells.size) * Layout.CELL_SIZE * 0.5
	if placement.is_tree():
		center.y += Layout.CELL_SIZE * tree_root_lowering
	return projection.ground_to_view(center)


func _project_prop(view: PropView, grounding: Vector2) -> void:
	view.node.position = _prop_root_at(view.placement, grounding)
	view.node.reset_physics_interpolation()
	if view.collider == null:
		return
	var extent := Vector2(view.placement.cells.size * Layout.CELL_SIZE)
	var collision_center := projection.ground_to_view(grounding + extent * 0.5)
	view.collider.position = collision_center - view.node.position
	var collision_shape := view.collider.shape as RectangleShape2D
	collision_shape.size = projection.ground_to_view(extent)
	if depth_enabled:
		view.shadow.material = _shadow_materials[view.shadow.texture]
		view.shadow.self_modulate = Color.WHITE
		view.shadow.transform = _shadow_transform(view.node.position)
	else:
		view.shadow.material = null
		view.shadow.self_modulate = Color(0.13, 0.20, 0.33, 0.30)
		view.shadow.transform = Transform2D(
			Vector2(0.90, 0.0), Vector2(-0.58, -0.30), view.node.position)
	view.shadow.transform = view.shadow.transform.scaled_local(view.sprite.scale)
	view.shadow.reset_physics_interpolation()


func _project_player(grounding: Vector2) -> void:
	projection.y_scale = clampf(ground_y_scale, 0.5, 1.0) if depth_enabled else 1.0
	player.configure_ground_projection(projection.y_scale)
	player.position = projection.ground_to_view(grounding)
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()


func _apply_depth_materials() -> void:
	for depth_material in _depth_materials:
		_set_depth_uniforms(depth_material)
	_player_shadow.visible = depth_enabled
	_player_shadow.transform = _shadow_transform(Vector2.ZERO) * player_sprite.transform
	_player_shadow.reset_physics_interpolation()
	var contact := player.get_node("Shadow") as Polygon2D
	var projected_contact := PackedVector2Array()
	for point in _player_contact_polygon:
		projected_contact.append(projection.ground_to_view(point))
	contact.polygon = projected_contact
	contacts.visible = depth_enabled
	contacts.queue_redraw()


func _set_depth_uniforms(depth_material: ShaderMaterial) -> void:
	depth_material.set_shader_parameter("depth_enabled", depth_enabled)
	depth_material.set_shader_parameter("haze_strength", haze_strength)
	depth_material.set_shader_parameter("haze_color", _live_haze_color)
	depth_material.set_shader_parameter("near_shade", near_shade)


func _target_haze_for_player() -> Color:
	var cell := Layout.world_to_cell(projection.view_to_ground(player.position))
	var b := layout.dominant_biome_at(cell)
	match b:
		Layout.Biome.PLAINS:
			return Color(0.46, 0.52, 0.44, 1.0)
		Layout.Biome.SNOW:
			return Color(0.50, 0.58, 0.66, 1.0)
		Layout.Biome.DESERT:
			return Color(0.56, 0.47, 0.36, 1.0)
		_:
			return haze_color


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F3:
			grid_overlay.visible = not grid_overlay.visible
			grid_overlay.queue_redraw()
			get_viewport().set_input_as_handled()
		KEY_F4:
			_depth_toggle_queued = not _depth_toggle_queued
			get_viewport().set_input_as_handled()
		KEY_1:
			_switch_mode(Layout.ViewMode.ALL_FOUR)
			get_viewport().set_input_as_handled()
		KEY_2:
			_switch_mode(Layout.ViewMode.PLAINS)
			get_viewport().set_input_as_handled()
		KEY_3:
			_switch_mode(Layout.ViewMode.SNOW)
			get_viewport().set_input_as_handled()
		KEY_4:
			_switch_mode(Layout.ViewMode.DESERT)
			get_viewport().set_input_as_handled()
		KEY_5:
			_switch_mode(Layout.ViewMode.FOREST)
			get_viewport().set_input_as_handled()
		KEY_R:
			seed_value = _draw_seed()
			_rebuild_world(false)
			get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if _depth_toggle_queued:
		_depth_toggle_queued = false
		depth_enabled = not depth_enabled
		_apply_depth_mode()


func _process(delta: float) -> void:
	_live_haze_color = _live_haze_color.lerp(_target_haze_for_player(), clampf(delta * 4.0, 0.0, 1.0))
	_update_atmosphere()
	_sync_player_shadow()
	var cell := Layout.world_to_cell(projection.view_to_ground(player.position))
	if cell != highlighted_cell:
		highlighted_cell = cell
		_update_status_text()
		if grid_overlay.visible:
			grid_overlay.queue_redraw()


func _update_status_text() -> void:
	var cell := Layout.world_to_cell(projection.view_to_ground(player.position))
	var biome_id := layout.dominant_biome_at(cell)
	var depth_text := "景深开" if depth_enabled else "基础显示"
	seed_label.text = "当前生态: %s · 格(%d,%d) · 种子 %d · WASD移动 · 1~5切生态 · R换种 · F3格线 · F4%s" % [
		Layout.biome_label(biome_id), cell.x, cell.y, seed_value, depth_text,
	]


func _update_atmosphere() -> void:
	var center := camera.get_screen_center_position()
	var height := get_viewport_rect().size.y / camera.zoom.y
	for depth_material in _depth_materials:
		depth_material.set_shader_parameter("view_center", center)
		depth_material.set_shader_parameter("view_height", height)
		depth_material.set_shader_parameter("haze_color", _live_haze_color)


func _sync_player_shadow() -> void:
	_player_shadow.animation = player_sprite.animation
	_player_shadow.frame = player_sprite.frame
	_player_shadow.flip_h = player_sprite.flip_h
	_player_shadow.flip_v = player_sprite.flip_v


func _draw_contacts() -> void:
	for view in _views:
		if view.collider == null:
			continue
		var extent := Vector2(view.placement.cells.size * Layout.CELL_SIZE)
		var radii := projection.ground_to_view(extent * Vector2(0.46, 0.28))
		for ring in range(3):
			var radius_factor := 1.0 - float(ring) * 0.27
			var opacity: float = contact_shadow_opacity * [0.25, 0.35, 0.60][ring]
			var polygon := PackedVector2Array()
			for vertex in range(16):
				var angle := TAU * float(vertex) / 16.0
				var offset := Vector2(cos(angle), sin(angle)) * radii * radius_factor
				polygon.append((view.node.position + offset).round())
			contacts.draw_colored_polygon(polygon, Color(
				shadow_color.r, shadow_color.g, shadow_color.b, opacity))


func _draw_grid() -> void:
	var area := projection.rect_to_view(Rect2(Layout.WORLD_ORIGIN, Layout.WORLD_SIZE))
	var line := Color(0.87, 0.92, 0.75, 0.24)
	for x in range(Layout.DIMENSIONS.x + 1):
		var px := area.position.x + x * Layout.CELL_SIZE
		grid_overlay.draw_line(Vector2(px, area.position.y), Vector2(px, area.end.y), line)
	for y in range(Layout.DIMENSIONS.y + 1):
		var py := area.position.y + y * Layout.CELL_SIZE * projection.y_scale
		grid_overlay.draw_line(Vector2(area.position.x, py), Vector2(area.end.x, py), line)
	for placement in layout.placements:
		var rect := projection.rect_to_view(Rect2(
			Layout.cell_to_world(placement.cells.position),
			Vector2(placement.cells.size * Layout.CELL_SIZE)))
		var color := Color(0.38, 0.87, 0.46, 0.45)
		if placement.kind == Layout.Kind.COPPER:
			color = Color(0.95, 0.52, 0.26, 0.85)
		elif placement.kind == Layout.Kind.CRYSTAL:
			color = Color(0.28, 0.88, 1.0, 0.90)
		elif placement.is_solid():
			color = Color(1.0, 0.62, 0.32, 0.78)
		grid_overlay.draw_rect(rect.grow(-1.0), color, false, 2.0)
	var player_cell := projection.rect_to_view(Rect2(
		Layout.cell_to_world(highlighted_cell), Vector2.ONE * Layout.CELL_SIZE))
	grid_overlay.draw_rect(player_cell.grow(-2.0), Color(0.42, 0.80, 1.0, 0.85), false, 2.0)
