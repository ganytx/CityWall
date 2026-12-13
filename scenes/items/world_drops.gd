extends RefCounted
## 地面掉落物实体管理。每个掉落物独立弹出到随机落点并轻微漂浮；
## 当局部邻域内的同类实体过多导致总数超过上限时，自动滑行合并（参考 Minecraft 机制）。
## 实例卸载、镜头原点迁移时，掉落物数据仍在本次运行的内存中保留。

const ItemDefinition = preload("res://assets/items/item_definition.gd")
const Inventory = preload("res://scenes/items/item_inventory.gd")

signal entity_spawned(entity: DropEntity)
signal entity_updated(entity: DropEntity)
signal entity_removed(entity_id: int)

const CELL_SIZE: float = 32.0
## 局部邻域内最多保留的独立掉落实体数量；超出后尝试将同类多余实体合并。
const MAX_LOCAL_ENTITIES: int = 5
## 合并检测半径（逻辑像素，约 1.5 格）。
const MERGE_RADIUS_PX: float = 48.0
const MERGE_DURATION: float = 0.18
const POP_DURATION: float = 0.36
const PICKUP_DELAY: float = 0.14
const PICKUP_RADIUS_PX: float = 24.0
const SCATTER_MIN_PX: float = 10.0
const SCATTER_MAX_PX: float = 24.0
## 生产落点限制在格内。调大普通弹散时仍要保留落点边缘余量。
const OUTPUT_SCATTER_SCALE: float = 0.5
const POP_HEIGHT_MIN: float = 12.0
const POP_HEIGHT_MAX: float = 18.0
const DEFAULT_SPLIT_PIECES: int = 5
const BASE_ABSORB_DURATION: float = 0.42

class DropEntity:
	var id: int
	var item: ItemDefinition
	var amount: int
	var cell: Vector2i
	var start_offset: Vector2
	var target_offset: Vector2
	var age: float = 0.0
	var pop_duration: float = POP_DURATION
	var pop_height: float = POP_HEIGHT_MIN
	var bob_phase: float = 0.0
	var merge_target_id: int = -1
	var merge_elapsed: float = 0.0
	var merge_start_ground := Vector2.ZERO
	var merge_pulse: float = 0.0
	## 基地 3 格内物流装置投出的物品设为 true，避免被自己或邻近运输装置反复吸回，但基地仓库和玩家可拾取。
	var ignore_logistics: bool = false
	## 定向产物只能在同一落点格合堆，避免被邻近旧堆拖出节点收料区。
	var directed_output: bool = false
	var absorbing_to_base: bool = false
	var absorb_elapsed: float = 0.0
	var absorb_start_ground := Vector2.ZERO
	var absorb_target_ground := Vector2.ZERO
	var absorb_inventory: Inventory
	## 玩家对本掉落实体的最小拾取延迟（按 Q 丢出时设 1.0s 防止站在原地立刻吸回）。
	var player_pickup_delay: float = PICKUP_DELAY

	func is_settled() -> bool:
		return age >= pop_duration and merge_target_id == -1 and not absorbing_to_base


var _next_id: int = 1
var _entities: Dictionary[int, DropEntity] = {}
var _cell_buckets: Dictionary[Vector2i, Array] = {}


func get_entity(entity_id: int) -> DropEntity:
	return _entities.get(entity_id) as DropEntity


func get_all_entities() -> Array[DropEntity]:
	var result: Array[DropEntity] = []
	for entity in _entities.values():
		result.append(entity)
	return result


func get_entities_in_chunk(chunk_coord: Vector2i, chunk_side: int) -> Array[DropEntity]:
	var result: Array[DropEntity] = []
	var origin := chunk_coord * chunk_side
	var area := Rect2i(origin, Vector2i.ONE * chunk_side)
	for bucket_cell: Vector2i in _cell_buckets:
		if not area.has_point(bucket_cell):
			continue
		for entity_id: int in _cell_buckets[bucket_cell]:
			var entity := get_entity(entity_id)
			if entity != null:
				result.append(entity)
	return result


## 统计指定格及其周边若干格内的掉落总件数（供调试 HUD 查看）。
func total_amount_near(center_cell: Vector2i, radius_cells: int = 1) -> int:
	var total := 0
	for dy in range(-radius_cells, radius_cells + 1):
		for dx in range(-radius_cells, radius_cells + 1):
			var bucket: Variant = _cell_buckets.get(center_cell + Vector2i(dx, dy))
			if bucket == null:
				continue
			for entity_id: int in bucket:
				var entity := get_entity(entity_id)
				if entity != null:
					total += entity.amount
	return total


## 生成掉落物。批量物品按上限拆分为多份飞散弹出，已有掉落物留在原地不重新回弹。
## 定向生产时 cell 为落点，launch_offset_cells 指向起跳格。普通掉落继续从原格随机飞散。
func spawn_drop(
	cell: Vector2i, item: ItemDefinition, amount: int,
	split_max_pieces: int = DEFAULT_SPLIT_PIECES, launch_offset_cells: Vector2i = Vector2i.ZERO
) -> void:
	if item == null or item.item_id == &"" or amount <= 0:
		return
	var piece_count := mini(amount, maxi(1, split_max_pieces))
	@warning_ignore("integer_division")
	var base_amount := amount / piece_count
	var remainder := amount % piece_count
	var base_angle := randf_range(0.0, TAU)
	for i in range(piece_count):
		var piece_amount := base_amount + (1 if i < remainder else 0)
		var angle := base_angle + (TAU * float(i) / float(piece_count)) + randf_range(-0.35, 0.35)
		var distance := randf_range(SCATTER_MIN_PX, SCATTER_MAX_PX)
		var entity := DropEntity.new()
		entity.id = _next_id
		_next_id += 1
		entity.item = item
		entity.amount = piece_amount
		entity.cell = cell
		entity.directed_output = launch_offset_cells != Vector2i.ZERO
		entity.start_offset = Vector2(launch_offset_cells) * CELL_SIZE
		# 各件木头仍有独立弧线，落点偏移缩至 5～12 px，严格小于半格。
		if entity.directed_output:
			distance = minf(distance * OUTPUT_SCATTER_SCALE, CELL_SIZE * 0.5 - 1.0)
		entity.target_offset = Vector2(cos(angle), sin(angle)) * distance
		entity.pop_duration = POP_DURATION + randf_range(-0.04, 0.05)
		entity.pop_height = randf_range(POP_HEIGHT_MIN, POP_HEIGHT_MAX)
		entity.bob_phase = randf_range(0.0, TAU)
		_add_entity(entity)
		entity_spawned.emit(entity)
	_schedule_merges_near(cell)


## 推进所有掉落实体的弹出弧线、落地漂浮、合并滑行、合并脉冲与基地中心吸收飞行动画。
func advance(delta: float, is_cell_visible: Callable) -> void:
	var landed_cells: Array[Vector2i] = []
	var completed_merges: Array[int] = []
	var completed_absorbs: Array[int] = []
	for entity_id: int in _entities.keys():
		var entity: DropEntity = _entities.get(entity_id)
		if entity == null:
			continue
		var was_settled := entity.is_settled()
		entity.age += delta
		if entity.merge_pulse > 0.0:
			entity.merge_pulse = maxf(0.0, entity.merge_pulse - delta * 4.5)
		if not was_settled and entity.is_settled():
			if not landed_cells.has(entity.cell):
				landed_cells.append(entity.cell)
		if entity.absorbing_to_base:
			if not bool(is_cell_visible.call(entity.cell)):
				completed_absorbs.append(entity.id)
				continue
			entity.absorb_elapsed += delta
			if entity.absorb_elapsed >= BASE_ABSORB_DURATION:
				completed_absorbs.append(entity.id)
			continue
		if entity.merge_target_id > 0:
			var target := get_entity(entity.merge_target_id)
			if target == null or target.merge_target_id > 0 or target.absorbing_to_base:
				# 目标在中途被拾取、也进入合并或正在被基地吸走：留在当前滑行点取消合并，绝不丢失物品。
				var current_ground := get_entity_ground_pos(entity)
				entity.merge_target_id = -1
				entity.merge_elapsed = 0.0
				entity.age = entity.pop_duration
				entity.target_offset = current_ground - _cell_center(entity.cell)
				entity.start_offset = entity.target_offset
				if not landed_cells.has(entity.cell):
					landed_cells.append(entity.cell)
				continue
			var visible_here: bool = is_cell_visible.call(entity.cell) or is_cell_visible.call(target.cell)
			if not visible_here:
				completed_merges.append(entity.id)
				continue
			entity.merge_elapsed += delta
			if entity.merge_elapsed >= MERGE_DURATION:
				completed_merges.append(entity.id)
	for source_id in completed_merges:
		_finish_merge(source_id)
	for absorb_id in completed_absorbs:
		_finish_base_absorb(absorb_id)
	for cell in landed_cells:
		_schedule_merges_near(cell)


## 向指定方向小幅弹出 1 件掉落物（供靠近基地的运输装置向基地投出），默认标记 ignore_logistics 防止被装置反复吸回。
func spawn_directed_drop(cell: Vector2i, item: ItemDefinition, direction: Vector2, p_ignore_logistics: bool = true) -> void:
	if item == null or item.item_id == &"":
		return
	var dir := direction.normalized() if not direction.is_zero_approx() else Vector2(0.0, 1.0)
	var spread := randf_range(-0.22, 0.22)
	var rotated_dir := dir.rotated(spread)
	var distance := randf_range(6.0, 13.0)
	var entity := DropEntity.new()
	entity.id = _next_id
	_next_id += 1
	entity.item = item
	entity.amount = 1
	entity.cell = cell
	entity.start_offset = Vector2.ZERO
	entity.target_offset = rotated_dir * distance
	entity.pop_duration = POP_DURATION * 0.75
	entity.pop_height = POP_HEIGHT_MIN * 0.85
	entity.bob_phase = randf_range(0.0, TAU)
	entity.ignore_logistics = p_ignore_logistics
	_add_entity(entity)
	entity_spawned.emit(entity)
	_schedule_merges_near(cell)


## 玩家主动按 Q 丢出 1 件手持物品：从脚底抛向目标方向约 1.2 格，带防立刻吸回冷却。
func spawn_player_drop(origin_ground: Vector2, item: ItemDefinition, direction: Vector2, pickup_delay: float = 1.0) -> void:
	if item == null or item.item_id == &"":
		return
	var dir := direction.normalized() if not direction.is_zero_approx() else Vector2(0.0, 1.0)
	var spread := randf_range(-0.18, 0.18)
	var dist := randf_range(36.0, 46.0)
	var landing_ground := origin_ground + dir.rotated(spread) * dist
	var landing_cell := _ground_to_cell(landing_ground)
	var cell_center := _cell_center(landing_cell)
	var entity := DropEntity.new()
	entity.id = _next_id
	_next_id += 1
	entity.item = item
	entity.amount = 1
	entity.cell = landing_cell
	entity.start_offset = origin_ground - cell_center
	entity.target_offset = landing_ground - cell_center
	entity.pop_duration = 0.34
	entity.pop_height = 14.0
	entity.bob_phase = randf_range(0.0, TAU)
	entity.player_pickup_delay = maxf(PICKUP_DELAY, pickup_delay)
	_add_entity(entity)
	entity_spawned.emit(entity)
	_schedule_merges_near(landing_cell)


## 计算实体在逻辑地面（未做斜俯视与透视前）的绝对像素坐标。
func get_entity_ground_pos(entity: DropEntity) -> Vector2:
	if entity.absorbing_to_base:
		var t := clampf(entity.absorb_elapsed / BASE_ABSORB_DURATION, 0.0, 1.0)
		var eased := t * t
		return entity.absorb_start_ground.lerp(entity.absorb_target_ground, eased)
	if entity.merge_target_id > 0:
		var target := get_entity(entity.merge_target_id)
		if target != null:
			var t := clampf(entity.merge_elapsed / MERGE_DURATION, 0.0, 1.0)
			var eased := t * t * (3.0 - 2.0 * t)
			return entity.merge_start_ground.lerp(get_entity_ground_pos(target), eased)
	return _cell_center(entity.cell) + _current_local_offset(entity)


## 计算实体在地面上方弹跳或漂浮的像素高度。
func get_entity_height(entity: DropEntity) -> float:
	if entity.absorbing_to_base:
		var t := clampf(entity.absorb_elapsed / BASE_ABSORB_DURATION, 0.0, 1.0)
		return lerpf(1.5, 20.0, t)
	if entity.merge_target_id > 0:
		var t := clampf(entity.merge_elapsed / MERGE_DURATION, 0.0, 1.0)
		return lerpf(1.5, 2.5, t)
	if entity.age < entity.pop_duration:
		var p := clampf(entity.age / entity.pop_duration, 0.0, 1.0)
		return entity.pop_height * 4.0 * p * (1.0 - p)
	return 1.5 + sin((entity.age - entity.pop_duration) * 3.2 + entity.bob_phase) * 1.5


## 玩家脚底靠近时自动拾取邻域内满足拾取延迟的掉落实体；装不下时保留余量在原地。
func collect_near(player_ground_pos: Vector2, inventory: Inventory, pickup_radius: float = PICKUP_RADIUS_PX) -> int:
	var player_cell := Vector2i(floori(player_ground_pos.x / CELL_SIZE), floori(player_ground_pos.y / CELL_SIZE))
	var radius_sq := pickup_radius * pickup_radius
	var collected := 0
	var candidate_ids: Array[int] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var bucket: Variant = _cell_buckets.get(player_cell + Vector2i(dx, dy))
			if bucket != null:
				for entity_id: int in bucket:
					candidate_ids.append(entity_id)
	for entity_id in candidate_ids:
		var entity := get_entity(entity_id)
		if entity == null or entity.absorbing_to_base or entity.age < entity.player_pickup_delay:
			continue
		if get_entity_ground_pos(entity).distance_squared_to(player_ground_pos) > radius_sq:
			continue
		var accepted := inventory.try_insert(entity.item, entity.amount)
		if accepted <= 0:
			continue
		entity.amount -= accepted
		collected += accepted
		if entity.amount <= 0:
			_remove_entity(entity.id)
		else:
			entity_updated.emit(entity)
	return collected


## 对基地吸收矩形内的掉落物启动向心吸引飞行动画；到达基地中心后才真正入库并消失。
func begin_base_absorb_in_rect(
	area: Rect2i,
	min_age: float,
	ejected_min_age: float,
	target_ground: Vector2,
	inventory: Inventory
) -> int:
	if inventory == null or not area.has_area():
		return 0
	var started := 0
	var candidate_ids := _collect_candidate_ids_in_rect(area.grow(1))
	for entity_id in candidate_ids:
		var entity := get_entity(entity_id)
		if entity == null or entity.absorbing_to_base or entity.merge_target_id > 0:
			continue
		var required_age := ejected_min_age if entity.ignore_logistics else min_age
		if entity.age < required_age or not inventory.can_accept(entity.item):
			continue
		var ground_pos := get_entity_ground_pos(entity)
		var ground_cell := _ground_to_cell(ground_pos)
		if not area.has_point(entity.cell) and not area.has_point(ground_cell):
			continue
		entity.absorbing_to_base = true
		entity.absorb_elapsed = 0.0
		entity.absorb_start_ground = ground_pos
		entity.absorb_target_ground = target_ground
		entity.absorb_inventory = inventory
		started += 1
	return started


## 利用格索引查找掉落物。指定半径时，按区域中心与物品实际地面位置的距离筛选；
## 未指定半径的中继站沿用矩形判定。两者都给能捡到物品的玩家让行。
func take_one_in_rect(
	area: Rect2i,
	min_age: float,
	player_ground_pos: Vector2 = Vector2(INF, INF),
	player_priority_radius: float = 0.0,
	player_inventory: Inventory = null,
	pickup_radius_px: float = 0.0
) -> ItemDefinition:
	if not area.has_area():
		return null
	var center_ground := (Vector2(area.position) + Vector2(area.size) * 0.5) * CELL_SIZE
	var radius_sq := pickup_radius_px * pickup_radius_px
	var priority_sq := player_priority_radius * player_priority_radius
	var check_player := player_priority_radius > 0.0 and player_inventory != null and is_finite(player_ground_pos.x)
	var candidate_ids := _collect_candidate_ids_in_rect(area.grow(1))
	for entity_id in candidate_ids:
		var entity := get_entity(entity_id)
		if entity == null or entity.ignore_logistics or entity.absorbing_to_base or entity.age < min_age or entity.merge_target_id > 0:
			continue
		var ground_pos := get_entity_ground_pos(entity)
		if pickup_radius_px > 0.0:
			if center_ground.distance_squared_to(ground_pos) > radius_sq:
				continue
		elif not area.has_point(entity.cell) and not area.has_point(_ground_to_cell(ground_pos)):
			continue
		# 定向产物只在玩家实际能拾取的半径内让行，避免玩家站在 24～40 px 之间时两边都不收。
		# 普通掉落继续保留原有的提前避让距离，背包已满时一律交给物流。
		var yield_sq := PICKUP_RADIUS_PX * PICKUP_RADIUS_PX if entity.directed_output else priority_sq
		if check_player and entity.age >= entity.player_pickup_delay and ground_pos.distance_squared_to(player_ground_pos) <= yield_sq and player_inventory.can_accept(entity.item):
			continue
		var picked := entity.item
		entity.amount -= 1
		if entity.amount <= 0:
			_remove_entity(entity.id)
		else:
			entity_updated.emit(entity)
		return picked
	return null


## 吞噬并清除指定世界地面坐标半径内的全部地面掉落物（供暗影敌人清理周围掉落物使用，忽略正在被基地吸收的物品）。
func clear_drops_near_ground(world_ground: Vector2, radius_px: float) -> int:
	if radius_px <= 0.0 or _entities.is_empty():
		return 0
	var radius_sq := radius_px * radius_px
	var min_cell := _ground_to_cell(world_ground - Vector2.ONE * radius_px) - Vector2i.ONE
	var max_cell := _ground_to_cell(world_ground + Vector2.ONE * radius_px) + Vector2i.ONE
	var scan_area := Rect2i(min_cell, max_cell - min_cell + Vector2i.ONE)
	var candidate_ids := _collect_candidate_ids_in_rect(scan_area)
	var cleared := 0
	for entity_id in candidate_ids:
		var entity := get_entity(entity_id)
		if entity == null or entity.absorbing_to_base:
			continue
		if get_entity_ground_pos(entity).distance_squared_to(world_ground) <= radius_sq:
			_remove_entity(entity.id)
			cleared += 1
	return cleared


func _ground_to_cell(ground_pos: Vector2) -> Vector2i:
	return Vector2i(floori(ground_pos.x / CELL_SIZE), floori(ground_pos.y / CELL_SIZE))


func _collect_candidate_ids_in_rect(scan_area: Rect2i) -> Array[int]:
	var candidate_ids: Array[int] = []
	if _cell_buckets.is_empty() or not scan_area.has_area():
		return candidate_ids
	# 局部小矩形（暗影 5×5 吞噬、运输 3×3、基地 7×7）直接按格号查字典 O(面积)，避免扫遍全世界桶。
	if scan_area.get_area() <= _cell_buckets.size():
		for y in range(scan_area.position.y, scan_area.end.y):
			for x in range(scan_area.position.x, scan_area.end.x):
				var bucket: Variant = _cell_buckets.get(Vector2i(x, y))
				if bucket == null:
					continue
				for entity_id: int in (bucket as Array):
					candidate_ids.append(entity_id)
		candidate_ids.sort()
		return candidate_ids
	for bucket_cell: Vector2i in _cell_buckets:
		if not scan_area.has_point(bucket_cell):
			continue
		for entity_id: int in _cell_buckets[bucket_cell]:
			candidate_ids.append(entity_id)
	candidate_ids.sort()
	return candidate_ids


func _current_local_offset(entity: DropEntity) -> Vector2:
	if entity.age < entity.pop_duration:
		var p := clampf(entity.age / entity.pop_duration, 0.0, 1.0)
		var travel := 1.0 - pow(1.0 - p, 3.0)
		return entity.start_offset.lerp(entity.target_offset, travel)
	return entity.target_offset


func _cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE


func _add_entity(entity: DropEntity) -> void:
	_entities[entity.id] = entity
	if not _cell_buckets.has(entity.cell):
		_cell_buckets[entity.cell] = []
	_cell_buckets[entity.cell].append(entity.id)


func _remove_entity(entity_id: int) -> void:
	var entity := get_entity(entity_id)
	if entity == null:
		return
	_entities.erase(entity_id)
	var bucket: Variant = _cell_buckets.get(entity.cell)
	if bucket != null:
		(bucket as Array).erase(entity_id)
		if (bucket as Array).is_empty():
			_cell_buckets.erase(entity.cell)
	entity_removed.emit(entity_id)


func _finish_merge(source_id: int) -> void:
	var source := get_entity(source_id)
	if source == null:
		return
	var target := get_entity(source.merge_target_id)
	if target == null or target.merge_target_id > 0 or target.absorbing_to_base:
		source.merge_target_id = -1
		source.merge_elapsed = 0.0
		return
	target.amount += source.amount
	target.merge_pulse = 1.0
	_remove_entity(source.id)
	entity_updated.emit(target)


func _finish_base_absorb(entity_id: int) -> void:
	var entity := get_entity(entity_id)
	if entity == null:
		return
	var inv := entity.absorb_inventory
	if inv != null:
		var accepted := inv.try_insert(entity.item, entity.amount)
		entity.amount -= accepted
	entity.absorbing_to_base = false
	entity.absorb_elapsed = 0.0
	entity.absorb_inventory = null
	if entity.amount <= 0:
		_remove_entity(entity.id)
	else:
		# 飞行途中基地恰好装满：保留余量在原点附近落地。
		var end_ground := entity.absorb_start_ground
		entity.target_offset = end_ground - _cell_center(entity.cell)
		entity.start_offset = entity.target_offset
		entity.age = entity.pop_duration
		entity_updated.emit(entity)


## 检查指定格周围 3×3 范围内的活跃实体。当局部总数超过上限时，将同类多余实体合并到主堆。
func _schedule_merges_near(center_cell: Vector2i) -> void:
	var center_pos := _cell_center(center_cell)
	var radius_sq := MERGE_RADIUS_PX * MERGE_RADIUS_PX
	var nearby: Array[DropEntity] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var bucket: Variant = _cell_buckets.get(center_cell + Vector2i(dx, dy))
			if bucket == null:
				continue
			for entity_id: int in bucket:
				var entity := get_entity(entity_id)
				if entity == null or entity.merge_target_id > 0 or entity.absorbing_to_base:
					continue
				if get_entity_ground_pos(entity).distance_squared_to(center_pos) <= radius_sq:
					nearby.append(entity)
	if nearby.size() <= MAX_LOCAL_ENTITIES:
		return

	# 按物品 ID 与 ignore_logistics 分组，仅在局部存在 ≥ 2 个同类已落地实体时触发合并。
	var by_item: Dictionary[String, Array] = {}
	for entity in nearby:
		if not entity.is_settled():
			continue
		var key := "%s:%d" % [String(entity.item.item_id), 1 if entity.ignore_logistics else 0]
		if entity.directed_output:
			key += ":output:%d:%d" % [entity.cell.x, entity.cell.y]
		if not by_item.has(key):
			by_item[key] = []
		by_item[key].append(entity)

	var active_count := nearby.size()
	for key: String in by_item:
		if active_count <= MAX_LOCAL_ENTITIES:
			break
		var group: Array = by_item[key]
		if group.size() < 2:
			continue
		# 数量最多（相同时最老）的实体作为吸收目标，其余较新或较小的同类实体滑入目标。
		group.sort_custom(func(a: DropEntity, b: DropEntity) -> bool:
			if a.amount != b.amount:
				return a.amount > b.amount
			return a.id < b.id)
		var target: DropEntity = group[0]
		for i in range(group.size() - 1, 0, -1):
			if active_count <= MAX_LOCAL_ENTITIES:
				break
			var source: DropEntity = group[i]
			# 必须在写入 merge_target_id 之前采样起点坐标，否则 get_entity_ground_pos 会误读尚未赋值的 merge_start_ground (0,0)。
			var start_ground := get_entity_ground_pos(source)
			source.merge_start_ground = start_ground
			source.merge_target_id = target.id
			source.merge_elapsed = 0.0
			active_count -= 1
