extends RefCounted
## 管理格框高亮、操作距离判定、手持放置（地板/石墙/设施）、镐子连续挥动（自然物→玩家建筑→地板→无限铜矿脉）、根部血条与碎屑粒子。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const WorldVisuals = preload("res://scenes/chunk_world/world_visuals.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const BuildSystem = preload("res://scenes/chunk_world/build_system.gd")
const PowerSystem = preload("res://scenes/chunk_world/power_system.gd")
const LogisticsSystem = preload("res://scenes/chunk_world/logistics_system.gd")
const TerritorySystem = preload("res://scenes/chunk_world/territory_system.gd")
const FarmingSystem = preload("res://scenes/chunk_world/farming_system.gd")
const FactorySystem = preload("res://scenes/chunk_world/factory_system.gd")
const Progression = preload("res://scenes/chunk_world/progression_system.gd")
const StructureCatalog = preload("res://scenes/chunk_world/structure_catalog.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const WOOD = preload("res://assets/items/wood.tres")
const STONE = preload("res://assets/items/stone.tres")
const COPPER = preload("res://assets/items/copper.tres")
const TREE_SEED = preload("res://assets/items/tree_seed.tres")
const PICKAXE = preload("res://assets/items/pickaxe.tres")
const NaturalHealthBar = preload("res://scenes/chunk_world/natural_hit_effect.gd")
const DamageState = preload("res://scenes/chunk_world/mining_damage_state.gd")
const MiningParticles = preload("res://scenes/chunk_world/mining_particles.gd")
const PlayerController = preload("res://scenes/player/player_controller.gd")
const Hotbar = preload("res://scenes/hotbar/hotbar.gd")
const BaseCraftPanel = preload("res://scenes/chunk_world/base_craft_panel.gd")

const CELL_SIZE: float = float(Layout.CELL_SIZE)

enum TargetKind { NONE, NATURE, STRUCTURE, FLOOR, COPPER_DEPOSIT, BLUE_CRYSTAL }

## 在放置提交成功或镐子确实造成伤害后，通知世界播放对应反馈。
signal placement_succeeded(cell: Vector2i)
signal pickaxe_hit(cell: Vector2i)

## 由 ChunkWorld 在启用交互前同步，挖掘、建造和基地共用场景的配置。
var interaction_range_cells: float
var pickaxe_damage: float = 5.0
var grass_health: int = 5
var small_tree_health: int = 20
var large_tree_health: int = 50
var small_rock_health: int = 15
var large_rock_health: int = 40
var stone_wall_health: int = 80
var floor_health: int = 10
var extractor_health: int = 12
## 世界主控按电力和物流各自的类别等级设置耐久，同类设施共享上限。
var power_network_health: int
var logistics_network_health: int
var sapling_health: int = 5
var tree_farm_health: int = 15
var sub_base_health: int = 160
var bullet_factory_health: int = 18
var brick_factory_health: int = 18
var machine_gun_health: int = 25
var watchtower_health: int = 25
var copper_mine_health: int = 20
var small_tree_wood: int = 5
var large_tree_wood: int = 15
var small_rock_stone: int = 3
var large_rock_stone: int = 10
var tree_seed_drop_chance: float = 0.30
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
var _territory_system: TerritorySystem
var _farming_system: FarmingSystem
var _factory_system: FactorySystem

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

## 以绝对根格记录本局伤势。只有 _health_bars 跟随显示区块卸载，避免离开镜头就回满血。
var _damage_states: Dictionary[Vector2i, DamageState] = {}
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
	territory_system: TerritorySystem,
	farming_system: FarmingSystem,
	factory_system: FactorySystem,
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
	_territory_system = territory_system
	_farming_system = farming_system
	_factory_system = factory_system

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


func get_prop_profile(kind: Layout.Kind, biome_id: int = 0) -> Dictionary:
	match kind:
		Layout.Kind.SMALL_TREE:
			return {
				"max_health": small_tree_health,
				"drop_item": WOOD,
				"drop_amount": small_tree_wood,
				"tint": Color(0.75, 0.68, 0.58) if biome_id == Generator.BiomeId.PLAINS else Color(0.69, 0.49, 0.29),
				"regen_rate": tree_regeneration_rate,
			}
		Layout.Kind.LARGE_TREE:
			return {
				"max_health": large_tree_health,
				"drop_item": WOOD,
				"drop_amount": large_tree_wood,
				"tint": Color(0.75, 0.68, 0.58) if biome_id == Generator.BiomeId.PLAINS else Color(0.69, 0.49, 0.29),
				"regen_rate": tree_regeneration_rate,
			}
		Layout.Kind.SMALL_ROCK:
			var s_tint := Color(0.68, 0.53, 0.38) if biome_id == Generator.BiomeId.DESERT else (Color(0.66, 0.70, 0.74) if biome_id == Generator.BiomeId.SNOW else Color(0.54, 0.57, 0.60))
			return {
				"max_health": small_rock_health,
				"drop_item": STONE,
				"drop_amount": small_rock_stone,
				"tint": s_tint,
				"regen_rate": 0.0,
			}
		Layout.Kind.LARGE_ROCK:
			var l_tint := Color(0.68, 0.53, 0.38) if biome_id == Generator.BiomeId.DESERT else (Color(0.66, 0.70, 0.74) if biome_id == Generator.BiomeId.SNOW else Color(0.54, 0.57, 0.60))
			return {
				"max_health": large_rock_health,
				"drop_item": STONE,
				"drop_amount": large_rock_stone,
				"tint": l_tint,
				"regen_rate": 0.0,
			}
		_:
			var g_tint := Color(0.68, 0.56, 0.34) if biome_id == Generator.BiomeId.DESERT else (Color(0.66, 0.75, 0.78) if biome_id == Generator.BiomeId.SNOW else Color(0.55, 0.68, 0.31))
			return {
				"max_health": grass_health,
				"drop_item": null,
				"drop_amount": 0,
				"tint": g_tint,
				"regen_rate": 0.0,
			}


func get_structure_profile(structure_id: int) -> Dictionary:
	match structure_id:
		BuildSystem.StructureId.EXTRACTOR:
			return {"max_health": extractor_health, "tint": Color(0.76, 0.49, 0.30)}
		BuildSystem.StructureId.GENERATOR:
			return {"max_health": power_network_health, "tint": Color(0.45, 0.78, 0.92)}
		BuildSystem.StructureId.TESLA_COIL:
			return {"max_health": power_network_health, "tint": Color(0.78, 0.56, 0.34)}
		BuildSystem.StructureId.TRANSPORTER:
			return {"max_health": logistics_network_health, "tint": Color(0.78, 0.52, 0.30)}
		BuildSystem.StructureId.RELAY:
			return {"max_health": logistics_network_health, "tint": Color(0.95, 0.76, 0.32)}
		BuildSystem.StructureId.SAPLING:
			return {"max_health": sapling_health, "tint": Color(0.45, 0.76, 0.35)}
		BuildSystem.StructureId.TREE_FARM:
			return {"max_health": tree_farm_health, "tint": Color(0.58, 0.45, 0.25)}
		BuildSystem.StructureId.SUB_BASE:
			return {"max_health": sub_base_health, "tint": Color(0.42, 0.86, 0.96)}
		BuildSystem.StructureId.GROWN_TREE:
			return {"max_health": small_tree_health, "tint": Color(0.69, 0.49, 0.29)}
		BuildSystem.StructureId.BULLET_FACTORY:
			return {"max_health": bullet_factory_health, "tint": Color(0.76, 0.62, 0.34)}
		BuildSystem.StructureId.BRICK_FACTORY:
			return {"max_health": brick_factory_health, "tint": Color(0.74, 0.42, 0.34)}
		BuildSystem.StructureId.MACHINE_GUN:
			return {"max_health": machine_gun_health, "tint": Color(0.46, 0.64, 0.82)}
		BuildSystem.StructureId.WATCHTOWER:
			return {"max_health": watchtower_health, "tint": Color(0.92, 0.78, 0.36)}
		BuildSystem.StructureId.SAFE_GATE:
			return {"max_health": stone_wall_health, "tint": Color(0.36, 0.72, 0.78)}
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


func _is_player_running() -> bool:
	return _player != null and _player.is_moving()


func handle_left_pressed(screen_position: Vector2) -> void:
	_mining_held = true
	var cell: Vector2i = _world_cell_at_screen_fn.call(screen_position)
	var item := _hotbar.get_selected_item()
	if _is_placeable_item(item):
		if can_reach_cell(cell):
			if not _try_seed_farm_at(cell, item):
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
	var damage: DamageState = _damage_states.get(prop.placement.cells.position)
	if damage != null and damage.target_kind == TargetKind.NATURE and damage.target_id == prop.placement.kind:
		_apply_mining_wear(prop.sprite, damage)


func sync_structure_wear_on_load(view: BuildSystem.StructureView) -> void:
	var damage: DamageState = _damage_states.get(view.cell)
	if damage != null and damage.target_kind == TargetKind.STRUCTURE and damage.target_id == view.structure_id:
		_apply_mining_wear(view.sprite, damage)


## 仅在该类别的等级和材料存档成功后调用。伤势按世界根格记录，离屏设施也能恢复。
## 回满只清除耐久损失、血条和受损材质，不重建设施，不清空库存、生产进度或维修偏好。
func restore_upgraded_group(group: String) -> void:
	for root: Vector2i in _damage_states.keys():
		var damage := _damage_states[root]
		if damage.target_kind != TargetKind.STRUCTURE or Progression.GROUP.get(damage.target_id) != group:
			continue
		damage.apply_heal(float(damage.max_health))
		_refresh_damage_view(root, damage)
		_forget_damage(root)


## 石墙受击时登记类型，拆除时清理。砖厂直接按逻辑坐标查询，远处的伤墙也能修，不触发读盘。
func get_damaged_wall_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for root: Vector2i in _damage_states:
		var damage: DamageState = _damage_states[root]
		if _is_damaged_wall(damage):
			result.append(root)
	return result


## 只有实际恢复血量时返回 true，供砖厂扣除一块砖。若目标在镜头附近，同时更新画面。
func repair_wall(cell: Vector2i, heal_amount: float) -> bool:
	var damage: DamageState = _damage_states.get(cell)
	if heal_amount <= 0.0 or not _is_damaged_wall(damage):
		return false
	var fully_repaired := damage.apply_heal(heal_amount)
	_refresh_damage_view(cell, damage)
	if fully_repaired:
		_forget_damage(cell)
	return true


## 暗影对玩家设施或城墙造成伤害（离屏/近场均可持久化扣血，不伤害树木植被，摧毁后不掉落物品）。
func apply_enemy_structure_damage(hit_cell: Vector2i, amount: float) -> Dictionary:
	if amount <= 0.0 or _build_system == null:
		return {"hit": false}
	var info := _build_system.get_existing_structure_info(hit_cell)
	if info.is_empty():
		return {"hit": false}
	var sid: int = int(info["structure_id"])
	if sid == BuildSystem.StructureId.NONE or sid == BuildSystem.StructureId.SAPLING or sid == BuildSystem.StructureId.GROWN_TREE:
		return {"hit": false}
	var root: Vector2i = info["root"]
	var profile := get_structure_profile(sid)
	var max_hp: int = maxi(1, int(profile["max_health"]))
	var tint: Color = profile["tint"]
	var damage: DamageState = _damage_states.get(root)
	if damage != null and (damage.target_kind != TargetKind.STRUCTURE or damage.target_id != sid):
		_forget_damage(root)
		damage = null
	var cur_hp := damage.get_health() if damage != null else float(max_hp)
	var is_active := bool(_is_cell_active_fn.call(root))
	var footprint_size := BuildSystem.structure_footprint_size(sid)
	var placement := Layout.Placement.new(Layout.Kind.SMALL_ROCK, Rect2i(root, footprint_size), 0)
	if cur_hp <= amount:
		if not _build_system.remove_structure(root, false):
			return {"hit": false}
		_forget_damage(root)
		if is_active:
			_emit_mining_particles(placement, hit_cell, tint, true)
		return {"hit": true, "destroyed": true, "root": root, "structure_id": sid}
	if damage == null:
		damage = DamageState.new(placement, TargetKind.STRUCTURE, sid, max_hp, tree_regeneration_delay, 0.0)
		_damage_states[root] = damage
	damage.apply_hit(amount, hit_cell)
	if is_active:
		_update_health_bar(root, damage)
		var st_view := _build_system.get_root_structure_view(root)
		if st_view != null and st_view.sprite != null:
			_apply_mining_wear(st_view.sprite, damage)
		_emit_mining_particles(placement, hit_cell, tint, false)
	return {"hit": true, "destroyed": false, "root": root, "structure_id": sid}


func advance(delta: float) -> void:
	for i in range(_mining_particles.size() - 1, -1, -1):
		if _mining_particles[i].advance(delta):
			_mining_particles[i].queue_free()
			_mining_particles.remove_at(i)
	for root: Vector2i in _damage_states.keys():
		var damage: DamageState = _damage_states[root]
		damage.advance(delta)
		_refresh_damage_view(root, damage)
		if damage.get_health() >= float(damage.max_health):
			_forget_damage(root)

	_mining_held = _mining_held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var running := _is_player_running()
	if running and _hit_pending:
		# 跑动中立刻打断尚未命中的挥镐动作并切回移动动画。
		_hit_pending = false
		_swing_target_kind = TargetKind.NONE
		_player.cancel_use()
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
		var seed_farm := _find_seedable_farm(cell, item)
		if seed_farm != null:
			var can_seed := within_range
			_draw_cursor_rect(Rect2i(seed_farm.cell, seed_farm.size), Color(0.58, 0.96, 0.68, 0.95) if can_seed else Color(0.95, 0.44, 0.40, 0.55))
			if _mining_held and can_seed:
				_try_seed_farm_at(cell, item)
		else:
			var footprint := Rect2i(cell, _build_system.get_item_footprint_size(item))
			var can_place := within_range and _build_system.can_place_item_at(cell, item)
			_draw_cursor_rect(footprint, Color(0.58, 0.96, 0.68, 0.95) if can_place else Color(0.95, 0.44, 0.40, 0.55))
			if _mining_held and can_place:
				_try_place_at(cell, item)
	else:
		var holding_pickaxe := item != null and item.item_id == PICKAXE.item_id
		var can_mine_now := within_range and (not holding_pickaxe or not running)
		_draw_cursor_color(cell, Color(1, 1, 1, 0.94) if can_mine_now else Color(0.68, 0.72, 0.75, 0.38))
		if _mining_held and can_mine_now:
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


func get_prop_health(root: Vector2i, default_max: int) -> float:
	return _get_target_health(root, TargetKind.NATURE, default_max)


func get_structure_health(root: Vector2i, default_max: int) -> float:
	return _get_target_health(root, TargetKind.STRUCTURE, default_max)


func get_floor_health(cell: Vector2i) -> float:
	return _get_target_health(cell, TargetKind.FLOOR, floor_health)


func _get_target_health(root: Vector2i, kind: TargetKind, default_max: int) -> float:
	var damage: DamageState = _damage_states.get(root)
	return damage.get_health() if damage != null and damage.target_kind == kind else float(default_max)


func _is_damaged_wall(damage: DamageState) -> bool:
	return (damage != null and damage.target_kind == TargetKind.STRUCTURE
		and StructureCatalog.is_wall_like(damage.target_id)
		and damage.get_health() < float(damage.max_health))


func format_target_debug(target_cell: Vector2i) -> String:
	var prop: WorldVisuals.PropView = _active_prop_at_fn.call(target_cell)
	if prop != null:
		var profile := get_prop_profile(prop.placement.kind, prop.biome_id)
		var maximum: int = profile["max_health"]
		var health := get_prop_health(prop.placement.cells.position, maximum)
		return "\n目标格 %s   血量 %.1f/%d" % [target_cell, health, maximum]
	var structure := _build_system.get_structure_view(target_cell)
	if structure != null:
		var profile := get_structure_profile(structure.structure_id)
		var maximum: int = profile["max_health"]
		var label := "树木" if structure.structure_id == BuildSystem.StructureId.GROWN_TREE else "建筑"
		var item_def := BuildSystem.item_for_structure_id(structure.structure_id)
		if item_def != null:
			label = item_def.display_name
		var health := get_structure_health(structure.cell, maximum)
		var parts: Array[String] = []
		var power_info := _power_system.get_node_debug_text(structure.cell)
		if not power_info.is_empty():
			parts.append(power_info)
		var logistics_info := _logistics_system.get_node_debug_text(structure.cell) if _logistics_system != null else ""
		if not logistics_info.is_empty():
			parts.append(logistics_info)
		if structure.structure_id == BuildSystem.StructureId.SAPLING and _farming_system != null:
			var sap_info := _farming_system.get_sapling_debug_text(structure.cell)
			if not sap_info.is_empty():
				parts.append(sap_info)
		elif structure.structure_id == BuildSystem.StructureId.TREE_FARM and _farming_system != null:
			var farm_info := _farming_system.get_farm_debug_text(structure.cell)
			if not farm_info.is_empty():
				parts.append(farm_info)
		elif structure.structure_id == BuildSystem.StructureId.SUB_BASE:
			parts.append("分基地 · 领地 %d×%d 区块 · 仓库+5格" % [
				_territory_system.territory_chunks_side if _territory_system != null else 3,
				_territory_system.territory_chunks_side if _territory_system != null else 3,
			])
		if _factory_system != null:
			var f_info := _factory_system.get_debug_text(structure.cell)
			if not f_info.is_empty():
				parts.append(f_info)
		var suffix := ("   " + " · ".join(parts)) if not parts.is_empty() else ""
		return "\n目标格 %s   %s %.1f/%d%s" % [target_cell, label, health, maximum, suffix]
	var state := _build_system.get_cell_state(target_cell)
	if state["floor_id"] != BuildSystem.FloorId.NONE:
		var floor_item := BuildSystem.item_for_floor_id(state["floor_id"])
		var label := floor_item.display_name if floor_item != null else "地板"
		var health := get_floor_health(target_cell)
		return "\n目标格 %s   %s %.1f/%d" % [target_cell, label, health, floor_health]
	var deposit := _build_system.get_deposit_view(target_cell)
	if deposit != null:
		if deposit.kind == Generator.DepositKind.COPPER_ORE:
			return "\n目标格 %s   铜矿脉" % target_cell
		return "\n目标格 %s   蓝水晶" % target_cell
	if _territory_system != null and not _territory_system.is_rect_in_territory(Rect2i(target_cell, Vector2i.ONE)):
		return "\n目标格 %s   领地外" % target_cell
	var held := _hotbar.get_selected_item()
	var held_sid := BuildSystem.structure_id_for_item(held)
	if held_sid == BuildSystem.StructureId.SUB_BASE:
		var c_state := _build_system.get_cell_state(target_cell)
		if c_state["floor_id"] == BuildSystem.FloorId.NONE:
			return "\n目标格 %s   需先铺地板" % target_cell
	if BuildSystem.is_factory_structure(held_sid):
		var fp := Rect2i(target_cell, Vector2i(2, 2))
		if _territory_system != null and not _territory_system.is_rect_in_factory_zone(fp):
			return "\n目标格 %s   超出工厂区" % target_cell
		if not _build_system.has_full_floor_pad(BuildSystem.factory_floor_pad_rect(target_cell)):
			return "\n目标格 %s   缺少 4×4 地板" % target_cell
	return ""


## 当玩家手持 2×2 工厂时，返回需要预览 4×4 地板外框的格坐标及铺设就绪状态。
func get_factory_pad_preview() -> Dictionary:
	if not _interaction_cursor.visible:
		return {"visible": false}
	var item := _hotbar.get_selected_item()
	var sid := BuildSystem.structure_id_for_item(item)
	if not BuildSystem.is_factory_structure(sid):
		return {"visible": false}
	var viewport: Viewport = _viewport_fn.call()
	var cell: Vector2i = _world_cell_at_screen_fn.call(viewport.get_mouse_position())
	var valid_pad := _build_system.has_full_floor_pad(BuildSystem.factory_floor_pad_rect(cell))
	return {"visible": true, "root": cell, "valid_pad": valid_pad}


func _is_placeable_item(item: ItemDefinition) -> bool:
	return item != null and (
		item.place_category == ItemDefinition.PlaceCategory.FLOOR
		or item.place_category == ItemDefinition.PlaceCategory.STRUCTURE
	)


func _try_place_at(cell: Vector2i, item: ItemDefinition) -> void:
	if _build_system.try_place_item(cell, item):
		# 建造会清草或更换原地板。多格建筑的每个占格都要清除旧目标的伤势。
		var footprint := Rect2i(cell, _build_system.get_item_footprint_size(item))
		for y in range(footprint.position.y, footprint.end.y):
			for x in range(footprint.position.x, footprint.end.x):
				var occupied := Vector2i(x, y)
				var damage: DamageState = _damage_states.get(occupied)
				if damage != null and damage.target_kind == TargetKind.COPPER_DEPOSIT:
					# 开采器覆盖矿脉后，矿脉的贴图仍复用。清掉色斑，避免拆机时露出已清除的伤势。
					var deposit := _build_system.get_deposit_view(occupied)
					if deposit != null:
						_clear_mining_wear(deposit.sprite)
				_forget_damage(occupied)
		var player_cell: Vector2i = _world_cell_at_view_fn.call(_player.position)
		_player.play_use(Vector2(cell - player_cell))
		_hit_pending = false
		_swing_target_kind = TargetKind.NONE
		placement_succeeded.emit(cell)


func _find_seedable_farm(cell: Vector2i, item: ItemDefinition) -> BuildSystem.StructureView:
	if item == null or item.item_id != TREE_SEED.item_id or _farming_system == null:
		return null
	var view := _build_system.get_structure_view(cell)
	if view != null and view.structure_id == BuildSystem.StructureId.TREE_FARM and not _farming_system.is_farm_seeded(view.cell):
		return view
	return null


func _try_seed_farm_at(cell: Vector2i, item: ItemDefinition) -> bool:
	var farm_view := _find_seedable_farm(cell, item)
	if farm_view == null:
		return false
	if _hotbar.inventory.count_item(TREE_SEED.item_id) < 1:
		return false
	if not _farming_system.seed_tree_farm(farm_view.cell):
		return false
	_hotbar.inventory.try_consume(TREE_SEED.item_id, 1)
	var player_cell: Vector2i = _world_cell_at_view_fn.call(_player.position)
	_player.play_use(Vector2(cell - player_cell))
	_hit_pending = false
	_swing_target_kind = TargetKind.NONE
	placement_succeeded.emit(farm_view.cell)
	return true


func _resolve_mine_target(cell: Vector2i) -> Dictionary:
	var prop: WorldVisuals.PropView = _active_prop_at_fn.call(cell)
	if prop != null:
		return {"kind": TargetKind.NATURE, "root": prop.placement.cells.position}
	var structure := _build_system.get_structure_view(cell)
	if structure != null:
		return {"kind": TargetKind.STRUCTURE, "root": structure.cell}
	var state := _build_system.get_cell_state(cell)
	if state["floor_id"] != BuildSystem.FloorId.NONE and not BuildSystem.is_protected_floor(cell):
		return {"kind": TargetKind.FLOOR, "root": cell}
	var deposit := _build_system.get_deposit_view(cell)
	if deposit != null and deposit.kind == Generator.DepositKind.COPPER_ORE:
		return {"kind": TargetKind.COPPER_DEPOSIT, "root": cell}
	if deposit != null and deposit.kind == Generator.DepositKind.BLUE_CRYSTAL:
		return {"kind": TargetKind.BLUE_CRYSTAL, "root": cell}
	return {"kind": TargetKind.NONE}


func _try_start_swing(cell: Vector2i) -> void:
	var item := _hotbar.get_selected_item()
	if not _is_ready_fn.call() or _is_player_running() or item == null or item.item_id != PICKAXE.item_id or not can_reach_cell(cell):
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
	if not _is_ready_fn.call() or _is_player_running() or not can_reach_cell(_swing_cell):
		return

	if target_kind == TargetKind.NATURE:
		var prop: WorldVisuals.PropView = _active_prop_at_fn.call(_swing_cell)
		if prop == null or prop.placement.cells.position != _swing_root:
			return
		var placement := prop.placement
		var profile := get_prop_profile(placement.kind, prop.biome_id)
		_apply_mine_damage(
			placement,
			prop.sprite,
			profile["max_health"],
			profile["regen_rate"],
			profile["tint"],
			TargetKind.NATURE,
			placement.kind,
			func() -> bool:
				if not _commit_removal_fn.call(prop):
					return false
				# 树石移除可能露出原先看不见的水晶，不能让同一次长按继续打碎矿点。
				var revealed := _build_system.get_deposit_view(_swing_cell)
				if revealed != null and revealed.kind == Generator.DepositKind.BLUE_CRYSTAL:
					_mining_held = false
				var drop_item: ItemDefinition = profile["drop_item"]
				var drop_amount: int = profile["drop_amount"]
				if drop_item != null and drop_amount > 0:
					_drop_system.spawn_drop(_swing_cell, drop_item, drop_amount)
				if placement.kind == Layout.Kind.SMALL_TREE or placement.kind == Layout.Kind.LARGE_TREE:
					if randf() < tree_seed_drop_chance:
						_drop_system.spawn_drop(_swing_cell, TREE_SEED as ItemDefinition, 1)
				return true
		)
	elif target_kind == TargetKind.STRUCTURE:
		var structure := _build_system.get_structure_view(_swing_cell)
		if structure == null or structure.cell != _swing_root:
			return
		var placement := Layout.Placement.new(Layout.Kind.SMALL_ROCK, Rect2i(structure.cell, structure.size), 0)
		var profile := get_structure_profile(structure.structure_id)
		var sid := structure.structure_id
		var dropped_item := (WOOD as ItemDefinition) if sid == BuildSystem.StructureId.GROWN_TREE else BuildSystem.item_for_structure_id(sid)
		var drop_count := small_tree_wood if sid == BuildSystem.StructureId.GROWN_TREE else 1
		_apply_mine_damage(
			placement,
			structure.sprite,
			profile["max_health"],
			0.0,
			profile["tint"],
			TargetKind.STRUCTURE,
			sid,
			func() -> bool:
				if not _build_system.remove_structure(_swing_cell):
					return false
				if sid == BuildSystem.StructureId.GENERATOR:
					# 拆机只取回机器，必须松开再按才能永久拆掉下方矿点。
					_mining_held = false
				if dropped_item != null and drop_count > 0:
					_drop_system.spawn_drop(_swing_cell, dropped_item, drop_count)
				if sid == BuildSystem.StructureId.GROWN_TREE and randf() < tree_seed_drop_chance:
					_drop_system.spawn_drop(_swing_cell, TREE_SEED as ItemDefinition, 1)
				return true
		)
	elif target_kind == TargetKind.FLOOR:
		if _build_system.get_structure_view(_swing_cell) != null or BuildSystem.is_protected_floor(_swing_cell):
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
			TargetKind.FLOOR,
			floor_id,
			func() -> bool:
				if not _build_system.remove_floor(_swing_cell):
					return false
				if floor_item != null:
					_drop_system.spawn_drop(_swing_cell, floor_item, 1)
				return true
		)
	elif target_kind == TargetKind.BLUE_CRYSTAL:
		# 一次有效镐击即碎，不建立耐久或回血状态。写盘失败时不发出命中反馈。
		_mining_held = false
		if not _build_system.break_crystal(_swing_cell):
			return
		_forget_damage(_swing_cell)
		var placement := Layout.Placement.new(Layout.Kind.SMALL_ROCK, Rect2i(_swing_cell, Vector2i.ONE), 0)
		_emit_mining_particles(placement, _swing_cell, Color(0.24, 0.88, 1.0), true)
		pickaxe_hit.emit(_swing_cell)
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
			TargetKind.COPPER_DEPOSIT,
			deposit.kind,
			func() -> bool:
				# 铜矿脉无穷无尽：每挖满一轮掉落 1 个铜矿并重置表面色斑，不删除矿脉节点。
				_clear_mining_wear(deposit.sprite)
				_drop_system.spawn_drop(_swing_cell, COPPER as ItemDefinition, 1)
				return true
		)


func _apply_mine_damage(
	placement: Layout.Placement,
	wear_sprite: Sprite2D,
	maximum: int,
	regen_rate: float,
	tint: Color,
	target_kind: TargetKind,
	target_id: int,
	on_destroy: Callable
) -> void:
	var damage: DamageState = _damage_states.get(_swing_root)
	if damage != null and (damage.target_kind != target_kind or damage.target_id != target_id):
		# 同坐标可能已换了目标，例如手种的树苗原地长成。新目标应从自己的最大血量开始。
		_forget_damage(_swing_root)
		damage = null
	var health := damage.get_health() if damage != null else float(maximum)
	# 非整数镐击可能留下浮点误差。理论上刚好清空耐久时，这一击就破坏目标。
	if health <= pickaxe_damage or is_equal_approx(health, pickaxe_damage):
		if not on_destroy.call():
			_mining_held = false
			return
		_forget_damage(_swing_root)
		_emit_mining_particles(placement, _swing_cell, tint, true)
		pickaxe_hit.emit(_swing_cell)
		return
	if damage == null:
		damage = DamageState.new(placement, target_kind, target_id, maximum, tree_regeneration_delay, regen_rate)
		_damage_states[_swing_root] = damage
	damage.apply_hit(pickaxe_damage, _swing_cell)
	_update_health_bar(_swing_root, damage)
	if wear_sprite != null:
		_apply_mining_wear(wear_sprite, damage)
	_emit_mining_particles(placement, _swing_cell, tint, false)
	pickaxe_hit.emit(_swing_cell)


func _draw_cursor_color(cell: Vector2i, cursor_color: Color) -> void:
	_draw_cursor_rect(Rect2i(cell, Vector2i.ONE), cursor_color)


func _draw_cursor_rect(footprint: Rect2i, cursor_color: Color) -> void:
	var start: Vector2 = _local_ground_fn.call(footprint.position)
	var extent := Vector2(footprint.size) * CELL_SIZE
	var corners := PackedVector2Array([
		start,
		start + Vector2(extent.x, 0.0),
		start + extent,
		start + Vector2(0.0, extent.y),
	])
	var canvas: Transform2D = _canvas_transform_fn.call()
	for i in range(corners.size()):
		corners[i] = canvas * _projection.project_drawn(_projection.ground_to_view(corners[i]))
	_interaction_cursor.points = corners
	_interaction_cursor.default_color = cursor_color


## 从已加载的场景对象更新血条和色斑。只有根区块活跃时才查画面，远处伤势独立保留。
func _refresh_damage_view(root: Vector2i, damage: DamageState) -> void:
	if not _is_cell_active_fn.call(root):
		_remove_health_bar(root)
		return
	var sprite: Sprite2D
	var target_exists := false
	match damage.target_kind:
		TargetKind.NATURE:
			var prop: WorldVisuals.PropView = _active_chunk_prop_fn.call(root)
			target_exists = prop != null and prop.placement.kind == damage.target_id
			if target_exists:
				sprite = prop.sprite
		TargetKind.STRUCTURE:
			var structure := _build_system.get_root_structure_view(root)
			target_exists = structure != null and structure.structure_id == damage.target_id
			if target_exists:
				sprite = structure.sprite
		TargetKind.FLOOR:
			var floor_state := _build_system.get_cell_state(root)
			target_exists = int(floor_state["floor_id"]) == damage.target_id
		TargetKind.COPPER_DEPOSIT:
			var deposit := _build_system.get_deposit_view(root)
			target_exists = deposit != null and deposit.kind == damage.target_id
			if target_exists:
				sprite = deposit.sprite
	if not target_exists:
		# 只有对应根区块的画面已就绪，才能判定原目标已被替换或移除。
		_forget_damage(root)
		return
	if sprite != null:
		_apply_mining_wear(sprite, damage)
	if damage.get_health() < float(damage.max_health):
		_update_health_bar(root, damage)


func _update_health_bar(root: Vector2i, damage: DamageState) -> void:
	var health_bar: NaturalHealthBar = _health_bars.get(root)
	if health_bar == null:
		health_bar = NaturalHealthBar.new(damage.placement)
		health_bar.material = _mining_feedback_material
		health_bar.z_index = 1
		_objects_layer.add_child(health_bar)
		_health_bars[root] = health_bar
		_position_health_bar(health_bar)
	health_bar.set_health_fraction(damage.get_health() / float(damage.max_health))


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


func _forget_damage(root: Vector2i) -> void:
	_damage_states.erase(root)
	_remove_health_bar(root)


## 普通树、石、建筑和矿脉继续共享材质。仅为正在显示的受损目标创建副本。
## 原材质挂在精灵上，伤势仍随绝对根格保存，离屏重载时重新套用。
func _apply_mining_wear(sprite: Sprite2D, damage: DamageState) -> void:
	var wear := damage.get_wear()
	if wear == Vector4.ZERO:
		_clear_mining_wear(sprite)
		return
	var material := sprite.material as ShaderMaterial
	if material == null:
		return
	if not sprite.has_meta(&"intact_material"):
		sprite.set_meta(&"intact_material", material)
		material = material.duplicate() as ShaderMaterial
		sprite.material = material
		# 副本也要随昼夜、相机和 F4 切换更新。初次命中可能发生在本帧相机同步之后。
		_visuals.register_sprite_material(material, _projection.perspective_strength)
		material.set_shader_parameter("view_center", _projection.view_center)
		material.set_shader_parameter("view_height", _projection.view_height)
		material.set_shader_parameter("mining_anchors", NaturalHealthBar.hit_anchors(damage.placement.cells))
		var release := _clear_mining_wear.bind(sprite)
		if not sprite.tree_exiting.is_connected(release):
			sprite.tree_exiting.connect(release, Object.CONNECT_ONE_SHOT)
	if material.get_shader_parameter("mining_wear") != wear:
		material.set_shader_parameter("mining_wear", wear)


## 回满、铜矿一轮结束和区块退树共用清理入口。先注销独立材质，避免世界的
## 光照更新列表继续持有它。多次清理不会误删同贴图其他物件的共享材质。
func _clear_mining_wear(sprite: Sprite2D) -> void:
	if not sprite.has_meta(&"intact_material"):
		return
	_visuals.unregister_depth_material(sprite.material as ShaderMaterial)
	sprite.material = sprite.get_meta(&"intact_material") as ShaderMaterial
	sprite.remove_meta(&"intact_material")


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
