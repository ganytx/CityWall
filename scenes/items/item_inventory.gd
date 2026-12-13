extends RefCounted
## 保存物品栏实际内容。插入返回接受的件数，调用者用它扣减地面物品。

const ItemDefinition = preload("res://assets/items/item_definition.gd")

signal changed
signal item_inserted(item_id: StringName, amount: int)
signal item_consumed(item_id: StringName, amount: int)

enum CraftResult { OK, MISSING_ITEMS, NO_SPACE }

class Stack:
	var item: ItemDefinition
	var amount: int

	func _init(definition: ItemDefinition, quantity: int) -> void:
		item = definition
		amount = quantity


class BuildPayment:
	var slots: Array[Stack] = []
	var serialized_slots: Array = []
	var used_item_id: StringName
	var refund_item: ItemDefinition
	var refund_as_drop: bool = false


## 为空的槽存 null；有物品的槽始终有正数数量。
var slots: Array[Stack] = []


func _init(slot_count: int) -> void:
	slots.resize(maxi(slot_count, 0))


func try_insert(item: ItemDefinition, amount: int) -> int:
	if item == null or item.item_id == &"" or amount <= 0:
		return 0
	var accepted := _insert_into(slots, item, amount)
	if accepted > 0:
		changed.emit()
		item_inserted.emit(item.item_id, accepted)
	return accepted


func count_item(item_id: StringName) -> int:
	var amount := 0
	for stack in slots:
		if stack != null and stack.item.item_id == item_id:
			amount += stack.amount
	return amount


## 只读判断库存是否至少还能装下 1 件指定物品（存在空槽或未满同类堆叠），不修改状态。
func can_accept(item: ItemDefinition) -> bool:
	if item == null or item.item_id == &"":
		return false
	for stack in slots:
		if stack == null:
			return true
		if stack.item.item_id == item.item_id and stack.amount < maxi(1, stack.item.max_stack):
			return true
	return false


## 返回当前已占用的非空槽位数量。
func used_slot_count() -> int:
	var used := 0
	for stack in slots:
		if stack != null:
			used += 1
	return used


## 将指定槽位的整组物品转移到目标库存；按目标可接受数量扣减，返回实际转移件数。
func transfer_slot_to(slot_index: int, target) -> int:
	if target == null or slot_index < 0 or slot_index >= slots.size():
		return 0
	var stack := slots[slot_index]
	if stack == null:
		return 0
	var moved: int = target.try_insert(stack.item, stack.amount)
	if moved <= 0:
		return 0
	stack.amount -= moved
	if stack.amount <= 0:
		slots[slot_index] = null
	changed.emit()
	return moved


## 动态调整库存格子上限（供建造/拆除分基地增减 5 格仓库使用）。
## 缩容时先尝试将尾部物品并入保留槽位，仍放不下的作为溢出 Stack 数组返回以掉落在世界地面。
func resize_slots(new_size: int) -> Array[Stack]:
	if maxi(0, new_size) == slots.size():
		return []
	var plan := preview_resize_slots(new_size)
	var retained: Array[Stack] = plan["retained"]
	var overflow: Array[Stack] = plan["overflow"]
	apply_resized_slots(retained)
	return overflow


## 升级时先克隆槽位并逐项扣料，任何一项不足都不会改动真实仓库。
## 仅允许原容量或扩容。写盘成功后由调用者统一提交，避免多次 changed 触发中间存档。
func preview_upgrade(costs: Dictionary[StringName, int], new_size: int) -> Dictionary:
	if new_size < slots.size():
		return {}
	var retained := _clone_slots(slots)
	for id: StringName in costs:
		if costs[id] <= 0 or _consume_from_copy(retained, id, costs[id]) != 0:
			return {}
	if retained.resize(new_size) != OK:
		return {}
	return {"retained": retained, "serialized": _serialize_slots(retained)}


## 只读预演扩/缩容后的槽位副本与溢出列表，不改动当前库存，供建造事务在写盘前生成提交快照。
func preview_resize_slots(new_size: int) -> Dictionary:
	var target_size := maxi(0, new_size)
	var retained := _clone_slots(slots)
	var overflow: Array[Stack] = []
	if target_size > retained.size():
		retained.resize(target_size)
	elif target_size < retained.size():
		var head: Array[Stack] = []
		for i in range(target_size):
			head.append(retained[i])
		for i in range(target_size, retained.size()):
			var extra := retained[i]
			if extra == null:
				continue
			var moved := _insert_into(head, extra.item, extra.amount)
			var rem := extra.amount - moved
			if rem > 0:
				overflow.append(Stack.new(extra.item, rem))
		retained = head
	return {
		"retained": retained,
		"overflow": overflow,
		"serialized": _serialize_slots(retained),
	}


## 在磁盘事务提交成功后正式应用已预演的扩/缩容槽位副本。
func apply_resized_slots(retained: Array[Stack]) -> void:
	slots = retained
	changed.emit()


## 消耗指定数量的同 ID 物品。库存不足时不做任何扣减并返回 false。
func try_consume(item_id: StringName, amount: int) -> bool:
	if item_id == &"" or amount <= 0 or count_item(item_id) < amount:
		return false
	var remaining := amount
	for i in range(slots.size()):
		if remaining <= 0:
			break
		var stack := slots[i]
		if stack == null or stack.item.item_id != item_id:
			continue
		var removed := mini(remaining, stack.amount)
		stack.amount -= removed
		remaining -= removed
		if stack.amount == 0:
			slots[i] = null
	changed.emit()
	item_consumed.emit(item_id, amount)
	return true


## 清空并返回指定槽位的物品堆叠（不触发生产消耗事件，供基地垃圾桶销毁或同仓整理使用）。
func clear_slot(slot_index: int) -> Stack:
	if slot_index < 0 or slot_index >= slots.size():
		return null
	var removed := slots[slot_index]
	if removed == null:
		return null
	slots[slot_index] = null
	changed.emit()
	return removed


## 在同一库存内合并或交换两个槽位（不触发入库/消耗统计）。
func move_or_swap_slot(from_index: int, to_index: int) -> bool:
	if from_index == to_index or from_index < 0 or to_index < 0 or from_index >= slots.size() or to_index >= slots.size():
		return false
	var src := slots[from_index]
	if src == null:
		return false
	var dst := slots[to_index]
	if dst == null:
		slots[to_index] = src
		slots[from_index] = null
		changed.emit()
		return true
	if dst.item.item_id == src.item.item_id:
		var max_cap := maxi(1, dst.item.max_stack)
		var space := maxi(0, max_cap - dst.amount)
		if space > 0:
			var moved := mini(space, src.amount)
			dst.amount += moved
			src.amount -= moved
			if src.amount <= 0:
				slots[from_index] = null
			changed.emit()
			return true
	slots[to_index] = src
	slots[from_index] = dst
	changed.emit()
	return true


## 从指定槽位精确扣减指定件数（供按 Q 丢弃当前手持槽物品），成功则返回被扣除的 ItemDefinition。
func try_consume_at(slot_index: int, amount: int = 1) -> ItemDefinition:
	if amount <= 0 or slot_index < 0 or slot_index >= slots.size():
		return null
	var stack := slots[slot_index]
	if stack == null or stack.amount < amount:
		return null
	var item := stack.item
	stack.amount -= amount
	if stack.amount <= 0:
		slots[slot_index] = null
	changed.emit()
	return item


## 将物品栏导出为可存盘的普通数组，供 player.save 持久化。
func serialize() -> Array:
	return _serialize_slots(slots)


## 在库存副本中扣掉一个建造材料，再尝试把替换下来的地板放回。实际库存等存档提交后才更新。
func prepare_build_payment(item_id: StringName, refund: ItemDefinition) -> BuildPayment:
	var payment := BuildPayment.new()
	payment.slots = _clone_slots(slots)
	if _consume_from_copy(payment.slots, item_id, 1) != 0:
		return null
	payment.used_item_id = item_id
	payment.refund_item = refund
	if refund != null:
		payment.refund_as_drop = _insert_into(payment.slots, refund, 1) == 0
	payment.serialized_slots = _serialize_slots(payment.slots)
	return payment


## 对观察者一次公布已落盘的完整变更，避免在返还地板前出现一个中间库存快照。
func apply_build_payment(payment: BuildPayment) -> void:
	slots = payment.slots
	changed.emit()
	item_consumed.emit(payment.used_item_id, 1)
	if payment.refund_item != null and not payment.refund_as_drop:
		item_inserted.emit(payment.refund_item.item_id, 1)


static func _serialize_slots(source: Array[Stack]) -> Array:
	var result: Array = []
	for stack in source:
		if stack == null:
			result.append(null)
		else:
			result.append({"id": String(stack.item.item_id), "amount": stack.amount})
	return result


## 从存档数组恢复物品栏。全部校验通过后才替换当前槽位并触发一次 changed。
func deserialize(entries: Array, resolve_item: Callable) -> bool:
	var restored: Array[Stack] = []
	restored.resize(slots.size())
	var count := mini(entries.size(), slots.size())
	for i in range(count):
		var raw: Variant = entries[i]
		if raw == null:
			continue
		if not raw is Dictionary:
			return false
		var entry := raw as Dictionary
		var item_id_raw: Variant = entry.get("id")
		var amount_raw: Variant = entry.get("amount")
		if not item_id_raw is String or not amount_raw is int:
			return false
		var item: ItemDefinition = resolve_item.call(StringName(item_id_raw))
		var amount: int = amount_raw
		if item == null or amount <= 0 or amount > item.max_stack:
			return false
		restored[i] = Stack.new(item, amount)
	slots = restored
	changed.emit()
	return true


## 在一份库存副本中扣材料、放成品。只有成品全部放得下才替换真实库存并发出一次通知。
func try_craft(costs: Dictionary[StringName, int], output: ItemDefinition, amount: int) -> CraftResult:
	if output == null or output.item_id == &"" or amount <= 0:
		return CraftResult.NO_SPACE
	var candidate: Array[Stack] = []
	for stack in slots:
		candidate.append(Stack.new(stack.item, stack.amount) if stack != null else null)
	for item_id in costs:
		var needed := costs[item_id]
		for i in range(candidate.size()):
			var stack := candidate[i]
			if needed <= 0:
				break
			if stack == null or stack.item.item_id != item_id:
				continue
			var removed := mini(needed, stack.amount)
			needed -= removed
			stack.amount -= removed
			if stack.amount == 0:
				candidate[i] = null
		if needed > 0:
			return CraftResult.MISSING_ITEMS
	if _insert_into(candidate, output, amount) != amount:
		return CraftResult.NO_SPACE
	slots = candidate
	changed.emit()
	return CraftResult.OK


## 优先从主仓库（如基地 30 格仓库）扣料，不足再从次仓库（如玩家背包）扣减；成品放入 output_target。
## 全部材料充足且成品放得下才提交并发出 changed，保证零部分扣料。
static func try_craft_combined(
	primary_source,
	secondary_source,
	output_target,
	costs: Dictionary[StringName, int],
	output: ItemDefinition,
	amount: int
) -> CraftResult:
	if secondary_source == null or output_target == null or output == null or output.item_id == &"" or amount <= 0:
		return CraftResult.NO_SPACE
	var primary_copy: Array[Stack] = []
	if primary_source != null:
		primary_copy = _clone_slots(primary_source.slots)
	var secondary_copy: Array[Stack] = _clone_slots(secondary_source.slots)

	var primary_used: Dictionary[StringName, int] = {}
	for item_id in costs:
		var needed := costs[item_id]
		if primary_source != null:
			var rem := _consume_from_copy(primary_copy, item_id, needed)
			var taken := needed - rem
			if taken > 0:
				primary_used[item_id] = int(primary_used.get(item_id, 0)) + taken
			needed = rem
		if needed > 0:
			needed = _consume_from_copy(secondary_copy, item_id, needed)
		if needed > 0:
			return CraftResult.MISSING_ITEMS

	var target_same_as_primary: bool = output_target == primary_source
	var target_same_as_secondary: bool = output_target == secondary_source
	var output_copy: Array[Stack]
	if target_same_as_primary:
		output_copy = primary_copy
	elif target_same_as_secondary:
		output_copy = secondary_copy
	else:
		output_copy = _clone_slots(output_target.slots)

	if _insert_into(output_copy, output, amount) != amount:
		return CraftResult.NO_SPACE

	if primary_source != null:
		primary_source.slots = primary_copy
		primary_source.changed.emit()
		for used_id: StringName in primary_used:
			primary_source.item_consumed.emit(used_id, primary_used[used_id])
	if not target_same_as_primary:
		secondary_source.slots = secondary_copy
		secondary_source.changed.emit()
	if not target_same_as_primary and not target_same_as_secondary:
		output_target.slots = output_copy
		output_target.changed.emit()
	return CraftResult.OK


static func _clone_slots(source: Array[Stack]) -> Array[Stack]:
	var result: Array[Stack] = []
	for stack in source:
		result.append(Stack.new(stack.item, stack.amount) if stack != null else null)
	return result


static func _consume_from_copy(copy: Array[Stack], item_id: StringName, needed: int) -> int:
	var remaining := needed
	for i in range(copy.size()):
		if remaining <= 0:
			break
		var stack := copy[i]
		if stack == null or stack.item.item_id != item_id:
			continue
		var removed := mini(remaining, stack.amount)
		remaining -= removed
		stack.amount -= removed
		if stack.amount == 0:
			copy[i] = null
	return remaining


static func _insert_into(target: Array[Stack], item: ItemDefinition, amount: int) -> int:
	var remaining := amount
	# 先填现有同 ID 的堆，不把同一物品优先塞进更靠前的空格。
	for stack in target:
		if stack == null or stack.item.item_id != item.item_id:
			continue
		var free := maxi(0, stack.item.max_stack - stack.amount)
		var moved := mini(free, remaining)
		stack.amount += moved
		remaining -= moved
		if remaining == 0:
			break
	# 一组掉落物可能超过一个槽的上限，按容量拆开填入空槽。
	var limit := maxi(1, item.max_stack)
	for i in range(target.size()):
		if remaining == 0:
			break
		if target[i] != null:
			continue
		var moved := mini(limit, remaining)
		target[i] = Stack.new(item, moved)
		remaining -= moved
	return amount - remaining
