extends RefCounted
## 只根据世界种子和绝对格坐标计算天然地图，与相机、场景加载顺序和存档读写无关。

const Layout = preload("res://scenes/forest_preview/forest_layout.gd")
const CELL_SIZE: int = Layout.CELL_SIZE
const SIDE: int = 16
const PIXELS: int = SIDE * CELL_SIZE
const MASK_SIDE: int = SIDE + 2
const SPAWN_CELL := Vector2i(8, 8)
const SPAWN_CLEAR := Rect2i(SPAWN_CELL - Vector2i(2, 2), Vector2i(5, 5))
const JUNGLE: StringName = &"jungle"

# 每种用途分配稳定编号。地表、树和草各自取样，改变一类规则不会因随机数读取顺序影响其它类。
enum Channel { OPENING = 11, PATCH = 12, DETAIL = 13, TREE_X = 21, TREE_Y = 22,
	TREE_PRESENCE = 23, TREE_SIZE = 24, TREE_ART = 25, GRASS_PRESENCE = 31, GRASS_ART = 32 }

class Chunk:
	var origin: Vector2i
	# 苔量含一格外沿。树索引和草按各自区块的 16×16 格保存，0 表示该格无对应物件。
	var moss := PackedByteArray()
	var tree_index := PackedByteArray()
	var grass := PackedByteArray()
	var cell_payloads: Dictionary[int, PackedByteArray] = {}
	# 包含跨界伸入的树，用于本区块占格查询。只有左上格所在区块负责创建精灵和碰撞。
	var trees: Array[Layout.Placement] = []

	func moss_at(local: Vector2i) -> float:
		return moss[(local.y + 1) * MASK_SIDE + local.x + 1] / 255.0

	func natural_at(local: Vector2i) -> Layout.Placement:
		var index := local.y * SIDE + local.x
		var tree_id := tree_index[index]
		if tree_id > 0:
			return trees[tree_id - 1]
		var variant := grass[index] - 1
		if variant < 0:
			return null
		return Layout.Placement.new(Layout.Kind.GRASS, Rect2i(origin + local, Vector2i.ONE), variant)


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


func generate_chunk(coordinate: Vector2i) -> Chunk:
	# 先得到地表，再登记树的完整占地，最后才在剩余格生成草。结果可直接写入存档。
	var chunk := Chunk.new()
	chunk.origin = coordinate * SIDE
	chunk.moss = _build_moss(chunk.origin)
	chunk.tree_index.resize(SIDE * SIDE)
	chunk.grass.resize(SIDE * SIDE)
	_place_trees(chunk)
	_place_grass(chunk)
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
