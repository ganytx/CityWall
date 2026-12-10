extends RefCounted
## 管理电力网络图（发电机、特斯拉中继、初级开采器）、容量分配与动态电流电弧绘制。
## 以发电机和特斯拉装置组成无向连通图（欧氏距离 ≤ 8 格），按每台发电机 5 个耗电名额供电。

const WorldProjection = preload("res://scenes/chunk_world/world_projection.gd")
const DropSystem = preload("res://scenes/chunk_world/drop_system.gd")
const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const ItemDefinition = preload("res://assets/items/item_definition.gd")
const COPPER_ITEM = preload("res://assets/items/copper.tres")

const CELL_SIZE: float = float(Generator.CELL_SIZE)
const TIP_OFFSET_EXTRACTOR: float = -26.0
const TIP_OFFSET_GENERATOR: float = -28.0
const TIP_OFFSET_TESLA: float = -84.0
const ARC_SEGMENTS: int = 6

enum NodeKind { NONE = 0, EXTRACTOR = 2, GENERATOR = 3, TESLA_COIL = 4 }

class PowerNode:
	var cell: Vector2i
	var kind: NodeKind
	var order_id: int
	var powered: bool = false
	var progress: float = 0.0
	var component_used: int = 0
	var component_capacity: int = 0


class ArcEdge:
	var from_cell: Vector2i
	var to_cell: Vector2i
	var from_kind: NodeKind
	var to_kind: NodeKind


var power_range_cells: float = 8.0:
	set(value):
		if not is_equal_approx(power_range_cells, value):
			power_range_cells = value
			_rebuild_network()
var generator_capacity: int = 5:
	set(value):
		if generator_capacity != value:
			generator_capacity = value
			_rebuild_network()
var extractor_interval: float = 6.0

var _power_arcs_node: Node2D
var _projection: WorldProjection
var _drop_system: DropSystem
var _local_ground_fn: Callable
var _is_cell_blocked_fn: Callable

var _next_order_id: int = 1
var _nodes: Dictionary[Vector2i, PowerNode] = {}
var _active_edges: Array[ArcEdge] = []
var _arc_time: float = 0.0


func configure(
	power_arcs_node: Node2D,
	projection: WorldProjection,
	drop_system: DropSystem,
	local_ground_fn: Callable,
	is_cell_blocked_fn: Callable
) -> void:
	_power_arcs_node = power_arcs_node
	_projection = projection
	_drop_system = drop_system
	_local_ground_fn = local_ground_fn
	_is_cell_blocked_fn = is_cell_blocked_fn


func register_node(cell: Vector2i, structure_id: int) -> void:
	var kind := _kind_from_structure_id(structure_id)
	if kind == NodeKind.NONE:
		return
	var existing: PowerNode = _nodes.get(cell)
	if existing != null:
		if existing.kind == kind:
			return
		_nodes.erase(cell)
	var node := PowerNode.new()
	node.cell = cell
	node.kind = kind
	node.order_id = _next_order_id
	_next_order_id += 1
	_nodes[cell] = node
	_rebuild_network()


func unregister_node(cell: Vector2i) -> void:
	if not _nodes.has(cell):
		return
	_nodes.erase(cell)
	_rebuild_network()


func advance(delta: float) -> void:
	_arc_time += delta
	if _power_arcs_node != null and (not _active_edges.is_empty() or _power_arcs_node.visible):
		if not _active_edges.is_empty():
			_power_arcs_node.queue_redraw()
	var interval := maxf(0.5, extractor_interval)
	for node: PowerNode in _nodes.values():
		if node.kind != NodeKind.EXTRACTOR:
			continue
		if not node.powered:
			node.progress = 0.0
			continue
		node.progress += delta
		if node.progress >= interval:
			node.progress -= interval
			var output_cell := _pick_output_cell(node.cell)
			_drop_system.spawn_drop(output_cell, COPPER_ITEM as ItemDefinition, 1)


func draw_power_arcs(canvas: Node2D) -> void:
	if _active_edges.is_empty():
		return
	var tick := floori(_arc_time * 18.0)
	for edge_idx in range(_active_edges.size()):
		var edge := _active_edges[edge_idx]
		var p0 := _endpoint_view(edge.from_cell, edge.from_kind)
		var p1 := _endpoint_view(edge.to_cell, edge.to_kind)
		var points := _build_bolt_points(p0, p1, tick + edge_idx * 31)
		canvas.draw_polyline(points, Color(0.18, 0.78, 1.0, 0.34), 3.4, true)
		canvas.draw_polyline(points, Color(0.78, 0.97, 1.0, 0.94), 1.3, true)
		canvas.draw_circle(p0, 2.2, Color(0.45, 0.92, 1.0, 0.85))
		canvas.draw_circle(p1, 2.2, Color(0.45, 0.92, 1.0, 0.85))


func get_node_debug_text(cell: Vector2i) -> String:
	var node: PowerNode = _nodes.get(cell)
	if node == null:
		return ""
	match node.kind:
		NodeKind.GENERATOR:
			return "发电机  供电负载 %d/%d" % [node.component_used, node.component_capacity]
		NodeKind.TESLA_COIL:
			if node.component_capacity > 0:
				return "特斯拉中继  已联网 %d/%d" % [node.component_used, node.component_capacity]
			return "特斯拉中继  未接入发电机"
		NodeKind.EXTRACTOR:
			if node.powered:
				var pct := clampi(roundi(node.progress / maxf(0.5, extractor_interval) * 100.0), 0, 100)
				return "初级开采器  通电运行 (%d%%  网格 %d/%d)" % [pct, node.component_used, node.component_capacity]
			return "初级开采器  未通电（需8格内特斯拉且发电机未满载）"
		_:
			return ""


func _rebuild_network() -> void:
	_active_edges.clear()
	var backbones: Array[PowerNode] = []
	var extractors: Array[PowerNode] = []
	for node: PowerNode in _nodes.values():
		node.powered = false
		node.component_used = 0
		node.component_capacity = 0
		if node.kind == NodeKind.GENERATOR or node.kind == NodeKind.TESLA_COIL:
			backbones.append(node)
		elif node.kind == NodeKind.EXTRACTOR:
			extractors.append(node)

	# 稳定排序：优先按放入顺序 order_id，其次按坐标，保证电网满载时不会因遍历顺序跳变。
	extractors.sort_custom(func(a: PowerNode, b: PowerNode) -> bool:
		if a.order_id != b.order_id:
			return a.order_id < b.order_id
		return a.cell < b.cell)

	var range_sq := power_range_cells * power_range_cells
	var visited: Dictionary[Vector2i, bool] = {}
	var powered_extractors: Dictionary[Vector2i, bool] = {}

	for seed_node in backbones:
		if visited.has(seed_node.cell):
			continue
		# 通过 BFS 划分以「发电机 <-> 特斯拉」或「特斯拉 <-> 特斯拉」相连的独立电网分量。
		var component: Array[PowerNode] = []
		var queue: Array[PowerNode] = [seed_node]
		visited[seed_node.cell] = true
		while not queue.is_empty():
			var current: PowerNode = queue.pop_front()
			component.append(current)
			for other in backbones:
				if visited.has(other.cell):
					continue
				if not _can_backbone_link(current, other, range_sq):
					continue
				visited[other.cell] = true
				queue.append(other)

		var generators: Array[PowerNode] = []
		var teslas: Array[PowerNode] = []
		for member in component:
			if member.kind == NodeKind.GENERATOR:
				member.powered = true
				generators.append(member)
			else:
				teslas.append(member)
		if generators.is_empty():
			continue

		var total_capacity := generators.size() * maxi(0, generator_capacity)
		var connected_teslas: Dictionary[Vector2i, bool] = {}
		var bfs_teslas: Array[PowerNode] = []
		# 1) 每台发电机向 8 格内特斯拉建立供电弧。
		for gen in generators:
			for tesla in teslas:
				if _dist_sq(gen.cell, tesla.cell) <= range_sq:
					_add_arc(gen.cell, gen.kind, tesla.cell, tesla.kind)
					if not connected_teslas.has(tesla.cell):
						connected_teslas[tesla.cell] = true
						tesla.powered = true
						bfs_teslas.append(tesla)

		# 2) 特斯拉之间沿生成树向更远处中继电流，避免网格内所有两两相连造成电弧重叠。
		var head := 0
		while head < bfs_teslas.size():
			var cur_tesla := bfs_teslas[head]
			head += 1
			for next_tesla in teslas:
				if connected_teslas.has(next_tesla.cell):
					continue
				if _dist_sq(cur_tesla.cell, next_tesla.cell) <= range_sq:
					connected_teslas[next_tesla.cell] = true
					next_tesla.powered = true
					_add_arc(cur_tesla.cell, cur_tesla.kind, next_tesla.cell, next_tesla.kind)
					bfs_teslas.append(next_tesla)

		# 3) 为距本分量内特斯拉 8 格内的开采器分配名额，超出 total_capacity 的新增装置不供电、不连电弧。
		var used := 0
		var comp_extractors: Array[PowerNode] = []
		for ext in extractors:
			if used >= total_capacity:
				break
			if powered_extractors.has(ext.cell):
				continue
			var nearest_tesla: PowerNode = null
			var best_dist := range_sq + 0.001
			for tesla in bfs_teslas:
				var d := _dist_sq(tesla.cell, ext.cell)
				if d <= range_sq and d < best_dist:
					best_dist = d
					nearest_tesla = tesla
			if nearest_tesla != null:
				ext.powered = true
				powered_extractors[ext.cell] = true
				comp_extractors.append(ext)
				used += 1
				_add_arc(nearest_tesla.cell, nearest_tesla.kind, ext.cell, ext.kind)

		for member in component:
			member.component_used = used
			member.component_capacity = total_capacity
		for ext in comp_extractors:
			ext.component_used = used
			ext.component_capacity = total_capacity

	if _power_arcs_node != null:
		_power_arcs_node.queue_redraw()


func _can_backbone_link(a: PowerNode, b: PowerNode, range_sq: float) -> bool:
	# 电力传输遵循：发电机 <-> 特斯拉，以及 特斯拉 <-> 特斯拉。
	if a.kind != NodeKind.TESLA_COIL and b.kind != NodeKind.TESLA_COIL:
		return false
	return _dist_sq(a.cell, b.cell) <= range_sq


func _dist_sq(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a - b).length_squared()


func _add_arc(from_cell: Vector2i, from_kind: NodeKind, to_cell: Vector2i, to_kind: NodeKind) -> void:
	var edge := ArcEdge.new()
	edge.from_cell = from_cell
	edge.from_kind = from_kind
	edge.to_cell = to_cell
	edge.to_kind = to_kind
	_active_edges.append(edge)


func _endpoint_view(cell: Vector2i, kind: NodeKind) -> Vector2:
	var local_corner: Vector2 = _local_ground_fn.call(cell)
	var root := _projection.ground_to_view(local_corner + Vector2.ONE * CELL_SIZE * 0.5)
	var weight := _projection.drawn_scale_at(root.y)
	var tip_y := TIP_OFFSET_TESLA
	if kind == NodeKind.GENERATOR:
		tip_y = TIP_OFFSET_GENERATOR
	elif kind == NodeKind.EXTRACTOR:
		tip_y = TIP_OFFSET_EXTRACTOR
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
	const OFFSETS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]
	for offset: Vector2i in OFFSETS:
		var candidate := center + offset
		if not _is_cell_blocked_fn.call(candidate):
			return candidate
	return center


static func _kind_from_structure_id(structure_id: int) -> NodeKind:
	match structure_id:
		2:
			return NodeKind.EXTRACTOR
		3:
			return NodeKind.GENERATOR
		4:
			return NodeKind.TESLA_COIL
		_:
			return NodeKind.NONE
