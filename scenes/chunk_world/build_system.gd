extends RefCounted
## 管理玩家建造的地板、石墙与电力/采矿设施（放置、拆除、持久化编码、地表矿脉显示），
## 并协同 PowerSystem 注册电网节点，对外提供 can_place_building(footprint, requires_floor)。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const WorldVisuals = preload("res://scenes/chunk_world/world_visuals.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const PowerSystem = preload("res://scenes/chunk_world/power_system.gd")
const LogisticsSystem = preload("res://scenes/chunk_world/logistics_system.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const ChunkSave = preload("res://scenes/chunk_world/chunk_save.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")
const PlayerController = preload("res://scenes/player/player_controller.gd")

const STONE_WALL_ITEM = preload("res://assets/items/stone_wall.tres")
const WOOD_FLOOR_ITEM = preload("res://assets/items/wood_floor.tres")
const STONE_FLOOR_ITEM = preload("res://assets/items/stone_floor.tres")
const EXTRACTOR_ITEM = preload("res://assets/items/basic_extractor.tres")
const GENERATOR_ITEM = preload("res://assets/items/generator.tres")
const TESLA_ITEM = preload("res://assets/items/tesla_coil.tres")
const TRANSPORTER_ITEM = preload("res://assets/items/item_transporter.tres")
const RELAY_ITEM = preload("res://assets/items/logistics_relay.tres")

const WOOD_FLOOR_TEX = preload("res://assets/world/build/floor_wood.png")
const STONE_FLOOR_TEX = preload("res://assets/world/build/floor_stone.png")
const STONE_WALL_TEX = preload("res://assets/world/build/stone_wall.png")
const COPPER_ORE_TEX = preload("res://assets/world/build/copper_ore.png")
const BLUE_CRYSTAL_TEX = preload("res://assets/world/build/blue_crystal.png")
const EXTRACTOR_TEX = preload("res://assets/world/build/basic_extractor.png")
const GENERATOR_TEX = preload("res://assets/world/build/generator.png")
const TESLA_TEX = preload("res://assets/world/build/tesla_coil.png")
const TRANSPORTER_TEX = preload("res://assets/world/build/item_transporter.png")
const RELAY_TEX = preload("res://assets/world/build/logistics_relay.png")

const PAYLOAD_VERSION: int = 1
const CELL_SIZE: float = float(Generator.CELL_SIZE)
const PLAYER_FOOT_GUARD_RADIUS: float = 5.5

enum FloorId { NONE = 0, WOOD = 1, STONE = 2 }
enum StructureId { NONE = 0, STONE_WALL = 1, EXTRACTOR = 2, GENERATOR = 3, TESLA_COIL = 4, TRANSPORTER = 5, RELAY = 6 }

class StructureView:
	var cell: Vector2i
	var structure_id: int
	var node: StaticBody2D
	var sprite: Sprite2D
	var shadow: Sprite2D
	var collider: CollisionShape2D


class DepositView:
	var cell: Vector2i
	var kind: int
	var sprite: Sprite2D


class ChunkBuildView:
	var floor_image: Image
	var floor_texture: ImageTexture
	var structures: Dictionary[Vector2i, StructureView] = {}
	var deposits: Dictionary[Vector2i, DepositView] = {}


var _objects_layer: Node2D
var _shadows_layer: Node2D
var _contacts_node: Node2D
var _player: PlayerController
var _inventory: Inventory
var _projection: WorldProjection
var _visuals: WorldVisuals
var _drop_system: DropSystem
var _power_system: PowerSystem
var _logistics_system: LogisticsSystem
var _save: ChunkSave
var _generator: Generator

var _local_ground_fn: Callable
var _cull_padding_fn: Callable
var _perspective_rate_fn: Callable
var _get_data_chunk_fn: Callable
var _cached_or_saved_chunk_fn: Callable
var _is_chunk_active_fn: Callable
var _remove_active_prop_fn: Callable

var _chunks: Dictionary[Vector2i, ChunkBuildView] = {}
var _sprite_materials: Dictionary[int, ShaderMaterial] = {}
var _shadow_materials: Dictionary[int, ShaderMaterial] = {}
var _deposit_materials: Dictionary[int, ShaderMaterial] = {}


func configure(
	objects_layer: Node2D,
	shadows_layer: Node2D,
	contacts_node: Node2D,
	player: PlayerController,
	inventory: Inventory,
	projection: WorldProjection,
	visuals: WorldVisuals,
	drop_system: DropSystem,
	power_system: PowerSystem,
	logistics_system: LogisticsSystem,
	save: ChunkSave,
	callbacks: Dictionary
) -> void:
	_objects_layer = objects_layer
	_shadows_layer = shadows_layer
	_contacts_node = contacts_node
	_player = player
	_inventory = inventory
	_projection = projection
	_visuals = visuals
	_drop_system = drop_system
	_power_system = power_system
	_logistics_system = logistics_system
	_save = save

	_local_ground_fn = callbacks["local_ground"]
	_cull_padding_fn = callbacks["cull_padding"]
	_perspective_rate_fn = callbacks["perspective_rate"]
	_get_data_chunk_fn = callbacks["get_data_chunk"]
	_cached_or_saved_chunk_fn = callbacks["cached_or_saved_chunk"]
	_is_chunk_active_fn = callbacks["is_chunk_active"]
	_remove_active_prop_fn = callbacks["remove_active_prop"]


func set_generator(generator: Generator) -> void:
	_generator = generator


static func encode_payload(floor_id: int, structure_id: int) -> PackedByteArray:
	if floor_id == FloorId.NONE and structure_id == StructureId.NONE:
		return PackedByteArray()
	return PackedByteArray([PAYLOAD_VERSION, floor_id, structure_id, 0])


static func decode_payload(payload: PackedByteArray) -> Vector2i:
	if payload.size() >= 3 and payload[0] == PAYLOAD_VERSION:
		return Vector2i(payload[1], payload[2])
	return Vector2i.ZERO


static func floor_id_for_item(item: ItemDefinition) -> int:
	if item == null:
		return FloorId.NONE
	if item.item_id == WOOD_FLOOR_ITEM.item_id:
		return FloorId.WOOD
	if item.item_id == STONE_FLOOR_ITEM.item_id:
		return FloorId.STONE
	return FloorId.NONE


static func item_for_floor_id(floor_id: int) -> ItemDefinition:
	match floor_id:
		FloorId.WOOD:
			return WOOD_FLOOR_ITEM as ItemDefinition
		FloorId.STONE:
			return STONE_FLOOR_ITEM as ItemDefinition
		_:
			return null


static func structure_id_for_item(item: ItemDefinition) -> int:
	if item == null:
		return StructureId.NONE
	if item.item_id == STONE_WALL_ITEM.item_id:
		return StructureId.STONE_WALL
	if item.item_id == EXTRACTOR_ITEM.item_id:
		return StructureId.EXTRACTOR
	if item.item_id == GENERATOR_ITEM.item_id:
		return StructureId.GENERATOR
	if item.item_id == TESLA_ITEM.item_id:
		return StructureId.TESLA_COIL
	if item.item_id == TRANSPORTER_ITEM.item_id:
		return StructureId.TRANSPORTER
	if item.item_id == RELAY_ITEM.item_id:
		return StructureId.RELAY
	return StructureId.NONE


static func item_for_structure_id(structure_id: int) -> ItemDefinition:
	match structure_id:
		StructureId.STONE_WALL:
			return STONE_WALL_ITEM as ItemDefinition
		StructureId.EXTRACTOR:
			return EXTRACTOR_ITEM as ItemDefinition
		StructureId.GENERATOR:
			return GENERATOR_ITEM as ItemDefinition
		StructureId.TESLA_COIL:
			return TESLA_ITEM as ItemDefinition
		StructureId.TRANSPORTER:
			return TRANSPORTER_ITEM as ItemDefinition
		StructureId.RELAY:
			return RELAY_ITEM as ItemDefinition
		_:
			return null


## 为地表 ColorRect 创建并绑定 16×16 floor_mask 贴图及木/石地板纹理。
func bind_chunk_ground(coordinate: Vector2i, data: Generator.Chunk, terrain_material: ShaderMaterial) -> void:
	var build_view := ChunkBuildView.new()
	var floor_image := Image.create_empty(Generator.SIDE, Generator.SIDE, false, Image.FORMAT_R8)
	for index: int in data.cell_payloads:
		if index < 0 or index >= Generator.SIDE * Generator.SIDE:
			continue
		var decoded := decode_payload(data.cell_payloads[index])
		if decoded.x > 0:
			@warning_ignore("integer_division")
			var lx := index % Generator.SIDE
			@warning_ignore("integer_division")
			var ly := index / Generator.SIDE
			floor_image.set_pixel(lx, ly, Color(float(decoded.x) / 255.0, 0.0, 0.0))
	build_view.floor_image = floor_image
	build_view.floor_texture = ImageTexture.create_from_image(floor_image)
	_chunks[coordinate] = build_view

	terrain_material.set_shader_parameter("wood_floor_texture", WOOD_FLOOR_TEX)
	terrain_material.set_shader_parameter("stone_floor_texture", STONE_FLOOR_TEX)
	terrain_material.set_shader_parameter("floor_mask", build_view.floor_texture)


func activate_chunk_structures(coordinate: Vector2i, data: Generator.Chunk) -> void:
	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if build_view == null:
		return
	if _generator != null:
		for y in range(Generator.SIDE):
			for x in range(Generator.SIDE):
				var cell := data.origin + Vector2i(x, y)
				var deposit_kind := _generator.deposit_at(cell)
				if deposit_kind != Generator.DepositKind.NONE and not _is_blocked_by_base_or_solid_nature(cell, data):
					_spawn_deposit_view(build_view, cell, deposit_kind)
	for index: int in data.cell_payloads:
		if index < 0 or index >= Generator.SIDE * Generator.SIDE:
			continue
		var decoded := decode_payload(data.cell_payloads[index])
		if decoded.y != StructureId.NONE:
			@warning_ignore("integer_division")
			var local := Vector2i(index % Generator.SIDE, index / Generator.SIDE)
			var cell := data.origin + local
			_spawn_structure_view(build_view, cell, decoded.y)
			_power_system.register_node(cell, decoded.y)
			if _logistics_system != null:
				_logistics_system.register_node(cell, decoded.y)


func deactivate_chunk(coordinate: Vector2i) -> void:
	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if build_view == null:
		return
	_chunks.erase(coordinate)
	for cell: Vector2i in build_view.structures:
		_power_system.unregister_node(cell)
		_free_structure_view(build_view.structures[cell])
	for deposit: DepositView in build_view.deposits.values():
		_free_deposit_view(deposit)


## 树木或岩石被砍挖移除后，若地下恰好藏有野外铜矿脉或蓝水晶，立即恢复显示。
func on_nature_removed(footprint: Rect2i) -> void:
	if _generator == null:
		return
	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			var cell := Vector2i(x, y)
			var coordinate := Generator.cell_to_chunk(cell)
			var build_view: ChunkBuildView = _chunks.get(coordinate)
			if build_view == null or build_view.deposits.has(cell):
				continue
			var deposit_kind := _generator.deposit_at(cell)
			if deposit_kind != Generator.DepositKind.NONE:
				_spawn_deposit_view(build_view, cell, deposit_kind)


func get_structure_view(cell: Vector2i) -> StructureView:
	var build_view: ChunkBuildView = _chunks.get(Generator.cell_to_chunk(cell))
	return build_view.structures.get(cell) as StructureView if build_view != null else null


func get_deposit_view(cell: Vector2i) -> DepositView:
	var build_view: ChunkBuildView = _chunks.get(Generator.cell_to_chunk(cell))
	return build_view.deposits.get(cell) as DepositView if build_view != null else null


func get_chunk_structures(coordinate: Vector2i) -> Array[StructureView]:
	var result: Array[StructureView] = []
	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if build_view != null:
		for view: StructureView in build_view.structures.values():
			result.append(view)
	return result


func get_cell_state(cell: Vector2i) -> Dictionary:
	var coordinate := Generator.cell_to_chunk(cell)
	var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(coordinate)
	if data == null:
		return {"floor_id": FloorId.NONE, "structure_id": StructureId.NONE}
	var index := _local_index(cell - data.origin)
	var payload: PackedByteArray = data.cell_payloads.get(index, PackedByteArray())
	var decoded := decode_payload(payload)
	return {"floor_id": decoded.x, "structure_id": decoded.y}


func get_deposit_kind(cell: Vector2i) -> int:
	if _generator == null:
		return Generator.DepositKind.NONE
	var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(Generator.cell_to_chunk(cell))
	if data != null and _is_blocked_by_base_or_solid_nature(cell, data):
		return Generator.DepositKind.NONE
	return _generator.deposit_at(cell)


func is_cell_blocked(cell: Vector2i) -> bool:
	var coordinate := Generator.cell_to_chunk(cell)
	var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(coordinate)
	if data != null and _is_blocked_by_base_or_solid_nature(cell, data):
		return true
	var state := get_cell_state(cell)
	return state["structure_id"] != StructureId.NONE


## 供工厂、仓库等建筑共用的占地校验：禁止压到基地、未清除实体、已有结构与资源矿点；
## requires_floor 为 true 时要求占地内每一格都已铺设地板（石墙/管道/矿脉开采器为 false）。
func can_place_building(footprint: Rect2i, requires_floor: bool) -> bool:
	if not footprint.has_area():
		return false
	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			var cell := Vector2i(x, y)
			var coordinate := Generator.cell_to_chunk(cell)
			var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(coordinate)
			if data == null:
				return false
			if _is_blocked_by_base_or_solid_nature(cell, data):
				return false
			if get_deposit_kind(cell) != Generator.DepositKind.NONE:
				return false
			var state := get_cell_state(cell)
			if state["structure_id"] != StructureId.NONE:
				return false
			if requires_floor and state["floor_id"] == FloorId.NONE:
				return false
	return true


func can_place_item_at(cell: Vector2i, item: ItemDefinition) -> bool:
	if item == null or item.place_category == ItemDefinition.PlaceCategory.NONE:
		return false
	var coordinate := Generator.cell_to_chunk(cell)
	if not _is_chunk_active_fn.call(coordinate):
		return false
	var data: Generator.Chunk = _get_data_chunk_fn.call(coordinate)
	if data == null or _is_blocked_by_base_or_solid_nature(cell, data):
		return false
	var state := get_cell_state(cell)
	var deposit_kind := get_deposit_kind(cell)
	match item.place_category:
		ItemDefinition.PlaceCategory.FLOOR:
			var new_floor_id := floor_id_for_item(item)
			if new_floor_id == FloorId.NONE:
				return false
			if state["structure_id"] != StructureId.NONE or deposit_kind != Generator.DepositKind.NONE:
				return false
			return state["floor_id"] != new_floor_id
		ItemDefinition.PlaceCategory.STRUCTURE:
			var structure_id := structure_id_for_item(item)
			if structure_id == StructureId.NONE or state["structure_id"] != StructureId.NONE:
				return false
			if _player_overlaps_cell(cell):
				return false
			match structure_id:
				StructureId.EXTRACTOR:
					return deposit_kind == Generator.DepositKind.COPPER_ORE
				StructureId.GENERATOR:
					return deposit_kind == Generator.DepositKind.BLUE_CRYSTAL
				_:
					return deposit_kind == Generator.DepositKind.NONE
		ItemDefinition.PlaceCategory.BUILDING:
			return can_place_building(Rect2i(cell, Vector2i.ONE), item.requires_floor) and not _player_overlaps_cell(cell)
		_:
			return false


## 放置地板、石墙或电力/采矿设施：自动清除格内草丛、扣减物品、原子写盘；替换旧地板时自动返还。
func try_place_item(cell: Vector2i, item: ItemDefinition) -> bool:
	if not can_place_item_at(cell, item):
		return false
	if _inventory.count_item(item.item_id) < 1:
		return false

	var coordinate := Generator.cell_to_chunk(cell)
	var data: Generator.Chunk = _get_data_chunk_fn.call(coordinate)
	var local := cell - data.origin
	var index := _local_index(local)
	var state := get_cell_state(cell)
	var old_floor_id: int = state["floor_id"]
	var old_structure_id: int = state["structure_id"]

	var new_floor_id := old_floor_id
	var new_structure_id := old_structure_id
	if item.place_category == ItemDefinition.PlaceCategory.FLOOR:
		new_floor_id = floor_id_for_item(item)
	elif item.place_category == ItemDefinition.PlaceCategory.STRUCTURE:
		new_structure_id = structure_id_for_item(item)
	else:
		return false

	var cleared_grass := false
	var occupant := data.natural_at(local)
	if occupant != null and occupant.kind == Layout.Kind.GRASS and not data.removed_nature.has(index):
		data.removed_nature[index] = true
		cleared_grass = true

	var updated_payloads: Dictionary[int, PackedByteArray] = data.cell_payloads.duplicate()
	var payload := encode_payload(new_floor_id, new_structure_id)
	if payload.is_empty():
		updated_payloads.erase(index)
	else:
		updated_payloads[index] = payload

	if _save.write_chunk(coordinate, data, updated_payloads) != OK:
		if cleared_grass:
			data.removed_nature.erase(index)
		push_error(_save.last_error)
		return false

	data.cell_payloads = updated_payloads
	if not _inventory.try_consume(item.item_id, 1):
		return false

	if cleared_grass:
		_remove_active_prop_fn.call(coordinate, cell)

	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if item.place_category == ItemDefinition.PlaceCategory.FLOOR:
		if build_view != null:
			_set_floor_pixel(build_view, local, new_floor_id)
		if old_floor_id != FloorId.NONE and old_floor_id != new_floor_id:
			var old_item := item_for_floor_id(old_floor_id)
			if old_item != null:
				var accepted := _inventory.try_insert(old_item, 1)
				if accepted < 1:
					_drop_system.spawn_drop(cell, old_item, 1)
	elif item.place_category == ItemDefinition.PlaceCategory.STRUCTURE:
		if build_view != null:
			_spawn_structure_view(build_view, cell, new_structure_id)
			_contacts_node.queue_redraw()
		_power_system.register_node(cell, new_structure_id)
		if _logistics_system != null:
			_logistics_system.register_node(cell, new_structure_id)
	return true


## 拆除指定格上的玩家建筑结构，保留底下地板或矿脉；写盘失败时自动回滚。
func remove_structure(cell: Vector2i) -> bool:
	var coordinate := Generator.cell_to_chunk(cell)
	var data: Generator.Chunk = _get_data_chunk_fn.call(coordinate)
	if data == null:
		return false
	var state := get_cell_state(cell)
	if state["structure_id"] == StructureId.NONE:
		return false
	var index := _local_index(cell - data.origin)
	var updated_payloads: Dictionary[int, PackedByteArray] = data.cell_payloads.duplicate()
	var payload := encode_payload(state["floor_id"], StructureId.NONE)
	if payload.is_empty():
		updated_payloads.erase(index)
	else:
		updated_payloads[index] = payload
	if _save.write_chunk(coordinate, data, updated_payloads) != OK:
		push_error(_save.last_error)
		return false
	data.cell_payloads = updated_payloads

	_power_system.unregister_node(cell)
	if _logistics_system != null:
		_logistics_system.unregister_node(cell)
	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if build_view != null:
		var view: StructureView = build_view.structures.get(cell)
		if view != null:
			build_view.structures.erase(cell)
			_free_structure_view(view)
			_contacts_node.queue_redraw()
	return true


## 拆除指定格上的地板（仅当该格没有上层结构时允许）。
func remove_floor(cell: Vector2i) -> bool:
	var coordinate := Generator.cell_to_chunk(cell)
	var data: Generator.Chunk = _get_data_chunk_fn.call(coordinate)
	if data == null:
		return false
	var state := get_cell_state(cell)
	if state["floor_id"] == FloorId.NONE or state["structure_id"] != StructureId.NONE:
		return false
	var local := cell - data.origin
	var index := _local_index(local)
	var updated_payloads: Dictionary[int, PackedByteArray] = data.cell_payloads.duplicate()
	updated_payloads.erase(index)
	if _save.write_chunk(coordinate, data, updated_payloads) != OK:
		push_error(_save.last_error)
		return false
	data.cell_payloads = updated_payloads

	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if build_view != null:
		_set_floor_pixel(build_view, local, FloorId.NONE)
	return true


func reposition_all() -> void:
	for build_view: ChunkBuildView in _chunks.values():
		for deposit: DepositView in build_view.deposits.values():
			_project_deposit(deposit)
			_set_deposit_bounds(deposit)
		for view: StructureView in build_view.structures.values():
			_project_structure(view)
			_set_structure_bounds(view)


func refresh_bounds() -> void:
	for build_view: ChunkBuildView in _chunks.values():
		for deposit: DepositView in build_view.deposits.values():
			_set_deposit_bounds(deposit)
		for view: StructureView in build_view.structures.values():
			_set_structure_bounds(view)


func draw_structure_contacts(contacts_node: Node2D) -> void:
	var props: Array[WorldVisuals.PropView] = []
	for build_view: ChunkBuildView in _chunks.values():
		for view: StructureView in build_view.structures.values():
			var proxy := WorldVisuals.PropView.new()
			proxy.placement = Layout.Placement.new(Layout.Kind.SMALL_ROCK, Rect2i(view.cell, Vector2i.ONE), 0)
			proxy.node = view.node
			proxy.collider = view.collider
			props.append(proxy)
	if not props.is_empty():
		_visuals.draw_contacts(contacts_node, props, _projection)


func draw_debug_overlay(grid_overlay: Node2D, area: Rect2i) -> void:
	for coordinate: Vector2i in _chunks:
		var build_view := _chunks[coordinate]
		var origin := coordinate * Generator.SIDE
		if area.intersects(Rect2i(origin, Vector2i.ONE * Generator.SIDE)):
			for y in range(Generator.SIDE):
				for x in range(Generator.SIDE):
					var cell := origin + Vector2i(x, y)
					if not area.has_point(cell):
						continue
					if build_view.floor_image.get_pixel(x, y).r8 > 0 and not build_view.structures.has(cell):
						var floor_rect := _projection.rect_to_view(Rect2(
							_local_ground_fn.call(cell), Vector2.ONE * CELL_SIZE))
						grid_overlay.draw_rect(floor_rect.grow(-2.0), Color(0.55, 0.78, 0.96, 0.55), false, 1.0)
		for deposit: DepositView in build_view.deposits.values():
			if not area.has_point(deposit.cell):
				continue
			var d_rect := _projection.rect_to_view(Rect2(
				_local_ground_fn.call(deposit.cell), Vector2.ONE * CELL_SIZE))
			var d_color := Color(0.92, 0.56, 0.28, 0.85) if deposit.kind == Generator.DepositKind.COPPER_ORE else Color(0.28, 0.84, 0.98, 0.9)
			grid_overlay.draw_rect(d_rect.grow(-2.0), d_color, false, 1.5)
		for view: StructureView in build_view.structures.values():
			if not area.has_point(view.cell):
				continue
			var s_rect := _projection.rect_to_view(Rect2(
				_local_ground_fn.call(view.cell), Vector2.ONE * CELL_SIZE))
			var s_color := Color(0.95, 0.72, 0.35, 0.85)
			if view.structure_id == StructureId.TRANSPORTER:
				s_color = Color(0.88, 0.56, 0.96, 0.90)
			elif view.structure_id == StructureId.RELAY:
				s_color = Color(1.0, 0.84, 0.32, 0.95)
			grid_overlay.draw_rect(s_rect.grow(-1.0), s_color, false, 2.0)


func _is_blocked_by_base_or_solid_nature(cell: Vector2i, data: Generator.Chunk) -> bool:
	if Generator.BASE_FOOTPRINT.has_point(cell) or cell in Generator.BASE_PILLAR_CELLS:
		return true
	var occupant := data.natural_at(cell - data.origin)
	if occupant == null or Generator.SPAWN_CLEAR.intersects(occupant.cells):
		return false
	if not occupant.is_solid():
		return false
	var root := occupant.cells.position
	var owner := data
	if not Rect2i(data.origin, Vector2i.ONE * Generator.SIDE).has_point(root):
		owner = _cached_or_saved_chunk_fn.call(Generator.cell_to_chunk(root))
	if owner != null and owner.removed_nature.has(_local_index(root - owner.origin)):
		return false
	return true


func _player_overlaps_cell(cell: Vector2i) -> bool:
	var feet_ground := _projection.view_to_ground(_player.position)
	var cell_start: Vector2 = _local_ground_fn.call(cell)
	var cell_rect := Rect2(cell_start, Vector2.ONE * CELL_SIZE)
	var closest := feet_ground.clamp(cell_rect.position, cell_rect.end)
	return feet_ground.distance_squared_to(closest) < PLAYER_FOOT_GUARD_RADIUS * PLAYER_FOOT_GUARD_RADIUS


func _set_floor_pixel(build_view: ChunkBuildView, local: Vector2i, floor_id: int) -> void:
	build_view.floor_image.set_pixel(local.x, local.y, Color(float(floor_id) / 255.0, 0.0, 0.0))
	build_view.floor_texture.update(build_view.floor_image)


func _structure_spec(structure_id: int) -> Dictionary:
	match structure_id:
		StructureId.EXTRACTOR:
			return {"texture": EXTRACTOR_TEX, "offset_y": -33.0, "height": 44.0}
		StructureId.GENERATOR:
			return {"texture": GENERATOR_TEX, "offset_y": -35.0, "height": 46.0}
		StructureId.TESLA_COIL:
			# 32x100 贴图约两倍角色身高（角色站立 ~50 px），底边对齐 1x1 格南缘 (+11 px)
			return {"texture": TESLA_TEX, "offset_y": -89.0, "height": 100.0}
		StructureId.TRANSPORTER:
			return {"texture": TRANSPORTER_TEX, "offset_y": -25.0, "height": 36.0}
		StructureId.RELAY:
			return {"texture": RELAY_TEX, "offset_y": -33.0, "height": 44.0}
		_:
			return {"texture": STONE_WALL_TEX, "offset_y": -39.0, "height": 50.0}


func _get_structure_sprite_material(structure_id: int) -> ShaderMaterial:
	if _sprite_materials.has(structure_id):
		return _sprite_materials[structure_id] as ShaderMaterial
	var spec := _structure_spec(structure_id)
	var offset_y: float = spec["offset_y"]
	var height: float = spec["height"]
	var mat := ShaderMaterial.new()
	mat.shader = WorldVisuals.SPRITE_SHADER
	mat.set_shader_parameter("sprite_rect", Vector4(-16.0, offset_y, 32.0, height))
	mat.set_shader_parameter("form_shading", 0.0)
	_visuals.register_depth_material(mat, _perspective_rate_fn.call())
	_sprite_materials[structure_id] = mat
	return mat


func _get_structure_shadow_material(structure_id: int) -> ShaderMaterial:
	if _shadow_materials.has(structure_id):
		return _shadow_materials[structure_id] as ShaderMaterial
	var spec := _structure_spec(structure_id)
	var mat := _visuals.make_shadow_material(spec["height"], _perspective_rate_fn.call())
	mat.set_shader_parameter("clip_tree_shadow", true)
	_shadow_materials[structure_id] = mat
	return mat


func _get_deposit_material(deposit_kind: int) -> ShaderMaterial:
	if _deposit_materials.has(deposit_kind):
		return _deposit_materials[deposit_kind] as ShaderMaterial
	var tex: Texture2D = COPPER_ORE_TEX if deposit_kind == Generator.DepositKind.COPPER_ORE else BLUE_CRYSTAL_TEX
	var offset_y := -15.0 if deposit_kind == Generator.DepositKind.COPPER_ORE else -25.0
	var mat := ShaderMaterial.new()
	mat.shader = WorldVisuals.SPRITE_SHADER
	mat.set_shader_parameter("sprite_rect", Vector4(-16.0, offset_y, 32.0, float(tex.get_height())))
	mat.set_shader_parameter("form_shading", 0.0)
	_visuals.register_depth_material(mat, _perspective_rate_fn.call())
	_deposit_materials[deposit_kind] = mat
	return mat


func _spawn_deposit_view(build_view: ChunkBuildView, cell: Vector2i, deposit_kind: int) -> void:
	if build_view.deposits.has(cell):
		return
	var deposit := DepositView.new()
	deposit.cell = cell
	deposit.kind = deposit_kind
	var sprite := Sprite2D.new()
	sprite.texture = COPPER_ORE_TEX if deposit_kind == Generator.DepositKind.COPPER_ORE else BLUE_CRYSTAL_TEX
	sprite.centered = false
	sprite.offset = Vector2(-16.0, -15.0 if deposit_kind == Generator.DepositKind.COPPER_ORE else -25.0)
	sprite.material = _get_deposit_material(deposit_kind)
	# 铜矿脉贴片保持略低于角色和机器的同格排序，蓝水晶正常参与立绘 Y 排序。
	if deposit_kind == Generator.DepositKind.COPPER_ORE:
		sprite.z_index = -1
	_objects_layer.add_child(sprite)
	deposit.sprite = sprite
	build_view.deposits[cell] = deposit
	_project_deposit(deposit)
	_set_deposit_bounds(deposit)


func _project_deposit(deposit: DepositView) -> void:
	var grounding: Vector2 = _local_ground_fn.call(deposit.cell)
	deposit.sprite.position = _projection.ground_to_view(grounding + Vector2.ONE * CELL_SIZE * 0.5)
	deposit.sprite.reset_physics_interpolation()


func _set_deposit_bounds(deposit: DepositView) -> void:
	WorldProjection.set_visual_bounds(deposit.sprite, deposit.sprite.get_rect(), _cull_padding_fn.call())


func _free_deposit_view(deposit: DepositView) -> void:
	_objects_layer.remove_child(deposit.sprite)
	deposit.sprite.queue_free()


func _spawn_structure_view(build_view: ChunkBuildView, cell: Vector2i, structure_id: int) -> void:
	if build_view.structures.has(cell):
		return
	var spec := _structure_spec(structure_id)
	var tex: Texture2D = spec["texture"]
	var view := StructureView.new()
	view.cell = cell
	view.structure_id = structure_id

	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = Vector2(-16.0, spec["offset_y"])
	sprite.material = _get_structure_sprite_material(structure_id)
	body.add_child(sprite)

	var collider := CollisionShape2D.new()
	collider.shape = RectangleShape2D.new()
	body.add_child(collider)
	_objects_layer.add_child(body)

	var shadow := Sprite2D.new()
	shadow.texture = tex
	shadow.centered = false
	shadow.offset = Vector2(-16.0, -spec["height"])
	_shadows_layer.add_child(shadow)

	view.node = body
	view.sprite = sprite
	view.collider = collider
	view.shadow = shadow
	build_view.structures[cell] = view
	_project_structure(view)
	_set_structure_bounds(view)


func _project_structure(view: StructureView) -> void:
	var grounding: Vector2 = _local_ground_fn.call(view.cell)
	var extent := Vector2.ONE * CELL_SIZE
	view.node.position = _projection.ground_to_view(grounding + extent * 0.5)
	view.node.reset_physics_interpolation()
	(view.collider.shape as RectangleShape2D).size = _projection.ground_to_view(extent)

	var shadow_root := view.node.position + Vector2(0.0, CELL_SIZE * 0.5 * _projection.y_scale)
	if _visuals.depth_enabled:
		view.shadow.material = _get_structure_shadow_material(view.structure_id)
		view.shadow.self_modulate = Color.WHITE
		view.shadow.transform = _visuals.shadow_transform(shadow_root, _projection.y_scale)
	else:
		view.shadow.material = null
		view.shadow.self_modulate = Color(0.13, 0.20, 0.33, 0.30)
		view.shadow.transform = Transform2D(Vector2(0.90, 0.0), Vector2(-0.58, -0.30), shadow_root)
	view.shadow.reset_physics_interpolation()


func _set_structure_bounds(view: StructureView) -> void:
	var cull_padding: Vector2 = _cull_padding_fn.call()
	WorldProjection.set_visual_bounds(view.sprite, view.sprite.get_rect(), cull_padding)
	WorldProjection.set_visual_bounds(view.shadow, view.shadow.get_rect(), cull_padding)


func _free_structure_view(view: StructureView) -> void:
	_objects_layer.remove_child(view.node)
	view.node.queue_free()
	_shadows_layer.remove_child(view.shadow)
	view.shadow.queue_free()


func _local_index(local: Vector2i) -> int:
	return local.y * Generator.SIDE + local.x
