extends RefCounted
## 集中登记全部已定义物品资源，供存档反序列化按稳定 item_id 解析对应 ItemDefinition。

const ItemDefinition = preload("res://assets/items/item_definition.gd")
const PICKAXE = preload("res://assets/items/pickaxe.tres")
const WOOD = preload("res://assets/items/wood.tres")
const STONE = preload("res://assets/items/stone.tres")
const EXTRACTOR = preload("res://assets/items/basic_extractor.tres")
const STONE_WALL = preload("res://assets/items/stone_wall.tres")
const WOOD_FLOOR = preload("res://assets/items/wood_floor.tres")
const STONE_FLOOR = preload("res://assets/items/stone_floor.tres")
const COPPER = preload("res://assets/items/copper.tres")
const GENERATOR = preload("res://assets/items/generator.tres")
const TESLA_COIL = preload("res://assets/items/tesla_coil.tres")
const ITEM_TRANSPORTER = preload("res://assets/items/item_transporter.tres")
const LOGISTICS_RELAY = preload("res://assets/items/logistics_relay.tres")
const TREE_SEED = preload("res://assets/items/tree_seed.tres")
const TREE_FARM = preload("res://assets/items/tree_farm.tres")
const SUB_BASE = preload("res://assets/items/sub_base.tres")
const BULLET_FACTORY = preload("res://assets/items/bullet_factory.tres")
const BRICK_FACTORY = preload("res://assets/items/brick_factory.tres")
const MACHINE_GUN = preload("res://assets/items/machine_gun.tres")
const WATCHTOWER = preload("res://assets/items/watchtower.tres")
const SAFE_GATE = preload("res://assets/items/safe_gate.tres")

static var _by_id: Dictionary[StringName, ItemDefinition] = {}


static func _ensure_map() -> void:
	if not _by_id.is_empty():
		return
	var all_items: Array[ItemDefinition] = [
		PICKAXE as ItemDefinition,
		WOOD as ItemDefinition,
		STONE as ItemDefinition,
		EXTRACTOR as ItemDefinition,
		STONE_WALL as ItemDefinition,
		WOOD_FLOOR as ItemDefinition,
		STONE_FLOOR as ItemDefinition,
		COPPER as ItemDefinition,
		GENERATOR as ItemDefinition,
		TESLA_COIL as ItemDefinition,
		ITEM_TRANSPORTER as ItemDefinition,
		LOGISTICS_RELAY as ItemDefinition,
		TREE_SEED as ItemDefinition,
		TREE_FARM as ItemDefinition,
		SUB_BASE as ItemDefinition,
		BULLET_FACTORY as ItemDefinition,
		BRICK_FACTORY as ItemDefinition,
		MACHINE_GUN as ItemDefinition,
		WATCHTOWER as ItemDefinition,
		SAFE_GATE as ItemDefinition,
	]
	for item in all_items:
		if item != null and item.item_id != &"":
			_by_id[item.item_id] = item


static func get_item(item_id: StringName) -> ItemDefinition:
	_ensure_map()
	return _by_id.get(item_id) as ItemDefinition
