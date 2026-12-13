extends RefCounted
## 管理基地 30 格自动收料仓库、物品运输装置与物流中继站网络。
## 核心规则：
## 1. 运输装置与中继站仅在横平竖直方向匹配距离不超过当前等级上限（一级 5 格）且中间无阻挡节点的对象；
##    多个候选按「左 → 上 → 右 → 下」顺时针依次连接，拆除/重放可改变连接方案。
## 2. 运输装置最多连 2 根黑线、容量 10（含暂存与在途飞来）；中继站最多连 4 根、容量 20。
## 3. 在既有黑线中间新放物流节点会打断原黑线，并让受影响端全部重新匹配。
## 4. 全网按距离基地（3 格内跳数 = 0）的最少跳数做 BFS，物品严格从高跳数流向低跳数；
##    中继站以最小跳数邻边作为唯一加粗红色输出端，在途物品统一显示为白点。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const TerritorySystem = preload("res://scenes/chunk_world/territory_system.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")
const StructureCatalog = preload("res://scenes/chunk_world/structure_catalog.gd")

signal state_changed

const CELL_SIZE: float = float(Generator.CELL_SIZE)
const UNREACHABLE_HOPS: int = 1_000_000
const NO_CELL := Vector2i(2147483647, 2147483647)
## 按「左 → 上 → 右 → 下」顺时针排列的四个正交方向。
const DIRS_CW: Array[Vector2i] = [
	Vector2i(-1, 0),
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(0, 1),
]
const TIP_OFFSET_TRANSPORTER: float = -19.0
const TIP_OFFSET_RELAY: float = -25.0
## 白点的基准半径为 2 个逻辑像素。只影响线路上的物品，不改地面掉落物和入库吸收特效。
const TRANSIT_DOT_RADIUS_PX := 2.0
const LINE_SEGMENTS: int = 4
const BASE_ABSORB_INTERVAL: float = 0.20
const BASE_DROP_MIN_AGE: float = 0.45
const BASE_EJECTED_MIN_AGE: float = 0.25
const NODE_PICKUP_MIN_AGE: float = 0.50
const PLAYER_PRIORITY_RADIUS_PX: float = 40.0

# 节点保存的编号沿用对应建筑，存档不需要一份重复的编号表。
const NodeKind = StructureCatalog.Id

class LogisticsNode:
	var cell: Vector2i
	var kind: int
	var order_id: int
	var neighbors: Array[Vector2i] = []
	var stored_items: Array[ItemDefinition] = []
	var incoming_count: int = 0
	var hops: int = UNREACHABLE_HOPS
	var output_target: Vector2i = NO_CELL
	var send_cooldown: float = 0.0
	var pickup_cooldown: float = 0.0

	func max_connections() -> int:
		return 4 if kind == NodeKind.RELAY else 2

	func total_load() -> int:
		return stored_items.size() + incoming_count


class TransitItem:
	var from_cell: Vector2i
	var to_cell: Vector2i
	var item: ItemDefinition
	var progress: float = 0.0


var logistics_range_cells: int = 5:
	set(value):
		if logistics_range_cells != maxi(1, value):
			logistics_range_cells = maxi(1, value)
var transporter_capacity: int = 10
var relay_capacity: int = 20
var base_absorb_radius: int = 3:
	set(value):
		if base_absorb_radius != maxi(1, value):
			base_absorb_radius = maxi(1, value)
			_recompute_hops()
			_refresh_relay_outputs()
			_queue_redraw()
var logistics_travel_speed: float = 2.5
var logistics_send_interval: float = 0.35
var logistics_pickup_interval: float = 0.25
## 运输器吸取半径以逻辑地面格为单位，中继站继续使用周围 3×3。
var transporter_pickup_radius_cells: float = 2.0

var _lines_node: Node2D
var _projection: WorldProjection
var _drop_system: DropSystem
var _base_inventory: Inventory
var _player_inventory: Inventory
var _territory_system: TerritorySystem
var _local_ground_fn: Callable
var _is_cell_blocked_fn: Callable
var _player_ground_pos_fn: Callable
var _is_cell_active_fn: Callable

var _next_order_id: int = 1
var _nodes: Dictionary[Vector2i, LogisticsNode] = {}
var _transits: Array[TransitItem] = []
var _base_absorb_cooldown: float = 0.0
var _dirty_for_save: bool = false


func configure(
	lines_node: Node2D,
	projection: WorldProjection,
	drop_system: DropSystem,
	base_inventory: Inventory,
	player_inventory: Inventory,
	territory_system: TerritorySystem,
	local_ground_fn: Callable,
	is_cell_blocked_fn: Callable,
	player_ground_pos_fn: Callable,
	is_cell_active_fn: Callable = Callable()
) -> void:
	_lines_node = lines_node
	_projection = projection
	_drop_system = drop_system
	_base_inventory = base_inventory
	_player_inventory = player_inventory
	_territory_system = territory_system
	_local_ground_fn = local_ground_fn
	_is_cell_blocked_fn = is_cell_blocked_fn
	_player_ground_pos_fn = player_ground_pos_fn
	_is_cell_active_fn = is_cell_active_fn


## 分基地增减时重算全网到任意主/分基地的跳数与中继站输出端。
func on_bases_changed() -> void:
	_recompute_hops()
	_refresh_relay_outputs()
	_queue_redraw()


func has_node(cell: Vector2i) -> bool:
	return _nodes.has(cell)


func get_node_capacity(node: LogisticsNode) -> int:
	return maxi(1, relay_capacity if node.kind == NodeKind.RELAY else transporter_capacity)


func has_free_capacity(node: LogisticsNode) -> bool:
	return node.total_load() < get_node_capacity(node)


## 树场或采矿机优先把产物弹向紧邻的物流节点，包含斜邻。
## 只决定弹出落点，不预扣容量也不直接入网。玩家、基地和节点仍对同一份地面实体结算。
func pick_production_landing(footprint: Rect2i) -> Vector2i:
	var ring := footprint.grow(1)
	var best: LogisticsNode = null
	for y in range(ring.position.y, ring.end.y):
		for x in range(ring.position.x, ring.end.x):
			var cell := Vector2i(x, y)
			if footprint.has_point(cell):
				continue
			var node: LogisticsNode = _nodes.get(cell)
			if node == null:
				continue
			# 空位计入在途物品。容量条件相同时先选到基地跳数更少的节点。
			if best == null or (has_free_capacity(node) and not has_free_capacity(best)):
				best = node
			elif has_free_capacity(node) == has_free_capacity(best) and node.hops < best.hops:
				best = node

	# 返回生产建筑根格表示附近没有节点。全满时仍在收料区内落地，腾出空位后可继续收。
	if best == null:
		return footprint.position
	# 优先落在节点旁可走到的空格，且不超出生产建筑外圈。远处只查常驻节点表，
	# 避免离屏产出触发区块读盘。被完全围住时以节点所在格兜底。
	if _is_cell_active_fn.is_valid() and _is_cell_active_fn.call(footprint.position):
		for direction: Vector2i in DIRS_CW:
			var landing := best.cell + direction
			if ring.has_point(landing) and not footprint.has_point(landing) and not _is_cell_blocked_fn.call(landing):
				return landing
	return best.cell


func is_near_base(cell: Vector2i) -> bool:
	if _territory_system != null:
		return _territory_system.is_near_any_base(cell, base_absorb_radius)
	return get_base_absorb_rect().has_point(cell)


func get_base_absorb_rect() -> Rect2i:
	var r := maxi(1, base_absorb_radius)
	return Rect2i(
		Generator.BASE_FOOTPRINT.position - Vector2i.ONE * r,
		Generator.BASE_FOOTPRINT.size + Vector2i.ONE * (r * 2)
	)


## 注册玩家新放置的运输装置或中继站；同一区块反复卸载重进时保持原网络不断开。
func register_node(cell: Vector2i, structure_id: int) -> void:
	var kind := _kind_from_structure_id(structure_id)
	if kind == NodeKind.NONE:
		return
	var existing: LogisticsNode = _nodes.get(cell)
	if existing != null:
		if existing.kind == kind:
			return
		unregister_node(cell)

	# 1. 检测新放节点是否正好压在已有黑线上，若压住则打断原黑线并记录受影响端点。
	var affected: Array[Vector2i] = []
	for a_cell: Vector2i in _nodes.keys():
		var a_node: LogisticsNode = _nodes[a_cell]
		for b_cell: Vector2i in a_node.neighbors.duplicate():
			if a_cell >= b_cell:
				continue
			if _segment_strictly_contains(a_cell, b_cell, cell):
				var b_node: LogisticsNode = _nodes.get(b_cell)
				_break_edge_and_rescue_transits(a_node, b_node)
				if not affected.has(a_cell):
					affected.append(a_cell)
				if not affected.has(b_cell):
					affected.append(b_cell)

	# 2. 先重算当前断开图的可达跳数，帮助随后加入的中继站准确挑选输出端。
	_recompute_hops()

	var node := LogisticsNode.new()
	node.cell = cell
	node.kind = kind
	node.order_id = _next_order_id
	_next_order_id += 1
	_nodes[cell] = node

	# 3. 受打断的原端点按放置顺序优先重新匹配，再为新节点执行顺时针匹配。
	affected.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
		var np: LogisticsNode = _nodes.get(p)
		var nq: LogisticsNode = _nodes.get(q)
		return (np.order_id if np != null else 0) < (nq.order_id if nq != null else 0))
	for a_cell in affected:
		var affected_node: LogisticsNode = _nodes.get(a_cell)
		if affected_node != null:
			_match_node(affected_node)
	_match_node(node)

	_recompute_hops()
	_refresh_relay_outputs()
	_mark_changed()


## 玩家显式拆除物流节点时调用：掉落节点暂存与在途物品，断开邻边后让原邻居重新匹配。
func unregister_node(cell: Vector2i) -> void:
	var node: LogisticsNode = _nodes.get(cell)
	if node == null:
		return

	# 回收相关在途物品，保证绝不因拆建筑丢失已发出的货物。
	for i in range(_transits.size() - 1, -1, -1):
		var transit := _transits[i]
		if transit.from_cell == cell or transit.to_cell == cell:
			if transit.to_cell != cell:
				var dest: LogisticsNode = _nodes.get(transit.to_cell)
				if dest != null:
					dest.incoming_count = maxi(0, dest.incoming_count - 1)
			if _drop_system != null and transit.item != null:
				_drop_system.spawn_drop(cell, transit.item, 1)
			_transits.remove_at(i)

	if _drop_system != null and not node.stored_items.is_empty():
		var dropped_counts: Dictionary[StringName, Dictionary] = {}
		for item in node.stored_items:
			if item == null:
				continue
			if not dropped_counts.has(item.item_id):
				dropped_counts[item.item_id] = {"item": item, "amount": 0}
			dropped_counts[item.item_id]["amount"] += 1
		for entry in dropped_counts.values():
			_drop_system.spawn_drop(cell, entry["item"] as ItemDefinition, entry["amount"])

	var former_neighbors: Array[Vector2i] = node.neighbors.duplicate()
	for nb_cell in former_neighbors:
		var nb: LogisticsNode = _nodes.get(nb_cell)
		if nb != null:
			nb.neighbors.erase(cell)
	_nodes.erase(cell)

	former_neighbors.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
		var np: LogisticsNode = _nodes.get(p)
		var nq: LogisticsNode = _nodes.get(q)
		return (np.order_id if np != null else 0) < (nq.order_id if nq != null else 0))
	for nb_cell in former_neighbors:
		var nb: LogisticsNode = _nodes.get(nb_cell)
		if nb != null:
			_match_node(nb)

	_recompute_hops()
	_refresh_relay_outputs()
	_mark_changed()


func advance(delta: float) -> void:
	# 1. 对主基地与所有分基地周围 3 格内满足条件的掉落物发起向心吸引飞行特效（飞至最近基地中心后再入库消失）。
	_base_absorb_cooldown -= delta
	if _base_absorb_cooldown <= 0.0:
		_base_absorb_cooldown = BASE_ABSORB_INTERVAL
		if _drop_system != null and _base_inventory != null:
			var started := 0
			var rects: Array[Rect2i] = _territory_system.get_all_base_absorb_rects(base_absorb_radius) if _territory_system != null else [get_base_absorb_rect()]
			for rect: Rect2i in rects:
				var center_ground := _territory_system.nearest_base_ground_center(rect.get_center()) if _territory_system != null else Vector2.ZERO
				started += _drop_system.begin_base_absorb_in_rect(
					rect,
					BASE_DROP_MIN_AGE,
					BASE_EJECTED_MIN_AGE,
					center_ground,
					_base_inventory
				)
			if started > 0:
				_queue_redraw()

	# 2. 推进全部沿黑线飞行中的掉落物。
	var speed := maxf(0.25, logistics_travel_speed)
	var changed_items := false
	for i in range(_transits.size() - 1, -1, -1):
		var transit := _transits[i]
		var dist := float(maxi(1, absi(transit.to_cell.x - transit.from_cell.x) + absi(transit.to_cell.y - transit.from_cell.y)))
		transit.progress += (speed / dist) * delta
		if transit.progress >= 1.0:
			var dest: LogisticsNode = _nodes.get(transit.to_cell)
			if dest != null:
				dest.incoming_count = maxi(0, dest.incoming_count - 1)
				dest.stored_items.append(transit.item)
			elif _drop_system != null and transit.item != null:
				_drop_system.spawn_drop(transit.to_cell, transit.item, 1)
			_transits.remove_at(i)
			changed_items = true

	# 3. 运输器按地面圆形吸取。中继站保留原邻域，玩家装得下时两个节点都优先让行。
	var player_ground := Vector2(INF, INF)
	if _player_ground_pos_fn.is_valid():
		player_ground = _player_ground_pos_fn.call()
	var send_interval := maxf(0.08, logistics_send_interval)
	var pickup_interval := maxf(0.08, logistics_pickup_interval)
	for node: LogisticsNode in _nodes.values():
		node.pickup_cooldown -= delta
		if node.pickup_cooldown <= 0.0:
			node.pickup_cooldown = pickup_interval
			if _drop_system != null and has_free_capacity(node):
				var radius := transporter_pickup_radius_cells if node.kind == NodeKind.TRANSPORTER else 0.0
				var extent := maxi(1, ceili(radius))
				var pickup_rect := Rect2i(node.cell - Vector2i.ONE * extent, Vector2i.ONE * (2 * extent + 1))
				var picked := _drop_system.take_one_in_rect(
					pickup_rect,
					NODE_PICKUP_MIN_AGE,
					player_ground,
					PLAYER_PRIORITY_RADIUS_PX,
					_player_inventory,
					radius * CELL_SIZE
				)
				if picked != null:
					node.stored_items.append(picked)
					changed_items = true

		node.send_cooldown -= delta
		if node.send_cooldown <= 0.0:
			node.send_cooldown = send_interval
			if not node.stored_items.is_empty():
				if _try_dispatch_from(node):
					changed_items = true

	if changed_items:
		_dirty_for_save = true
	if _lines_node != null and (not _nodes.is_empty() or not _transits.is_empty()):
		_lines_node.queue_redraw()


func draw_logistics(canvas: Node2D) -> void:
	if _nodes.is_empty() and _transits.is_empty():
		return
	var scale_hint := 1.0
	var relay_outputs: Dictionary[Vector2i, Vector2i] = {}
	for node: LogisticsNode in _nodes.values():
		if node.kind == NodeKind.RELAY and node.output_target != NO_CELL:
			relay_outputs[node.cell] = node.output_target

	# 1. 绘制所有连接（两端均离屏时跳过）；中继站唯一输出端明显加粗加红（不画箭头）。
	for a_cell: Vector2i in _nodes:
		var a_node: LogisticsNode = _nodes[a_cell]
		var a_active: bool = not _is_cell_active_fn.is_valid() or bool(_is_cell_active_fn.call(a_cell))
		for b_cell: Vector2i in a_node.neighbors:
			if a_cell >= b_cell:
				continue
			if not a_active and not _is_cell_active_fn.call(b_cell):
				continue
			var b_node: LogisticsNode = _nodes.get(b_cell)
			if b_node == null:
				continue
			var a_is_out: bool = relay_outputs.has(a_cell) and relay_outputs[a_cell] == b_cell
			var b_is_out: bool = relay_outputs.has(b_cell) and relay_outputs[b_cell] == a_cell
			var is_relay_output: bool = a_is_out or b_is_out
			var p_from := _node_tip_view(a_node)
			var p_to := _node_tip_view(b_node)
			var mid_view := p_from.lerp(p_to, 0.5)
			scale_hint = _projection.drawn_scale_at(mid_view.y)
			if is_relay_output:
				var out_from := p_from if a_is_out else p_to
				var out_to := p_to if a_is_out else p_from
				_draw_projected_red_gradient(canvas, out_from, out_to, 1.45 * scale_hint, 4.2 * scale_hint)
			else:
				_draw_projected_segment(canvas, p_from, p_to, Color(0.07, 0.08, 0.11, 0.95), 2.2 * scale_hint)

	# 若中继站就在主/分基地 3 格内 (hops == 0)，绘制指向最近基地的短加粗红线（两侧渐变）。
	for node: LogisticsNode in _nodes.values():
		if node.kind == NodeKind.RELAY and node.hops == 0:
			if _is_cell_active_fn.is_valid() and not _is_cell_active_fn.call(node.cell):
				continue
			var p_from := _node_tip_view(node)
			var origin_local: Vector2 = _local_ground_fn.call(Vector2i.ZERO)
			var base_center_abs := _territory_system.nearest_base_ground_center(node.cell) if _territory_system != null else Vector2.ZERO
			var base_view := _projection.ground_to_view(origin_local + base_center_abs) + Vector2(0.0, -24.0)
			var p_to := p_from.lerp(base_view, clampf(26.0 / maxf(1.0, p_from.distance_to(base_view)), 0.0, 0.85))
			scale_hint = _projection.drawn_scale_at(p_from.y)
			_draw_projected_red_gradient(canvas, p_from, p_to, 1.35 * scale_hint, 3.9 * scale_hint)

	# 2. 普通线和中继输出线共用在途数据。白点同色且不透明，交叠结果与顺序无关，
	# 可以直接遍历，省去逐帧复制、排序和读取物品贴图。
	for transit: TransitItem in _transits:
		if _is_cell_active_fn.is_valid() and not _is_cell_active_fn.call(transit.from_cell) and not _is_cell_active_fn.call(transit.to_cell):
			continue
		var from_node: LogisticsNode = _nodes.get(transit.from_cell)
		var to_node: LogisticsNode = _nodes.get(transit.to_cell)
		if from_node == null or to_node == null or transit.item == null:
			continue
		var p_from := _node_tip_view(from_node)
		var p_to := _node_tip_view(to_node)
		var view_pos := p_from.lerp(p_to, clampf(transit.progress, 0.0, 1.0))
		var s := _projection.drawn_scale_at(view_pos.y)
		var draw_pos := _projection.project_drawn(view_pos)
		canvas.draw_circle(draw_pos, maxf(1.0, TRANSIT_DOT_RADIUS_PX * s), Color.WHITE)


## 悬停只显示连通性、容量和端口。F3 的目标格详情沿用完整路径、暂存和在途数据。
func get_node_debug_text(cell: Vector2i, compact: bool = false) -> String:
	var node: LogisticsNode = _nodes.get(cell)
	if node == null:
		return ""
	var cap := get_node_capacity(node)
	if compact:
		var state := "未连通基地" if node.hops >= UNREACHABLE_HOPS else "已连通基地"
		return "%s · 容量 %d/%d · 连接 %d/%d" % [
			state, node.total_load(), cap, node.neighbors.size(), node.max_connections()]
	var hop_text := "近基地(0跳)" if node.hops == 0 else ("未连通基地" if node.hops >= UNREACHABLE_HOPS else "%d跳" % node.hops)
	var load_text := "容量 %d/%d(存%d+飞%d)   连接 %d/%d" % [
		node.total_load(), cap, node.stored_items.size(), node.incoming_count,
		node.neighbors.size(), node.max_connections()]
	if node.kind == NodeKind.RELAY:
		var out_text := "直接向基地投递" if node.hops == 0 else (
			"输出→%s" % node.output_target if node.output_target != NO_CELL else "无可用输出")
		return "%s   %s   %s" % [hop_text, load_text, out_text]
	return "%s   %s" % [hop_text, load_text]


func pop_save_dirty() -> bool:
	var was_dirty := _dirty_for_save
	_dirty_for_save = false
	return was_dirty


func serialize() -> Dictionary:
	# 在途物品只遍历一次。按发货格分组，保留每个起点原有的发货顺序和存档字段。
	# 节点仍按原顺序写出，没有对应发货节点的旧记录与原算法一样不会写入。
	var outgoing: Dictionary[Vector2i, Array] = {}
	for transit in _transits:
		if transit.item == null:
			continue
		if not outgoing.has(transit.from_cell):
			outgoing[transit.from_cell] = []
		outgoing[transit.from_cell].append({
			"to": [transit.to_cell.x, transit.to_cell.y],
			"item": String(transit.item.item_id),
			"progress": transit.progress,
		})
	var serialized_nodes: Array = []
	for cell: Vector2i in _nodes:
		var node: LogisticsNode = _nodes[cell]
		var nb_arr: Array = []
		for nb in node.neighbors:
			nb_arr.append([nb.x, nb.y])
		var stored_arr: Array = []
		for item in node.stored_items:
			if item != null:
				stored_arr.append(String(item.item_id))
		serialized_nodes.append({
			"cell": [cell.x, cell.y],
			"kind": int(node.kind),
			"order_id": node.order_id,
			"neighbors": nb_arr,
			"stored": stored_arr,
			"transits": outgoing.get(cell, []),
		})
	return {"nodes": serialized_nodes, "next_order_id": _next_order_id}


func deserialize(data: Dictionary, resolve_item: Callable) -> bool:
	_nodes.clear()
	_transits.clear()
	_next_order_id = maxi(1, int(data.get("next_order_id", 1)))
	var raw_nodes: Variant = data.get("nodes", [])
	if not raw_nodes is Array:
		return false

	# 第一遍创建节点对象，校验基本字段格式。
	var pending_neighbors: Dictionary[Vector2i, Array] = {}
	var pending_transits: Dictionary[Vector2i, Array] = {}
	for raw_entry: Variant in raw_nodes:
		if not raw_entry is Dictionary:
			return false
		var entry := raw_entry as Dictionary
		var cell_arr: Variant = entry.get("cell")
		var kind_raw: Variant = entry.get("kind")
		var order_raw: Variant = entry.get("order_id")
		if not cell_arr is Array or cell_arr.size() != 2 or not kind_raw is int or not order_raw is int:
			return false
		var kind := _kind_from_structure_id(int(kind_raw))
		if kind == NodeKind.NONE:
			return false
		var node := LogisticsNode.new()
		node.cell = Vector2i(int(cell_arr[0]), int(cell_arr[1]))
		node.kind = kind
		node.order_id = int(order_raw)
		_next_order_id = maxi(_next_order_id, node.order_id + 1)

		var stored_raw: Variant = entry.get("stored", [])
		if not stored_raw is Array:
			return false
		for item_id_str: Variant in stored_raw:
			if not item_id_str is String:
				return false
			var def: ItemDefinition = resolve_item.call(StringName(item_id_str))
			if def != null:
				node.stored_items.append(def)

		_nodes[node.cell] = node
		pending_neighbors[node.cell] = entry.get("neighbors", []) as Array
		pending_transits[node.cell] = entry.get("transits", []) as Array

	# 第二遍恢复无向邻接和在途货物，并重新统计 incoming_count。
	for cell: Vector2i in _nodes:
		var node: LogisticsNode = _nodes[cell]
		for nb_raw: Variant in pending_neighbors[cell]:
			if not nb_raw is Array or nb_raw.size() != 2:
				continue
			var nb_cell := Vector2i(int(nb_raw[0]), int(nb_raw[1]))
			var nb_node: LogisticsNode = _nodes.get(nb_cell)
			if nb_node == null or nb_cell == cell:
				continue
			if not node.neighbors.has(nb_cell) and node.neighbors.size() < node.max_connections() and nb_node.neighbors.size() < nb_node.max_connections():
				node.neighbors.append(nb_cell)
				nb_node.neighbors.append(cell)

	for cell: Vector2i in _nodes:
		for tr_raw: Variant in pending_transits[cell]:
			if not tr_raw is Dictionary:
				continue
			var tr_entry := tr_raw as Dictionary
			var to_arr: Variant = tr_entry.get("to")
			var id_str: Variant = tr_entry.get("item")
			if not to_arr is Array or to_arr.size() != 2 or not id_str is String:
				continue
			var to_cell := Vector2i(int(to_arr[0]), int(to_arr[1]))
			var dest: LogisticsNode = _nodes.get(to_cell)
			var def: ItemDefinition = resolve_item.call(StringName(id_str))
			if dest == null or def == null:
				continue
			var transit := TransitItem.new()
			transit.from_cell = cell
			transit.to_cell = to_cell
			transit.item = def
			transit.progress = clampf(float(tr_entry.get("progress", 0.0)), 0.0, 0.99)
			dest.incoming_count += 1
			_transits.append(transit)

	_recompute_hops()
	_refresh_relay_outputs()
	_dirty_for_save = false
	_queue_redraw()
	return true


func _try_dispatch_from(node: LogisticsNode) -> bool:
	if node.stored_items.is_empty():
		return false
	# 1. 位于主/分基地 3 格内的装置直接朝最近基地中心投出掉落物（由基地自动吸收）。
	if node.hops == 0:
		var item: ItemDefinition = node.stored_items[0]
		node.stored_items.remove_at(0)
		if _drop_system != null and item != null:
			var target_center := _territory_system.nearest_base_ground_center(node.cell) if _territory_system != null else Vector2.ZERO
			var drop_cell := _pick_base_eject_cell(node.cell, target_center)
			var to_base := target_center - ((Vector2(drop_cell) + Vector2(0.5, 0.5)) * CELL_SIZE)
			_drop_system.spawn_directed_drop(drop_cell, item, to_base, true)
		return true

	if node.hops >= UNREACHABLE_HOPS:
		return false

	# 2. 中继站只向唯一输出端发货；普通运输装置向跳数更低的已连邻居发货。
	var target: LogisticsNode = null
	if node.kind == NodeKind.RELAY:
		if node.output_target != NO_CELL:
			var out_node: LogisticsNode = _nodes.get(node.output_target)
			if out_node != null and out_node.hops < node.hops and has_free_capacity(out_node):
				target = out_node
	else:
		var best_hops := node.hops
		var best_dir := 99
		for nb_cell in node.neighbors:
			var nb: LogisticsNode = _nodes.get(nb_cell)
			if nb == null or nb.hops >= node.hops or not has_free_capacity(nb):
				continue
			var dir_idx := _dir_order_index(nb.cell - node.cell)
			if nb.hops < best_hops or (nb.hops == best_hops and dir_idx < best_dir):
				best_hops = nb.hops
				best_dir = dir_idx
				target = nb

	if target == null:
		return false

	var shipped: ItemDefinition = node.stored_items[0]
	node.stored_items.remove_at(0)
	target.incoming_count += 1
	var transit := TransitItem.new()
	transit.from_cell = node.cell
	transit.to_cell = target.cell
	transit.item = shipped
	transit.progress = 0.0
	_transits.append(transit)
	return true


func _pick_base_eject_cell(from_cell: Vector2i, target_center_px: Vector2) -> Vector2i:
	var to_base := target_center_px - ((Vector2(from_cell) + Vector2(0.5, 0.5)) * CELL_SIZE)
	var step := Vector2i.ZERO
	if absf(to_base.x) >= absf(to_base.y):
		step.x = 1 if to_base.x > 0.0 else -1
	else:
		step.y = 1 if to_base.y > 0.0 else -1
	var preferred := from_cell + step
	if _is_cell_blocked_fn.is_valid() and not _is_cell_blocked_fn.call(preferred):
		return preferred
	return from_cell


## 升级只给空闲端口补线。已有连接、暂存物和在途物保持原样，按安装顺序竞争新端口。
func extend_reach(new_range: int) -> void:
	logistics_range_cells = new_range
	var ordered: Array[LogisticsNode] = []
	ordered.assign(_nodes.values())
	ordered.sort_custom(func(a: LogisticsNode, b: LogisticsNode) -> bool:
		return a.order_id < b.order_id)
	var connected := false
	for node in ordered:
		var before := node.neighbors.size()
		_match_node(node)
		if node.neighbors.size() > before:
			connected = true
	if connected:
		_recompute_hops()
		_refresh_relay_outputs()
		_mark_changed()


func _match_node(node: LogisticsNode) -> void:
	if node.neighbors.size() >= node.max_connections():
		return
	var candidates := _find_orthogonal_candidates(node.cell)

	# 中继站优先选择可连通基地且跳数最小的候选作为首个绑定对象（输出方向优先稳定）。
	if node.kind == NodeKind.RELAY:
		var best_cand: LogisticsNode = null
		var best_hops := UNREACHABLE_HOPS
		for cand_cell in candidates:
			var cand: LogisticsNode = _nodes.get(cand_cell)
			if cand == null or node.neighbors.has(cand_cell):
				continue
			if cand.neighbors.size() >= cand.max_connections():
				continue
			if cand.hops < best_hops:
				best_hops = cand.hops
				best_cand = cand
		if best_cand != null:
			_connect_nodes(node, best_cand)

	for cand_cell in candidates:
		if node.neighbors.size() >= node.max_connections():
			break
		if node.neighbors.has(cand_cell):
			continue
		var cand: LogisticsNode = _nodes.get(cand_cell)
		if cand == null or cand.neighbors.size() >= cand.max_connections():
			continue
		_connect_nodes(node, cand)


func _connect_nodes(a: LogisticsNode, b: LogisticsNode) -> void:
	if not a.neighbors.has(b.cell):
		a.neighbors.append(b.cell)
	if not b.neighbors.has(a.cell):
		b.neighbors.append(a.cell)


func _find_orthogonal_candidates(origin: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var max_dist := maxi(1, logistics_range_cells)
	# 等级无上限。稀疏管网直连距离很大时扫描实际节点，避免逐格探测大片空地。
	# 依旧只保留每个方向上最近的节点，包括满端口节点，不能穿过它连接更远的节点。
	if max_dist > _nodes.size():
		var nearest: Dictionary[int, int] = {}
		for cell: Vector2i in _nodes:
			var offset := cell - origin
			if offset == Vector2i.ZERO or (offset.x != 0 and offset.y != 0):
				continue
			var distance := absi(offset.x) + absi(offset.y)
			var index := _dir_order_index(offset)
			if distance <= max_dist and (not nearest.has(index) or distance < nearest[index]):
				nearest[index] = distance
		for i in range(DIRS_CW.size()):
			if nearest.has(i):
				result.append(origin + DIRS_CW[i] * nearest[i])
		return result
	for dir in DIRS_CW:
		for step in range(1, max_dist + 1):
			var probe := origin + dir * step
			if _nodes.has(probe):
				result.append(probe)
				break
	return result


func _break_edge_and_rescue_transits(a: LogisticsNode, b: LogisticsNode) -> void:
	a.neighbors.erase(b.cell)
	b.neighbors.erase(a.cell)
	for i in range(_transits.size() - 1, -1, -1):
		var transit := _transits[i]
		var match_ab := (transit.from_cell == a.cell and transit.to_cell == b.cell) or (transit.from_cell == b.cell and transit.to_cell == a.cell)
		if not match_ab:
			continue
		var src: LogisticsNode = _nodes.get(transit.from_cell)
		var dst: LogisticsNode = _nodes.get(transit.to_cell)
		if dst != null:
			dst.incoming_count = maxi(0, dst.incoming_count - 1)
		if src != null and transit.item != null:
			src.stored_items.append(transit.item)
		elif _drop_system != null and transit.item != null:
			_drop_system.spawn_drop(transit.from_cell, transit.item, 1)
		_transits.remove_at(i)


func _recompute_hops() -> void:
	var queue: Array[Vector2i] = []
	for cell: Vector2i in _nodes:
		var node: LogisticsNode = _nodes[cell]
		if is_near_base(cell):
			node.hops = 0
			queue.append(cell)
		else:
			node.hops = UNREACHABLE_HOPS

	var head := 0
	while head < queue.size():
		var cur_cell := queue[head]
		head += 1
		var cur_node: LogisticsNode = _nodes[cur_cell]
		for nb_cell in cur_node.neighbors:
			var nb: LogisticsNode = _nodes.get(nb_cell)
			if nb != null and nb.hops > cur_node.hops + 1:
				nb.hops = cur_node.hops + 1
				queue.append(nb_cell)


func _refresh_relay_outputs() -> void:
	for node: LogisticsNode in _nodes.values():
		if node.kind != NodeKind.RELAY or node.hops == 0 or node.hops >= UNREACHABLE_HOPS:
			node.output_target = NO_CELL
			continue
		var best_target := NO_CELL
		var best_hops := node.hops
		var best_dir := 99
		for nb_cell in node.neighbors:
			var nb: LogisticsNode = _nodes.get(nb_cell)
			if nb == null or nb.hops >= node.hops:
				continue
			var dir_idx := _dir_order_index(nb_cell - node.cell)
			if nb.hops < best_hops or (nb.hops == best_hops and dir_idx < best_dir):
				best_hops = nb.hops
				best_dir = dir_idx
				best_target = nb_cell
		node.output_target = best_target


func _segment_strictly_contains(a: Vector2i, b: Vector2i, p: Vector2i) -> bool:
	if p == a or p == b:
		return false
	if a.x == b.x and p.x == a.x:
		return p.y > mini(a.y, b.y) and p.y < maxi(a.y, b.y)
	if a.y == b.y and p.y == a.y:
		return p.x > mini(a.x, b.x) and p.x < maxi(a.x, b.x)
	return false


func _dir_order_index(delta: Vector2i) -> int:
	if delta.x < 0:
		return 0
	if delta.y < 0:
		return 1
	if delta.x > 0:
		return 2
	if delta.y > 0:
		return 3
	return 99


func _node_tip_view(node: LogisticsNode) -> Vector2:
	var ground_center: Vector2 = _local_ground_fn.call(node.cell) + Vector2.ONE * CELL_SIZE * 0.5
	var base_view := _projection.ground_to_view(ground_center)
	var offset_y := TIP_OFFSET_RELAY if node.kind == NodeKind.RELAY else TIP_OFFSET_TRANSPORTER
	return base_view + Vector2(0.0, offset_y)


func _draw_projected_segment(canvas: Node2D, from_view: Vector2, to_view: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in range(LINE_SEGMENTS + 1):
		var t := float(i) / float(LINE_SEGMENTS)
		points.append(_projection.project_drawn(from_view.lerp(to_view, t)))
	canvas.draw_polyline(points, color, maxf(1.0, width), false)


func _draw_projected_red_gradient(canvas: Node2D, from_view: Vector2, to_view: Vector2, core_half_w: float, outer_half_w: float) -> void:
	var points := PackedVector2Array()
	for i in range(LINE_SEGMENTS + 1):
		var t := float(i) / float(LINE_SEGMENTS)
		points.append(_projection.project_drawn(from_view.lerp(to_view, t)))
	draw_red_gradient_polyline(canvas, points, core_half_w, outer_half_w)


## 绘制中心亮红、向线身左右两侧平滑羽化渐隐至透明的多边形渐变线（世界场景与大地图共用）。
static func draw_red_gradient_polyline(canvas: CanvasItem, points: PackedVector2Array, core_half_w: float, outer_half_w: float) -> void:
	var count := points.size()
	if count < 2:
		return
	var outer := maxf(outer_half_w, core_half_w + 0.5)
	var normals: Array[Vector2] = []
	normals.resize(count)
	var fallback_tan := Vector2.RIGHT
	for i in range(count):
		var tangent := Vector2.ZERO
		if i == 0:
			tangent = points[1] - points[0]
		elif i == count - 1:
			tangent = points[count - 1] - points[count - 2]
		else:
			tangent = points[i + 1] - points[i - 1]
		if tangent.length_squared() <= 0.0001:
			tangent = fallback_tan
		else:
			tangent = tangent.normalized()
			fallback_tan = tangent
		normals[i] = Vector2(-tangent.y, tangent.x)

	var offsets: Array[float] = [-outer, -core_half_w, 0.0, core_half_w, outer]
	var colors: Array[Color] = [
		Color(0.96, 0.14, 0.12, 0.0),
		Color(0.96, 0.22, 0.18, 0.90),
		Color(1.00, 0.44, 0.34, 0.98),
		Color(0.96, 0.22, 0.18, 0.90),
		Color(0.96, 0.14, 0.12, 0.0),
	]
	for i in range(count - 1):
		if points[i].distance_squared_to(points[i + 1]) <= 0.01:
			continue
		var p0 := points[i]
		var p1 := points[i + 1]
		var n0 := normals[i]
		var n1 := normals[i + 1]
		for band in range(4):
			var quad := PackedVector2Array([
				p0 + n0 * offsets[band],
				p1 + n1 * offsets[band],
				p1 + n1 * offsets[band + 1],
				p0 + n0 * offsets[band + 1],
			])
			var quad_cols := PackedColorArray([
				colors[band],
				colors[band],
				colors[band + 1],
				colors[band + 1],
			])
			canvas.draw_polygon(quad, quad_cols)


## 返回全图已登记物流节点、连线（含中继输出红线标记与基地 3 格内投递线）的只读快照，零磁盘读取。
func get_map_network_snapshot() -> Dictionary:
	var relay_outputs: Dictionary[Vector2i, Vector2i] = {}
	var node_list: Array[Dictionary] = []
	for node: LogisticsNode in _nodes.values():
		var is_relay := node.kind == NodeKind.RELAY
		if is_relay and node.output_target != NO_CELL:
			relay_outputs[node.cell] = node.output_target
		node_list.append({
			"cell": node.cell,
			"pos": Vector2(node.cell) + Vector2(0.5, 0.5),
			"is_relay": is_relay,
			"hops": node.hops,
		})

	var edge_list: Array[Dictionary] = []
	for a_cell: Vector2i in _nodes:
		var a_node: LogisticsNode = _nodes[a_cell]
		for b_cell: Vector2i in a_node.neighbors:
			if a_cell >= b_cell or not _nodes.has(b_cell):
				continue
			var a_out := relay_outputs.has(a_cell) and relay_outputs[a_cell] == b_cell
			var b_out := relay_outputs.has(b_cell) and relay_outputs[b_cell] == a_cell
			var p_from := Vector2(a_cell) + Vector2(0.5, 0.5)
			var p_to := Vector2(b_cell) + Vector2(0.5, 0.5)
			edge_list.append({
				"from_cell": a_cell,
				"to_cell": b_cell,
				"from": p_from,
				"to": p_to,
				"is_red": a_out or b_out,
			})

	for node: LogisticsNode in _nodes.values():
		if node.kind == NodeKind.RELAY and node.hops == 0:
			var p_start := Vector2(node.cell) + Vector2(0.5, 0.5)
			var base_center_cell := (_territory_system.nearest_base_ground_center(node.cell) / CELL_SIZE) if _territory_system != null else Vector2.ZERO
			var dist := p_start.distance_to(base_center_cell)
			var p_end := p_start.lerp(base_center_cell, clampf(1.2 / maxf(0.1, dist), 0.0, 0.85))
			var base_cell := Vector2i(floori(base_center_cell.x), floori(base_center_cell.y))
			edge_list.append({
				"from_cell": node.cell,
				"to_cell": base_cell,
				"from": p_start,
				"to": p_end,
				"is_red": true,
			})
	return {"nodes": node_list, "edges": edge_list}


func _mark_changed() -> void:
	_dirty_for_save = true
	_queue_redraw()
	state_changed.emit()


func _queue_redraw() -> void:
	if _lines_node != null:
		_lines_node.queue_redraw()


static func _kind_from_structure_id(structure_id: int) -> int:
	match structure_id:
		NodeKind.TRANSPORTER:
			return NodeKind.TRANSPORTER
		NodeKind.RELAY:
			return NodeKind.RELAY
		_:
			return NodeKind.NONE
