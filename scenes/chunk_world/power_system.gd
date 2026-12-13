extends RefCounted
## 管理电力网络图（发电机、特斯拉中继、初级开采器）、容量分配与动态电流电弧绘制。
## 以发电机和特斯拉装置组成无向连通图（一级半径 8 格），每台发电机一级提供 5 个耗电名额。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const TerritorySystem = preload("res://scenes/chunk_world/territory_system.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const ChunkSave = preload("res://scenes/chunk_world/chunk_save.gd")
const StructureCatalog = preload("res://scenes/chunk_world/structure_catalog.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const COPPER_ITEM = preload("res://assets/items/copper.tres")
const STONE_ITEM = preload("res://assets/items/stone.tres")

signal state_changed
signal network_rebuilt

const CELL_SIZE: float = float(Generator.CELL_SIZE)
const TIP_OFFSET_EXTRACTOR: float = -26.0
const TIP_OFFSET_GENERATOR: float = -28.0
const TIP_OFFSET_TESLA: float = -84.0
const TIP_OFFSET_TREE_FARM: float = -22.0
const TIP_OFFSET_FACTORY: float = -34.0
const TIP_OFFSET_WATCHTOWER: float = -54.0
const ARC_SEGMENTS: int = 6

# 供电节点的类型和占地沿用建筑目录，电力存档复用同一组稳定编号。
const NodeKind = StructureCatalog.Id

class PowerNode:
	var cell: Vector2i
	var kind: int
	var order_id: int
	var powered: bool = false
	var progress: float = 0.0
	var component_used: int = 0
	var component_capacity: int = 0


class ArcEdge:
	var from_cell: Vector2i
	var to_cell: Vector2i
	var from_kind: int
	var to_kind: int
	var powered: bool = true


class _MstEdge:
	var idx_a: int
	var idx_b: int
	var dist_sq: float
	var min_cell: Vector2i
	var max_cell: Vector2i


## 两项共用 apply_specs 入口，以免升级过程中先按旧容量切断设备、再按新容量重连。
var power_range_cells: float = 8.0
var generator_capacity: int = 5
## 一批只抽一次矿种，升级改变整批数量，保持出矿概率、间隔与落点规则。
var extractor_output := 1
var extractor_interval: float = 6.0
## 初级开采器产出铜矿的概率（默认 1/3 产铜、2/3 产石头），可通过 Inspector 调整。
var extractor_copper_chance: float = 1.0 / 3.0

var _power_arcs_node: Node2D
var _projection: WorldProjection
var _drop_system: DropSystem
var _local_ground_fn: Callable
var _is_cell_blocked_fn: Callable
var _is_cell_active_fn: Callable

var _next_order_id: int = 1
var _nodes: Dictionary[Vector2i, PowerNode] = {}
var _active_edges: Array[ArcEdge] = []
## 仅记录本轮分配成功的「用电设备根格 → 实际供电特斯拉根格」。这张表只供地面白线使用，
## 不加入骨干最小生成树、地图电弧或存档，读档后由供电结果重新推导。
var _supply_sources: Dictionary[Vector2i, Vector2i] = {}
var _arc_time: float = 0.0
var _save_dirty := false
## 历史区块损坏须停下读档，候选索引写入失败则可保留当前游标等待玩家重试。
var last_restore_write_failed := false

# 用绝对格坐标恢复逻辑设备。此队列只持有区块坐标，读过的远处区块不会常驻内存。
var _territory_system: TerritorySystem
var _restore_save: ChunkSave
var _restore_queue: Array[Vector2i] = []
var _restore_cursor := 0
var _restore_legacy := false
var _restore_running := false
var _restore_previous: Dictionary[Vector2i, PowerNode] = {}
var _restore_first_order := 1


func configure(
	power_arcs_node: Node2D,
	projection: WorldProjection,
	drop_system: DropSystem,
	local_ground_fn: Callable,
	is_cell_blocked_fn: Callable,
	territory_system: TerritorySystem,
	is_cell_active_fn: Callable = Callable()
) -> void:
	_power_arcs_node = power_arcs_node
	_projection = projection
	_drop_system = drop_system
	_local_ground_fn = local_ground_fn
	_is_cell_blocked_fn = is_cell_blocked_fn
	_territory_system = territory_system
	_is_cell_active_fn = is_cell_active_fn


## 建筑占地和存档索引使用同一个设备分类，新增耗电设备时不必另外更新一份索引类型表。
static func supports_structure(structure_id: int) -> bool:
	return _kind_from_structure_id(structure_id) != NodeKind.NONE


## 读档先取上次保存的顺序和开采进度，等分帧扫描核实建筑后再启用供电模拟。
## 旧档没有安装顺序记录，用区块坐标、格号顺序做确定的补序。扫描中建的新设备排在旧设备之后。
func begin_restore(save: ChunkSave, state: Dictionary) -> Error:
	_restore_save = save
	_restore_legacy = state.is_empty()
	if not _restore_legacy and not _read_previous_state(state):
		save.last_code = ERR_FILE_CORRUPT
		save.last_error = "电力快照内容无效（power.save）"
		return save.last_code
	_restore_queue = save.list_power_restore_chunks(_restore_legacy)
	if save.last_code != OK:
		return save.last_code
	_restore_first_order = _next_order_id
	_next_order_id += _restore_queue.size() * Generator.SIDE * Generator.SIDE
	_restore_cursor = 0
	_restore_running = not _restore_queue.is_empty()
	if not _restore_running:
		_finish_restore()
	return OK


## 一帧只检查少量候选块。使用当前数据窗口优先复用的区块，避免玩家在扫描中建造时读到旧副本。
## 只认可根格，跨区块的 2×2 建筑不会增加额外供电节点。空候选块和旧快照里的已拆除设备自然忽略。
func advance_restore(max_chunks: int, cached_chunk: Callable, find_roots: Callable) -> Error:
	last_restore_write_failed = false
	if not _restore_running:
		return OK
	for _i in range(maxi(max_chunks, 1)):
		var coordinate := _restore_queue[_restore_cursor]
		var chunk: Generator.Chunk = cached_chunk.call(coordinate)
		if chunk == null:
			chunk = _restore_save.read_chunk(coordinate)
			if _restore_save.last_code != OK:
				return _restore_save.last_code
		if chunk != null:
			var roots: Dictionary[Vector2i, int] = find_roots.call(chunk)
			if _restore_legacy and not roots.is_empty() and _restore_save.note_power_chunk(coordinate) != OK:
				last_restore_write_failed = true
				return _restore_save.last_code
			for cell: Vector2i in roots:
				if _nodes.has(cell):
					continue
				var kind := _kind_from_structure_id(roots[cell])
				var previous: PowerNode = _restore_previous.get(cell)
				if previous != null and previous.kind == kind:
					_nodes[cell] = previous
				else:
					var local := cell - chunk.origin
					var order := _restore_first_order + ((_restore_cursor * Generator.SIDE + local.y) * Generator.SIDE + local.x)
					_nodes[cell] = _make_node(cell, kind, order)
		_restore_cursor += 1
		if _restore_cursor == _restore_queue.size():
			_finish_restore()
			break
	return OK


func is_restore_complete() -> bool:
	return not _restore_running


func _finish_restore() -> void:
	_restore_running = false
	_restore_queue.clear()
	_restore_previous.clear()
	# 回收未用的安装顺序区间，避免反复打开世界时仅因扫描候选就推进计数器。
	_next_order_id = _restore_first_order
	for node: PowerNode in _nodes.values():
		_next_order_id = maxi(_next_order_id, node.order_id + 1)
	_rebuild_network()
	_save_dirty = true


func serialize() -> Dictionary:
	var entries: Array[Dictionary] = []
	for node: PowerNode in _nodes.values():
		entries.append({"cell": node.cell, "kind": int(node.kind), "order": node.order_id, "progress": node.progress})
	return {"nodes": entries, "next_order_id": _next_order_id}


func pop_save_dirty() -> bool:
	var dirty := _save_dirty
	_save_dirty = false
	return dirty


func _read_previous_state(state: Dictionary) -> bool:
	var entries: Variant = state.get("nodes")
	var next_order: Variant = state.get("next_order_id")
	if not entries is Array or not next_order is int or next_order < 1:
		return false
	_next_order_id = next_order
	for entry: Variant in entries:
		if not entry is Dictionary:
			return false
		var cell: Variant = entry.get("cell")
		var raw_kind: Variant = entry.get("kind")
		var order: Variant = entry.get("order")
		var progress: Variant = entry.get("progress")
		if not cell is Vector2i or not raw_kind is int or not order is int or order < 1 or order >= _next_order_id:
			return false
		if not progress is float or not is_finite(progress) or progress < 0.0:
			return false
		# 旧电力快照可能含机枪节点。这里跳过，弹药和炮头仍由工厂存档恢复。
		if raw_kind == NodeKind.MACHINE_GUN:
			continue
		var kind := _kind_from_structure_id(raw_kind)
		if kind == NodeKind.NONE or _restore_previous.has(cell):
			return false
		var node := _make_node(cell, kind, order)
		node.progress = progress
		_restore_previous[cell] = node
	return true


static func _make_node(cell: Vector2i, kind: int, order: int) -> PowerNode:
	var node := PowerNode.new()
	node.cell = cell
	node.kind = kind
	node.order_id = order
	return node


func register_node(cell: Vector2i, structure_id: int) -> void:
	var kind := _kind_from_structure_id(structure_id)
	if kind == NodeKind.NONE:
		return
	var existing: PowerNode = _nodes.get(cell)
	if existing != null:
		if existing.kind == kind:
			return
		_nodes.erase(cell)
	var node := _make_node(cell, kind, _next_order_id)
	_next_order_id += 1
	_nodes[cell] = node
	_on_topology_changed()


func unregister_node(cell: Vector2i) -> void:
	if not _nodes.erase(cell):
		return
	_on_topology_changed()


func _on_topology_changed() -> void:
	# 显式建造和拆除才触发拓扑变化。恢复时统一重算，避免只发现部分设备就错误分配供电名额。
	if is_restore_complete():
		_rebuild_network()
		_save_dirty = true
		state_changed.emit()


## 领土变动时重新分配供电。停机的设备保留注册和排序，不占电力名额也不清除生产进度。
func on_territory_changed() -> void:
	if is_restore_complete():
		_rebuild_network()


func is_outside_operating_area(cell: Vector2i) -> bool:
	var node: PowerNode = _nodes.get(cell)
	return node != null and _territory_system != null and not _territory_system.allows_device_operation(cell, node.kind)


## 同一类别同时改变距离和容量，只在两者都写完后重算一次骨干和用电分配。
func apply_specs(radius: float, capacity: int) -> void:
	if is_equal_approx(power_range_cells, radius) and capacity == generator_capacity:
		return
	power_range_cells = radius
	generator_capacity = capacity
	if is_restore_complete():
		_rebuild_network()


func advance(delta: float) -> void:
	if _restore_running:
		return
	_arc_time += delta
	if _power_arcs_node != null and (not _active_edges.is_empty() or _power_arcs_node.visible):
		if not _active_edges.is_empty():
			_power_arcs_node.queue_redraw()
	var interval := maxf(0.5, extractor_interval)
	for node: PowerNode in _nodes.values():
		if node.kind != NodeKind.EXTRACTOR:
			continue
		if not node.powered:
			if node.progress > 0.0:
				node.progress = 0.0
				_save_dirty = true
			continue
		node.progress += delta
		if node.progress >= interval:
			node.progress -= interval
			# 自动存档以生产事件为界，避免只因每帧积累小数进度就不停重写整个电网快照。
			# 玩家手动保存或正常退出时仍直接读取此刻的精确进度。
			_save_dirty = true
			var output_cell := _pick_output_cell(node.cell)
			var drop_item := (COPPER_ITEM as ItemDefinition) if randf() < extractor_copper_chance else (STONE_ITEM as ItemDefinition)
			_drop_system.spawn_production_drop(Rect2i(node.cell, Vector2i.ONE), output_cell, drop_item, extractor_output)


func is_powered(cell: Vector2i) -> bool:
	var node: PowerNode = _nodes.get(cell)
	return node != null and node.powered


## 返回全图已登记电网节点与输电/供电连线的只读逻辑坐标快照（供大地图绘制，零磁盘读取）。
func get_map_network_snapshot() -> Dictionary:
	var node_list: Array[Dictionary] = []
	for node: PowerNode in _nodes.values():
		node_list.append({
			"cell": node.cell,
			"pos": _node_center_cells(node.cell, node.kind),
			"kind": node.kind,
			"powered": node.powered,
		})
	var edge_list: Array[Dictionary] = []
	for edge: ArcEdge in _active_edges:
		edge_list.append({
			"from_cell": edge.from_cell,
			"to_cell": edge.to_cell,
			"from": _node_center_cells(edge.from_cell, edge.from_kind),
			"to": _node_center_cells(edge.to_cell, edge.to_kind),
			"powered": edge.powered,
		})
	return {"nodes": node_list, "edges": edge_list}


func has_supply_wires() -> bool:
	return not _supply_sources.is_empty()


## 复用地面布线层。先以实际占地中心换算到局部地面，再做与地表相同的压缩和透视。
## 直接连接两端，不走工厂的避障路径。暗色细边让白线在雪地和浅色地板上也清楚。
func draw_supply_wires(canvas: Node2D) -> void:
	for cell: Vector2i in _supply_sources:
		var source := _supply_sources[cell]
		if _is_cell_active_fn.is_valid() and not _is_cell_active_fn.call(source) and not _is_cell_active_fn.call(cell):
			continue
		var start := _ground_wire_point(source, NodeKind.TESLA_COIL)
		var end := _ground_wire_point(cell, _nodes[cell].kind)
		canvas.draw_line(start, end, Color(0.07, 0.09, 0.12, 0.42), 2.5, true)
		canvas.draw_line(start, end, Color(1.0, 1.0, 1.0, 0.94), 1.15, true)


func _ground_wire_point(cell: Vector2i, kind: int) -> Vector2:
	var corner: Vector2 = _local_ground_fn.call(cell)
	var center := corner + Vector2(StructureCatalog.footprint_size(kind)) * (CELL_SIZE * 0.5)
	return _projection.project_drawn(_projection.ground_to_view(center))


func draw_power_arcs(canvas: Node2D) -> void:
	if _active_edges.is_empty():
		return
	var tick := floori(_arc_time * 18.0)
	for edge_idx in range(_active_edges.size()):
		var edge := _active_edges[edge_idx]
		# 电网始终推进；两端都没有视图的线段不提交绘制，避免远处网络给当前帧增加图元。
		if _is_cell_active_fn.is_valid() and not _is_cell_active_fn.call(edge.from_cell) and not _is_cell_active_fn.call(edge.to_cell):
			continue
		var p0 := _endpoint_view(edge.from_cell, edge.from_kind)
		var p1 := _endpoint_view(edge.to_cell, edge.to_kind)
		if edge.powered:
			var points := _build_bolt_points(p0, p1, tick + edge_idx * 31)
			canvas.draw_polyline(points, Color(0.18, 0.78, 1.0, 0.34), 3.4, true)
			canvas.draw_polyline(points, Color(0.78, 0.97, 1.0, 0.94), 1.3, true)
			canvas.draw_circle(p0, 2.2, Color(0.45, 0.92, 1.0, 0.85))
			canvas.draw_circle(p1, 2.2, Color(0.45, 0.92, 1.0, 0.85))
		else:
			# 未接入发电机的骨干最小生成树以暗淡静态青灰细线提示拓扑结构，不渲染电弧抖动。
			canvas.draw_line(p0, p1, Color(0.16, 0.26, 0.34, 0.45), 2.2, true)
			canvas.draw_line(p0, p1, Color(0.42, 0.58, 0.68, 0.72), 1.0, true)
			canvas.draw_circle(p0, 1.6, Color(0.38, 0.56, 0.68, 0.70))
			canvas.draw_circle(p1, 1.6, Color(0.38, 0.56, 0.68, 0.70))


func get_node_debug_text(cell: Vector2i) -> String:
	var node: PowerNode = _nodes.get(cell)
	if node == null:
		return ""
	if is_outside_operating_area(cell):
		return "领土外 · 停机"
	match node.kind:
		NodeKind.GENERATOR:
			return "负载 %d/%d" % [node.component_used, node.component_capacity]
		NodeKind.TESLA_COIL:
			if node.component_capacity > 0:
				return "已联网 %d/%d · 半径 %.1f 格" % [node.component_used, node.component_capacity, power_range_cells]
			return "未接入发电机 · 半径 %.1f 格" % power_range_cells
		NodeKind.EXTRACTOR:
			if node.powered:
				var pct := clampi(roundi(node.progress / maxf(0.5, extractor_interval) * 100.0), 0, 100)
				return "运行 %d%% · 电网 %d/%d" % [pct, node.component_used, node.component_capacity]
			return "未通电"
		NodeKind.TREE_FARM:
			if node.powered:
				return "已通电 %d/%d" % [node.component_used, node.component_capacity]
			return "未通电"
		NodeKind.BULLET_FACTORY:
			if node.powered:
				return "已通电 %d/%d" % [node.component_used, node.component_capacity]
			return "未通电"
		NodeKind.BRICK_FACTORY:
			if node.powered:
				return "已通电 %d/%d" % [node.component_used, node.component_capacity]
			return "未通电"
		NodeKind.WATCHTOWER:
			if node.powered:
				return "已通电 %d/%d" % [node.component_used, node.component_capacity]
			return "未通电"
		_:
			return ""


## 返回全部已通电哨塔的世界格坐标，供昼夜照明、大地图监控框与受击告警校验使用。
func get_powered_watchtower_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for node: PowerNode in _nodes.values():
		if node.kind == NodeKind.WATCHTOWER and node.powered:
			result.append(node.cell)
	result.sort()
	return result


## 判断指定格是否处于任意一座已通电哨塔的管辖范围内（默认 2×2 区块 = 32×32 格）。
func is_cell_in_watchtower_range(cell: Vector2i, chunks_side: int = 2) -> bool:
	var side_cells := maxi(1, chunks_side) * Generator.SIDE
	@warning_ignore("integer_division")
	var half := side_cells / 2
	for node: PowerNode in _nodes.values():
		if node.kind != NodeKind.WATCHTOWER or not node.powered:
			continue
		var rect := Rect2i(node.cell - Vector2i(half, half), Vector2i(side_cells, side_cells))
		if rect.has_point(cell):
			return true
	return false


## 对全部发电机与特斯拉中继按欧氏距离构造全局 Kruskal 最小生成树（无环且覆盖未通电分量），
## 再为含发电机的连通分量内位于特斯拉供电半径内的耗电设备按安装顺序无线分配供电名额（特斯拉与设备之间不绘制电弧）。
func _rebuild_network() -> void:
	_active_edges.clear()
	_supply_sources.clear()
	var backbones: Array[PowerNode] = []
	var extractors: Array[PowerNode] = []
	for node: PowerNode in _nodes.values():
		node.powered = false
		node.component_used = 0
		node.component_capacity = 0
		if _is_backbone_kind(node.kind):
			backbones.append(node)
		elif _is_consumer_kind(node.kind) and not is_outside_operating_area(node.cell):
			extractors.append(node)

	# 骨干节点按格坐标排定确定性下标，保证等距候选边与 MST 形态在每次重算间完全一致。
	backbones.sort_custom(func(a: PowerNode, b: PowerNode) -> bool:
		return a.cell < b.cell)
	# 耗电设备优先按放入顺序 order_id、其次按坐标排序，保证电网满载时已供电设备不跳变。
	extractors.sort_custom(func(a: PowerNode, b: PowerNode) -> bool:
		if a.order_id != b.order_id:
			return a.order_id < b.order_id
		return a.cell < b.cell)

	var range_sq := power_range_cells * power_range_cells
	var backbone_count := backbones.size()
	var candidates: Array[_MstEdge] = []
	for i in range(backbone_count):
		var a := backbones[i]
		for j in range(i + 1, backbone_count):
			var b := backbones[j]
			if not _can_backbone_pair(a, b):
				continue
			var d_sq := _dist_sq(a.cell, b.cell)
			if d_sq > range_sq:
				continue
			var cand := _MstEdge.new()
			cand.idx_a = i
			cand.idx_b = j
			cand.dist_sq = d_sq
			cand.min_cell = a.cell if a.cell < b.cell else b.cell
			cand.max_cell = b.cell if a.cell < b.cell else a.cell
			candidates.append(cand)

	candidates.sort_custom(func(ea: _MstEdge, eb: _MstEdge) -> bool:
		if not is_equal_approx(ea.dist_sq, eb.dist_sq):
			return ea.dist_sq < eb.dist_sq
		if ea.min_cell != eb.min_cell:
			return ea.min_cell < eb.min_cell
		return ea.max_cell < eb.max_cell)

	# 标准并查集（路径压缩）：无论分量是否接通发电机，都只保留连接不同连通分量的最短无环边。
	var parent: Array[int] = []
	parent.resize(backbone_count)
	for i in range(backbone_count):
		parent[i] = i

	var mst_edges: Array[_MstEdge] = []
	for cand in candidates:
		var ra := _dsu_find(parent, cand.idx_a)
		var rb := _dsu_find(parent, cand.idx_b)
		if ra != rb:
			parent[rb] = ra
			mst_edges.append(cand)

	var comp_nodes: Dictionary[int, Array] = {}
	var comp_roots: Array[int] = []
	var node_roots: Array[int] = []
	node_roots.resize(backbone_count)
	for i in range(backbone_count):
		var root := _dsu_find(parent, i)
		node_roots[i] = root
		if not comp_nodes.has(root):
			comp_nodes[root] = []
			comp_roots.append(root)
		var members: Array = comp_nodes[root]
		members.append(backbones[i])

	var comp_powered: Dictionary[int, bool] = {}
	var powered_extractors: Dictionary[Vector2i, bool] = {}

	for root in comp_roots:
		var members: Array = comp_nodes[root]
		var generators: Array[PowerNode] = []
		var teslas: Array[PowerNode] = []
		for member_v: Variant in members:
			var member: PowerNode = member_v
			if member.kind == NodeKind.GENERATOR:
				generators.append(member)
			else:
				teslas.append(member)
		var has_gen := not generators.is_empty()
		comp_powered[root] = has_gen
		if not has_gen:
			continue

		var total_capacity := generators.size() * maxi(0, generator_capacity)
		for member_v: Variant in members:
			var member: PowerNode = member_v
			member.powered = true

		# 仍按安装顺序分配名额。只在成功分配时记录本分量内的最近特斯拉，
		# 避免把设备画到更近但断电、满载或属于另一电网的装置上。
		var used := 0
		var comp_extractors: Array[PowerNode] = []
		for ext in extractors:
			if used >= total_capacity:
				break
			if powered_extractors.has(ext.cell):
				continue
			var nearest_tesla: PowerNode = null
			var best_dist := range_sq + 0.001
			for tesla in teslas:
				var d := _node_dist_sq(tesla, ext)
				if d <= range_sq and d < best_dist:
					best_dist = d
					nearest_tesla = tesla
			if nearest_tesla != null:
				ext.powered = true
				_supply_sources[ext.cell] = nearest_tesla.cell
				powered_extractors[ext.cell] = true
				comp_extractors.append(ext)
				used += 1

		for member_v: Variant in members:
			var member: PowerNode = member_v
			member.component_used = used
			member.component_capacity = total_capacity
		for ext in comp_extractors:
			ext.component_used = used
			ext.component_capacity = total_capacity

	# 先提交未通电分量的 MST 连线，再提交已通电分量的 MST 连线，避免暗线压住亮电弧。
	for edge in mst_edges:
		if bool(comp_powered.get(node_roots[edge.idx_a], false)):
			continue
		var a := backbones[edge.idx_a]
		var b := backbones[edge.idx_b]
		_add_arc(a.cell, a.kind, b.cell, b.kind, false)
	for edge in mst_edges:
		if not bool(comp_powered.get(node_roots[edge.idx_a], false)):
			continue
		var a := backbones[edge.idx_a]
		var b := backbones[edge.idx_b]
		_add_arc(a.cell, a.kind, b.cell, b.kind, true)

	if _power_arcs_node != null:
		_power_arcs_node.queue_redraw()
	network_rebuilt.emit()


static func _dsu_find(parent: Array[int], idx: int) -> int:
	var root := idx
	while parent[root] != root:
		root = parent[root]
	var cur := idx
	while cur != root:
		var nxt := parent[cur]
		parent[cur] = root
		cur = nxt
	return root


static func _is_backbone_kind(kind: int) -> bool:
	return kind == NodeKind.GENERATOR or kind == NodeKind.TESLA_COIL


static func _can_backbone_pair(a: PowerNode, b: PowerNode) -> bool:
	if a.cell == b.cell or not _is_backbone_kind(a.kind) or not _is_backbone_kind(b.kind):
		return false
	# 至少有一端是特斯拉装置（发电机之间不直连）。
	return a.kind == NodeKind.TESLA_COIL or b.kind == NodeKind.TESLA_COIL


func _node_center_cells(cell: Vector2i, kind: int) -> Vector2:
	return Vector2(cell) + Vector2(StructureCatalog.footprint_size(kind)) * 0.5


func _node_dist_sq(a: PowerNode, b: PowerNode) -> float:
	return (_node_center_cells(a.cell, a.kind) - _node_center_cells(b.cell, b.kind)).length_squared()


func _dist_sq(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a - b).length_squared()


func _add_arc(from_cell: Vector2i, from_kind: int, to_cell: Vector2i, to_kind: int, powered: bool = true) -> void:
	var edge := ArcEdge.new()
	edge.from_cell = from_cell
	edge.from_kind = from_kind
	edge.to_cell = to_cell
	edge.to_kind = to_kind
	edge.powered = powered
	_active_edges.append(edge)


func _endpoint_view(cell: Vector2i, kind: int) -> Vector2:
	var local_corner: Vector2 = _local_ground_fn.call(cell)
	var offset_cells := Vector2(1.0, 1.0) if _is_2x2_kind(kind) else Vector2(0.5, 0.5)
	var root := _projection.ground_to_view(local_corner + offset_cells * CELL_SIZE)
	var weight := _projection.drawn_scale_at(root.y)
	var tip_y := TIP_OFFSET_TESLA
	if kind == NodeKind.GENERATOR:
		tip_y = TIP_OFFSET_GENERATOR
	elif kind == NodeKind.EXTRACTOR:
		tip_y = TIP_OFFSET_EXTRACTOR
	elif kind == NodeKind.TREE_FARM:
		tip_y = TIP_OFFSET_TREE_FARM
	elif kind == NodeKind.BULLET_FACTORY or kind == NodeKind.BRICK_FACTORY:
		tip_y = TIP_OFFSET_FACTORY
	elif kind == NodeKind.WATCHTOWER:
		tip_y = TIP_OFFSET_WATCHTOWER
	return _projection.project_drawn(root) + Vector2(0.0, tip_y * weight)


func _build_bolt_points(p0: Vector2, p1: Vector2, seed_int: int) -> PackedVector2Array:
	var delta := p1 - p0
	var length := delta.length()
	var normal := Vector2(-delta.y, delta.x) / maxf(length, 1.0)
	var jitter_amp := clampf(length * 0.04, 1.5, 6.0)
	var points := PackedVector2Array()
	points.resize(ARC_SEGMENTS + 1)
	points[0] = p0
	points[ARC_SEGMENTS] = p1
	for i in range(1, ARC_SEGMENTS):
		var t := float(i) / float(ARC_SEGMENTS)
		var h := ((seed_int * 1103515245 + i * 2654435761) & 0xffff) / 65535.0
		var offset := (h * 2.0 - 1.0) * jitter_amp * sin(t * PI)
		points[i] = p0.lerp(p1, t) + normal * offset
	return points


func _pick_output_cell(center: Vector2i) -> Vector2i:
	# 远处非活跃开采器不扫描周围区块，避免每 6 秒触发同步磁盘读取。
	if _is_cell_active_fn.is_valid() and not _is_cell_active_fn.call(center):
		return center
	const OFFSETS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]
	for offset: Vector2i in OFFSETS:
		var candidate := center + offset
		if not _is_cell_blocked_fn.call(candidate):
			return candidate
	return center


static func _is_consumer_kind(kind: int) -> bool:
	return kind in [
		NodeKind.EXTRACTOR,
		NodeKind.TREE_FARM,
		NodeKind.BULLET_FACTORY,
		NodeKind.BRICK_FACTORY,
		NodeKind.WATCHTOWER,
	]


static func _is_2x2_kind(kind: int) -> bool:
	return StructureCatalog.footprint_size(kind) == Vector2i(2, 2)


static func _kind_from_structure_id(structure_id: int) -> int:
	if structure_id == NodeKind.GENERATOR or structure_id == NodeKind.TESLA_COIL or _is_consumer_kind(structure_id):
		return structure_id
	return NodeKind.NONE
