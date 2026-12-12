extends Node2D
## 开始界面专用只读展示世界背景：
## - 使用专属固定展示种子与紧凑四生态配置，在内存中实时生成地图（不触碰任何玩家存档）。
## - 依据 SubViewport 的反投影视野优先生成地面，确认画面完整后再开始向右巡游。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const WorldVisuals = preload("res://scenes/chunk_world/world_visuals.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const SpawnBase = preload("res://scenes/chunk_world/spawn_base.gd")
const SnowWeather = preload("res://scenes/chunk_world/snow_weather.gd")

const CHUNK_GROUND = preload("res://scenes/chunk_world/chunk_ground.gdshader")
const PLANE_GEOMETRY = preload("res://scenes/chunk_world/chunk_plane_geometry.gdshader")
const BASE_BEAM_SHADER = preload("res://scenes/chunk_world/base_beam.gdshader")
const SHOWCASE_SPRITE_SHADER = preload("res://scenes/main_menu/menu_showcase_sprite.gdshader")

const DIRT = preload("res://assets/world/forest/ground_dirt.png")
const MOSS = preload("res://assets/world/forest/ground_moss.png")
const WOOD_FLOOR_TEX = preload("res://assets/world/build/floor_wood.png")
const STONE_FLOOR_TEX = preload("res://assets/world/build/floor_stone.png")
const COPPER_ORE_TEX = preload("res://assets/world/build/copper_ore.png")
const BLUE_CRYSTAL_TEX = preload("res://assets/world/build/blue_crystal.png")

## 展示窗口半宽/半高（按区块计）：扩大至 8×6 = 48 块，覆盖 1152×648 视口的 2.5D 透视斜拉与向右平移余量。
## 所有展示精灵均采用无 instance uniform 的 menu_showcase_sprite.gdshader，不占用着色器实例池。
const VIEW_LEFT_CHUNKS: int = 3
const VIEW_RIGHT_CHUNKS: int = 4
const VIEW_TOP_CHUNKS: int = 3
const VIEW_BOTTOM_CHUNKS: int = 2
const REBASE_DISTANCE_CHUNKS: int = 8
## 展示路径可循环复用，窗口外旧块按与装入相同的数量上限分帧回收。
const MAX_CHUNKS_PER_FRAME: int = 2
const START_CAM_GROUND := Vector2(-4.0 * float(Generator.CELL_SIZE), 1.5 * float(Generator.CELL_SIZE))

@export var showcase_seed: int = 20260719
## 展示视口已扩展为 1152×648（较游戏 576×324 视野扩大 4 倍面积），相机维持 1.0 原生 1:1 采样避免非整数缩放抖动。
@export var camera_zoom: Vector2 = Vector2(1.0, 1.0)
## 镜头每秒向右缓慢移动的逻辑地面像素（60 秒横越约 67.5 格，平稳纵览四群系）。
@export var pan_speed_px: float = 36.0
## 单次巡游循环总时长（秒）：临近末尾渐黑屏，重置回起点后再渐亮继续巡游。
@export_range(10.0, 300.0, 5.0) var loop_duration_seconds: float = 60.0
## 渐黑屏与重新出发渐亮各自使用的过渡时长（秒）。
@export_range(0.3, 4.0, 0.1) var loop_fade_seconds: float = 1.4
## 首屏独立渐亮时间。与预载外围一圈重叠进行，减少按钮出现后等待背景的时间。
@export_range(0.1, 1.4, 0.05) var opening_fade_seconds: float = 0.35
@export_range(0.0, 0.65, 0.01) var perspective_strength: float = 0.46
@export_range(0.5, 1.0, 0.03125) var ground_y_scale: float = 0.6875
@export_range(8.0, 64.0, 1.0) var base_beam_width: float = 28.0


class ShowcaseChunkView:
	var terrain: Polygon2D
	var props: Dictionary[Vector2i, WorldVisuals.PropView] = {}
	var solid_props: Array[WorldVisuals.PropView] = []
	var deposits: Array[Sprite2D] = []


var _projection := WorldProjection.new()
var _visuals := WorldVisuals.new()
var _generator: Generator

var _chunk_ground: Node2D
var _shadows: Node2D
var _contacts: Node2D
var _ysorted: Node2D
var _snow_weather: SnowWeather
var _camera: Camera2D
var _spawn_base: SpawnBase
var _beam_anchor: Node2D
var _base_beam: ColorRect
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect

var _plains_a: Texture2D
var _plains_b: Texture2D
var _snow_a: Texture2D
var _snow_b: Texture2D
var _desert_a: Texture2D
var _desert_b: Texture2D
var _empty_floor_mask: ImageTexture
var _deposit_materials: Dictionary[int, ShaderMaterial] = {}
var _showcase_sprite_materials: Dictionary = {}

var _active: Dictionary[Vector2i, ShowcaseChunkView] = {}
var _load_queue: Array[Vector2i] = []
var _origin_chunk := Vector2i.ZERO
var _center_chunk := Vector2i.ZERO
var _cam_ground: Vector2 = START_CAM_GROUND
var _cull_padding: Vector2 = Vector2.ZERO
var _loop_elapsed: float = 0.0
# 仅首次入场优先展示完整视野，之后每次循环仍保留原有的预热与转场节奏。
var _first_tour := true
var _opening_preload := true
var _warming_up := true
var _required_window := Rect2i()
var _retire_queue: Array[Vector2i] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_projection.y_scale = clampf(ground_y_scale, 0.5, 1.0)
	_projection.perspective_strength = perspective_strength

	_visuals.depth_enabled = true
	_visuals.haze_strength = 0.24
	_visuals.haze_color = Color(0.38, 0.50, 0.60, 1.0)
	_visuals.near_shade = 0.08
	_visuals.form_shading = 0.18
	_visuals.shadow_length = 0.65
	_visuals.shadow_slant = 0.55
	_visuals.shadow_opacity = 0.38
	_visuals.shadow_color = Color(0.10, 0.16, 0.24, 1.0)
	_visuals.contact_shadow_opacity = 0.30
	_visuals.tree_visual_scale = 1.5
	_visuals.tree_root_lowering = 0.25

	_build_scene_layers()
	_load_textures()

	# 使用紧凑四生态尺度，并通过 macro_biome_overrides 沿向右巡游路线依次呈现森林→平原→雪地→沙漠。
	_generator = Generator.new(showcase_seed, 0.66, 0.55)
	_generator.biome_cell_side = 18
	_generator.biome_blend_cells = 3.5
	_generator.forest_biome_weight = 0.25
	_generator.plains_biome_weight = 0.25
	_generator.snow_biome_weight = 0.25
	_generator.desert_biome_weight = 0.25
	_configure_showcase_biome_route()

	_apply_showcase_materials()
	_reset_tour()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if not _warming_up and loop_duration_seconds > 0.0 and _loop_elapsed + dt >= loop_duration_seconds:
		_first_tour = false
		_opening_preload = false
		_reset_tour()

	# 先核对下一帧会露出的地面和树根。若补块尚未完成，保留上一帧完整的相机位置。
	# 首次和复位时仅让背景幕保持全黑，菜单按钮不受影响，巡游计时也不消耗。
	var next_ground := _cam_ground
	if not _warming_up:
		next_ground.x += pan_speed_px * dt
	var visible_chunks := _visible_chunks(next_ground)
	var required := visible_chunks.grow(1)
	if required != _required_window:
		_required_window = required
		_refresh_window()
	_step_load_queue()
	# 首次开场只等反投影覆盖的完整矩形。移动仍逐帧检查下一位置，绝不展示缺地面的帧。
	# 预载窗口和每帧装卸上限不变，外围一圈在首屏渐亮时继续装入。
	# 按实际就绪状态结束首屏预载，避免低帧率下渐亮结束却因尚缺外围区块而突然停顿。
	var ring_ready := _covers_window(_required_window)
	if ring_ready:
		_opening_preload = false
	if ring_ready or (_opening_preload and _covers_window(visible_chunks)):
		if _warming_up:
			_warming_up = false
		else:
			_cam_ground = next_ground
			_loop_elapsed += dt
			var next_chunk := _camera_world_chunk()
			if next_chunk != _center_chunk:
				_center_chunk = next_chunk
				if maxi(absi(next_chunk.x - _origin_chunk.x), absi(next_chunk.y - _origin_chunk.y)) >= REBASE_DISTANCE_CHUNKS:
					_shift_origin(next_chunk)
				_refresh_window()

	_sync_camera_and_projection()
	_update_base_beam()
	_update_loop_fade()
	if _warming_up:
		return

	if _snow_weather != null and _generator != null:
		var cam_cell := Vector2i(
			floori(_cam_ground.x / float(Generator.CELL_SIZE)),
			floori(_cam_ground.y / float(Generator.CELL_SIZE))
		)
		var snow_w: float = _generator.biome_weights_at(cam_cell).b
		var view_ext: Vector2 = _viewport_world_extent()
		_snow_weather.advance(dt, _camera.get_screen_center_position(), view_ext, snow_w)


func _build_scene_layers() -> void:
	_chunk_ground = Node2D.new()
	_chunk_ground.name = "ChunkGround"
	_chunk_ground.z_index = -4
	add_child(_chunk_ground)

	_shadows = Node2D.new()
	_shadows.name = "Shadows"
	_shadows.z_index = -2
	add_child(_shadows)

	_contacts = Node2D.new()
	_contacts.name = "ContactShadows"
	_contacts.z_index = -1
	_contacts.draw.connect(_draw_contacts)
	add_child(_contacts)

	_ysorted = Node2D.new()
	_ysorted.name = "YSorted"
	_ysorted.y_sort_enabled = true
	add_child(_ysorted)

	_beam_anchor = Node2D.new()
	_beam_anchor.name = "BeamAnchor"
	_beam_anchor.visible = false
	_ysorted.add_child(_beam_anchor)

	_base_beam = ColorRect.new()
	_base_beam.name = "BaseBeam"
	_base_beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var beam_mat := ShaderMaterial.new()
	beam_mat.shader = BASE_BEAM_SHADER
	_base_beam.material = beam_mat
	_beam_anchor.add_child(_base_beam)

	_snow_weather = SnowWeather.new()
	_snow_weather.name = "SnowWeather"
	_snow_weather.z_index = 2
	_snow_weather.max_particles = 140
	add_child(_snow_weather)

	_camera = Camera2D.new()
	_camera.name = "ShowcaseCamera"
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.enabled = true
	_camera.limit_enabled = false
	_camera.position_smoothing_enabled = false
	_camera.zoom = camera_zoom
	add_child(_camera)
	_camera.make_current()

	# 展示世界内部的渐黑过渡幕：仅暗化背景世界本身，不影响外层标题与按钮交互。
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "LoopFadeLayer"
	_fade_layer.layer = 10
	add_child(_fade_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "LoopFadeRect"
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.01, 0.02, 0.04, 0.0)
	_fade_layer.add_child(_fade_rect)


func _load_textures() -> void:
	_plains_a = WorldVisuals._load_biome_tex("res://assets/world/biomes/plains/ground_meadow.png", MOSS)
	_plains_b = WorldVisuals._load_biome_tex("res://assets/world/biomes/plains/ground_path.png", DIRT)
	_snow_a = WorldVisuals._load_biome_tex("res://assets/world/biomes/snow/ground_snow.png", MOSS)
	_snow_b = WorldVisuals._load_biome_tex("res://assets/world/biomes/snow/ground_frost.png", DIRT)
	_desert_a = WorldVisuals._load_biome_tex("res://assets/world/biomes/desert/ground_sand.png", DIRT)
	_desert_b = WorldVisuals._load_biome_tex("res://assets/world/biomes/desert/ground_sandstone.png", DIRT)

	var empty_img := Image.create(Generator.SIDE, Generator.SIDE, false, Image.FORMAT_R8)
	empty_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_empty_floor_mask = ImageTexture.create_from_image(empty_img)


func _apply_showcase_materials() -> void:
	var contact_mat := ShaderMaterial.new()
	contact_mat.shader = PLANE_GEOMETRY
	_visuals.register_depth_material(contact_mat, perspective_strength)
	_contacts.material = contact_mat
	_visuals.apply_depth_materials(perspective_strength)


func _camera_world_chunk() -> Vector2i:
	var cell := Vector2i(
		floori(_cam_ground.x / float(Generator.CELL_SIZE)),
		floori(_cam_ground.y / float(Generator.CELL_SIZE))
	)
	return Generator.cell_to_chunk(cell)


func _local_ground(world_cell: Vector2i) -> Vector2:
	return Vector2((world_cell - _origin_chunk * Generator.SIDE) * Generator.CELL_SIZE)


func _viewport_world_extent() -> Vector2:
	var vp_size: Vector2 = Vector2(get_viewport_rect().size)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1152.0, 648.0)
	return vp_size / Vector2(maxf(camera_zoom.x, 0.1), maxf(camera_zoom.y, 0.1))


func _sync_camera_and_projection() -> void:
	var local_cam_ground: Vector2 = _cam_ground - Vector2(_origin_chunk * Generator.PIXELS)
	var cam_view: Vector2 = _projection.ground_to_view(local_cam_ground)
	_camera.position = cam_view
	_camera.zoom = camera_zoom
	_camera.force_update_scroll()
	var view_ext: Vector2 = _viewport_world_extent()
	# 以相机实际画布中心为准，保证地面、精灵和 CPU 裁剪使用完全相同的投影。
	var center := _camera.get_screen_center_position()
	_projection.update_camera_view(center, view_ext.y)
	_visuals.update_atmosphere(center, view_ext.y)
	_project_visible_ground()
	_update_cull_padding(view_ext)


func _update_cull_padding(view_ext: Vector2) -> void:
	# 按最大透视斜拉倍率估算可见边缘扩幅，并额外放大纵横边距避免四角与大树冠被 CPU 提前裁剪。
	var top_expand: float = maxf(perspective_strength / maxf(1.0 - perspective_strength, 0.25), 0.25)
	var pad := Vector2(
		view_ext.x * 0.5 * top_expand + 256.0,
		maxf(256.0, view_ext.y * 0.55)
	)
	if pad.is_equal_approx(_cull_padding):
		return
	_cull_padding = pad
	for view: ShowcaseChunkView in _active.values():
		for prop: WorldVisuals.PropView in view.props.values():
			WorldProjection.set_visual_bounds(prop.sprite, prop.sprite.get_rect(), _cull_padding)
			if prop.shadow != null:
				WorldProjection.set_visual_bounds(prop.shadow, prop.shadow.get_rect(), _cull_padding)
		for dep: Sprite2D in view.deposits:
			WorldProjection.set_visual_bounds(dep, dep.get_rect(), _cull_padding)
	_update_base_bounds()


func _update_loop_fade() -> void:
	if _fade_rect == null or loop_duration_seconds <= 0.0:
		return
	var fade_span: float = clampf(loop_fade_seconds, 0.1, loop_duration_seconds * 0.4)
	var fade_in := opening_fade_seconds if _first_tour else fade_span
	var alpha: float = 0.0
	if _loop_elapsed < fade_in:
		alpha = 1.0 - smoothstep(0.0, fade_in, _loop_elapsed)
	elif _loop_elapsed >= loop_duration_seconds - fade_span:
		alpha = smoothstep(loop_duration_seconds - fade_span, loop_duration_seconds, _loop_elapsed)
	_fade_rect.color.a = clampf(alpha, 0.0, 1.0)


## 重置时不清空所有区块。仍在新窗口内的整块地面、植物和基地可继续使用。
func _reset_tour() -> void:
	_fade_rect.color.a = 1.0
	_warming_up = true
	_loop_elapsed = 0.0
	if _origin_chunk != Vector2i.ZERO:
		_shift_origin(Vector2i.ZERO)
	_cam_ground = START_CAM_GROUND
	_center_chunk = _camera_world_chunk()
	_sync_camera_and_projection()
	_required_window = _visible_chunks(_cam_ground).grow(1)
	_refresh_window()
	_snow_weather.reset_around(_projection.view_center, _viewport_world_extent())


## 上边缘的反投影宽度和高度都比下边缘大。用最远一行的包围矩形保守覆盖四角，
## 加一像素防止恰好落在整块边界。负坐标必须向下取整，不能直接转 int。
func _visible_chunks(ground_center: Vector2) -> Rect2i:
	var half_view := _viewport_world_extent() * 0.5 + Vector2.ONE
	var reach := _projection.view_to_ground(half_view / (1.0 - perspective_strength * 0.5))
	var first := Vector2i(((ground_center - reach) / float(Generator.PIXELS)).floor())
	var last := Vector2i(((ground_center + reach) / float(Generator.PIXELS)).floor())
	return Rect2i(first, last - first + Vector2i.ONE)


func _covers_window(window: Rect2i) -> bool:
	for y in range(window.position.y, window.end.y):
		for x in range(window.position.x, window.end.x):
			if not _active.has(Vector2i(x, y)):
				return false
	return true


func _configure_showcase_biome_route() -> void:
	var overrides: Dictionary[Vector2i, int] = {}
	for my in range(-2, 3):
		overrides[Vector2i(-1, my)] = Generator.BiomeId.FOREST
		overrides[Vector2i(0, my)] = Generator.BiomeId.FOREST
		overrides[Vector2i(1, my)] = Generator.BiomeId.PLAINS
		overrides[Vector2i(2, my)] = Generator.BiomeId.SNOW
		overrides[Vector2i(3, my)] = Generator.BiomeId.DESERT
		overrides[Vector2i(4, my)] = Generator.BiomeId.DESERT
		overrides[Vector2i(5, my)] = Generator.BiomeId.DESERT
	_generator.macro_biome_overrides = overrides


func _desired_window() -> Rect2i:
	return Rect2i(
		_center_chunk - Vector2i(VIEW_LEFT_CHUNKS, VIEW_TOP_CHUNKS),
		Vector2i(VIEW_LEFT_CHUNKS + VIEW_RIGHT_CHUNKS + 1, VIEW_TOP_CHUNKS + VIEW_BOTTOM_CHUNKS + 1)
	)


## 固定预载窗作为下限。宽视野或缩小相机时按反投影扩大范围，永远不裁掉必需行。
func _refresh_window() -> void:
	var win := _desired_window().merge(_required_window)
	_retire_queue.clear()
	for coord: Vector2i in _active:
		if not win.has_point(coord):
			_retire_queue.append(coord)
	_load_queue.clear()
	for y in range(win.position.y, win.end.y):
		for x in range(win.position.x, win.end.x):
			var c := Vector2i(x, y)
			if not _active.has(c):
				_load_queue.append(c)
	# 从尾部取最近的必需块，屏外的预载项不能挡在前面。
	# 去掉预载余量即得到真实可见区。先排完四角，再补外围，避免近处屏外块抢占首屏预算。
	var visible_chunks := _required_window.grow(-1)
	_load_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if visible_chunks.has_point(a) != visible_chunks.has_point(b):
			return visible_chunks.has_point(b)
		if _required_window.has_point(a) != _required_window.has_point(b):
			return _required_window.has_point(b)
		return (a - _center_chunk).length_squared() > (b - _center_chunk).length_squared()
	)


func _step_load_queue() -> void:
	for i in range(mini(MAX_CHUNKS_PER_FRAME, _retire_queue.size())):
		_remove_chunk(_retire_queue.pop_back())
	var budget: int = MAX_CHUNKS_PER_FRAME
	while budget > 0 and not _load_queue.is_empty():
		var c: Vector2i = _load_queue.pop_back()
		if not _active.has(c):
			_add_chunk(c)
			budget -= 1
	if budget < MAX_CHUNKS_PER_FRAME:
		_contacts.queue_redraw()


func _add_chunk(coordinate: Vector2i) -> void:
	var data: Generator.Chunk = _generator.generate_chunk(coordinate)
	var view := ShowcaseChunkView.new()
	view.terrain = _create_ground(data)

	var base_fp: Rect2i = Generator.spawn_base_at(coordinate)
	if base_fp.has_area():
		var make_sprite := func(texture: Texture2D) -> Sprite2D:
			var sp := _visuals.rooted_sprite(texture)
			sp.material = _get_showcase_sprite_material(texture, _visuals.form_shading)
			return sp
		_spawn_base = SpawnBase.new(base_fp, Generator.BASE_PILLAR_CELLS, Generator.CELL_SIZE, make_sprite)
		_ysorted.add_child(_spawn_base)
		var base_center := _projection.ground_to_view(_local_ground(Generator.BASE_CENTER))
		_spawn_base.position_in_view(base_center, _projection.y_scale)
		_update_base_bounds()

	var own_area := Rect2i(data.origin, Vector2i.ONE * Generator.SIDE)
	for tree in data.trees:
		var root: Vector2i = tree.cells.position
		if own_area.has_point(root):
			_add_prop(view, tree)
	for rock in data.rocks:
		_add_prop(view, rock)
	for y in range(Generator.SIDE):
		for x in range(Generator.SIDE):
			var idx: int = y * Generator.SIDE + x
			if data.grass[idx] > 0:
				var gp: Layout.Placement = data.natural_at(Vector2i(x, y))
				if gp != null:
					_add_prop(view, gp)
			var cell: Vector2i = data.origin + Vector2i(x, y)
			if not Generator.SPAWN_CLEAR.has_point(cell):
				var dep_kind: int = _generator.deposit_at(cell)
				if dep_kind != Generator.DepositKind.NONE:
					var nat: Layout.Placement = data.natural_at(Vector2i(x, y))
					if nat == null or not nat.is_solid():
						_add_deposit(view, cell, dep_kind)

	_active[coordinate] = view


func _remove_chunk(coordinate: Vector2i) -> void:
	var view: ShowcaseChunkView = _active[coordinate]
	_active.erase(coordinate)
	if coordinate == Generator.BASE_CHUNK and _spawn_base != null:
		_ysorted.remove_child(_spawn_base)
		_spawn_base.queue_free()
		_spawn_base = null
		_beam_anchor.hide()
		_base_beam.hide()
	var mat: ShaderMaterial = view.terrain.material as ShaderMaterial
	_visuals.unregister_depth_material(mat)
	_chunk_ground.remove_child(view.terrain)
	view.terrain.queue_free()
	for prop: WorldVisuals.PropView in view.props.values():
		_visuals.remove_prop(prop, _ysorted, _shadows)
	for dep: Sprite2D in view.deposits:
		_ysorted.remove_child(dep)
		dep.queue_free()
	_contacts.queue_redraw()


func _get_showcase_sprite_material(texture: Texture2D, form_rate: float) -> ShaderMaterial:
	var key := "%d:%.3f" % [texture.get_rid().get_id(), form_rate]
	if _showcase_sprite_materials.has(key):
		return _showcase_sprite_materials[key] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = SHOWCASE_SPRITE_SHADER
	mat.set_shader_parameter("sprite_rect", Vector4(
		-floorf(float(texture.get_width()) * 0.5),
		-float(texture.get_height()),
		float(texture.get_width()),
		float(texture.get_height())
	))
	mat.set_shader_parameter("form_shading", form_rate)
	_visuals.register_sprite_material(mat, perspective_strength)
	mat.set_shader_parameter("view_center", _projection.view_center)
	mat.set_shader_parameter("view_height", _projection.view_height)
	_showcase_sprite_materials[key] = mat
	return mat


func _add_prop(view: ShowcaseChunkView, placement: Layout.Placement) -> void:
	var root: Vector2i = placement.cells.position
	var biome_id: int = _generator.biome_id_at(root)
	var prop: WorldVisuals.PropView = _visuals.create_prop(placement, _ysorted, _shadows, perspective_strength, biome_id)
	# 将展品材质替换为无 instance uniform 的展示专用着色器，避免占满全局实例槽位。
	prop.sprite.material = _get_showcase_sprite_material(prop.sprite.texture, _visuals.form_shading)
	_visuals.project_prop(prop, _local_ground(root), _projection)
	prop.node.reset_physics_interpolation()
	prop.sprite.reset_physics_interpolation()
	if prop.shadow != null:
		prop.shadow.reset_physics_interpolation()
	WorldProjection.set_visual_bounds(prop.sprite, prop.sprite.get_rect(), _cull_padding)
	if prop.shadow != null:
		WorldProjection.set_visual_bounds(prop.shadow, prop.shadow.get_rect(), _cull_padding)
	if prop.collider != null:
		prop.collider.disabled = true
	view.props[root] = prop
	if prop.collider != null:
		view.solid_props.append(prop)


func _add_deposit(view: ShowcaseChunkView, cell: Vector2i, deposit_kind: int) -> void:
	var tex: Texture2D = COPPER_ORE_TEX if deposit_kind == Generator.DepositKind.COPPER_ORE else BLUE_CRYSTAL_TEX
	var offset_y: float = -15.0 if deposit_kind == Generator.DepositKind.COPPER_ORE else -25.0
	if not _deposit_materials.has(deposit_kind):
		var mat := ShaderMaterial.new()
		mat.shader = SHOWCASE_SPRITE_SHADER
		mat.set_shader_parameter("sprite_rect", Vector4(-16.0, offset_y, 32.0, float(tex.get_height())))
		mat.set_shader_parameter("form_shading", 0.06 if deposit_kind == Generator.DepositKind.BLUE_CRYSTAL else 0.0)
		_visuals.register_sprite_material(mat, perspective_strength)
		mat.set_shader_parameter("view_center", _projection.view_center)
		mat.set_shader_parameter("view_height", _projection.view_height)
		_deposit_materials[deposit_kind] = mat
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = Vector2(-16.0, offset_y)
	sprite.material = _deposit_materials[deposit_kind]
	if deposit_kind == Generator.DepositKind.COPPER_ORE:
		sprite.z_index = -1
	sprite.position = _projection.ground_to_view(_local_ground(cell) + Vector2(0.5 * float(Generator.CELL_SIZE), 0.5 * float(Generator.CELL_SIZE)))
	sprite.reset_physics_interpolation()
	WorldProjection.set_visual_bounds(sprite, sprite.get_rect(), _cull_padding)
	_ysorted.add_child(sprite)
	view.deposits.append(sprite)


## 透视会把原本位于屏幕上方的整行区块压入视野。直接给渲染器投影后的四角，
## 避免以原始矩形做屏外剔除。只更新可见区块，预载区不构建多边形。
## 节点本身仍在未投影的区块原点，供地表 shader 反算采样格，四角使用相对坐标。
func _project_visible_ground() -> void:
	var visible_rect := _visible_chunks(_cam_ground)
	var extent := _projection.ground_to_view(Vector2.ONE * Generator.PIXELS)
	for coord: Vector2i in _active:
		var terrain: Polygon2D = _active[coord].terrain
		terrain.visible = visible_rect.has_point(coord)
		if not terrain.visible:
			continue
		var start := terrain.position
		var end := start + extent
		# 与 chunk_ground.gdshader 的近端截线一致，防止视野外的顶点翻转。
		if perspective_strength > 0.0:
			end.y = minf(end.y, _projection.view_center.y + _projection.view_height)
		if end.y <= start.y:
			terrain.hide()
			continue
		terrain.polygon = PackedVector2Array([
			_projection.project_drawn(start) - start,
			_projection.project_drawn(Vector2(end.x, start.y)) - start,
			_projection.project_drawn(end) - start,
			_projection.project_drawn(Vector2(start.x, end.y)) - start,
		])


func _create_ground(data: Generator.Chunk) -> Polygon2D:
	var terrain := Polygon2D.new()
	var mat := ShaderMaterial.new()
	mat.shader = CHUNK_GROUND
	mat.set_shader_parameter("dirt_texture", DIRT)
	mat.set_shader_parameter("moss_texture", MOSS)
	mat.set_shader_parameter("plains_a", _plains_a)
	mat.set_shader_parameter("plains_b", _plains_b)
	mat.set_shader_parameter("snow_a", _snow_a)
	mat.set_shader_parameter("snow_b", _snow_b)
	mat.set_shader_parameter("desert_a", _desert_a)
	mat.set_shader_parameter("desert_b", _desert_b)
	mat.set_shader_parameter("wood_floor_texture", WOOD_FLOOR_TEX)
	mat.set_shader_parameter("stone_floor_texture", STONE_FLOOR_TEX)

	var base_inside: Rect2i = Generator.BASE_FOOTPRINT.intersection(Rect2i(data.origin, Vector2i.ONE * Generator.SIDE))
	if base_inside.has_area():
		var f_img := Image.create(Generator.SIDE, Generator.SIDE, false, Image.FORMAT_R8)
		f_img.fill(Color(0.0, 0.0, 0.0, 1.0))
		for by in range(base_inside.position.y, base_inside.end.y):
			for bx in range(base_inside.position.x, base_inside.end.x):
				var lb: Vector2i = Vector2i(bx, by) - data.origin
				f_img.set_pixel(lb.x, lb.y, Color(2.0 / 255.0, 0.0, 0.0, 1.0))
		mat.set_shader_parameter("floor_mask", ImageTexture.create_from_image(f_img))
	else:
		mat.set_shader_parameter("floor_mask", _empty_floor_mask)

	var t_img := Image.create_from_data(Generator.MASK_SIDE, Generator.MASK_SIDE, false, Image.FORMAT_R8, data.moss)
	mat.set_shader_parameter("terrain_mask", ImageTexture.create_from_image(t_img))
	var b_img: Image = _generator.build_biome_mask(data.origin)
	mat.set_shader_parameter("biome_mask", ImageTexture.create_from_image(b_img))
	mat.set_shader_parameter("chunk_pixels", float(Generator.PIXELS))
	mat.set_shader_parameter("mask_inner_side", float(Generator.SIDE))

	var ox: int = int(data.origin.x) * Generator.CELL_SIZE
	var oy: int = int(data.origin.y) * Generator.CELL_SIZE
	mat.set_shader_parameter("texture_phase", Vector2(posmod(ox, 2 * DIRT.get_width()), posmod(oy, 2 * DIRT.get_height())))
	mat.set_shader_parameter("grain_phase", Vector2(posmod(ox, 1024), posmod(oy, 1024)))
	mat.set_shader_parameter("canopy_phase", fposmod(float(ox) * 0.031 + float(oy) * 0.019, TAU))
	mat.set_shader_parameter("woodland_shade", 0.18)

	_visuals.register_depth_material(mat, perspective_strength)
	mat.set_shader_parameter("view_center", _projection.view_center)
	mat.set_shader_parameter("view_height", _projection.view_height)
	mat.set_shader_parameter("preprojected_ground", true)
	mat.set_shader_parameter("chunk_display_size", _projection.ground_to_view(Vector2.ONE * Generator.PIXELS))
	terrain.material = mat
	terrain.position = _projection.ground_to_view(_local_ground(data.origin))
	_chunk_ground.add_child(terrain)
	return terrain


func _shift_origin(next_origin: Vector2i) -> void:
	var delta_chunks: Vector2i = next_origin - _origin_chunk
	var shift_view: Vector2 = _projection.ground_to_view(Vector2(delta_chunks) * Generator.PIXELS)
	_origin_chunk = next_origin
	if _snow_weather != null:
		_snow_weather.shift_origin(shift_view)
	for view: ShowcaseChunkView in _active.values():
		view.terrain.position -= shift_view
		for prop: WorldVisuals.PropView in view.props.values():
			prop.node.position -= shift_view
			if prop.shadow != null:
				prop.shadow.position -= shift_view
		for dep: Sprite2D in view.deposits:
			dep.position -= shift_view
	if _spawn_base != null:
		_spawn_base.position -= shift_view
	_contacts.queue_redraw()


func _draw_contacts() -> void:
	var solids: Array[WorldVisuals.PropView] = []
	for view: ShowcaseChunkView in _active.values():
		solids.append_array(view.solid_props)
	_visuals.draw_contacts(_contacts, solids, _projection)


func _update_base_bounds() -> void:
	if _spawn_base == null:
		return
	for sprite in _spawn_base.visuals:
		WorldProjection.set_visual_bounds(sprite, sprite.get_rect(), _cull_padding)


func _update_base_beam() -> void:
	if _spawn_base == null or not _spawn_base.beacon.is_visible_in_tree():
		_beam_anchor.hide()
		_base_beam.hide()
		return
	var anchor: Vector2 = _spawn_base.position
	var weight: float = _projection.drawn_scale_at(anchor.y)
	var perspective := Transform2D(Vector2(weight, 0.0), Vector2(0.0, weight), _projection.project_drawn(anchor))
	var world_transform: Transform2D = perspective * _spawn_base.beacon.transform
	var screen_transform: Transform2D = get_canvas_transform() * world_transform
	var sprite_rect: Rect2 = _spawn_base.beacon.get_rect()
	var emitter_local := Vector2(sprite_rect.get_center().x, sprite_rect.position.y + 2.0)
	var emitter_screen: Vector2 = screen_transform * emitter_local
	var vp_rect: Rect2 = get_viewport_rect()
	var first: Vector2 = screen_transform * sprite_rect.position
	var last: Vector2 = screen_transform * sprite_rect.end
	var visible_body := Rect2(first, last - first).abs()
	var show_beam: bool = vp_rect.intersects(visible_body) and emitter_screen.y > vp_rect.position.y
	_beam_anchor.visible = show_beam
	_base_beam.visible = show_beam
	if not show_beam:
		return
	var emitter_world: Vector2 = world_transform * emitter_local
	var top_world: Vector2 = get_canvas_transform().affine_inverse() * Vector2(emitter_screen.x, vp_rect.position.y)
	var world_scale: float = world_transform.x.length() / SpawnBase.SPIRE_VISUAL_SCALE
	var width: float = base_beam_width * world_scale
	_beam_anchor.position = _spawn_base.position
	_base_beam.position = Vector2(emitter_world.x - width * 0.5, top_world.y) - _beam_anchor.position
	_base_beam.size = Vector2(width, maxf(0.0, emitter_world.y - top_world.y))
