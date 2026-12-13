extends RefCounted
## 管理主基地与所有分基地的领地范围、工厂建设区、吸取矩形与外扩建造权限校验。
## 主基地与分基地共用全局仓储与合成服务，各自提供独立的领地圈（不必相连）。

const Generator = preload("res://scenes/chunk_world/chunk_generator.gd")
const StructureCatalog = preload("res://scenes/chunk_world/structure_catalog.gd")

signal bases_changed

const CELL_SIZE: float = float(Generator.CELL_SIZE)
## 主基地八根柱子围合的内圈矩形范围（x∈[-4,3], y∈[-3,2]），作为基地之间传送触发区。
const MAIN_BASE_TELEPORT_RECT := Rect2i(-4, -3, 8, 6)

## 以每座基地为中心划定的领地边长（单位：区块，1 区块 = 16 格）。默认 3×3 区块（48×48 格）。
const DEFAULT_TERRITORY_CHUNKS_SIDE: int = 3
var territory_chunks_side: int = DEFAULT_TERRITORY_CHUNKS_SIDE
## 步 2 预留的每座基地周边工厂可建区边长（单位：区块）。默认 2×2 区块（32×32 格）。
var factory_chunks_side: int = 2
## 分基地无柱子，玩家走近其外扩该格数以内即可作为传送出发区（默认 3 格）。
var sub_base_teleport_radius: int = 3

var _sub_bases: Dictionary[Vector2i, bool] = {}


func sub_base_count() -> int:
	return _sub_bases.size()


func get_sub_base_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell: Vector2i in _sub_bases:
		result.append(cell)
	result.sort()
	return result


func register_sub_base(cell: Vector2i) -> void:
	if _sub_bases.has(cell):
		return
	_sub_bases[cell] = true
	bases_changed.emit()


func unregister_sub_base(cell: Vector2i) -> void:
	if not _sub_bases.has(cell):
		return
	_sub_bases.erase(cell)
	bases_changed.emit()


func clear_sub_bases() -> void:
	if _sub_bases.is_empty():
		return
	_sub_bases.clear()
	bases_changed.emit()


## 领地外只开放采矿、供电、物流和建立新分基地所需的设施。
static func can_place_structure_outside_territory(structure_id: int) -> bool:
	return structure_id in [
		StructureCatalog.Id.EXTRACTOR,
		StructureCatalog.Id.GENERATOR,
		StructureCatalog.Id.TESLA_COIL,
		StructureCatalog.Id.TRANSPORTER,
		StructureCatalog.Id.RELAY,
		StructureCatalog.Id.SUB_BASE,
		StructureCatalog.Id.WATCHTOWER,
	]


func get_all_territory_rects() -> Array[Rect2i]:
	var side_cells := maxi(1, territory_chunks_side) * Generator.SIDE
	return _build_centered_rects(side_cells)


## 以覆盖的地面格数计面积。同一行从左向右合并区间，只加超出已覆盖右缘的宽度。
## 计算与探索状态无关，适用于领地重叠、相邻或远离的飞地。HUD 只在基地变更时调用。
func get_territory_area() -> int:
	return _covered_area(get_all_territory_rects())


## 主基地矩形是列表首项。平移至候选分基地，在建造事务写盘前预览并集面积。
func preview_expanded_territory_area(cell: Vector2i) -> int:
	var rects := get_all_territory_rects()
	var candidate := rects[0]
	candidate.position += cell
	rects.append(candidate)
	return _covered_area(rects)


static func _covered_area(rects: Array[Rect2i]) -> int:
	rects.sort_custom(func(a: Rect2i, b: Rect2i) -> bool: return a.position.x < b.position.x)
	var row_ends: Dictionary[int, int] = {}
	var area := 0
	for rect: Rect2i in rects:
		for y in range(rect.position.y, rect.end.y):
			var previous_end := int(row_ends.get(y, rect.position.x))
			var uncovered_start := maxi(previous_end, rect.position.x)
			if rect.end.x > uncovered_start:
				area += rect.end.x - uncovered_start
				row_ends[y] = rect.end.x
	return area


func get_all_factory_rects() -> Array[Rect2i]:
	var side_cells := maxi(1, factory_chunks_side) * Generator.SIDE
	return _build_centered_rects(side_cells)


## 运行时也检查整块设备占地。工厂同时需要工厂区，和放置时的领土条件一致。
## 地板、墙门等没有运行循环，调用方只对会工作或耗电的设备使用此检查。
func allows_device_operation(root: Vector2i, structure_id: int) -> bool:
	if can_place_structure_outside_territory(structure_id):
		return true
	var footprint := Rect2i(root, StructureCatalog.footprint_size(structure_id))
	return is_rect_in_territory(footprint) and (
		not StructureCatalog.is_factory(structure_id) or is_rect_in_factory_zone(footprint))


func is_rect_in_territory(footprint: Rect2i) -> bool:
	return _is_rect_covered(footprint, get_all_territory_rects())


## 判断单格是否位于任意主基地或分基地领地内（供敌人刷怪区与越界告警判断）。
func is_cell_in_any_territory(cell: Vector2i) -> bool:
	for rect in get_all_territory_rects():
		if rect.has_point(cell):
			return true
	return false


## 判断单格是否为主基地所属领地范围（区分一级分领土破墙与二级主领土破墙告警）。
func is_cell_in_main_territory(cell: Vector2i) -> bool:
	var side_cells := maxi(1, territory_chunks_side) * Generator.SIDE
	@warning_ignore("integer_division")
	var half := side_cells / 2
	var main_rect := Rect2i(Vector2i(-half, -half), Vector2i(side_cells, side_cells))
	return main_rect.has_point(cell)


func is_rect_in_factory_zone(footprint: Rect2i) -> bool:
	return _is_rect_covered(footprint, get_all_factory_rects())


func is_near_any_base(cell: Vector2i, radius_cells: int) -> bool:
	for rect in get_all_base_absorb_rects(radius_cells):
		if rect.has_point(cell):
			return true
	return false


func get_all_base_absorb_rects(radius_cells: int) -> Array[Rect2i]:
	var r := maxi(1, radius_cells)
	var rects: Array[Rect2i] = []
	rects.append(Rect2i(
		Generator.BASE_FOOTPRINT.position - Vector2i.ONE * r,
		Generator.BASE_FOOTPRINT.size + Vector2i.ONE * (r * 2)
	))
	for cell: Vector2i in _sub_bases:
		rects.append(Rect2i(cell - Vector2i.ONE * r, Vector2i.ONE * (1 + r * 2)))
	return rects


## 返回指定世界格最近的主/分基地逻辑像素中心（供基地吸收特效与投递方向计算）。
func nearest_base_ground_center(from_cell: Vector2i) -> Vector2:
	var from_ground := (Vector2(from_cell) + Vector2(0.5, 0.5)) * CELL_SIZE
	var best_center := Vector2.ZERO
	var best_dist_sq := from_ground.distance_squared_to(best_center)
	for cell: Vector2i in _sub_bases:
		var center := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE
		var dist_sq := from_ground.distance_squared_to(center)
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best_center = center
	return best_center


## 判断玩家当前脚底是否位于任意主基地或分基地的交互距离内（供右键打开工坊/仓库面板）。
func can_player_reach_any_base(player_ground: Vector2, range_px: float) -> bool:
	var range_sq := range_px * range_px
	if player_ground.distance_squared_to(Vector2.ZERO) <= range_sq:
		return true
	for cell: Vector2i in _sub_bases:
		var center := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE
		if player_ground.distance_squared_to(center) <= range_sq:
			return true
	return false


func is_in_main_base_teleport_zone(cell: Vector2i) -> bool:
	return MAIN_BASE_TELEPORT_RECT.has_point(cell)


## 判断玩家当前格是否位于主基地柱子以内或某座分基地周围；返回当前所在基地描述。
func get_teleport_base_at(cell: Vector2i) -> Dictionary:
	if is_in_main_base_teleport_zone(cell):
		return {"valid": true, "id": "main", "is_main": true, "cell": Vector2i.ZERO, "name": "主基地"}
	var r := maxi(1, sub_base_teleport_radius)
	var sub_cells := get_sub_base_cells()
	for i in range(sub_cells.size()):
		var sc := sub_cells[i]
		var rect := Rect2i(sc - Vector2i.ONE * r, Vector2i.ONE * (1 + r * 2))
		if rect.has_point(cell):
			return {"valid": true, "id": "sub:%d:%d" % [sc.x, sc.y], "is_main": false, "cell": sc, "name": "分基地 %d" % (i + 1)}
	return {"valid": false}


## 在已预读的区域内按固定顺序查找落脚格。返回 null 时，调用者可保持原位置并提示。
static func find_teleport_landing_cell(is_main: bool, sub_cell: Vector2i, is_cell_blocked: Callable) -> Variant:
	if is_main:
		var main_candidates: Array[Vector2i] = [
			Vector2i(0, 2), Vector2i(-1, 2), Vector2i(0, -2), Vector2i(-1, -2),
			Vector2i(-2, 0), Vector2i(-2, -1), Vector2i(1, 0), Vector2i(1, -1),
			Generator.SPAWN_CELL,
		]
		for c in main_candidates:
			if not is_cell_blocked.call(c):
				return c
		# 保留原来出入口优先级，常用落点都被堵住时查完柱内区域再报告失败。
		var inner := MAIN_BASE_TELEPORT_RECT
		for y in range(inner.position.y, inner.end.y):
			for x in range(inner.position.x, inner.end.x):
				var c := Vector2i(x, y)
				if c not in main_candidates and not is_cell_blocked.call(c):
					return c
		return null

	var ring_offsets: Array[Vector2i] = [
		Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]
	for off in ring_offsets:
		var cand := sub_cell + off
		if not is_cell_blocked.call(cand):
			return cand
	for r in range(2, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var cand := sub_cell + Vector2i(dx, dy)
				if not is_cell_blocked.call(cand):
					return cand
	return null


## 专用于主基地复活落点查找：先按主基地柱内传送逻辑查找空格，若柱内全被堵死则继续在外围预载区内向外螺旋查找空格；
## 绝不返回被墙或建筑占用的格，全堵死时返回 null 延后复活。
static func find_respawn_landing_cell(is_cell_blocked: Callable, max_outer_radius: int = 10) -> Variant:
	var inner_cand: Variant = find_teleport_landing_cell(true, Vector2i.ZERO, is_cell_blocked)
	if inner_cand != null:
		return inner_cand
	for r in range(3, maxi(3, max_outer_radius) + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var cand := Vector2i(dx, dy)
				if MAIN_BASE_TELEPORT_RECT.has_point(cand):
					continue
				if not is_cell_blocked.call(cand):
					return cand
	return null


func is_player_in_teleport_zone(cell: Vector2i) -> bool:
	return bool(get_teleport_base_at(cell).get("valid", false))


## 返回全部基地信息清单（主基地排首位，分基地按坐标稳定排序），供小地图/大地图渲染与点击传送。
func get_all_bases_info() -> Array[Dictionary]:
	var result: Array[Dictionary] = [{
		"id": "main",
		"is_main": true,
		"cell": Vector2i.ZERO,
		"name": "主基地",
	}]
	var sub_cells := get_sub_base_cells()
	for i in range(sub_cells.size()):
		var sc := sub_cells[i]
		result.append({
			"id": "sub:%d:%d" % [sc.x, sc.y],
			"is_main": false,
			"cell": sc,
			"name": "分基地 %d" % (i + 1),
		})
	return result


func serialize_sub_bases() -> Array:
	var result: Array = []
	for cell in get_sub_base_cells():
		result.append([cell.x, cell.y])
	return result


func deserialize_sub_bases(entries: Array) -> bool:
	_sub_bases.clear()
	for raw: Variant in entries:
		if not raw is Array or raw.size() != 2:
			return false
		_sub_bases[Vector2i(int(raw[0]), int(raw[1]))] = true
	bases_changed.emit()
	return true


func _build_centered_rects(side_cells: int) -> Array[Rect2i]:
	@warning_ignore("integer_division")
	var half := side_cells / 2
	var rects: Array[Rect2i] = []
	rects.append(Rect2i(Vector2i(-half, -half), Vector2i(side_cells, side_cells)))
	for cell: Vector2i in _sub_bases:
		rects.append(Rect2i(cell - Vector2i(half, half), Vector2i(side_cells, side_cells)))
	return rects


static func _is_rect_covered(footprint: Rect2i, rects: Array[Rect2i]) -> bool:
	if not footprint.has_area():
		return false
	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			var cell := Vector2i(x, y)
			var covered := false
			for rect in rects:
				if rect.has_point(cell):
					covered = true
					break
			if not covered:
				return false
	return true
