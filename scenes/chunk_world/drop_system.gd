extends RefCounted
## 负责把 WorldDrops 的独立掉落物实体渲染为带透视和弹跳动画的地面精灵。
## 掉落数据长期驻留在 WorldDrops 内存，近场区块卸载只回收对应精灵节点。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const WorldVisuals = preload("res://scenes/chunk_world/world_visuals.gd")
const WorldDropsClass = preload("res://scenes/items/world_drops.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")

const DROP_VISUAL_SCALE: float = 0.75

var drops := WorldDropsClass.new()
var _views: Dictionary[int, Sprite2D] = {}
var _objects_layer: Node2D
var _visuals: WorldVisuals
var _projection: WorldProjection
var _pick_production_landing: Callable
var _is_cell_active: Callable
var _local_origin_pixels: Callable
var _perspective_rate_fn: Callable
var _cull_padding_fn: Callable


func configure(
	objects_layer: Node2D,
	pick_production_landing: Callable,
	visuals: WorldVisuals,
	projection: WorldProjection,
	is_cell_active: Callable,
	local_origin_pixels: Callable,
	perspective_rate_fn: Callable,
	cull_padding_fn: Callable
) -> void:
	_objects_layer = objects_layer
	_pick_production_landing = pick_production_landing
	_visuals = visuals
	_projection = projection
	_is_cell_active = is_cell_active
	_local_origin_pixels = local_origin_pixels
	_perspective_rate_fn = perspective_rate_fn
	_cull_padding_fn = cull_padding_fn
	drops.entity_spawned.connect(_on_entity_spawned)
	drops.entity_updated.connect(_on_entity_updated)
	drops.entity_removed.connect(_on_entity_removed)


func spawn_drop(cell: Vector2i, item: ItemDefinition, amount: int = 1) -> void:
	drops.spawn_drop(cell, item, amount)


## 自动生产保留原有的无物流落点。存在相邻节点时以落点格建桶，
## 从生产建筑最靠近落点的一格弹出，玩家拾取和节点吸取仍共用 WorldDrops。
func spawn_production_drop(footprint: Rect2i, fallback_cell: Vector2i, item: ItemDefinition, amount: int) -> void:
	var landing: Vector2i = _pick_production_landing.call(footprint)
	if landing == footprint.position:
		spawn_drop(fallback_cell, item, amount)
		return
	var origin := landing.clamp(footprint.position, footprint.end - Vector2i.ONE)
	drops.spawn_drop(landing, item, amount, WorldDropsClass.DEFAULT_SPLIT_PIECES, origin - landing)


func spawn_directed_drop(cell: Vector2i, item: ItemDefinition, direction: Vector2, ignore_logistics: bool = true) -> void:
	drops.spawn_directed_drop(cell, item, direction, ignore_logistics)


func spawn_player_drop(origin_ground: Vector2, item: ItemDefinition, direction: Vector2, pickup_delay: float = 1.0) -> void:
	drops.spawn_player_drop(origin_ground, item, direction, pickup_delay)


func begin_base_absorb_in_rect(
	area: Rect2i,
	min_age: float,
	ejected_min_age: float,
	target_ground: Vector2,
	inventory: Inventory
) -> int:
	return drops.begin_base_absorb_in_rect(area, min_age, ejected_min_age, target_ground, inventory)


## 转交物流收取请求。半径使用地面像素，传入 0 时使用原有矩形范围。
func take_one_in_rect(
	area: Rect2i,
	min_age: float,
	player_ground_pos: Vector2 = Vector2(INF, INF),
	player_priority_radius: float = 0.0,
	player_inventory: Inventory = null,
	pickup_radius_px: float = 0.0
) -> ItemDefinition:
	return drops.take_one_in_rect(area, min_age, player_ground_pos, player_priority_radius, player_inventory, pickup_radius_px)


func advance(delta: float) -> void:
	drops.advance(delta, _is_cell_active)
	for entity_id: int in _views:
		var entity := drops.get_entity(entity_id)
		if entity != null:
			_position_sprite(entity, _views[entity_id])


func collect_near(player_view_pos: Vector2, inventory: Inventory) -> int:
	var local_origin: Vector2 = _local_origin_pixels.call()
	var player_ground := local_origin + _projection.view_to_ground(player_view_pos)
	return drops.collect_near(player_ground, inventory)


func total_amount_near(center_cell: Vector2i, radius_cells: int = 1) -> int:
	return drops.total_amount_near(center_cell, radius_cells)


## 清除指定逻辑地面坐标半径内的地面掉落物（供暗影敌人经过时吞噬掉落物）。
func clear_drops_near_ground(world_ground: Vector2, radius_px: float) -> int:
	return drops.clear_drops_near_ground(world_ground, radius_px)


## 查找鼠标地面逻辑坐标附近（默认 18 px 内）最近的地面掉落实体，供 0.5s 悬停提示使用。
func find_drop_near_ground(world_ground: Vector2, radius_px: float = 18.0) -> Dictionary:
	var max_dist_sq := radius_px * radius_px
	var best_dist_sq := max_dist_sq + 0.001
	var best_entity: WorldDropsClass.DropEntity = null
	for entity_id: int in _views:
		var entity := drops.get_entity(entity_id)
		if entity == null or entity.absorbing_to_base or entity.item == null:
			continue
		var pos := drops.get_entity_ground_pos(entity)
		var d_sq := pos.distance_squared_to(world_ground)
		if d_sq <= max_dist_sq and d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_entity = entity
	if best_entity == null:
		return {}
	return {
		"id": best_entity.id,
		"name": best_entity.item.display_name,
		"amount": best_entity.amount,
	}


func on_chunk_activated(chunk_coord: Vector2i, chunk_side: int) -> void:
	for entity in drops.get_entities_in_chunk(chunk_coord, chunk_side):
		_create_sprite(entity)


func on_chunk_deactivated(chunk_coord: Vector2i, chunk_side: int) -> void:
	var origin := chunk_coord * chunk_side
	var area := Rect2i(origin, Vector2i.ONE * chunk_side)
	for entity_id: int in _views.keys():
		var entity := drops.get_entity(entity_id)
		if entity == null or area.has_point(entity.cell):
			_remove_sprite(entity_id)


func reposition_all() -> void:
	for entity_id: int in _views:
		var entity := drops.get_entity(entity_id)
		if entity != null:
			_position_sprite(entity, _views[entity_id])
			refresh_entity_bounds(_views[entity_id])


func refresh_bounds() -> void:
	for sprite: Sprite2D in _views.values():
		refresh_entity_bounds(sprite)


func refresh_entity_bounds(sprite: Sprite2D) -> void:
	var cull_padding: Vector2 = _cull_padding_fn.call()
	WorldProjection.set_visual_bounds(sprite, sprite.get_rect(), cull_padding)


func _on_entity_spawned(entity: WorldDropsClass.DropEntity) -> void:
	if _is_cell_active.call(entity.cell):
		_create_sprite(entity)


func _on_entity_updated(entity: WorldDropsClass.DropEntity) -> void:
	var sprite: Sprite2D = _views.get(entity.id)
	if sprite != null:
		_position_sprite(entity, sprite)


func _on_entity_removed(entity_id: int) -> void:
	_remove_sprite(entity_id)


func _create_sprite(entity: WorldDropsClass.DropEntity) -> void:
	if _views.has(entity.id):
		return
	var texture := entity.item.get_drop_texture()
	if texture == null:
		return
	var sprite: Sprite2D = _visuals.upright_sprite(texture, float(_perspective_rate_fn.call()))
	# 掉落图标的位置每帧随弹跳/漂浮更新，关闭物理插值防止双重补帧。
	sprite.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_objects_layer.add_child(sprite)
	_views[entity.id] = sprite
	_position_sprite(entity, sprite)
	refresh_entity_bounds(sprite)


func _position_sprite(entity: WorldDropsClass.DropEntity, sprite: Sprite2D) -> void:
	var local_origin: Vector2 = _local_origin_pixels.call()
	var local_ground := drops.get_entity_ground_pos(entity) - local_origin
	var height := drops.get_entity_height(entity)
	sprite.position = _projection.ground_to_view(local_ground) + Vector2.UP * height
	if entity.absorbing_to_base:
		var t := clampf(entity.absorb_elapsed / WorldDropsClass.BASE_ABSORB_DURATION, 0.0, 1.0)
		var shrink := lerpf(1.0, 0.25, t * t)
		sprite.scale = Vector2.ONE * (DROP_VISUAL_SCALE * shrink)
		sprite.modulate = Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.68, 1.0, t))
	else:
		var pulse_scale := 1.0 + 0.18 * entity.merge_pulse
		sprite.scale = Vector2.ONE * (DROP_VISUAL_SCALE * pulse_scale)
		sprite.modulate = Color.WHITE


func _remove_sprite(entity_id: int) -> void:
	var sprite: Sprite2D = _views.get(entity_id)
	if sprite == null:
		return
	_views.erase(entity_id)
	_objects_layer.remove_child(sprite)
	sprite.queue_free()
