extends RefCounted
## 管理玩家建造的地板、石墙与电力/采矿设施（放置、拆除、持久化编码、地表矿脉显示），
## 并协同 PowerSystem 注册电网节点，对外提供 can_place_building(footprint, requires_floor)。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const WorldVisuals = preload("res://scenes/chunk_world/world_visuals.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const PowerSystem = preload("res://scenes/chunk_world/power_system.gd")
const LogisticsSystem = preload("res://scenes/chunk_world/logistics_system.gd")
const TerritorySystem = preload("res://scenes/chunk_world/territory_system.gd")
const FarmingSystem = preload("res://scenes/chunk_world/farming_system.gd")
const FactorySystem = preload("res://scenes/chunk_world/factory_system.gd")
const TurretHeadView = preload("res://scenes/chunk_world/turret_head_view.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const ChunkSave = preload("res://scenes/chunk_world/chunk_save.gd")
const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")
const PlayerController = preload("res://scenes/player/player_controller.gd")
const StructureCatalog = preload("res://scenes/chunk_world/structure_catalog.gd")
const StructureId = StructureCatalog.Id

const WOOD_FLOOR_ITEM = preload("res://assets/items/wood_floor.tres")
const STONE_FLOOR_ITEM = preload("res://assets/items/stone_floor.tres")
const TREE_SEED_ITEM = preload("res://assets/items/tree_seed.tres")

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
const SAPLING_TEX = preload("res://assets/world/build/tree_sapling.png")
const TREE_FARM_TEX = preload("res://assets/world/build/tree_farm.png")
const SUB_BASE_TEX = preload("res://assets/world/build/sub_base.png")
const BULLET_FACTORY_TEX = preload("res://assets/world/build/bullet_factory.png")
const BRICK_FACTORY_TEX = preload("res://assets/world/build/brick_factory.png")
const MACHINE_GUN_BASE_TEX = preload("res://assets/world/build/machine_gun_base.png")
const MACHINE_GUN_BARREL_TEX = preload("res://assets/world/build/machine_gun_barrel.png")
const WATCHTOWER_TEX_PATH := "res://assets/world/build/watchtower.png"
const SAFE_GATE_TEX_PATH := "res://assets/world/build/safe_gate.png"
static var _watchtower_tex: Texture2D
static var _safe_gate_tex: Texture2D

const PAYLOAD_VERSION: int = 1
const CELL_SIZE: float = float(Generator.CELL_SIZE)
const PLAYER_FOOT_GUARD_RADIUS: float = 5.5
const PART_OFFSETS: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)
]

enum FloorId { NONE = 0, WOOD = 1, STONE = 2 }

class StructureView:
	var cell: Vector2i
	var structure_id: int
	var size: Vector2i = Vector2i.ONE
	var node: StaticBody2D
	var sprite: Sprite2D
	var shadow: Sprite2D
	var collider: CollisionShape2D
	var stage_sprite: Sprite2D
	var turret_head: Node2D


class DepositView:
	var cell: Vector2i
	var kind: int
	var node: Node2D
	var sprite: Sprite2D
	var collider: CollisionShape2D


class ChunkBuildView:
	var floor_image: Image
	var floor_texture: ImageTexture
	var structures: Dictionary[Vector2i, StructureView] = {}
	var deposits: Dictionary[Vector2i, DepositView] = {}
	# 激活光标归属当前视图，重进或取消后随视图一起销毁。后续放置和拆除仍直接更新活动视图。
	var next_deposit_row := 0
	var pending_indices: Array[int] = []
	var next_structure := 0


var _objects_layer: Node2D
var _shadows_layer: Node2D
var _player: PlayerController
var _inventory: Inventory
var _projection: WorldProjection
var _visuals: WorldVisuals
var _drop_system: DropSystem
var _power_system: PowerSystem
var _logistics_system: LogisticsSystem
var _territory_system: TerritorySystem
var _farming_system: FarmingSystem
var _factory_system: FactorySystem
var _save: ChunkSave
var _generator: Generator

var _local_ground_fn: Callable
var _cull_padding_fn: Callable
var _perspective_rate_fn: Callable
var _get_data_chunk_fn: Callable
var _cached_or_saved_chunk_fn: Callable
var _is_chunk_active_fn: Callable
var _remove_active_prop_fn: Callable
var _mark_map_dirty_fn: Callable
var _storage_error_fn: Callable
var _apply_player_payment_fn: Callable
var _player_ground_pos_fn: Callable
var _can_commit_fn: Callable
var _prepare_sub_base_change_fn: Callable
var _apply_sub_base_change_fn: Callable
var _structures_changed_fn: Callable

## 由 ChunkWorld 的 Building Visuals 参数传入，供新建与读档还原的哨塔共用。
var watchtower_visual_scale: float = 1.0
var factory_visual_scale: float = 1.0
var wall_visual_height_px: float

var _chunks: Dictionary[Vector2i, ChunkBuildView] = {}
# 旧版本允许玩家站在水晶上保存。只跟踪加载时已与脚底重叠的个别矿点，离开后恢复碰撞。
var _overlapping_crystals: Array[DepositView] = []
var _sprite_materials: Dictionary[int, ShaderMaterial] = {}
var _shadow_materials: Dictionary[int, ShaderMaterial] = {}
var _deposit_materials: Dictionary[int, ShaderMaterial] = {}
var _farm_stage_materials: Dictionary[int, ShaderMaterial] = {}
var _turret_head_material: ShaderMaterial


func configure(
	objects_layer: Node2D,
	shadows_layer: Node2D,
	player: PlayerController,
	inventory: Inventory,
	projection: WorldProjection,
	visuals: WorldVisuals,
	drop_system: DropSystem,
	power_system: PowerSystem,
	logistics_system: LogisticsSystem,
	territory_system: TerritorySystem,
	farming_system: FarmingSystem,
	factory_system: FactorySystem,
	save: ChunkSave,
	callbacks: Dictionary
) -> void:
	_objects_layer = objects_layer
	_shadows_layer = shadows_layer
	_player = player
	_inventory = inventory
	_projection = projection
	_visuals = visuals
	_drop_system = drop_system
	_power_system = power_system
	_logistics_system = logistics_system
	_territory_system = territory_system
	_farming_system = farming_system
	_factory_system = factory_system
	_save = save

	_local_ground_fn = callbacks["local_ground"]
	_cull_padding_fn = callbacks["cull_padding"]
	_perspective_rate_fn = callbacks["perspective_rate"]
	_get_data_chunk_fn = callbacks["get_data_chunk"]
	_cached_or_saved_chunk_fn = callbacks["cached_or_saved_chunk"]
	_is_chunk_active_fn = callbacks["is_chunk_active"]
	_remove_active_prop_fn = callbacks["remove_active_prop"]
	_mark_map_dirty_fn = callbacks.get("mark_map_dirty", Callable())
	_storage_error_fn = callbacks.get("storage_error", Callable())
	_apply_player_payment_fn = callbacks.get("apply_player_payment", Callable())
	_player_ground_pos_fn = callbacks.get("player_ground_pos", Callable())
	_can_commit_fn = callbacks.get("can_commit", Callable())
	_prepare_sub_base_change_fn = callbacks.get("prepare_sub_base_change", Callable())
	_apply_sub_base_change_fn = callbacks.get("apply_sub_base_change", Callable())
	_structures_changed_fn = callbacks.get("structures_changed", Callable())


func set_generator(generator: Generator) -> void:
	_generator = generator


static func encode_payload(floor_id: int, structure_id: int, part_index: int = 0) -> PackedByteArray:
	if floor_id == FloorId.NONE and structure_id == StructureId.NONE:
		return PackedByteArray()
	return PackedByteArray([PAYLOAD_VERSION, floor_id, structure_id, clampi(part_index, 0, 3)])


static func decode_payload(payload: PackedByteArray) -> Vector2i:
	if payload.size() >= 3 and payload[0] == PAYLOAD_VERSION:
		return Vector2i(payload[1], payload[2])
	return Vector2i.ZERO


static func decode_full_payload(payload: PackedByteArray) -> Vector3i:
	if payload.size() >= 4 and payload[0] == PAYLOAD_VERSION:
		return Vector3i(payload[1], payload[2], payload[3])
	if payload.size() >= 3 and payload[0] == PAYLOAD_VERSION:
		return Vector3i(payload[1], payload[2], 0)
	return Vector3i.ZERO


static func structure_footprint_size(structure_id: int) -> Vector2i:
	return StructureCatalog.footprint_size(structure_id)


static func is_factory_structure(structure_id: int) -> bool:
	return StructureCatalog.is_factory(structure_id)


## 2×2 工厂放置要求其外圈整片 4×4 格均已铺设木/石地板（工厂本体占中心 2×2）。
static func factory_floor_pad_rect(root: Vector2i) -> Rect2i:
	return Rect2i(root - Vector2i.ONE, Vector2i(4, 4))


## 返回主基地下方固定受保护、不可挖掘或覆盖替换的 2×2 石砖地板区域。
static func is_protected_floor(cell: Vector2i) -> bool:
	return Generator.BASE_FOOTPRINT.has_point(cell)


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
	return StructureCatalog.id_for_item(item)


static func item_for_structure_id(structure_id: int) -> ItemDefinition:
	return StructureCatalog.item_for_id(structure_id)


## 为地表 ColorRect 创建并绑定 16×16 floor_mask 贴图及木/石地板纹理。
func bind_chunk_ground(
	coordinate: Vector2i, data: Generator.Chunk, terrain_material: ShaderMaterial, recycled_mask: ImageTexture
) -> ImageTexture:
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
	# 初始主基地 2×2 核心下方固定铺设石制地板，跨区块部分由对应区块各自着色渲染。
	var base_inside := Generator.BASE_FOOTPRINT.intersection(Rect2i(data.origin, Vector2i.ONE * Generator.SIDE))
	if base_inside.has_area():
		for by in range(base_inside.position.y, base_inside.end.y):
			for bx in range(base_inside.position.x, base_inside.end.x):
				var local_b := Vector2i(bx, by) - data.origin
				floor_image.set_pixel(local_b.x, local_b.y, Color(float(FloorId.STONE) / 255.0, 0.0, 0.0))
	build_view.floor_image = floor_image
	# 地板图像从空白重新生成，复用时整张覆盖，避免上一块地板残留到新位置。
	if recycled_mask == null:
		build_view.floor_texture = ImageTexture.create_from_image(floor_image)
	else:
		recycled_mask.update(floor_image)
		build_view.floor_texture = recycled_mask
	build_view.pending_indices.assign(data.cell_payloads.keys())
	_chunks[coordinate] = build_view

	terrain_material.set_shader_parameter("wood_floor_texture", WOOD_FLOOR_TEX)
	terrain_material.set_shader_parameter("stone_floor_texture", STONE_FLOOR_TEX)
	terrain_material.set_shader_parameter("floor_mask", build_view.floor_texture)
	return build_view.floor_texture


## 矿点按行、建筑按格分批挂载，保持存档的注册顺序。处理一项后检查预算，
## 传送与复活传 0 表示必须当场补齐碰撞。续帧重新取载荷，跨帧被拆掉的格子不会复活。
func activate_chunk_structures(
	coordinate: Vector2i, data: Generator.Chunk, deadline: int, remaining: int
) -> bool:
	var build_view := _chunks[coordinate]
	while build_view.next_deposit_row < Generator.SIDE and _generator != null:
		var y := build_view.next_deposit_row
		build_view.next_deposit_row += 1
		for x in range(Generator.SIDE):
			var cell := data.origin + Vector2i(x, y)
			var deposit_kind := _generator.deposit_at(cell, data)
			if deposit_kind != Generator.DepositKind.NONE and not _is_blocked_by_base_or_solid_nature(cell, data):
				_spawn_deposit_view(build_view, cell, deposit_kind)
		if deadline > 0 and Time.get_ticks_usec() >= deadline:
			return false
	while build_view.next_structure < build_view.pending_indices.size():
		var index := build_view.pending_indices[build_view.next_structure]
		build_view.next_structure += 1
		if not data.cell_payloads.has(index):
			continue
		if index < 0 or index >= Generator.SIDE * Generator.SIDE:
			continue
		var decoded := decode_full_payload(data.cell_payloads[index])
		if decoded.y != StructureId.NONE:
			@warning_ignore("integer_division")
			var local := Vector2i(index % Generator.SIDE, index / Generator.SIDE)
			var cell := data.origin + local
			if decoded.z == 0:
				_spawn_structure_view(build_view, cell, decoded.y)
				if decoded.y == StructureId.SUB_BASE and _territory_system != null:
					_territory_system.register_sub_base(cell)
				if decoded.y == StructureId.SAPLING and _farming_system != null:
					_farming_system.register_sapling(cell)
				elif decoded.y == StructureId.TREE_FARM and _farming_system != null:
					_farming_system.register_tree_farm(cell)
			if decoded.z == 0 and _factory_system != null:
				_factory_system.register_structure(cell, decoded.y)
			if decoded.z == 0 and _logistics_system != null:
				_logistics_system.register_node(cell, decoded.y)
			# 仅实际生成立绘的根格占用名额。续格和地板仍检查时间预算。
			if decoded.z == 0 and remaining > 0:
				remaining -= 1
				if remaining == 0:
					return false
		if deadline > 0 and Time.get_ticks_usec() >= deadline:
			return false
	build_view.pending_indices.clear()
	return true


## 供读档恢复电网使用。只读区块建筑载荷，既不实例化建筑，也不把跨区块的续格重复注册。
func find_power_roots(data: Generator.Chunk) -> Dictionary[Vector2i, int]:
	var roots: Dictionary[Vector2i, int] = {}
	for index: int in data.cell_payloads:
		var decoded := decode_full_payload(data.cell_payloads[index])
		if decoded.z == 0 and PowerSystem.supports_structure(decoded.y):
			@warning_ignore("integer_division")
			var local := Vector2i(index % Generator.SIDE, index / Generator.SIDE)
			roots[data.origin + local] = decoded.y
	return roots


func deactivate_chunk(coordinate: Vector2i) -> void:
	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if build_view == null:
		return
	_chunks.erase(coordinate)
	for cell: Vector2i in build_view.structures:
		var st_view: StructureView = build_view.structures[cell]
		if _factory_system != null and StructureCatalog.is_wall_like(st_view.structure_id):
			_factory_system.unregister_active_wall(cell)
		# 只回收近场视图，供电设施仍在逻辑世界；拆除建筑才调用 unregister_node。
		_free_structure_view(st_view)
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
			var data: Generator.Chunk = _get_data_chunk_fn.call(coordinate)
			if data == null:
				continue
			var deposit_kind := _generator.deposit_at(cell, data)
			if deposit_kind != Generator.DepositKind.NONE:
				_spawn_deposit_view(build_view, cell, deposit_kind)


func resolve_structure_root(cell: Vector2i) -> Vector2i:
	var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(Generator.cell_to_chunk(cell))
	if data == null:
		return cell
	var payload: PackedByteArray = data.cell_payloads.get(_local_index(cell - data.origin), PackedByteArray())
	var decoded := decode_full_payload(payload)
	if decoded.y == StructureId.NONE or decoded.z <= 0 or decoded.z >= PART_OFFSETS.size():
		return cell
	return cell - PART_OFFSETS[decoded.z]


func get_structure_view(cell: Vector2i) -> StructureView:
	return get_root_structure_view(resolve_structure_root(cell))


## 已知根格的显示回调只查活跃内存。远处设备没有显示对象时直接返回，不读取区块快照。
func get_root_structure_view(root: Vector2i) -> StructureView:
	var build_view: ChunkBuildView = _chunks.get(Generator.cell_to_chunk(root))
	return build_view.structures.get(root) as StructureView if build_view != null else null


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


func _cell_state_from_chunk(cell: Vector2i, data: Generator.Chunk) -> Dictionary:
	if data == null:
		return {"floor_id": FloorId.NONE, "structure_id": StructureId.NONE, "part_index": 0}
	var index := _local_index(cell - data.origin)
	var payload: PackedByteArray = data.cell_payloads.get(index, PackedByteArray())
	var decoded := decode_full_payload(payload)
	var floor_id := decoded.x
	if floor_id == FloorId.NONE and Generator.BASE_FOOTPRINT.has_point(cell):
		floor_id = FloorId.STONE
	return {"floor_id": floor_id, "structure_id": decoded.y, "part_index": decoded.z}


func _deposit_kind_from_chunk(cell: Vector2i, data: Generator.Chunk) -> int:
	if _generator == null:
		return Generator.DepositKind.NONE
	if data != null and _is_blocked_by_base_or_solid_nature(cell, data):
		return Generator.DepositKind.NONE
	return _generator.deposit_at(cell, data)


func get_cell_state(cell: Vector2i) -> Dictionary:
	var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(Generator.cell_to_chunk(cell))
	return _cell_state_from_chunk(cell, data)


func get_deposit_kind(cell: Vector2i) -> int:
	if _generator == null:
		return Generator.DepositKind.NONE
	var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(Generator.cell_to_chunk(cell))
	return _deposit_kind_from_chunk(cell, data)


## 只读查询已生成或已存盘区块中的结构与根格；不会为纯空地或未探索区块新生成文件。
func get_existing_structure_info(cell: Vector2i) -> Dictionary:
	var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(Generator.cell_to_chunk(cell))
	if data == null:
		return {}
	var index := _local_index(cell - data.origin)
	var payload: PackedByteArray = data.cell_payloads.get(index, PackedByteArray())
	var decoded := decode_full_payload(payload)
	if decoded.y == StructureId.NONE:
		return {}
	var root := cell
	if decoded.z > 0 and decoded.z < PART_OFFSETS.size():
		root = cell - PART_OFFSETS[decoded.z]
	return {
		"structure_id": decoded.y,
		"root": root,
	}


## 按区块一次性构建全部非空结构格索引，供暗影系统按区块缓存在建造/拆除前零重复读盘使用。
func get_chunk_structure_index(coordinate: Vector2i) -> Dictionary:
	var data: Generator.Chunk = _get_data_chunk_fn.call(coordinate) if _get_data_chunk_fn.is_valid() else null
	if data == null and _cached_or_saved_chunk_fn.is_valid():
		data = _cached_or_saved_chunk_fn.call(coordinate)
	if data == null:
		return {}
	var index_map: Dictionary[Vector2i, Dictionary] = {}
	for local_idx: int in data.cell_payloads:
		var decoded := decode_full_payload(data.cell_payloads[local_idx])
		if decoded.y == StructureId.NONE:
			continue
		@warning_ignore("integer_division")
		var local := Vector2i(local_idx % Generator.SIDE, local_idx / Generator.SIDE)
		var cell := data.origin + local
		var root := cell
		if decoded.z > 0 and decoded.z < PART_OFFSETS.size():
			root = cell - PART_OFFSETS[decoded.z]
		index_map[cell] = {
			"structure_id": decoded.y,
			"root": root,
		}
	return index_map


func is_cell_blocked(cell: Vector2i) -> bool:
	var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(Generator.cell_to_chunk(cell))
	if data != null and _is_blocked_by_base_or_solid_nature(cell, data):
		return true
	if _cell_state_from_chunk(cell, data)["structure_id"] != StructureId.NONE:
		return true
	return _deposit_kind_from_chunk(cell, data) != Generator.DepositKind.NONE


## 仅查询当前常驻内存缓存区块（不触发磁盘同步读取），供工厂地面布线等高频拓扑避障使用。
func is_cell_blocked_cached(cell: Vector2i) -> bool:
	if Generator.BASE_FOOTPRINT.has_point(cell) or cell in Generator.BASE_PILLAR_CELLS:
		return true
	var data: Generator.Chunk = _get_data_chunk_fn.call(Generator.cell_to_chunk(cell)) if _get_data_chunk_fn.is_valid() else null
	if data == null:
		return false
	if _is_blocked_by_base_or_solid_nature(cell, data):
		return true
	if _cell_state_from_chunk(cell, data)["structure_id"] != StructureId.NONE:
		return true
	return _generator != null and _generator.deposit_at(cell, data) != Generator.DepositKind.NONE


## 供工厂、仓库等建筑共用的占地校验：禁止压到基地、未清除实体、已有结构与资源矿点；
## requires_floor 为 true 时要求占地内每一格都已铺设地板（石墙/管道/矿脉开采器为 false）。
func can_place_building(footprint: Rect2i, requires_floor: bool) -> bool:
	if not footprint.has_area():
		return false
	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			var cell := Vector2i(x, y)
			var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(Generator.cell_to_chunk(cell))
			if data == null:
				return false
			if _is_blocked_by_base_or_solid_nature(cell, data):
				return false
			if _deposit_kind_from_chunk(cell, data) != Generator.DepositKind.NONE:
				return false
			var state := _cell_state_from_chunk(cell, data)
			if state["structure_id"] != StructureId.NONE:
				return false
			if requires_floor and state["floor_id"] == FloorId.NONE:
				return false
	return true


func get_item_footprint_size(item: ItemDefinition) -> Vector2i:
	if item != null and item.place_category == ItemDefinition.PlaceCategory.STRUCTURE:
		return structure_footprint_size(structure_id_for_item(item))
	return Vector2i.ONE


func is_inside_territory_for_item(footprint: Rect2i, item: ItemDefinition) -> bool:
	if _territory_system == null or item == null:
		return true
	if item.place_category == ItemDefinition.PlaceCategory.FLOOR:
		return true
	if item.place_category == ItemDefinition.PlaceCategory.STRUCTURE:
		var sid := structure_id_for_item(item)
		if TerritorySystem.can_place_structure_outside_territory(sid):
			return true
	return _territory_system.is_rect_in_territory(footprint)


func has_full_floor_pad(pad: Rect2i) -> bool:
	for y in range(pad.position.y, pad.end.y):
		for x in range(pad.position.x, pad.end.x):
			if get_cell_state(Vector2i(x, y))["floor_id"] == FloorId.NONE:
				return false
	return true


func can_place_item_at(cell: Vector2i, item: ItemDefinition) -> bool:
	if item == null or item.place_category == ItemDefinition.PlaceCategory.NONE:
		return false
	var footprint_size := get_item_footprint_size(item)
	var footprint := Rect2i(cell, footprint_size)
	if not is_inside_territory_for_item(footprint, item):
		return false

	# 逐格核验活跃区块、障碍物与玩家脚底防压保护。
	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			var c := Vector2i(x, y)
			var coordinate := Generator.cell_to_chunk(c)
			if not _is_chunk_active_fn.call(coordinate):
				return false
			var data: Generator.Chunk = _get_data_chunk_fn.call(coordinate)
			if data == null or _is_blocked_by_base_or_solid_nature(c, data):
				return false

	match item.place_category:
		ItemDefinition.PlaceCategory.FLOOR:
			if is_protected_floor(cell):
				return false
			var new_floor_id := floor_id_for_item(item)
			if new_floor_id == FloorId.NONE:
				return false
			var state := get_cell_state(cell)
			if state["structure_id"] != StructureId.NONE or get_deposit_kind(cell) != Generator.DepositKind.NONE:
				return false
			return state["floor_id"] != new_floor_id
		ItemDefinition.PlaceCategory.STRUCTURE:
			var structure_id := structure_id_for_item(item)
			if structure_id == StructureId.NONE:
				return false
			if is_factory_structure(structure_id):
				if _territory_system != null and not _territory_system.is_rect_in_factory_zone(footprint):
					return false
				if not has_full_floor_pad(factory_floor_pad_rect(cell)):
					return false
			if structure_id != StructureId.SAPLING and structure_id != StructureId.SAFE_GATE:
				for y in range(footprint.position.y, footprint.end.y):
					for x in range(footprint.position.x, footprint.end.x):
						if _player_overlaps_cell(Vector2i(x, y)):
							return false
			for y in range(footprint.position.y, footprint.end.y):
				for x in range(footprint.position.x, footprint.end.x):
					var c := Vector2i(x, y)
					var state := get_cell_state(c)
					var deposit_kind := get_deposit_kind(c)
					if state["structure_id"] != StructureId.NONE:
						return false
					match structure_id:
						StructureId.EXTRACTOR:
							if deposit_kind != Generator.DepositKind.COPPER_ORE:
								return false
						StructureId.GENERATOR:
							if deposit_kind != Generator.DepositKind.BLUE_CRYSTAL:
								return false
						StructureId.SAPLING:
							if deposit_kind != Generator.DepositKind.NONE or state["floor_id"] != FloorId.NONE:
								return false
						StructureId.SUB_BASE:
							if deposit_kind != Generator.DepositKind.NONE or state["floor_id"] == FloorId.NONE:
								return false
						StructureId.SAFE_GATE:
							if deposit_kind != Generator.DepositKind.NONE or not _has_opposing_walls_for_gate(c):
								return false
						_:
							if deposit_kind != Generator.DepositKind.NONE:
								return false
			return true
		ItemDefinition.PlaceCategory.BUILDING:
			return can_place_building(footprint, item.requires_floor) and not _player_overlaps_cell(cell)
		_:
			return false


## 放置前先准备所有区块和库存的候选快照。全部写盘成功后再同步内存、场景和各设施系统。
func try_place_item(cell: Vector2i, item: ItemDefinition) -> bool:
	if not can_place_item_at(cell, item):
		return false
	# 应在覆盖前读取原地板。覆盖后再读会读到新类型，导致旧地板无法返还。
	var old_floor: ItemDefinition = null
	if item.place_category == ItemDefinition.PlaceCategory.FLOOR:
		old_floor = item_for_floor_id(get_cell_state(cell)["floor_id"])
	var payment := _inventory.prepare_build_payment(item.item_id, old_floor)
	if payment == null:
		return false
	# 先持久标记根区块，再写建筑。标记只表示需要查档，建筑未提交时重启也不会恢复出错误设备。
	if PowerSystem.supports_structure(structure_id_for_item(item)):
		if _save.note_power_chunk(Generator.cell_to_chunk(cell)) != OK:
			_report_build_storage_error()
			return false

	var footprint := Rect2i(cell, get_item_footprint_size(item))
	var touched_chunks: Dictionary[Vector2i, ChunkSave.BuildChunkChange] = {}
	var cleared_grass_cells: Array[Vector2i] = []

	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			var c := Vector2i(x, y)
			var coordinate := Generator.cell_to_chunk(c)
			if not touched_chunks.has(coordinate):
				var data_chunk: Generator.Chunk = _get_data_chunk_fn.call(coordinate)
				if data_chunk == null:
					return false
				touched_chunks[coordinate] = ChunkSave.BuildChunkChange.new(data_chunk)
			var change := touched_chunks[coordinate]
			var data := change.data
			var local := c - data.origin
			var index := _local_index(local)
			var state := get_cell_state(c)
			var new_floor_id: int = state["floor_id"]
			var cell_structure_id: int = state["structure_id"]
			var part_index := 0
			if item.place_category == ItemDefinition.PlaceCategory.FLOOR:
				new_floor_id = floor_id_for_item(item)
			elif item.place_category == ItemDefinition.PlaceCategory.STRUCTURE:
				cell_structure_id = structure_id_for_item(item)
				part_index = (y - footprint.position.y) * footprint.size.x + (x - footprint.position.x)
			else:
				return false

			var occupant := data.natural_at(local)
			if occupant != null and occupant.kind == Layout.Kind.GRASS and not data.removed_nature.has(index):
				change.removed_nature[index] = true
				cleared_grass_cells.append(c)

			change.payloads[index] = encode_payload(new_floor_id, cell_structure_id, part_index)

	var new_structure_id := structure_id_for_item(item) if item.place_category == ItemDefinition.PlaceCategory.STRUCTURE else StructureId.NONE
	var sub_base_plan: Dictionary = {}
	var player_overrides: Dictionary = {}
	if new_structure_id == StructureId.SUB_BASE and _prepare_sub_base_change_fn.is_valid():
		var plan_v: Variant = _prepare_sub_base_change_fn.call(cell, true)
		if plan_v is Dictionary:
			sub_base_plan = plan_v as Dictionary
			var ov: Variant = sub_base_plan.get("overrides", {})
			if ov is Dictionary:
				player_overrides = ov as Dictionary

	var pos_arg: Variant = _player_ground_pos_fn.call() if _player_ground_pos_fn.is_valid() else null
	if not _commit_build_changes(touched_chunks, payment.serialized_slots, pos_arg, player_overrides):
		return false
	if _apply_player_payment_fn.is_valid():
		_apply_player_payment_fn.call(payment)
	else:
		_inventory.apply_build_payment(payment)

	for cleared_c in cleared_grass_cells:
		_remove_active_prop_fn.call(Generator.cell_to_chunk(cleared_c), cleared_c)

	var root_coord := Generator.cell_to_chunk(cell)
	var build_view: ChunkBuildView = _chunks.get(root_coord)
	if item.place_category == ItemDefinition.PlaceCategory.FLOOR:
		var new_floor_id := floor_id_for_item(item)
		if build_view != null:
			_set_floor_pixel(build_view, cell - _get_data_chunk_fn.call(root_coord).origin, new_floor_id)
		if payment.refund_as_drop:
			_drop_system.spawn_drop(cell, old_floor, 1)
	elif item.place_category == ItemDefinition.PlaceCategory.STRUCTURE:
		if build_view != null:
			_spawn_structure_view(build_view, cell, new_structure_id)
		_power_system.register_node(cell, new_structure_id)
		if _logistics_system != null:
			_logistics_system.register_node(cell, new_structure_id)
		if new_structure_id == StructureId.SUB_BASE:
			if not sub_base_plan.is_empty() and _apply_sub_base_change_fn.is_valid():
				_apply_sub_base_change_fn.call(sub_base_plan, true)
			elif _territory_system != null:
				_territory_system.register_sub_base(cell)
		if new_structure_id == StructureId.SAPLING and _farming_system != null:
			_farming_system.register_sapling(cell)
		elif new_structure_id == StructureId.TREE_FARM and _farming_system != null:
			_farming_system.register_tree_farm(cell)
		if new_structure_id != StructureId.NONE and _factory_system != null:
			_factory_system.register_structure(cell, new_structure_id)
	for coordinate: Vector2i in touched_chunks:
		_notify_map_dirty(coordinate)
		_notify_structures_changed(coordinate)
	return true


## 将成长完毕的手种树苗原地转为可砍伐的成长树（1×1），保持同一格存盘记录。
func promote_sapling_to_tree(cell: Vector2i) -> bool:
	var coordinate := Generator.cell_to_chunk(cell)
	var data: Generator.Chunk = _cached_or_saved_chunk_fn.call(coordinate)
	if data == null:
		return false
	var index := _local_index(cell - data.origin)
	var raw_payload: PackedByteArray = data.cell_payloads.get(index, PackedByteArray())
	var decoded := decode_full_payload(raw_payload)
	if decoded.y != StructureId.SAPLING:
		return false
	var updated_payloads: Dictionary[int, PackedByteArray] = data.cell_payloads.duplicate()
	updated_payloads[index] = encode_payload(decoded.x, StructureId.GROWN_TREE, 0)
	if _save.write_chunk(coordinate, data, updated_payloads) != OK:
		_report_build_storage_error()
		return false
	data.cell_payloads = updated_payloads
	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if build_view != null:
		var old_view: StructureView = build_view.structures.get(cell)
		if old_view != null:
			build_view.structures.erase(cell)
			_free_structure_view(old_view)
		_spawn_structure_view(build_view, cell, StructureId.GROWN_TREE)
	_notify_map_dirty(coordinate)
	_notify_structures_changed(coordinate)
	return true


## 更新 2×2 自动树场内部显示的树苗/成长树阶段贴图。
## 统一将 stage_sprite 的局部原点保持在 Vector2.ZERO 并挂载 SPRITE_SHADER，使其与树场底座共用同一个透视根点，不随镜头移动漂移。
func update_farm_stage_visual(root: Vector2i, stage: int) -> void:
	var view := get_root_structure_view(root)
	if view == null or view.stage_sprite == null:
		return
	match stage:
		FarmingSystem.FarmStage.SAPLING:
			view.stage_sprite.texture = SAPLING_TEX
			view.stage_sprite.centered = false
			view.stage_sprite.position = Vector2.ZERO
			view.stage_sprite.offset = Vector2(-16.0, -18.0)
			view.stage_sprite.scale = Vector2.ONE * 0.9
			view.stage_sprite.material = _get_farm_stage_material(stage)
			view.stage_sprite.visible = true
		FarmingSystem.FarmStage.GROWING:
			var pine := WorldVisuals.TREE_PINE
			var sz := pine.get_size()
			view.stage_sprite.texture = pine
			view.stage_sprite.centered = false
			view.stage_sprite.position = Vector2.ZERO
			view.stage_sprite.offset = Vector2(-sz.x * 0.5, -sz.y + 8.0)
			view.stage_sprite.scale = Vector2.ONE * 0.65
			view.stage_sprite.material = _get_farm_stage_material(stage)
			view.stage_sprite.visible = true
		_:
			view.stage_sprite.visible = false
	_set_structure_bounds(view)


## 更新机枪塔旋转炮头角度与紧凑弹药进度条。
func update_turret_visual(cell: Vector2i, aim_angle: float, ammo: int, max_ammo: int, powered: bool) -> void:
	var view := get_root_structure_view(cell)
	if view == null or view.turret_head == null:
		return
	view.turret_head.call("set_state", aim_angle, ammo, max_ammo, powered)


## 同步子弹工厂/砖厂暂停生产的本体色调反馈。
func update_factory_visual(root: Vector2i, paused: bool) -> void:
	var view := get_root_structure_view(root)
	if view == null or view.sprite == null:
		return
	view.sprite.self_modulate = Color(0.72, 0.76, 0.84, 1.0) if paused else Color.WHITE


## 寻找矩形区域周围可掉落木头的未阻挡旁格；远处非活跃树场直接落在占地根格，避免同步读盘。
func pick_free_adjacent_cell(footprint: Rect2i) -> Vector2i:
	if not _chunks.has(Generator.cell_to_chunk(footprint.position)):
		return footprint.position
	for y in range(footprint.position.y - 1, footprint.end.y + 1):
		for x in range(footprint.position.x - 1, footprint.end.x + 1):
			var c := Vector2i(x, y)
			if footprint.has_point(c):
				continue
			if not is_cell_blocked(c):
				return c
	return footprint.position


## 拆除指定格上的玩家建筑结构（多格结构会自动解析至左上根格整块拆除），保留底下地板或矿脉；
## 敌人摧毁建筑时传 drop_contents = false 以避免免费掉落树种等物品。
func remove_structure(cell: Vector2i, drop_contents: bool = true) -> bool:
	var root := resolve_structure_root(cell)
	var state := get_cell_state(root)
	var structure_id: int = state["structure_id"]
	if structure_id == StructureId.NONE:
		return false
	var footprint := Rect2i(root, structure_footprint_size(structure_id))
	var touched_chunks: Dictionary[Vector2i, ChunkSave.BuildChunkChange] = {}

	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			var c := Vector2i(x, y)
			var coordinate := Generator.cell_to_chunk(c)
			var existing_change: ChunkSave.BuildChunkChange = touched_chunks.get(coordinate)
			var data: Generator.Chunk = existing_change.data if existing_change != null else _get_data_chunk_fn.call(coordinate)
			if data == null and _cached_or_saved_chunk_fn.is_valid():
				# 远处离开玩家 23×23 内存窗口的已存盘建筑同样允许被暗影摧毁，避免变成永久无敌障碍。
				data = _cached_or_saved_chunk_fn.call(coordinate)
				if _save != null and _save.last_code != OK:
					_report_build_storage_error()
					return false
			if data == null:
				return false
			var c_state := _cell_state_from_chunk(c, data)
			var expected_part := (y - root.y) * footprint.size.x + x - root.x
			# 若旧档曾出现残缺建筑，只清除确实属于这个根格的子格，保留后来建在空隙中的其他设施。
			if c_state["structure_id"] != structure_id or c_state["part_index"] != expected_part:
				continue
			if existing_change == null:
				existing_change = ChunkSave.BuildChunkChange.new(data)
				touched_chunks[coordinate] = existing_change
			var idx := _local_index(c - data.origin)
			var payload := encode_payload(c_state["floor_id"], StructureId.NONE, 0)
			if payload.is_empty():
				existing_change.payloads.erase(idx)
			else:
				existing_change.payloads[idx] = payload

	var sub_base_plan: Dictionary = {}
	var player_overrides: Dictionary = {}
	if structure_id == StructureId.SUB_BASE and _prepare_sub_base_change_fn.is_valid():
		var plan_v: Variant = _prepare_sub_base_change_fn.call(root, false)
		if plan_v is Dictionary:
			sub_base_plan = plan_v as Dictionary
			var ov: Variant = sub_base_plan.get("overrides", {})
			if ov is Dictionary:
				player_overrides = ov as Dictionary

	if not _commit_build_changes(touched_chunks, null, null, player_overrides):
		return false

	_power_system.unregister_node(root)
	if _logistics_system != null:
		_logistics_system.unregister_node(root)
	if _factory_system != null:
		_factory_system.unregister_structure(root, structure_id)
	if structure_id == StructureId.SAPLING and _farming_system != null:
		_farming_system.unregister_sapling(root)
	elif structure_id == StructureId.TREE_FARM and _farming_system != null:
		var was_seeded := _farming_system.unregister_tree_farm(root)
		if drop_contents and was_seeded:
			_drop_system.spawn_drop(root, TREE_SEED_ITEM as ItemDefinition, 1)
	elif structure_id == StructureId.SUB_BASE:
		if not sub_base_plan.is_empty() and _apply_sub_base_change_fn.is_valid():
			_apply_sub_base_change_fn.call(sub_base_plan, drop_contents)
		elif _territory_system != null:
			_territory_system.unregister_sub_base(root)

	var root_coord := Generator.cell_to_chunk(root)
	var build_view: ChunkBuildView = _chunks.get(root_coord)
	if build_view != null:
		var view: StructureView = build_view.structures.get(root)
		if view != null:
			build_view.structures.erase(root)
			_free_structure_view(view)
	for coordinate: Vector2i in touched_chunks:
		_notify_map_dirty(coordinate)
		_notify_structures_changed(coordinate)
	return true


## 放置和拆除共享提交路径。游戏结束或存档挂起时拒绝写入；写入失败先请世界主控保留现场。
func _commit_build_changes(
	changes: Dictionary[Vector2i, ChunkSave.BuildChunkChange],
	player_slots: Variant = null,
	player_pos: Variant = null,
	player_overrides: Dictionary = {}
) -> bool:
	if _can_commit_fn.is_valid() and not bool(_can_commit_fn.call()):
		return false
	if _save.write_build_transaction(changes, player_slots, player_pos, player_overrides) != OK:
		_report_build_storage_error()
		return false
	for change: ChunkSave.BuildChunkChange in changes.values():
		change.data.cell_payloads = change.payloads
		change.data.removed_nature = change.removed_nature
	return true


func _report_build_storage_error() -> void:
	if _storage_error_fn.is_valid():
		_storage_error_fn.call()
	else:
		push_error(_save.last_error)


## 水晶是种子派生的矿点，不能只删场景节点。命中帧再次核实目标和上层建筑，
## 将本地格索引随区块同步落盘。写入失败时回滚内存，保留矿点、碰撞和夜间光源供重试。
func break_crystal(cell: Vector2i) -> bool:
	var coordinate := Generator.cell_to_chunk(cell)
	var data: Generator.Chunk = _get_data_chunk_fn.call(coordinate)
	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if data == null or build_view == null:
		return false
	var deposit: DepositView = build_view.deposits.get(cell)
	if deposit == null or deposit.kind != Generator.DepositKind.BLUE_CRYSTAL:
		return false
	if _cell_state_from_chunk(cell, data)["structure_id"] != StructureId.NONE:
		return false
	if _can_commit_fn.is_valid() and not bool(_can_commit_fn.call()):
		return false
	var index := _local_index(cell - data.origin)
	if data.removed_crystals.has(index):
		return false
	data.removed_crystals[index] = true
	if _save.write_chunk(coordinate, data, data.cell_payloads) != OK:
		data.removed_crystals.erase(index)
		_report_build_storage_error()
		return false

	build_view.deposits.erase(cell)
	_free_deposit_view(deposit)
	_notify_map_dirty(coordinate)
	# 碰撞变化后让地面布线等依赖占格的缓存重新计算。
	_notify_structures_changed(coordinate)
	return true


## 拆除指定格上的地板（仅当该格没有上层结构且不属于主基地受保护石砖时允许）。
func remove_floor(cell: Vector2i) -> bool:
	if is_protected_floor(cell):
		return false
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
		_report_build_storage_error()
		return false
	data.cell_payloads = updated_payloads

	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if build_view != null:
		_set_floor_pixel(build_view, local, FloorId.NONE)
	_notify_map_dirty(coordinate)
	return true


func _notify_map_dirty(coordinate: Vector2i) -> void:
	if _mark_map_dirty_fn.is_valid():
		_mark_map_dirty_fn.call(coordinate)


func _notify_structures_changed(coordinate: Vector2i) -> void:
	if _structures_changed_fn.is_valid():
		_structures_changed_fn.call(coordinate)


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


## 只读当前区块建筑，地板变化和跨区建筑仍经 structures_changed 通知所属区块。
func draw_structure_contacts(contacts_node: Node2D, coordinate: Vector2i) -> void:
	var build_view: ChunkBuildView = _chunks.get(coordinate)
	if build_view == null:
		return
	var props: Array[WorldVisuals.PropView] = []
	for view: StructureView in build_view.structures.values():
		if view.collider == null:
			continue
		var proxy := WorldVisuals.PropView.new()
		proxy.placement = Layout.Placement.new(Layout.Kind.SMALL_ROCK, Rect2i(view.cell, view.size), 0)
		proxy.node = view.node
		proxy.collider = view.collider
		props.append(proxy)
	if not props.is_empty():
		_visuals.draw_contacts(contacts_node, props, _projection, true)


func draw_debug_overlay(grid_overlay: Node2D, area: Rect2i) -> void:
	for coordinate: Vector2i in _chunks:
		var build_view := _chunks[coordinate]
		var origin := coordinate * Generator.SIDE
		# 保留根在屏外而续格在屏内的 2×2 建筑，跳过更远区块的矿点和建筑遍历。
		if not area.intersects(Rect2i(origin, Vector2i.ONE * (Generator.SIDE + 1))):
			continue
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
			var footprint := Rect2i(view.cell, view.size)
			if not area.intersects(footprint):
				continue
			var s_rect := _projection.rect_to_view(Rect2(
				_local_ground_fn.call(view.cell), Vector2(view.size) * CELL_SIZE))
			var s_color := Color(0.95, 0.72, 0.35, 0.85)
			if view.structure_id == StructureId.TRANSPORTER:
				s_color = Color(0.88, 0.56, 0.96, 0.90)
			elif view.structure_id == StructureId.RELAY:
				s_color = Color(1.0, 0.84, 0.32, 0.95)
			elif view.structure_id == StructureId.SUB_BASE:
				s_color = Color(0.32, 0.94, 0.96, 0.96)
			elif view.structure_id == StructureId.TREE_FARM:
				s_color = Color(0.45, 0.90, 0.42, 0.92)
			elif view.structure_id == StructureId.SAPLING or view.structure_id == StructureId.GROWN_TREE:
				s_color = Color(0.48, 0.86, 0.38, 0.78)
			elif view.structure_id == StructureId.BULLET_FACTORY:
				s_color = Color(0.28, 0.76, 1.0, 0.94)
			elif view.structure_id == StructureId.BRICK_FACTORY:
				s_color = Color(0.95, 0.45, 0.34, 0.94)
			elif view.structure_id == StructureId.MACHINE_GUN:
				s_color = Color(0.36, 0.84, 0.98, 0.92)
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
	var owner_chunk := data
	if not Rect2i(data.origin, Vector2i.ONE * Generator.SIDE).has_point(root):
		owner_chunk = _cached_or_saved_chunk_fn.call(Generator.cell_to_chunk(root))
	if owner_chunk != null and owner_chunk.removed_nature.has(_local_index(root - owner_chunk.origin)):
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
			return {"texture": EXTRACTOR_TEX, "width": 32.0, "offset_x": -16.0, "offset_y": -33.0, "height": 44.0, "scale": 1.0, "collider": true}
		StructureId.GENERATOR:
			return {"texture": GENERATOR_TEX, "width": 32.0, "offset_x": -16.0, "offset_y": -35.0, "height": 46.0, "scale": 1.0, "collider": true}
		StructureId.TESLA_COIL:
			# 32x100 贴图约两倍角色身高（角色站立 ~50 px），底边对齐 1x1 格南缘 (+11 px)
			return {"texture": TESLA_TEX, "width": 32.0, "offset_x": -16.0, "offset_y": -89.0, "height": 100.0, "scale": 1.0, "collider": true}
		StructureId.TRANSPORTER:
			return {"texture": TRANSPORTER_TEX, "width": 32.0, "offset_x": -16.0, "offset_y": -25.0, "height": 36.0, "scale": 1.0, "collider": true}
		StructureId.RELAY:
			return {"texture": RELAY_TEX, "width": 32.0, "offset_x": -16.0, "offset_y": -33.0, "height": 44.0, "scale": 1.0, "collider": true}
		StructureId.SAPLING:
			return {"texture": SAPLING_TEX, "width": 32.0, "offset_x": -16.0, "offset_y": -18.0, "height": 26.0, "scale": 1.0, "collider": false}
		StructureId.TREE_FARM:
			# 2x2 占地南缘位于中心下方 22 px，64x54 贴图取 offset_y = -32 使底边齐平。
			return {"texture": TREE_FARM_TEX, "width": 64.0, "offset_x": -32.0, "offset_y": -32.0, "height": 54.0, "scale": 1.0, "collider": true}
		StructureId.SUB_BASE:
			return {"texture": SUB_BASE_TEX, "width": 32.0, "offset_x": -16.0, "offset_y": -41.0, "height": 52.0, "scale": 1.0, "collider": true}
		StructureId.BULLET_FACTORY, StructureId.BRICK_FACTORY:
			# 保留原图坐标供着色器采样。显示倍率由精灵和斜影共用，底边在投影时校正。
			var texture := BULLET_FACTORY_TEX if structure_id == StructureId.BULLET_FACTORY else BRICK_FACTORY_TEX
			return {"texture": texture, "width": 64.0, "offset_x": -32.0, "offset_y": -34.0, "height": 56.0, "scale": factory_visual_scale, "collider": true}
		StructureId.MACHINE_GUN:
			return {"texture": MACHINE_GUN_BASE_TEX, "width": 32.0, "offset_x": -16.0, "offset_y": -25.0, "height": 36.0, "scale": 1.0, "collider": true}
		StructureId.WATCHTOWER:
			return {"texture": _get_watchtower_texture(), "width": 32.0, "offset_x": -16.0, "offset_y": -63.0, "height": 74.0, "scale": watchtower_visual_scale, "collider": true}
		StructureId.SAFE_GATE:
			# 和石墙共用 32×50 源图尺寸，显示高度在创建精灵时统一调整。城门仍可穿行。
			return {"texture": _get_safe_gate_texture(), "width": 32.0, "offset_x": -16.0, "offset_y": -39.0, "height": 50.0, "scale": 1.0, "collider": false}
		StructureId.GROWN_TREE:
			var pine := WorldVisuals.TREE_PINE
			var sz := pine.get_size()
			return {"texture": pine, "width": sz.x, "offset_x": -sz.x * 0.5, "offset_y": -sz.y + 8.0, "height": sz.y, "scale": _visuals.tree_visual_scale, "collider": true}
		_:
			return {"texture": STONE_WALL_TEX, "width": 32.0, "offset_x": -16.0, "offset_y": -39.0, "height": 50.0, "scale": 1.0, "collider": true}


func _get_structure_sprite_material(structure_id: int) -> ShaderMaterial:
	if _sprite_materials.has(structure_id):
		return _sprite_materials[structure_id] as ShaderMaterial
	var spec := _structure_spec(structure_id)
	var width: float = spec["width"]
	var offset_x: float = spec["offset_x"]
	var offset_y: float = spec["offset_y"]
	var height: float = spec["height"]
	var mat := ShaderMaterial.new()
	mat.shader = WorldVisuals.SPRITE_SHADER
	mat.set_shader_parameter("sprite_rect", Vector4(offset_x, offset_y, width, height))
	mat.set_shader_parameter("form_shading", 0.16 if structure_id == StructureId.GROWN_TREE else 0.08)
	_visuals.register_sprite_material(mat, _perspective_rate_fn.call())
	_sprite_materials[structure_id] = mat
	return mat


func _get_structure_shadow_material(structure_id: int) -> ShaderMaterial:
	if _shadow_materials.has(structure_id):
		return _shadow_materials[structure_id] as ShaderMaterial
	var spec := _structure_spec(structure_id)
	var height_px: float = spec["height"] * float(spec["scale"])
	var rate: float = _perspective_rate_fn.call()
	var mat := _visuals.make_shadow_material(height_px, rate)
	mat.set_shader_parameter("clip_tree_shadow", true)
	_shadow_materials[structure_id] = mat
	return mat


func _get_turret_head_material() -> ShaderMaterial:
	if _turret_head_material != null:
		return _turret_head_material
	var mat := ShaderMaterial.new()
	mat.shader = WorldVisuals.SPRITE_SHADER
	mat.set_shader_parameter("sprite_rect", Vector4(-24.0, -38.0, 48.0, 48.0))
	mat.set_shader_parameter("form_shading", 0.08)
	_visuals.register_sprite_material(mat, _perspective_rate_fn.call())
	_turret_head_material = mat
	return mat


func _get_farm_stage_material(stage: int) -> ShaderMaterial:
	if _farm_stage_materials.has(stage):
		return _farm_stage_materials[stage] as ShaderMaterial
	var rect := Vector4(-16.0, -18.0, 32.0, 26.0)
	if stage == FarmingSystem.FarmStage.GROWING:
		var sz := WorldVisuals.TREE_PINE.get_size()
		rect = Vector4(-sz.x * 0.5, -sz.y + 8.0, sz.x, sz.y)
	var mat := ShaderMaterial.new()
	mat.shader = WorldVisuals.SPRITE_SHADER
	mat.set_shader_parameter("sprite_rect", rect)
	mat.set_shader_parameter("form_shading", 0.12 if stage == FarmingSystem.FarmStage.GROWING else 0.06)
	_visuals.register_sprite_material(mat, _perspective_rate_fn.call())
	_farm_stage_materials[stage] = mat
	return mat


func _get_deposit_material(deposit_kind: int) -> ShaderMaterial:
	if _deposit_materials.has(deposit_kind):
		return _deposit_materials[deposit_kind] as ShaderMaterial
	var tex: Texture2D = COPPER_ORE_TEX if deposit_kind == Generator.DepositKind.COPPER_ORE else BLUE_CRYSTAL_TEX
	var offset_y := -15.0 if deposit_kind == Generator.DepositKind.COPPER_ORE else -25.0
	var mat := ShaderMaterial.new()
	mat.shader = WorldVisuals.SPRITE_SHADER
	mat.set_shader_parameter("sprite_rect", Vector4(-16.0, offset_y, 32.0, float(tex.get_height())))
	mat.set_shader_parameter("form_shading", 0.06 if deposit_kind == Generator.DepositKind.BLUE_CRYSTAL else 0.0)
	_visuals.register_sprite_material(mat, _perspective_rate_fn.call())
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
	# 两种矿点共用一格实体碰撞，投影变化时由 _project_deposit 同步纵向压缩。
	# 铜矿贴地，蓝水晶延续直立物件的 Y 排序；水晶照明取 body 的位置。
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	if deposit_kind == Generator.DepositKind.COPPER_ORE:
		sprite.z_index = -1
	body.add_child(sprite)
	var collider := CollisionShape2D.new()
	collider.shape = RectangleShape2D.new()
	if deposit_kind == Generator.DepositKind.BLUE_CRYSTAL and _player_overlaps_cell(cell):
		collider.disabled = true
		_overlapping_crystals.append(deposit)
	body.add_child(collider)
	_objects_layer.add_child(body)
	deposit.node = body
	deposit.collider = collider
	deposit.sprite = sprite
	build_view.deposits[cell] = deposit
	_project_deposit(deposit)
	_set_deposit_bounds(deposit)


func _project_deposit(deposit: DepositView) -> void:
	var grounding: Vector2 = _local_ground_fn.call(deposit.cell)
	deposit.node.position = _projection.ground_to_view(grounding + Vector2.ONE * CELL_SIZE * 0.5)
	deposit.node.reset_physics_interpolation()
	if deposit.collider != null:
		(deposit.collider.shape as RectangleShape2D).size = _projection.ground_to_view(Vector2.ONE * CELL_SIZE)


func _set_deposit_bounds(deposit: DepositView) -> void:
	WorldProjection.set_visual_bounds(deposit.sprite, deposit.sprite.get_rect(), _cull_padding_fn.call())


## 玩家走出旧存档的重叠格后立即恢复阻挡，避免强制改写存档站位或把玩家夹在障碍中。
func refresh_crystal_collisions() -> void:
	for i in range(_overlapping_crystals.size() - 1, -1, -1):
		var deposit := _overlapping_crystals[i]
		if not _player_overlaps_cell(deposit.cell):
			deposit.collider.disabled = false
			_overlapping_crystals.remove_at(i)


func _free_deposit_view(deposit: DepositView) -> void:
	_overlapping_crystals.erase(deposit)
	_objects_layer.remove_child(deposit.node)
	deposit.node.queue_free()


func _spawn_structure_view(build_view: ChunkBuildView, cell: Vector2i, structure_id: int) -> void:
	if build_view.structures.has(cell):
		return
	var spec := _structure_spec(structure_id)
	var tex: Texture2D = spec["texture"]
	var view := StructureView.new()
	view.cell = cell
	view.structure_id = structure_id
	view.size = structure_footprint_size(structure_id)

	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = Vector2(spec["offset_x"], spec["offset_y"])
	sprite.scale = Vector2.ONE * float(spec["scale"])
	# 默认视角下南缘比格心低 11 px，66 px 高的墙顶在格心上方 55 px。
	# 缩放仅作用于立绘，斜影沿用 sprite.scale，碰撞仍用下方的真实占地。
	if StructureCatalog.is_wall_like(structure_id) and wall_visual_height_px > 0.0:
		sprite.scale.y = wall_visual_height_px / float(tex.get_height())
	sprite.material = _get_structure_sprite_material(structure_id)
	body.add_child(sprite)

	if structure_id == StructureId.TREE_FARM:
		var stage_sp := Sprite2D.new()
		stage_sp.visible = false
		stage_sp.centered = false
		stage_sp.position = Vector2.ZERO
		body.add_child(stage_sp)
		view.stage_sprite = stage_sp
	elif structure_id == StructureId.MACHINE_GUN:
		var head := TurretHeadView.new()
		head.barrel_texture = MACHINE_GUN_BARREL_TEX
		head.material = _get_turret_head_material()
		body.add_child(head)
		view.turret_head = head

	if bool(spec["collider"]):
		var collider := CollisionShape2D.new()
		collider.shape = RectangleShape2D.new()
		body.add_child(collider)
		view.collider = collider
	_objects_layer.add_child(body)

	var shadow := Sprite2D.new()
	shadow.texture = tex
	shadow.centered = false
	shadow.offset = Vector2(spec["offset_x"], -float(spec["height"]))
	shadow.scale = Vector2.ONE * float(spec["scale"])
	_shadows_layer.add_child(shadow)

	view.node = body
	view.sprite = sprite
	view.shadow = shadow
	build_view.structures[cell] = view
	_project_structure(view)
	_set_structure_bounds(view)
	if structure_id == StructureId.TREE_FARM and _farming_system != null:
		update_farm_stage_visual(cell, _farming_system.get_farm_stage(cell))


func _project_structure(view: StructureView) -> void:
	var grounding: Vector2 = _local_ground_fn.call(view.cell)
	var extent := Vector2(view.size) * CELL_SIZE
	view.node.position = _projection.ground_to_view(grounding + extent * 0.5)
	view.node.reset_physics_interpolation()
	var align_bottom := view.structure_id == StructureId.WATCHTOWER or is_factory_structure(view.structure_id) or StructureCatalog.is_wall_like(view.structure_id)
	if align_bottom and view.sprite.texture != null:
		# Sprite2D 的 offset 会乘立绘倍率。先把占地南缘反算到贴图坐标，让工厂、塔身和墙门从原落点向上延长。
		# 节点原点留在占地中心，切换景深后仍以同一点计算整张立绘的透视和 Y 排序。
		var bottom_y := extent.y * 0.5 * _projection.y_scale
		var offset_y := bottom_y / view.sprite.scale.y - float(view.sprite.texture.get_height())
		if not is_equal_approx(view.sprite.offset.y, offset_y):
			view.sprite.offset = Vector2(view.sprite.offset.x, offset_y)
			# 采样矩形一起更新，使着色器的法线明暗继续对应立绘边缘。
			var sprite_rect := view.sprite.get_rect()
			var bounds := Vector4(sprite_rect.position.x, sprite_rect.position.y, sprite_rect.size.x, sprite_rect.size.y)
			var shared := _get_structure_sprite_material(view.structure_id)
			shared.set_shader_parameter("sprite_rect", bounds)
			# 若此时正在显示磨损，独立副本和修复后要恢复的共享材质都需要新矩形。
			if view.sprite.material != shared:
				(view.sprite.material as ShaderMaterial).set_shader_parameter("sprite_rect", bounds)
	if view.collider != null:
		(view.collider.shape as RectangleShape2D).size = _projection.ground_to_view(extent)
	_update_structure_shadow(view)


func _update_structure_shadow(view: StructureView) -> void:
	var extent := Vector2(view.size) * CELL_SIZE
	var shadow_root := view.node.position + Vector2(0.0, extent.y * 0.5 * _projection.y_scale)
	if _visuals.depth_enabled:
		view.shadow.material = _get_structure_shadow_material(view.structure_id)
		view.shadow.self_modulate = Color.WHITE
		view.shadow.transform = _visuals.shadow_transform(shadow_root, _projection.y_scale)
	else:
		view.shadow.material = null
		view.shadow.self_modulate = Color(0.13, 0.20, 0.33, 0.30)
		view.shadow.transform = Transform2D(Vector2(0.90, 0.0), Vector2(-0.58, -0.30), shadow_root)
	view.shadow.transform = view.shadow.transform.scaled_local(view.sprite.scale)
	view.shadow.reset_physics_interpolation()


## 随昼夜日影轨迹批量更新当前激活区块内全部玩家建筑与栽培树的斜影。
func refresh_shadow_transforms() -> void:
	for build_view: ChunkBuildView in _chunks.values():
		for view: StructureView in build_view.structures.values():
			_update_structure_shadow(view)


## 收集当前激活区块内会在夜间发射真实 PointLight2D 的蓝水晶、分基地、电力设施与运行中工厂/机枪塔。
func collect_night_lights(out_lights: Array[Dictionary]) -> void:
	for build_view: ChunkBuildView in _chunks.values():
		for deposit: DepositView in build_view.deposits.values():
			if deposit.kind == Generator.DepositKind.BLUE_CRYSTAL:
				out_lights.append({
					"view_pos": deposit.node.position,
					"radius": 74.0,
					"height": 14.0,
					"energy": 0.82,
					"priority": 40,
					"color": Color(0.24, 0.88, 1.0, 1.0),
					"phase": float(deposit.cell.x * 7 + deposit.cell.y * 13),
				})
		for view: StructureView in build_view.structures.values():
			var sid := view.structure_id
			var ph := float(view.cell.x * 11 + view.cell.y * 5)
			if sid == StructureId.SUB_BASE:
				out_lights.append({
					"view_pos": view.node.position,
					"radius": 140.0,
					"height": 36.0,
					"energy": 1.30,
					"priority": 90,
					"color": Color(0.24, 0.90, 1.0, 1.0),
					"phase": ph,
				})
			elif sid == StructureId.GENERATOR:
				out_lights.append({
					"view_pos": view.node.position,
					"radius": 110.0,
					"height": 26.0,
					"energy": 1.08,
					"priority": 75,
					"color": Color(0.28, 0.86, 1.0, 1.0),
					"phase": ph,
				})
			elif sid == StructureId.TESLA_COIL:
				if _power_system != null and _power_system.is_powered(view.cell):
					out_lights.append({
						"view_pos": view.node.position,
						"radius": 96.0,
						"height": 56.0,
						"energy": 0.92,
						"priority": 60,
						"color": Color(0.38, 0.88, 1.0, 1.0),
						"phase": ph,
					})
			elif sid == StructureId.BULLET_FACTORY or sid == StructureId.BRICK_FACTORY:
				var active := (_power_system != null and _power_system.is_powered(view.cell)) and (_factory_system == null or not _factory_system.is_factory_paused(view.cell))
				if active:
					out_lights.append({
						"view_pos": view.node.position,
						"radius": 124.0,
						"height": 28.0,
						"energy": 1.18,
						"priority": 80,
						"color": Color(1.0, 0.68, 0.32, 1.0),
						"phase": ph,
					})
			elif sid == StructureId.MACHINE_GUN:
				if _power_system != null and _power_system.is_powered(view.cell):
					out_lights.append({
						"view_pos": view.node.position,
						"radius": 72.0,
						"height": 20.0,
						"energy": 0.76,
						"priority": 50,
						"color": Color(0.36, 0.82, 1.0, 1.0),
						"phase": ph,
					})
			elif sid == StructureId.WATCHTOWER:
				if _power_system != null and _power_system.is_powered(view.cell):
					# 灯罩在塔身贴图的上部。读 Sprite2D 当前的 rect 与 transform，
					# 让泛光跟随立绘缩放和南缘偏移，地面点光仍以占地中心为准。
					var rect := view.sprite.get_rect()
					var lamp_pos := rect.position + rect.size * Vector2(0.484, 0.142)
					out_lights.append({
						"view_pos": view.node.position,
						"glow_offset": view.sprite.transform * lamp_pos,
						"radius": 175.0,
						"height": 52.0,
						"energy": 1.38,
						"priority": 88,
						"color": Color(1.0, 0.86, 0.46, 1.0),
						"phase": ph,
					})


func _set_structure_bounds(view: StructureView) -> void:
	var cull_padding: Vector2 = _cull_padding_fn.call()
	WorldProjection.set_visual_bounds(view.sprite, view.sprite.get_rect(), cull_padding)
	WorldProjection.set_visual_bounds(view.shadow, view.shadow.get_rect(), cull_padding)
	if view.stage_sprite != null and view.stage_sprite.texture != null:
		WorldProjection.set_visual_bounds(view.stage_sprite, view.stage_sprite.get_rect(), cull_padding)
	if view.turret_head != null:
		WorldProjection.set_visual_bounds(view.turret_head, TurretHeadView.BOUNDS, cull_padding)


func _free_structure_view(view: StructureView) -> void:
	_objects_layer.remove_child(view.node)
	view.node.queue_free()
	_shadows_layer.remove_child(view.shadow)
	view.shadow.queue_free()


func _local_index(local: Vector2i) -> int:
	return local.y * Generator.SIDE + local.x


static func _get_watchtower_texture() -> Texture2D:
	if _watchtower_tex == null:
		_watchtower_tex = ItemDefinition.load_texture_from_res(WATCHTOWER_TEX_PATH)
	return _watchtower_tex


static func _get_safe_gate_texture() -> Texture2D:
	if _safe_gate_tex == null:
		_safe_gate_tex = ItemDefinition.load_texture_from_res(SAFE_GATE_TEX_PATH)
	return _safe_gate_tex


## 安全城门只允许夹在左右或上下两堵石墙之间放置。
func _has_opposing_walls_for_gate(cell: Vector2i) -> bool:
	var left_id: int = int(get_cell_state(cell + Vector2i(-1, 0))["structure_id"])
	var right_id: int = int(get_cell_state(cell + Vector2i(1, 0))["structure_id"])
	if left_id == StructureId.STONE_WALL and right_id == StructureId.STONE_WALL:
		return true
	var up_id: int = int(get_cell_state(cell + Vector2i(0, -1))["structure_id"])
	var down_id: int = int(get_cell_state(cell + Vector2i(0, 1))["structure_id"])
	return up_id == StructureId.STONE_WALL and down_id == StructureId.STONE_WALL
