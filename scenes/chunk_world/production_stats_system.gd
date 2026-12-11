extends RefCounted
## 基地物资产量与消耗统计系统：
## 追踪自世界创建以来进入主/分基地共享仓库的物资总量，以及最近 60 秒滑动窗口内的每分钟进入量与消耗量。

const WINDOW_SECONDS: int = 60

signal stats_changed


class ItemStat:
	var total_in: int = 0
	var total_out: int = 0
	var in_buckets := PackedInt32Array()
	var out_buckets := PackedInt32Array()

	func _init() -> void:
		in_buckets.resize(WINDOW_SECONDS)
		out_buckets.resize(WINDOW_SECONDS)


var _items: Dictionary[StringName, ItemStat] = {}
var _cursor: int = 0
var _second_accum: float = 0.0
var _save_dirty: bool = false


## 每帧推进 60 秒环形窗口；每秒轮转清理过期桶以反映最近 1 分钟实时速率。
func advance(delta: float) -> void:
	_second_accum += delta
	var any_expired := false
	while _second_accum >= 1.0:
		_second_accum -= 1.0
		_cursor = (_cursor + 1) % WINDOW_SECONDS
		for stat: ItemStat in _items.values():
			if stat.in_buckets[_cursor] != 0 or stat.out_buckets[_cursor] != 0:
				stat.in_buckets[_cursor] = 0
				stat.out_buckets[_cursor] = 0
				any_expired = true
	if any_expired:
		stats_changed.emit()


## 记录进入基地仓库的物品数量（含地上吸收、物流汇聚与仓库手动存入）。
func record_in(item_id: StringName, amount: int) -> void:
	if item_id == &"" or amount <= 0:
		return
	var stat := _get_or_create(item_id)
	stat.total_in += amount
	stat.in_buckets[_cursor] += amount
	_save_dirty = true
	stats_changed.emit()


## 记录被基地工坊合成或工厂生产实际消耗掉的基地仓库物品数量。
func record_out(item_id: StringName, amount: int) -> void:
	if item_id == &"" or amount <= 0:
		return
	var stat := _get_or_create(item_id)
	stat.total_out += amount
	stat.out_buckets[_cursor] += amount
	_save_dirty = true
	stats_changed.emit()


func pop_save_dirty() -> bool:
	var dirty := _save_dirty
	_save_dirty = false
	return dirty


## 生成供产量面板绘制的汇总与排序明细快照。
func get_snapshot() -> Dictionary:
	var sum_total_in := 0
	var sum_in_min := 0
	var sum_out_min := 0
	var rows: Array[Dictionary] = []

	for item_id: StringName in _items:
		var stat: ItemStat = _items[item_id]
		if stat.total_in <= 0 and stat.total_out <= 0:
			continue
		var in_min := _sum_buckets(stat.in_buckets)
		var out_min := _sum_buckets(stat.out_buckets)
		sum_total_in += stat.total_in
		sum_in_min += in_min
		sum_out_min += out_min
		rows.append({
			"item_id": item_id,
			"total_in": stat.total_in,
			"total_out": stat.total_out,
			"in_per_min": in_min,
			"out_per_min": out_min,
			"net_per_min": in_min - out_min,
		})

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var act_a: int = int(a["in_per_min"]) + int(a["out_per_min"])
		var act_b: int = int(b["in_per_min"]) + int(b["out_per_min"])
		if act_a != act_b:
			return act_a > act_b
		var tot_a: int = int(a["total_in"])
		var tot_b: int = int(b["total_in"])
		if tot_a != tot_b:
			return tot_a > tot_b
		return String(a["item_id"]) < String(b["item_id"])
	)

	return {
		"total_in": sum_total_in,
		"in_per_min": sum_in_min,
		"out_per_min": sum_out_min,
		"rows": rows,
	}


func serialize() -> Dictionary:
	var totals_in: Dictionary = {}
	var totals_out: Dictionary = {}
	for item_id: StringName in _items:
		var stat: ItemStat = _items[item_id]
		if stat.total_in > 0:
			totals_in[String(item_id)] = stat.total_in
		if stat.total_out > 0:
			totals_out[String(item_id)] = stat.total_out
	return {
		"totals_in": totals_in,
		"totals_out": totals_out,
	}


func deserialize(data: Dictionary) -> bool:
	var raw_in: Variant = data.get("totals_in", {})
	var raw_out: Variant = data.get("totals_out", {})
	if not raw_in is Dictionary or not raw_out is Dictionary:
		return false
	_items.clear()
	_cursor = 0
	_second_accum = 0.0
	var dict_in := raw_in as Dictionary
	for k: Variant in dict_in:
		var v: Variant = dict_in[k]
		if not k is String or not v is int or int(v) < 0:
			_items.clear()
			return false
		var stat := _get_or_create(StringName(k as String))
		stat.total_in = int(v)
	var dict_out := raw_out as Dictionary
	for k: Variant in dict_out:
		var v: Variant = dict_out[k]
		if not k is String or not v is int or int(v) < 0:
			_items.clear()
			return false
		var stat := _get_or_create(StringName(k as String))
		stat.total_out = int(v)
	_save_dirty = false
	stats_changed.emit()
	return true


func _get_or_create(item_id: StringName) -> ItemStat:
	var stat: ItemStat = _items.get(item_id)
	if stat == null:
		stat = ItemStat.new()
		_items[item_id] = stat
	return stat


static func _sum_buckets(buckets: PackedInt32Array) -> int:
	var total := 0
	for i in range(buckets.size()):
		total += buckets[i]
	return total
