extends Node2D

const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const GroundProjection = preload("res://scenes/forest_preview/forest_projection.gd")
const PlayerController = preload("res://scenes/player/player_controller.gd")
const SPRITE_SHADER = preload("res://scenes/forest_preview/forest_sprite.gdshader")
const SHADOW_SHADER = preload("res://scenes/forest_preview/forest_shadow.gdshader")
const TREE_PINE = preload("res://assets/world/forest/tree_pine.png")
const LARGE_TREES = [
	preload("res://assets/world/forest/tree_oak.png"),
	preload("res://assets/world/forest/tree_amber.png"),
]
const GRASSES = [
	preload("res://assets/world/forest/grass_thin.png"),
	preload("res://assets/world/forest/grass_moss.png"),
	preload("res://assets/world/forest/grass_olive.png"),
	preload("res://assets/world/forest/grass_straw.png"),
]

## 0 picks a new seed when this scene starts. Enter a shown seed to revisit it.
@export var world_seed: int = 0
@export_range(0.0, 1.0, 0.05) var tree_density: float = 0.68
@export_range(0.0, 1.0, 0.05) var grass_density: float = 0.62
@export var show_grid: bool = false

@export_group("Depth")
## F4 compares the same seed and logical position with the basic view.
@export var depth_enabled: bool = true
## Ground cell height / width. 0.6875 displays a logical 32x32 cell as 32x22.
@export_range(0.5, 1.0, 0.03125) var ground_y_scale: float = 0.6875
@export_range(0.0, 0.5, 0.01) var haze_strength: float = 0.28
@export var haze_color := Color(0.38, 0.48, 0.52, 1.0)
@export_range(0.0, 0.3, 0.01) var near_shade: float = 0.10
@export_range(0.0, 0.4, 0.01) var form_shading: float = 0.18
@export_range(0.0, 0.4, 0.01) var woodland_shade: float = 0.18

@export_group("Shadows")
## A unit of sprite height casts this much shadow across the logical ground.
@export_range(0.1, 1.2, 0.05) var shadow_length: float = 0.65
@export_range(-1.0, 1.0, 0.05) var shadow_slant: float = 0.55
@export_range(0.0, 0.7, 0.01) var shadow_opacity: float = 0.38
@export var shadow_color := Color(0.10, 0.16, 0.24, 1.0)
@export_range(0.0, 0.6, 0.01) var contact_shadow_opacity: float = 0.30

@onready var ground := get_node_or_null("Ground") as ColorRect
@onready var boundary := get_node_or_null("Boundary/Outline") as CollisionPolygon2D
@onready var shadows: Node2D = $Shadows
@onready var contacts: Node2D = $ContactShadows
@onready var objects: Node2D = $YSorted
@onready var player: PlayerController = $YSorted/Player
@onready var camera: Camera2D = $YSorted/Player/Camera2D
@onready var player_sprite: AnimatedSprite2D = $YSorted/Player/AnimatedSprite2D
@onready var grid_overlay: Node2D = $GridOverlay
@onready var seed_label: Label = $HUD/SeedLabel

var layout := Layout.new()
var projection := GroundProjection.new()
var highlighted_cell := Vector2i(-1, -1)
var seed_value: int = 0
var _depth_toggle_queued: bool = false
var _views: Array[PropView] = []
var _depth_materials: Array[ShaderMaterial] = []
var _sprite_materials: Dictionary = {}
var _shadow_materials: Dictionary = {}
var _player_shadow: AnimatedSprite2D
var _player_shadow_material: ShaderMaterial
var _player_contact_polygon := PackedVector2Array()


class PropView:
	var placement: Layout.Placement
	var node: Node2D
	var shadow: Sprite2D
	var collider: RectangleShape2D


func _ready() -> void:
	_choose_seed()
	layout.generate(seed_value, tree_density, grass_density)
	_build_ground()
	for placement in layout.placements:
		_add_placement(placement)
	_setup_view_layers()
	player.position = Layout.cell_to_world(Layout.SPAWN_CELL) + Vector2.ONE * Layout.CELL_SIZE * 0.5
	_apply_depth_mode()
	_update_atmosphere()


func _choose_seed() -> void:
	seed_value = world_seed
	if seed_value == 0:
		var random_seed := RandomNumberGenerator.new()
		random_seed.randomize()
		seed_value = random_seed.randi_range(1, 2147483647)


func _setup_view_layers() -> void:
	_build_player_effects()
	var contact_material := _make_shadow_material(1.0)
	contact_material.set_shader_parameter("height_fade", false)
	contact_material.set_shader_parameter("shadow_opacity", 1.0)
	contacts.material = contact_material
	contacts.draw.connect(_draw_contacts)
	grid_overlay.draw.connect(_draw_grid)
	grid_overlay.visible = show_grid


func _build_ground() -> void:
	var mask := Image.create_empty(Layout.DIMENSIONS.x, Layout.DIMENSIONS.y, false, Image.FORMAT_R8)
	for y in range(Layout.DIMENSIONS.y):
		for x in range(Layout.DIMENSIONS.x):
			mask.set_pixel(x, y, Color(layout.moss_at(Vector2i(x, y)), 0.0, 0.0))
	var ground_material := ground.material as ShaderMaterial
	ground_material.set_shader_parameter("terrain_mask", ImageTexture.create_from_image(mask))
	ground_material.set_shader_parameter("world_size", Layout.WORLD_SIZE)
	ground_material.set_shader_parameter("woodland_shade", woodland_shade)
	_depth_materials.append(ground_material)


func _add_placement(placement: Layout.Placement) -> PropView:
	var view := PropView.new()
	view.placement = placement
	_views.append(view)
	if not placement.is_solid():
		var grass := _rooted_sprite(GRASSES[placement.variant])
		grass.material = _sprite_material(grass.texture)
		objects.add_child(grass)
		view.node = grass
		return view

	var texture: Texture2D = TREE_PINE
	if placement.kind == Layout.Kind.LARGE_TREE:
		texture = LARGE_TREES[placement.variant % LARGE_TREES.size()]
	var tree := StaticBody2D.new()
	tree.collision_layer = 1
	tree.collision_mask = 0
	var sprite := _rooted_sprite(texture)
	sprite.flip_h = placement.variant >= 2
	sprite.material = _sprite_material(texture)
	tree.add_child(sprite)
	view.collider = RectangleShape2D.new()
	var collider := CollisionShape2D.new()
	collider.shape = view.collider
	tree.add_child(collider)
	objects.add_child(tree)
	view.node = tree
	view.shadow = _rooted_sprite(texture)
	view.shadow.flip_h = sprite.flip_h
	shadows.add_child(view.shadow)
	if not _shadow_materials.has(texture):
		_shadow_materials[texture] = _make_shadow_material(texture.get_height())
	return view


func _rooted_sprite(texture: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.offset = Vector2(-floorf(texture.get_width() * 0.5), -texture.get_height())
	return sprite


func _sprite_material(texture: Texture2D) -> ShaderMaterial:
	if _sprite_materials.has(texture):
		return _sprite_materials[texture] as ShaderMaterial
	var material := ShaderMaterial.new()
	material.shader = SPRITE_SHADER
	material.set_shader_parameter("sprite_rect", Vector4(
		-floorf(texture.get_width() * 0.5), -texture.get_height(),
		texture.get_width(), texture.get_height()))
	material.set_shader_parameter("form_shading", form_shading)
	_set_depth_uniforms(material)
	_sprite_materials[texture] = material
	_depth_materials.append(material)
	return material


func _make_shadow_material(height: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADOW_SHADER
	material.set_shader_parameter("silhouette_height", height)
	material.set_shader_parameter("shadow_color", shadow_color)
	material.set_shader_parameter("shadow_opacity", shadow_opacity)
	_set_depth_uniforms(material)
	_depth_materials.append(material)
	return material


func _build_player_effects() -> void:
	var material := ShaderMaterial.new()
	material.shader = SPRITE_SHADER
	material.set_shader_parameter("root_offset_y", -player_sprite.position.y)
	# Preserve the original face and outfit shading; only atmospheric depth applies.
	material.set_shader_parameter("form_shading", 0.0)
	player_sprite.material = material
	_depth_materials.append(material)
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
	# Reproject the current logical position, not the spawn point. No new RNG calls.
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
	var mode := "景深开" if depth_enabled else "基础显示"
	seed_label.text = "种子 %d · WASD 移动 · F3 格子 · F4 %s" % [seed_value, mode]


func _project_prop(view: PropView, grounding: Vector2) -> void:
	var extent := Vector2(view.placement.cells.size * Layout.CELL_SIZE)
	view.node.position = projection.ground_to_view(grounding + extent * 0.5)
	view.node.reset_physics_interpolation()
	if view.collider == null:
		return
	view.collider.size = projection.ground_to_view(extent)
	if depth_enabled:
		view.shadow.material = _shadow_materials[view.shadow.texture]
		view.shadow.self_modulate = Color.WHITE
		view.shadow.transform = _shadow_transform(view.node.position)
	else:
		view.shadow.material = null
		view.shadow.self_modulate = Color(0.13, 0.20, 0.33, 0.30)
		view.shadow.transform = Transform2D(
			Vector2(0.90, 0.0), Vector2(-0.58, -0.30), view.node.position)
	view.shadow.reset_physics_interpolation()


func _project_player(grounding: Vector2) -> void:
	projection.y_scale = clampf(ground_y_scale, 0.5, 1.0) if depth_enabled else 1.0
	player.configure_ground_projection(projection.y_scale)
	player.position = projection.ground_to_view(grounding)
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()


func _apply_depth_materials() -> void:
	for material in _depth_materials:
		_set_depth_uniforms(material)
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


func _set_depth_uniforms(material: ShaderMaterial) -> void:
	material.set_shader_parameter("depth_enabled", depth_enabled)
	material.set_shader_parameter("haze_strength", haze_strength)
	material.set_shader_parameter("haze_color", haze_color)
	material.set_shader_parameter("near_shade", near_shade)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_F3:
		grid_overlay.visible = not grid_overlay.visible
		grid_overlay.queue_redraw()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F4:
		# Change geometry at the start of the next physics tick, before player motion.
		_depth_toggle_queued = not _depth_toggle_queued
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if _depth_toggle_queued:
		_depth_toggle_queued = false
		depth_enabled = not depth_enabled
		_apply_depth_mode()


func _process(_delta: float) -> void:
	_update_atmosphere()
	_sync_player_shadow()
	if grid_overlay.visible:
		var cell := Layout.world_to_cell(projection.view_to_ground(player.position))
		if cell != highlighted_cell:
			highlighted_cell = cell
			grid_overlay.queue_redraw()


func _update_atmosphere() -> void:
	var center := camera.get_screen_center_position()
	var height := get_viewport_rect().size.y / camera.zoom.y
	for material in _depth_materials:
		material.set_shader_parameter("view_center", center)
		material.set_shader_parameter("view_height", height)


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
		if placement.is_solid():
			color = Color(1.0, 0.62, 0.32, 0.78)
		grid_overlay.draw_rect(rect.grow(-1.0), color, false, 2.0)
	var player_cell := projection.rect_to_view(Rect2(
		Layout.cell_to_world(highlighted_cell), Vector2.ONE * Layout.CELL_SIZE))
	grid_overlay.draw_rect(player_cell.grow(-2.0), Color(0.42, 0.80, 1.0, 0.85), false, 2.0)
