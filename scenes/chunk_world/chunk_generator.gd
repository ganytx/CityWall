extends RefCounted
## 只根据世界种子和绝对格坐标计算天然地图，与相机、场景加载顺序和存档读写无关。

const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const CELL_SIZE: int = Layout.CELL_SIZE
const SIDE: int = 16
const PIXELS: int = SIDE * CELL_SIZE
const MASK_SIDE: int = SIDE + 2
## 信标轴线在整数格交点 (0,0)，四个核心格分别位于原点两侧。唯一生成归属为区块 (0,0)。
const BASE_CENTER := Vector2i.ZERO
const BASE_CHUNK := Vector2i.ZERO
const BASE_CHUNKS := [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0),
]
const BASE_FOOTPRINT := Rect2i(-1, -1, 2, 2)
## 八根柱子各自占一格：南北两对留出两格主入口，左右两对各向外拉开一格且纵向留出侧向通道。
const BASE_PILLAR_CELLS := [
	Vector2i(-2, -3), Vector2i(1, -3), Vector2i(-2, 2), Vector2i(1, 2),
	Vector2i(-4, -2), Vector2i(-4, 1), Vector2i(3, -2), Vector2i(3, 1),
]
const SPAWN_CELL := Vector2i(0, 3)
## 覆盖加宽后的柱阵、南侧出生点（0,3）和木头测试格（2,3），避免生成物占住基地或开局通道。
const SPAWN_CLEAR := Rect2i(-4, -3, 9, 8)
## 出生点附近保底资源：西侧一颗蓝水晶、东侧一簇铜矿脉，避开基地、柱阵与出生通道。
const SPAWN_BLUE_CRYSTAL := Vector2i(-3, 3)
const SPAWN_COPPER_CELLS := [
	Vector2i(4, 2), Vector2i(4, 3), Vector2i(4, 4), Vector2i(3, 4),
]
const COPPER_GROUP_SIDE: int = 8
const COPPER_GROUP_CHANCE: float = 0.16
const CRYSTAL_CHUNK_CHANCE: float = 0.38
const JUNGLE: StringName = &"jungle"
const ROCK_CANDIDATE_SIDE: int = 4
const ROCK_CANDIDATE_CHANCE: float = 0.36
const LARGE_ROCK_CHANCE: float = 0.28

enum DepositKind { NONE = 0, COPPER_ORE = 1, BLUE_CRYSTAL = 2 }

# 每种用途分配稳定编号。地表、树和草各自取样，改变一类规则不会因随机数读取顺序影响其它类。
enum Channel { OPENING = 11, PATCH = 12, DETAIL = 13, TREE_X = 21, TREE_Y = 22,
	TREE_PRESENCE = 23, TREE_SIZE = 24, TREE_ART = 25, GRASS_PRESENCE = 31, GRASS_ART = 32,
	ROCK_PRESENCE = 41, ROCK_OFFSET = 42, ROCK_SIZE = 43, ROCK_ART = 44,
	COPPER_PRESENCE = 51, COPPER_SHAPE = 52, CRYSTAL_PRESENCE = 53, CRYSTAL_POS = 54 }

class Chunk:
	var origin: Vector2i
	# 苔量含一格外沿。树索引和草按各自区块的 16×16 格保存，0 表示该格无对应物件。
	var moss := PackedByteArray()
	var tree_index := PackedByteArray()
	var grass := PackedByteArray()
	# 石头整块归属单一区块。存档保存根格记录，读取时重建下面的本地占格索引。
	var rock_index := PackedByteArray()
	var rocks: Array[Layout.Placement] = []
	var rocks_initialized: bool = false
	var cell_payloads: Dictionary[int, PackedByteArray] = {}
	# 破坏记录归属物件左上根格。跨区块树的生成快照留在原处供校验和查找归属。
	var removed_nature: Dictionary[int, bool] = {}
	# 包含跨界伸入的树，用于本区块占格查询。只有左上格所在区块负责创建精灵和碰撞。
	var trees: Array[Layout.Placement] = []

	func _init() -> void:
		rock_index.resize(SIDE * SIDE)

	func moss_at(local: Vector2i) -> float:
		return moss[(local.y + 1) * MASK_SIDE + local.x + 1] / 255.0

	func natural_at(local: Vector2i) -> Layout.Placement:
		var index := local.y * SIDE + local.x
		var tree_id := tree_index[index]
		if tree_id > 0:
			return trees[tree_id - 1]
		var rock_id := rock_index[index]
		if rock_id > 0:
			return rocks[rock_id - 1]
		var variant := grass[index] - 1
		if variant < 0:
			return null
		return Layout.Placement.new(Layout.Kind.GRASS, Rect2i(origin + local, Vector2i.ONE), variant)

	## 创建与读档共用占地校验。完全检查后再登记，失败时区块的占格表不会只写入一部分。
	func try_add_rock(rock: Layout.Placement, require_empty_payload: bool = false) -> bool:
		var local := Rect2i(rock.cells.position - origin, rock.cells.size)
		if not Rect2i(Vector2i.ZERO, Vector2i(SIDE, SIDE)).encloses(local) or rocks.size() >= 255:
			return false
		for y in range(local.position.y, local.end.y):
			for x in range(local.position.x, local.end.x):
				var index := y * SIDE + x
				if tree_index[index] != 0 or grass[index] != 0 or rock_index[index] != 0:
					return false
				if require_empty_payload and cell_payloads.has(index):
					return false
		rocks.append(rock)
		for y in range(local.position.y, local.end.y):
			for x in range(local.position.x, local.end.x):
				rock_index[y * SIDE + x] = rocks.size()
		return true


var seed_value: int
var tree_density: float
var grass_density: float


func _init(p_seed: int, p_tree_density: float, p_grass_density: float) -> void:
	seed_value = p_seed
	tree_density = p_tree_density
	grass_density = p_grass_density


static func floor_div(value: int, divisor: int) -> int:
	# 整数除法直接使用会向零截断。先减去正余数，使 -1 属于第 -1 区块的最后一格。
	@warning_ignore("integer_division")
	return (value - posmod(value, divisor)) / divisor


static func cell_to_chunk(cell: Vector2i) -> Vector2i:
	return Vector2i(floor_div(cell.x, SIDE), floor_div(cell.y, SIDE))


static func biome_at(_cell: Vector2i) -> StringName:
	# 目前只有丛林群系。泥地和苔地是同一群系里的地表变化。
	return JUNGLE


## 展示层从生成坐标获得基地；不依赖档里有没有摆设记录，跨四区块也只实例化一次。
static func spawn_base_at(coordinate: Vector2i) -> Rect2i:
	return BASE_FOOTPRINT if coordinate == BASE_CHUNK else Rect2i()


func generate_chunk(coordinate: Vector2i) -> Chunk:
	# 先得到地表并登记树的完整占地，再在剩余格生成草。
	var chunk := Chunk.new()
	chunk.origin = coordinate * SIDE
	chunk.moss = _build_moss(chunk.origin)
	chunk.tree_index.resize(SIDE * SIDE)
	chunk.grass.resize(SIDE * SIDE)
	_place_trees(chunk)
	_place_grass(chunk)
	place_rocks(chunk)
	return chunk


func _word(cell: Vector2i, channel: int) -> int:
	# 用整数混合种子、坐标和用途编号。每步只保留低 32 位，避免运算依靠溢出行为。
	const MASK: int = 0xffffffff
	const MIX: int = 0x45d9f3b
	var h := (seed_value ^ (seed_value >> 32)) & MASK
	h = ((h ^ (cell.x & MASK)) * MIX) & MASK
	h = ((h ^ (cell.y & MASK)) * MIX) & MASK
	h = ((h ^ channel) * MIX) & MASK
	h = ((h ^ (h >> 16)) * MIX) & MASK
	h = ((h ^ (h >> 16)) * MIX) & MASK
	return h ^ (h >> 16)


func _unit(cell: Vector2i, channel: int) -> float:
	return _word(cell, channel) / 4294967296.0


func _noise_patch(start: Vector2i, period: int, channel: int) -> PackedFloat32Array:
	# 只对稀疏噪声网格的角点取随机值。相邻区块引用同一组绝对角点，在周期内做平滑插值。
	var last := start + Vector2i.ONE * (MASK_SIDE - 1)
	var first_corner := Vector2i(floor_div(start.x, period), floor_div(start.y, period))
	var last_corner := Vector2i(floor_div(last.x, period), floor_div(last.y, period)) + Vector2i.ONE
	var width := last_corner.x - first_corner.x + 1
	var height := last_corner.y - first_corner.y + 1
	var corners := PackedFloat32Array()
	corners.resize(width * height)
	for y in range(height):
		for x in range(width):
			corners[y * width + x] = _unit(first_corner + Vector2i(x, y), channel) * 2.0 - 1.0
	var column_indices := PackedInt32Array()
	var column_weights := PackedFloat32Array()
	for x in range(MASK_SIDE):
		column_indices.append(floor_div(start.x + x, period) - first_corner.x)
		column_weights.append(smoothstep(0.0, 1.0, posmod(start.x + x, period) / float(period)))
	var patch := PackedFloat32Array()
	patch.resize(MASK_SIDE * MASK_SIDE)
	for y in range(MASK_SIDE):
		var row := (floor_div(start.y + y, period) - first_corner.y) * width
		var v := smoothstep(0.0, 1.0, posmod(start.y + y, period) / float(period))
		for x in range(MASK_SIDE):
			var index := row + column_indices[x]
			var u := column_weights[x]
			var above := lerpf(corners[index], corners[index + 1], u)
			var below := lerpf(corners[index + width], corners[index + width + 1], u)
			patch[y * MASK_SIDE + x] = lerpf(above, below, v)
	return patch


func _build_moss(origin: Vector2i) -> PackedByteArray:
	# 64、16、4 格的三层噪声分别决定成片林地、中型空地和局部边缘。
	# 苔量取样向四周多出一格，供跨界树检测以及地表 shader 的双线性过渡。
	var start := origin - Vector2i.ONE
	var openings := _noise_patch(start, 64, Channel.OPENING)
	var patches := _noise_patch(start, 16, Channel.PATCH)
	var details := _noise_patch(start, 4, Channel.DETAIL)
	var moss := PackedByteArray()
	moss.resize(MASK_SIDE * MASK_SIDE)
	for y in range(MASK_SIDE):
		for x in range(MASK_SIDE):
			var i := y * MASK_SIDE + x
			var value := 0.62 + 0.27 * openings[i] + 0.13 * patches[i] + 0.06 * details[i]
			var relative := start + Vector2i(x, y) - SPAWN_CELL
			if absi(relative.x) <= 12 and absi(relative.y) <= 9:
				var radius := (Vector2(relative) / Layout.CLEARING_RADII).length()
				var clearing_edge := radius + details[i] * 0.48
				var clearing_moss := clampf(0.5 + (clearing_edge - 1.0) * 0.8, 0.0, 1.0)
				value = lerpf(clearing_moss, value, smoothstep(1.0, 2.0, radius))
			moss[i] = roundi(clampf(value, 0.0, 1.0) * 255.0)
	return moss


func _place_trees(chunk: Chunk) -> void:
	var area := Rect2i(chunk.origin, Vector2i.ONE * SIDE)
	var step := Layout.TREE_CANDIDATE_STEP
	# 2×2 大树可以从北边或西边伸入一格。从边界外多枚举候选，本区块也能登记跨界占用。
	var first := area.position - Vector2i(2, 2)
	for gy in range(floor_div(first.y, step), floor_div(area.end.y - 1, step) + 1):
		for gx in range(floor_div(first.x, step), floor_div(area.end.x - 1, step) + 1):
			var candidate := Vector2i(gx, gy)
			if _unit(candidate, Channel.TREE_PRESENCE) >= tree_density:
				continue
			var root := candidate * step + Vector2i(
				_word(candidate, Channel.TREE_X) & 1, _word(candidate, Channel.TREE_Y) & 1)
			var large := _unit(candidate, Channel.TREE_SIZE) < Layout.LARGE_TREE_CHANCE
			var extent := Vector2i(2, 2) if large else Vector2i.ONE
			var footprint := Rect2i(root, extent)
			if not footprint.intersects(area) or footprint.intersects(SPAWN_CLEAR):
				continue
			_register_tree(chunk, area, footprint, large, _word(candidate, Channel.TREE_ART) & 3)


func _register_tree(chunk: Chunk, area: Rect2i, footprint: Rect2i, large: bool, variant: int) -> void:
	# 先检查整棵树的苔量，再只把与当前区块交叠的部分写进本区块的占格数组。
	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			if chunk.moss_at(Vector2i(x, y) - chunk.origin) < Layout.TREE_MIN_MOSS:
				return
	var kind := Layout.Kind.LARGE_TREE if large else Layout.Kind.SMALL_TREE
	chunk.trees.append(Layout.Placement.new(kind, footprint, variant))
	var inside := area.intersection(footprint)
	for y in range(inside.position.y, inside.end.y):
		for x in range(inside.position.x, inside.end.x):
			var local := Vector2i(x, y) - chunk.origin
			chunk.tree_index[local.y * SIDE + local.x] = chunk.trees.size()


func _place_grass(chunk: Chunk) -> void:
	# 草优先分布在林缘和苔地。树已占用的格子以及出生保护区直接跳过。
	for y in range(SIDE):
		for x in range(SIDE):
			var local := Vector2i(x, y)
			var cell := chunk.origin + local
			var i := y * SIDE + x
			if chunk.tree_index[i] != 0 or SPAWN_CLEAR.has_point(cell):
				continue
			var moss := chunk.moss_at(local)
			var edge := 1.0 - clampf(absf(moss - 0.52) / 0.30, 0.0, 1.0)
			var base := 0.42 if moss > 0.52 else 0.07
			if _unit(cell, Channel.GRASS_PRESENCE) < grass_density * (base + edge * 0.55):
				var roll := _word(cell, Channel.GRASS_ART)
				var variant := roll % 3 if moss > 0.52 else 2 + (roll & 1)
				chunk.grass[i] = variant + 1


## 新区块和旧档升级共用同一过程。候选组只在区块内部落地，载入顺序不会影响占格。
func place_rocks(chunk: Chunk) -> void:
	if chunk.rocks_initialized:
		return
	for y in range(0, SIDE, ROCK_CANDIDATE_SIDE):
		for x in range(0, SIDE, ROCK_CANDIDATE_SIDE):
			var group := chunk.origin + Vector2i(x, y)
			if _unit(group, Channel.ROCK_PRESENCE) >= ROCK_CANDIDATE_CHANCE:
				continue
			var kind := Layout.Kind.LARGE_ROCK if _unit(group, Channel.ROCK_SIZE) < LARGE_ROCK_CHANCE else Layout.Kind.SMALL_ROCK
			var footprint_size := Layout.footprint_size(kind)
			var variant := _word(group, Channel.ROCK_ART) & 1
			var start := _word(group, Channel.ROCK_OFFSET) % 9
			# 种子给出首次尝试位置。被树、草或建设占用时，尝试同组的其余位置。
			for i in range(9):
				var position_index := (start + i) % 9
				@warning_ignore("integer_division")
				var root := group + Vector2i(position_index % 3, position_index / 3)
				var footprint := Rect2i(root, footprint_size)
				if footprint.intersects(SPAWN_CLEAR):
					continue
				if chunk.try_add_rock(Layout.Placement.new(kind, footprint, variant), true):
					break
	# 空结果也标为已处理，避免反复尝试补生成或在挖掉后重生。
	chunk.rocks_initialized = true


## 无状态查询绝对世界格是否生成铜矿脉或蓝水晶；兼容已有旧区块存档且不随加载顺序变化。
func deposit_at(world_cell: Vector2i) -> int:
	if world_cell == SPAWN_BLUE_CRYSTAL:
		return DepositKind.BLUE_CRYSTAL
	if world_cell in SPAWN_COPPER_CELLS:
		return DepositKind.COPPER_ORE
	if SPAWN_CLEAR.has_point(world_cell):
		return DepositKind.NONE

	# 铜矿按 8×8 格组采样成簇（3～5 格），保持在组内 [1..6] 避免跨组粘连。
	var group := Vector2i(floor_div(world_cell.x, COPPER_GROUP_SIDE), floor_div(world_cell.y, COPPER_GROUP_SIDE))
	if _unit(group, Channel.COPPER_PRESENCE) < COPPER_GROUP_CHANCE:
		var shape_roll := _word(group, Channel.COPPER_SHAPE)
		var ox := 1 + (shape_roll % 5)
		var oy := 1 + ((shape_roll >> 4) % 5)
		var base := group * COPPER_GROUP_SIDE + Vector2i(ox, oy)
		var rel := world_cell - base
		var shape_id := (shape_roll >> 8) & 3
		if _copper_shape_has(shape_id, rel):
			return DepositKind.COPPER_ORE

	# 蓝水晶较为稀有，按 16×16 区块概率生成 1 格。
	var chunk_coord := cell_to_chunk(world_cell)
	if _unit(chunk_coord, Channel.CRYSTAL_PRESENCE) < CRYSTAL_CHUNK_CHANCE:
		var pos_roll := _word(chunk_coord, Channel.CRYSTAL_POS)
		var lx := 2 + (pos_roll % 12)
		var ly := 2 + ((pos_roll >> 8) % 12)
		if world_cell == chunk_coord * SIDE + Vector2i(lx, ly):
			return DepositKind.BLUE_CRYSTAL
	return DepositKind.NONE


func _copper_shape_has(shape_id: int, rel: Vector2i) -> bool:
	match shape_id:
		0:
			return rel.x >= 0 and rel.x <= 1 and rel.y >= 0 and rel.y <= 1
		1:
			return rel in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)]
		2:
			return rel in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2), Vector2i(0, 2)]
		_:
			return rel in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]
