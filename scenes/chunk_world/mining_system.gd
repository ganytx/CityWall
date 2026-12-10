extends RefCounted
## 管理格框高亮、操作距离判定、手持放置（地板/石墙/设施）、镐子连续挥动（自然物→玩家建筑→地板→无限铜矿脉）、根部血条与碎屑粒子。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const WorldVisuals = preload("res://scenes/chunk_world/world_visuals.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const BuildSystem = preload("res://scenes/chunk_world/build_system.gd")
const PowerSystem = preload("res://scenes/chunk_world/power_system.gd")
const LogisticsSystem = preload("res://scenes/chunk_world/logistics_system.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const WOOD = preload("res://assets/items/wood.tres")
const STONE = preload("res://assets/items/stone.tres")
const COPPER = preload("res://assets/items/copper.tres")
const PICKAXE = preload("res://assets/items/pickaxe.tres")
const NaturalHealthBar = preload("res://scenes/chunk_world/natural_hit_effect.gd")
const MiningParticles = preload("res://scenes/chunk_world/mining_particles.gd")
const PlayerController = preload("res://scenes/player/player_controller.gd")
const Hotbar = preload("res://scenes/hotbar/hotbar.gd")
const BaseCraftPanel = preload("res://scenes/chunk_world/base_craft_panel.gd")

const CELL_SIZE: float = float(Layout.CELL_SIZE)

enum TargetKind { NONE, NATURE, STRUCTURE, FLOOR, COPPER_DEPOSIT }

## 由 ChunkWorld 在启用交互前同步，挖掘、建造和基地共用场景的配置。
var interaction_range_cells: float
var pickaxe_damage: int = 5
var grass_health: int = 5
var small_tree_health: int = 20
var large_tree_health: int = 50
var small_rock_health: int = 15
var large_rock_health: int = 40
var stone_wall_health: int = 25
var floor_health: int = 10
var extractor_health: int = 20
var generator_health: int = 30
var tesla_coil_health: int = 20
var transporter_health: int = 15
var relay_health: int = 20
var copper_mine_health: int = 20
var small_tree_wood: int = 5
var large_tree_wood: int = 15
var small_rock_stone: int = 3
var large_rock_stone: int = 10
var tree_regeneration_delay: float = 3.0
var tree_regeneration_rate: float = 1.0

var _objects_layer: Node2D
var _interaction_cursor: Line2D
var _player: PlayerController
var _hotbar: Hotbar
var _craft_panel: BaseCraftPanel
var _projection: WorldProjection
var _visuals: WorldVisuals
var _drop_system: DropSystem
var _build_system: BuildSystem
var _power_system: PowerSystem
var _logistics_system: LogisticsSystem

var _is_ready_fn: Callable
var _is_ui_blocking_fn: Callable
var _is_cell_active_fn: Callable
var _local_ground_fn: Callable
var _world_cell_at_view_fn: Callable
var _world_cell_at_screen_fn: Callable
var _active_prop_at_fn: Callable
var _active_chunk_prop_fn: Callable
var _commit_removal_fn: Callable
var _cull_padding_fn: Callable
var _canvas_transform_fn: Callable
var _viewport_fn: Callable

var _health_bars: Dictionary[Vector2i, NaturalHealthBar] = {}
var _mining_particles: Array[MiningParticles] = []
var _mining_feedback_material := ShaderMaterial.new()
var _mining_held: bool = false
var _hit_pending: bool = false
var _swing_cell: Vector2i
var _swing_root: Vector2i
var _swing_target_kind: TargetKind = TargetKind.NONE


func configure(
	objects_layer: Node2D,
	interaction_cursor: Line2D,
	player: PlayerController,
	hotbar: Hotbar,
	craft_panel: BaseCraftPanel,
	projection: WorldProjection,
	visuals: WorldVisuals,
	drop_system: DropSystem,
	build_system: BuildSystem,
	power_system: PowerSystem,
	logistics_system: LogisticsSystem,
	perspective_rate: float,
	callbacks: Dictionary
) -> void:
	_objects_layer = objects_layer
	_interaction_cursor = interaction_cursor
	_player = player
	_hotbar = hotbar
	_craft_panel = craft_panel
	_projection = projection
	_visuals = visuals
	_drop_system = drop_system
	_build_system = build_system
	_power_system = power_system
	_logistics_system = logistics_system

	_is_ready_fn = callbacks["is_ready"]
	_is_ui_blocking_fn = callbacks["is_ui_blocking"]
	_is_cell_active_fn = callbacks["is_cell_active"]
	_local_ground_fn = callbacks["local_ground"]
	_world_cell_at_view_fn = callbacks["world_cell_at_view"]
	_world_cell_at_screen_fn = callbacks["world_cell_at_screen"]
	_active_prop_at_fn = callbacks["active_prop_at"]
	_active_chunk_prop_fn = callbacks["active_chunk_prop"]
	_commit_removal_fn = callbacks["commit_removal"]
	_cull_padding_fn = callbacks["cull_padding"]
	_canvas_transform_fn = callbacks["canvas_transform"]
	_viewport_fn = callbacks["viewport"]

	_mining_feedback_material.shader = WorldVisuals.SPRITE_SHADER
	_mining_feedback_material.set_shader_parameter("form_shading", 0.0)
	_visuals.register_depth_material(_mining_feedback_material, perspective_rate)

	_hotbar.selected_item_changed.connect(on_held_item_changed)
	_player.use_impact.connect(_on_use_impact)


func get_prop_profile(kind: Layout.Kind) -> Dictionary:
	match kind:
		Layout.Kind.SMALL_TREE:
			return {
				"max_health": small_tree_health,
				"drop_item": WOOD,
				"drop_amount": small_tree_wood,
				"tint": Color(0.69, 0.49, 0.29),
				"regen_rate": tree_regeneration_rate,
			}
		Layout.Kind.LARGE_TREE:
			return {
				"max_health": large_tree_health,
				"drop_item": WOOD,
				"drop_amount": large_tree_wood,
				"tint": Color(0.69, 0.49, 0.29),
				"regen_rate": tree_regeneration_rate,
			}
		Layout.Kind.SMALL_ROCK:
			return {
				"max_health": small_rock_health,
				"drop_item": STONE,
				"drop_amount": small_rock_stone,
				"tint": Color(0.54, 0.57, 0.60),
				"regen_rate": 0.0,
			}
		Layout.Kind.LARGE_ROCK:
			return {
				"max_health": large_rock_health,
				"drop_item": STONE,
				"drop_amount": large_rock_stone,
				"tint": Color(0.54, 0.57, 0.60),
				"regen_rate": 0.0,
			}
		_:
			return {
				"max_health": grass_health,
				"drop_item": null,
				"drop_amount": 0,
				"tint": Color(0.55, 0.68, 0.31),
				"regen_rate": 0.0,
			}


func get_structure_profile(structure_id: int) -> Dictionary:
	match structure_id:
		BuildSystem.StructureId.EXTRACTOR:
			return {"max_health": extractor_health, "tint": Color(0.76, 0.49, 0.30)}
		BuildSystem.StructureId.GENERATOR:
			return {"max_health": generator_health, "tint": Color(0.45, 0.78, 0.92)}
		BuildSystem.StructureId.TESLA_COIL:
			return {"max_health": tesla_coil_health, "tint": Color(0.78, 0.56, 0.34)}
		BuildSystem.StructureId.TRANSPORTER:
			return {"max_health": transporter_health, "tint": Color(0.78, 0.52, 0.30)}
		BuildSystem.StructureId.RELAY:
			return {"max_health": relay_health, "tint": Color(0.95, 0.76, 0.32)}
		_:
			return {"max_health": stone_wall_health, "tint": Color(0.54, 0.57, 0.60)}


func on_held_item_changed(item: ItemDefinition) -> void:
	_hit_pending = false
	_swing_target_kind = TargetKind.NONE
	_player.set_held_item(item)


func cancel_input() -> void:
	_mining_held = false
	_hit_pending = false
	_swing_target_kind = TargetKind.NONE


func handle_left_pressed(screen_position: Vector2) -> void:
	_mining_held = true
	var cell: Vector2i = _world_cell_at_screen_fn.call(screen_position)
	var item := _hotbar.get_selected_item()
	if _is_placeable_item(item):
		if can_reach_cell(cell):
			_try_place_at(cell, item)
	else:
		_try_start_swing(cell)


func handle_left_released() -> void:
	_mining_held = false


func can_reach_cell(cell: Vector2i) -> bool:
	var center: Vector2 = _local_ground_fn.call(cell) + Vector2.ONE * CELL_SIZE * 0.5
	return can_reach_local_ground(center)


func can_reach_local_ground(local_ground: Vector2) -> bool:
	var feet := _projection.view_to_ground(_player.position)
	var reach := interaction_range_cells * CELL_SIZE
	return feet.distance_squared_to(local_ground) <= reach * reach


func sync_prop_wear_on_load(prop: WorldVisuals.PropView) -> void:
	var health_bar: NaturalHealthBar = _health_bars.get(prop.placement.cells.position)
	if health_bar != null:
		_apply_mining_wear(prop.sprite, health_bar)


func sync_structure_wear_on_load(view: BuildSystem.StructureView) -> void:
	var health_bar: NaturalHealthBar = _health_bars.get(view.cell)
	if health_bar != null:
		_apply_mining_wear(view.sprite, health_bar)


func advance(delta: float) -> void:
	for i in range(_mining_particles.size() - 1, -1, -1):
		if _mining_particles[i].advance(delta):
			_mining_particles[i].queue_free()
			_mining_particles.remove_at(i)
	for root: Vector2i in _health_bars.keys():
		var health_bar := _health_bars[root]
		var recovered := health_bar.advance(delta)
		var prop: WorldVisuals.PropView = _active_chunk_prop_fn.call(root)
		var structure := _build_system.get_structure_view(root)
		var deposit := _build_system.get_deposit_view(root)
		var floor_active := false
		var deposit_active := deposit != null and deposit.kind == Generator.DepositKind.COPPER_ORE
		if prop == null and structure == null and not deposit_active and _is_cell_active_fn.call(root):
			floor_active = _build_system.get_cell_state(root)["floor_id"] != BuildSystem.FloorId.NONE
		health_bar.visible = prop != null or structure != null or floor_active or deposit_active
		if prop != null:
			_apply_mining_wear(prop.sprite, health_bar)
		elif structure != null:
			_apply_mining_wear(structure.sprite, health_bar)
		elif deposit_active:
			_apply_mining_wear(deposit.sprite, health_bar)
		if recovered or not health_bar.visible:
			_remove_health_bar(root)

	_mining_held = _mining_held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var viewport: Viewport = _viewport_fn.call()
	var mouse := viewport.get_mouse_position()
	var ready: bool = _is_ready_fn.call()
	var blocked: bool = _is_ui_blocking_fn.call(mouse)
	_interaction_cursor.visible = ready and viewport.get_visible_rect().has_point(mouse) and not blocked
	if not _interaction_cursor.visible:
		return
	var cell: Vector2i = _world_cell_at_screen_fn.call(mouse)
	var within_range := can_reach_cell(cell)
	var item := _hotbar.get_selected_item()
	if _is_placeable_item(item):
		var can_place := within_range and _build_system.can_place_item_at(cell, item)
		_draw_cursor_color(cell, Color(0.58, 0.96, 0.68, 0.95) if can_place else Color(0.95, 0.44, 0.40, 0.55))
		if _mining_held and can_place:
			_try_place_at(cell, item)
	else:
		_draw_cursor_color(cell, Color(1, 1, 1, 0.94) if within_range else Color(0.68, 0.72, 0.75, 0.38))
		if _mining_held and within_range:
			_try_start_swing(cell)


func reposition_all() -> void:
	for health_bar in _health_bars.values():
		_position_health_bar(health_bar)
	for particles in _mining_particles:
		_position_mining_particles(particles)


func refresh_bounds() -> void:
	var cull_padding: Vector2 = _cull_padding_fn.call()
	for health_bar in _health_bars.values():
		WorldProjection.set_visual_bounds(health_bar, NaturalHealthBar.BAR_RECT, cull_padding)
	for particles in _mining_particles:
		WorldProjection.set_visual_bounds(particles, MiningParticles.BOUNDS, cull_padding)


func format_target_debug(target_cell: Vector2i) -> String:
	var prop: WorldVisuals.PropView = _active_prop_at_fn.call(target_cell)
	if prop != null:
		var profile := get_prop_profile(prop.placement.kind)
		var maximum: int = profile["max_health"]
		var health_bar: NaturalHealthBar = _health_bars.get(prop.placement.cells.position)
		var health := health_bar.get_health() if health_bar != null else float(maximum)
		return "\n目标格 %s   血量 %.1f/%d" % [target_cell, health, maximum]
	var structure := _build_system.get_structure_view(target_cell)
	if structure != null:
		var profile := get_structure_profile(structure.structure_id)
		var maximum: int = profile["max_health"]
		var item_def := BuildSystem.item_for_structure_id(structure.structure_id)
		var label := item_def.display_name if item_def != null else "建筑"
		var health_bar: NaturalHealthBar = _health_bars.get(target_cell)
		var health := health_bar.get_health() if health_bar != null else float(maximum)
		var power_info := _power_system.get_node_debug_text(target_cell)
		var logistics_info := _logistics_system.get_node_debug_text(target_cell) if _logistics_system != null else ""
		var extra := power_info if not power_info.is_empty() else logistics_info
		var suffix := ("   " + extra) if not extra.is_empty() else ""
		return "\n目标格 %s   %s %.1f/%d%s" % [target_cell, label, health, maximum, suffix]
	var state := _build_system.get_cell_state(target_cell)
	if state["floor_id"] != BuildSystem.FloorId.NONE:
		var floor_item := BuildSystem.item_for_floor_id(state["floor_id"])
		var label := floor_item.display_name if floor_item != null else "地板"
		var health_bar: NaturalHealthBar = _health_bars.get(target_cell)
		var health := health_bar.get_health() if health_bar != null else float(floor_health)
		return "\n目标格 %s   %s %.1f/%d" % [target_cell, label, health, floor_health]
	var deposit := _build_system.get_deposit_view(target_cell)
	if deposit != null:
		if deposit.kind == Generator.DepositKind.COPPER_ORE:
			return "\n目标格 %s   铜矿脉（无限开采，可手挖或放置初级开采器）" % target_cell
		return "\n目标格 %s   蓝水晶（无限能源，可在其上放置发电机）" % target_cell
	return ""


func _is_placeable_item(item: ItemDefinition) -> bool:
	return item != null and (
		item.place_category == ItemDefinition.PlaceCategory.FLOOR
		or item.place_category == ItemDefinition.PlaceCategory.STRUCTURE
	)


func _try_place_at(cell: Vector2i, item: ItemDefinition) -> void:
	if _build_system.try_place_item(cell, item):
		_remove_health_bar(cell)
		var player_cell: Vector2i = _world_cell_at_view_fn.call(_player.position)
		_player.play_use(Vector2(cell - player_cell))
		_hit_pending = false
		_swing_target_kind = TargetKind.NONE


func _resolve_mine_target(cell: Vector2i) -> Dictionary:
	var prop: WorldVisuals.PropView = _active_prop_at_fn.call(cell)
	if prop != null:
		return {"kind": TargetKind.NATURE, "root": prop.placement.cells.position}
	var structure := _build_system.get_structure_view(cell)
	if structure != null:
		return {"kind": TargetKind.STRUCTURE, "root": cell}
	var state := _build_system.get_cell_state(cell)
	if state["floor_id"] != BuildSystem.FloorId.NONE:
		return {"kind": TargetKind.FLOOR, "root": cell}
	var deposit := _build_system.get_deposit_view(cell)
	if deposit != null and deposit.kind == Generator.DepositKind.COPPER_ORE:
		return {"kind": TargetKind.COPPER_DEPOSIT, "root": cell}
	return {"kind": TargetKind.NONE}


func _try_start_swing(cell: Vector2i) -> void:
	var item := _hotbar.get_selected_item()
	if not _is_ready_fn.call() or item == null or item.item_id != PICKAXE.item_id or not can_reach_cell(cell):
		return
	var target := _resolve_mine_target(cell)
	var target_kind: TargetKind = target["kind"]
	if target_kind == TargetKind.NONE:
		return
	var player_cell: Vector2i = _world_cell_at_view_fn.call(_player.position)
	var direction := Vector2(cell - player_cell)
	if _player.play_use(direction):
		_swing_cell = cell
		_swing_root = target["root"]
		_swing_target_kind = target_kind
		_hit_pending = true


func _on_use_impact() -> void:
	if not _hit_pending:
		return
	_hit_pending = false
	var target_kind := _swing_target_kind
	_swing_target_kind = TargetKind.NONE
	if not _is_ready_fn.call() or not can_reach_cell(_swing_cell):
		return

	if target_kind == TargetKind.NATURE:
		var prop: WorldVisuals.PropView = _active_prop_at_fn.call(_swing_cell)
		if prop == null or prop.placement.cells.position != _swing_root:
			return
		var placement := prop.placement
		var profile := get_prop_profile(placement.kind)
		_apply_mine_damage(
			placement,
			prop.sprite,
			profile["max_health"],
			profile["regen_rate"],
			profile["tint"],
			func() -> bool:
				if not _commit_removal_fn.call(prop):
					return false
				var drop_item: ItemDefinition = profile["drop_item"]
				var drop_amount: int = profile["drop_amount"]
				if drop_item != null and drop_amount > 0:
					_drop_system.spawn_drop(_swing_cell, drop_item, drop_amount)
				return true
		)
	elif target_kind == TargetKind.STRUCTURE:
		var structure := _build_system.get_structure_view(_swing_cell)
		if structure == null:
			return
		var placement := Layout.Placement.new(Layout.Kind.SMALL_ROCK, Rect2i(_swing_cell, Vector2i.ONE), 0)
		var profile := get_structure_profile(structure.structure_id)
		var dropped_item := BuildSystem.item_for_structure_id(structure.structure_id)
		_apply_mine_damage(
			placement,
			structure.sprite,
			profile["max_health"],
			0.0,
			profile["tint"],
			func() -> bool:
				if not _build_system.remove_structure(_swing_cell):
					return false
				if dropped_item != null:
					_drop_system.spawn_drop(_swing_cell, dropped_item, 1)
				return true
		)
	elif target_kind == TargetKind.FLOOR:
		if _build_system.get_structure_view(_swing_cell) != null:
			return
		var state := _build_system.get_cell_state(_swing_cell)
		var floor_id: int = state["floor_id"]
		if floor_id == BuildSystem.FloorId.NONE:
			return
		var floor_item := BuildSystem.item_for_floor_id(floor_id)
		var tint := Color(0.69, 0.49, 0.29) if floor_id == BuildSystem.FloorId.WOOD else Color(0.54, 0.57, 0.60)
		var placement := Layout.Placement.new(Layout.Kind.GRASS, Rect2i(_swing_cell, Vector2i.ONE), 0)
		_apply_mine_damage(
			placement,
			null,
			floor_health,
			0.0,
			tint,
			func() -> bool:
				if not _build_system.remove_floor(_swing_cell):
					return false
				if floor_item != null:
					_drop_system.spawn_drop(_swing_cell, floor_item, 1)
				return true
		)
	elif target_kind == TargetKind.COPPER_DEPOSIT:
		if _build_system.get_structure_view(_swing_cell) != null:
			return
		var deposit := _build_system.get_deposit_view(_swing_cell)
		if deposit == null or deposit.kind != Generator.DepositKind.COPPER_ORE:
			return
		var placement := Layout.Placement.new(Layout.Kind.SMALL_ROCK, Rect2i(_swing_cell, Vector2i.ONE), 0)
		_apply_mine_damage(
			placement,
			deposit.sprite,
			copper_mine_health,
			0.0,
			Color(0.86, 0.49, 0.25),
			func() -> bool:
				# 铜矿脉无穷无尽：每挖满一轮掉落 1 个铜矿并重置表面色斑，不删除矿脉节点。
				deposit.sprite.set_instance_shader_parameter("mining_wear", Vector4.ZERO)
				_drop_system.spawn_drop(_swing_cell, COPPER as ItemDefinition, 1)
				return true
		)


func _apply_mine_damage(
	placement: Layout.Placement,
	wear_sprite: Sprite2D,
	maximum: int,
	regen_rate: float,
	tint: Color,
	on_destroy: Callable
) -> void:
	var health_bar: NaturalHealthBar = _health_bars.get(_swing_root)
	var health := health_bar.get_health() if health_bar != null else float(maximum)
	if health <= pickaxe_damage:
		if not on_destroy.call():
			_mining_held = false
			return
		_remove_health_bar(_swing_root)
		_emit_mining_particles(placement, _swing_cell, tint, true)
		return
	if health_bar == null:
		health_bar = NaturalHealthBar.new(placement, maximum, tree_regeneration_delay, regen_rate)
		health_bar.material = _mining_feedback_material
		health_bar.z_index = 1
		_objects_layer.add_child(health_bar)
		_health_bars[_swing_root] = health_bar
		_position_health_bar(health_bar)
	health_bar.apply_hit(pickaxe_damage, _swing_cell)
	if wear_sprite != null:
		_apply_mining_wear(wear_sprite, health_bar)
	_emit_mining_particles(placement, _swing_cell, tint, false)


func _draw_cursor_color(cell: Vector2i, cursor_color: Color) -> void:
	var start: Vector2 = _local_ground_fn.call(cell)
	var corners := PackedVector2Array([start, start + Vector2(CELL_SIZE, 0),
		start + Vector2(CELL_SIZE, CELL_SIZE), start + Vector2(0, CELL_SIZE)])
	var canvas: Transform2D = _canvas_transform_fn.call()
	for i in range(corners.size()):
		corners[i] = canvas * _projection.project_drawn(_projection.ground_to_view(corners[i]))
	_interaction_cursor.points = corners
	_interaction_cursor.default_color = cursor_color


func _position_health_bar(health_bar: NaturalHealthBar) -> void:
	health_bar.position = _feedback_anchor(health_bar.placement)
	health_bar.reset_physics_interpolation()
	WorldProjection.set_visual_bounds(health_bar, NaturalHealthBar.BAR_RECT, _cull_padding_fn.call())


func _remove_health_bar(root: Vector2i) -> void:
	var health_bar: NaturalHealthBar = _health_bars.get(root)
	if health_bar != null:
		_health_bars.erase(root)
		health_bar.hide()
		health_bar.queue_free()


func _apply_mining_wear(sprite: Sprite2D, health_bar: NaturalHealthBar) -> void:
	var wear := health_bar.get_wear()
	if sprite.get_instance_shader_parameter("mining_wear") != wear:
		sprite.set_instance_shader_parameter("mining_anchors", NaturalHealthBar.hit_anchors(health_bar.placement.cells))
		sprite.set_instance_shader_parameter("mining_wear", wear)


func _emit_mining_particles(placement: Layout.Placement, cell: Vector2i, tint: Color, broken: bool) -> void:
	var offset := NaturalHealthBar.hit_offset(placement.cells, cell)
	var particles := MiningParticles.new(placement, offset, tint, broken)
	particles.material = _mining_feedback_material
	particles.z_index = 1
	_objects_layer.add_child(particles)
	_mining_particles.append(particles)
	_position_mining_particles(particles)


func _position_mining_particles(particles: MiningParticles) -> void:
	particles.position = _feedback_anchor(particles.placement)
	particles.reset_physics_interpolation()
	WorldProjection.set_visual_bounds(particles, MiningParticles.BOUNDS, _cull_padding_fn.call())


func _feedback_anchor(placement: Layout.Placement) -> Vector2:
	var ground_corner: Vector2 = _local_ground_fn.call(placement.cells.position)
	return _visuals.prop_root_at(placement, ground_corner, _projection)
