extends RefCounted
## 每个世界持有独立的等级状态。保存剩余经验和已入账击杀数，调整奖励不会重算已花掉的经验。
## 数值均为首版估算。一级基础属性仍从 ChunkWorld 的 Inspector 读取。

const Catalog = preload("res://scenes/chunk_world/structure_catalog.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")

# 技术类别采用稳定字符串存档，排列和界面名称可改。每行先木头、再石头、最后铜矿。
# 第 L 级升到 L+1 的材料是下表乘以 L。单项最高总价低于每级新增槽位可堆叠的数量。
const BASE := "base"
const WALL := "wall"
const TRANSPORT := "transport"
const PRODUCTION := "production"
const POWER := "power"
const GUN := "gun"
const TITLES := {BASE: "主基地", WALL: "城墙与安全门", TRANSPORT: "运输与中继",
	PRODUCTION: "生产设施", POWER: "电力设施", GUN: "机枪塔"}
const MATERIALS := {
	WALL: Vector3i(30, 100, 10),
	TRANSPORT: Vector3i(60, 20, 40),
	PRODUCTION: Vector3i(80, 80, 50),
	POWER: Vector3i(30, 60, 60),
	GUN: Vector3i(20, 80, 70),
}
const IDS := [&"wood", &"stone", &"copper"]
const GROUP := {
	Catalog.Id.STONE_WALL: WALL, Catalog.Id.SAFE_GATE: WALL,
	Catalog.Id.TRANSPORTER: TRANSPORT, Catalog.Id.RELAY: TRANSPORT,
	Catalog.Id.TREE_FARM: PRODUCTION, Catalog.Id.EXTRACTOR: PRODUCTION,
	Catalog.Id.BULLET_FACTORY: PRODUCTION, Catalog.Id.BRICK_FACTORY: PRODUCTION,
	Catalog.Id.GENERATOR: POWER, Catalog.Id.TESLA_COIL: POWER, Catalog.Id.MACHINE_GUN: GUN,
}

const XP_PER_KILL := 10
## 固定面积档位。首次达到起算值发基础奖励，后续每档的奖励再加固定经验。
const TERRITORY_FIRST_AREA := 3000
const TERRITORY_AREA_STEP := 1000
const TERRITORY_FIRST_XP := 100
const TERRITORY_XP_STEP := 50
const FIRST_XP := 100
const XP_STEP := 50
const HP_STEP := 100
const SLOTS_STEP := 5
const WALL_HP_STEP := 40
const TRANSPORT_RANGE_STEP := 1
const TREE_STEP := 2
const ORE_STEP := 1
const BULLET_STEP := 2
const BRICK_STEP := 1
const POWER_RANGE_STEP := 1.0
const CAPACITY_STEP := 2
const DAMAGE_STEP := 4.0
const SHADOW_HP_STEP := 5.0
const SHADOW_ATTACK_STEP := 1.0

var levels: Dictionary = {}

var base_level := 1
var xp := 0
var credited_kills := 0
var territory_record_area := 0


## 成本使用当前等级，效果使用已经完成的升级次数。没有固定等级表，也没有封顶等级。
func needed_xp() -> int:
	return FIRST_XP + (base_level - 1) * XP_STEP


func health_limit(initial: int) -> int:
	return maxi(50, initial) + (base_level - 1) * HP_STEP


## 墙门的实际耐久按墙门等级计算。镐击用同一公式查询与基地同级的参考耐久。
static func wall_health_at(initial: int, target_wall_level: int) -> int:
	return initial + (target_wall_level - 1) * WALL_HP_STEP


func storage_bonus() -> int:
	return (base_level - 1) * SLOTS_STEP


## combat.save 有延迟写入，player.save 可能更早或更晚。以较大的累计击杀数为准，
## 仅补发差额。旧档首次读取时从零开始补发，天亮自然消散不经过击杀回调。
func credit_to(total_kills: int) -> void:
	if total_kills > credited_kills:
		xp += (total_kills - credited_kills) * XP_PER_KILL
		credited_kills = total_kills


## 初始化历史纪录。旧档只有当前领土面积可用，读档时记入纪录，已有档位不补发经验。
func initialize_territory_record(current_area: int) -> void:
	territory_record_area = maxi(territory_record_area, current_area)


## 扩张事务先预演纪录与经验，写盘成功后才提交。区间求和可一次结算飞地跨过的所有新档。
func preview_territory_expansion(new_area: int) -> Dictionary:
	var state := serialize()
	if new_area <= territory_record_area:
		return state
	var previous_tier := _territory_tier(territory_record_area)
	var new_tier := _territory_tier(new_area)
	var gained_tiers := new_tier - previous_tier
	var first_xp := TERRITORY_FIRST_XP + previous_tier * TERRITORY_XP_STEP
	var last_xp := TERRITORY_FIRST_XP + (new_tier - 1) * TERRITORY_XP_STEP
	@warning_ignore("integer_division")
	state["xp"] = xp + gained_tiers * (first_xp + last_xp) / 2
	state["territory_record_area"] = new_area
	return state


static func _territory_tier(area_cells: int) -> int:
	if area_cells < TERRITORY_FIRST_AREA:
		return 0
	@warning_ignore("integer_division")
	return 1 + (area_cells - TERRITORY_FIRST_AREA) / TERRITORY_AREA_STEP


func level(group: String) -> int:
	return base_level if group == BASE else int(levels.get(group, 1))


func costs(group: String) -> Dictionary[StringName, int]:
	var result: Dictionary[StringName, int] = {}
	if MATERIALS.has(group):
		var units: Vector3i = MATERIALS[group]
		for i in range(IDS.size()):
			if units[i] > 0:
				result[IDS[i]] = units[i] * level(group)
	return result


## 按钮和实际提交共用前置检查。经验允许溢出并留给下一级，建筑从不消耗经验。
func blocked_reason(group: String, warehouse: Inventory) -> String:
	if group == BASE:
		return "经验不足" if xp < needed_xp() else ""
	if not MATERIALS.has(group):
		return "未知类别"
	if level(group) >= base_level:
		return "请先升级主基地"
	var price := costs(group)
	for id: StringName in price:
		if warehouse.count_item(id) < price[id]:
			return "仓库材料不足"
	return ""


## 预演下一步，不改动当前等级。写盘成功后再用 deserialize 提交。
func preview(group: String) -> Dictionary:
	var state := serialize()
	if group == BASE:
		state["base_level"] = base_level + 1
		state["xp"] = xp - needed_xp()
	else:
		state["levels"][group] = level(group) + 1
	return state


func serialize() -> Dictionary:
	return {"base_level": base_level, "xp": xp, "credited_kills": credited_kills,
		"territory_record_area": territory_record_area, "levels": levels.duplicate()}


func deserialize(state: Dictionary) -> bool:
	if state.is_empty():
		return true
	for key in ["base_level", "xp", "credited_kills"]:
		if not state.get(key) is int or int(state[key]) < 0:
			return false
	if int(state["base_level"]) < 1:
		return false
	var saved_territory: Variant = state.get("territory_record_area", 0)
	if not saved_territory is int or saved_territory < 0:
		return false
	var saved: Variant = state.get("levels", {})
	if not saved is Dictionary:
		return false
	for group: Variant in saved:
		if not MATERIALS.has(group) or not saved[group] is int:
			return false
		if int(saved[group]) < 1 or int(saved[group]) > int(state["base_level"]):
			return false
	levels = (saved as Dictionary).duplicate()
	base_level = state["base_level"]
	xp = state["xp"]
	territory_record_area = int(saved_territory)
	credited_kills = state["credited_kills"]
	return true
