extends RefCounted
## 建筑的稳定存档编号、物品资源和占格在此登记。显示和模拟系统都可引用本表，
## 无需互相预加载。现有编号已经写入区块和子系统存档，不可重排或复用。

const ItemDefinition = preload("res://assets/items/item_definition.gd")

enum Id {
	NONE = 0,
	STONE_WALL = 1,
	EXTRACTOR = 2,
	GENERATOR = 3,
	TESLA_COIL = 4,
	TRANSPORTER = 5,
	RELAY = 6,
	SAPLING = 7,
	TREE_FARM = 8,
	SUB_BASE = 9,
	GROWN_TREE = 10,
	BULLET_FACTORY = 11,
	BRICK_FACTORY = 12,
	MACHINE_GUN = 13,
	WATCHTOWER = 14,
	SAFE_GATE = 15,
}

## 放下和拆除都由同一份映射查物品。成熟树走砍伐产木流程，因此没有对应的放置物品。
const ITEM_BY_ID: Dictionary = {
	Id.STONE_WALL: preload("res://assets/items/stone_wall.tres"),
	Id.EXTRACTOR: preload("res://assets/items/basic_extractor.tres"),
	Id.GENERATOR: preload("res://assets/items/generator.tres"),
	Id.TESLA_COIL: preload("res://assets/items/tesla_coil.tres"),
	Id.TRANSPORTER: preload("res://assets/items/item_transporter.tres"),
	Id.RELAY: preload("res://assets/items/logistics_relay.tres"),
	Id.SAPLING: preload("res://assets/items/tree_seed.tres"),
	Id.TREE_FARM: preload("res://assets/items/tree_farm.tres"),
	Id.SUB_BASE: preload("res://assets/items/sub_base.tres"),
	Id.BULLET_FACTORY: preload("res://assets/items/bullet_factory.tres"),
	Id.BRICK_FACTORY: preload("res://assets/items/brick_factory.tres"),
	Id.MACHINE_GUN: preload("res://assets/items/machine_gun.tres"),
	Id.WATCHTOWER: preload("res://assets/items/watchtower.tres"),
	Id.SAFE_GATE: preload("res://assets/items/safe_gate.tres"),
}


static func id_for_item(item: ItemDefinition) -> int:
	if item == null:
		return Id.NONE
	for structure_id: int in ITEM_BY_ID:
		var definition: ItemDefinition = ITEM_BY_ID[structure_id]
		if definition.item_id == item.item_id:
			return structure_id
	return Id.NONE


static func item_for_id(structure_id: int) -> ItemDefinition:
	return ITEM_BY_ID.get(structure_id) as ItemDefinition


## 占地同时决定建造校验、跨区块的部件编号和供电的距离计算中心。
static func footprint_size(structure_id: int) -> Vector2i:
	if structure_id == Id.TREE_FARM or is_factory(structure_id):
		return Vector2i(2, 2)
	return Vector2i.ONE


static func is_factory(structure_id: int) -> bool:
	return structure_id == Id.BULLET_FACTORY or structure_id == Id.BRICK_FACTORY


## 石墙与安全城门在砖厂保护/修墙、暗影阻挡与防御告警判定中视为同一类城墙防线结构。
static func is_wall_like(structure_id: int) -> bool:
	return structure_id == Id.STONE_WALL or structure_id == Id.SAFE_GATE
