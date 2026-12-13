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
const BIOME_FOREST: StringName = &"forest"
const BIOME_PLAINS: StringName = &"plains"
const BIOME_SNOW: StringName = &"snow"
const BIOME_DESERT: StringName = &"desert"
const ROCK_CANDIDATE_SIDE: int = 4
const ROCK_CANDIDATE_CHANCE: float = 0.36
const LARGE_ROCK_CHANCE: float = 0.28

enum BiomeId { FOREST = 0, PLAINS = 1, SNOW = 2, DESERT = 3 }
enum DepositKind { NONE = 0, COPPER_ORE = 1, BLUE_CRYSTAL = 2 }

# 每种用途分配稳定编号。地表、树和草各自取样，改变一类规则不会因随机数读取顺序影响其它类。
enum Channel { OPENING = 11, PATCH = 12, DETAIL = 13, TREE_X = 21, TREE_Y = 22,
	TREE_PRESENCE = 23, TREE_SIZE = 24, TREE_ART = 25, GRASS_PRESENCE = 31, GRASS_ART = 32,
	ROCK_PRESENCE = 41, ROCK_OFFSET = 42, ROCK_SIZE = 43, ROCK_ART = 44,
	COPPER_PRESENCE = 51, COPPER_SHAPE = 52, CRYSTAL_PRESENCE = 53, CRYSTAL_POS = 54, SNOW_CRYSTAL_EXTRA = 55,
	BIOME_WARP_X = 61, BIOME_WARP_Y = 62, BIOME_WARP_FINE_X = 63, BIOME_WARP_FINE_Y = 64,
	BIOME_SITE_X = 65, BIOME_SITE_Y = 66, BIOME_KIND = 67, BIOME_NEIGHBOR_ORDER = 68 }

class Chunk:
	var origin: Vector2i
	# 苔量含一格外沿。树索引和草按各自区块的 16×16 格保存，0 表示该格无对应物件。
	var moss := PackedByteArray()
	var tree_index := PackedByteArray()
	var grass := PackedByteArray()
	# 仅在常驻内存复用。后台完成后整块移交主线程，不写入区块存档。
	var biome_mask_bytes := PackedByteArray()
	var cell_weights := PackedColorArray()
	var deposits := PackedByteArray()
	# 新生成区块启用第二个雪地候选点。旧区块读档时由可选字段决定，避免在旧建筑里长出矿点。
	var extra_snow_crystals: bool = true
	# 石头整块归属单一区块。存档保存根格记录，读取时重建下面的本地占格索引。
	var rock_index := PackedByteArray()
	var rocks: Array[Layout.Placement] = []
	var rocks_initialized: bool = false
	var cell_payloads: Dictionary[int, PackedByteArray] = {}
	# 破坏记录归属物件左上根格。跨区块树的生成快照留在原处供校验和查找归属。
	var removed_nature: Dictionary[int, bool] = {}
	# 水晶由种子推算，没有树石那样的根格记录。单独保存破碎格，铺拆地板都不能让它重生。
	var removed_crystals: Dictionary[int, bool] = {}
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

## 生态分布与分生态资源参数（默认单片约 8～9 区块，由 ChunkWorld 统一配置同步）。
var biome_cell_side: int = 46
var biome_blend_cells: float = 5.5
var forest_biome_weight: float = 0.40
var plains_biome_weight: float = 0.36
var snow_biome_weight: float = 0.12
var desert_biome_weight: float = 0.12
var plains_tree_density: float = 0.14
var snow_tree_density: float = 0.30
var forest_rock_chance: float = 0.36
var plains_rock_chance: float = 0.16
var snow_rock_chance: float = 0.28
var desert_rock_chance: float = 0.32
var forest_copper_chance: float = 0.03
var plains_copper_chance: float = 0.04
var desert_copper_chance: float = 0.34
var forest_crystal_chance: float = 0.04
var plains_crystal_chance: float = 0.06
var snow_crystal_chance: float = 0.58
var snow_crystal_density_multiplier: float = 2.0
## 可选宏观生态覆盖表（供只读展示世界精确编排巡游路径，正式世界留空不受任何影响）。
var macro_biome_overrides: Dictionary[Vector2i, int] = {}

## 单个生成器独享的宏观采样缓存。只在后台参数固定后启用，菜单可继续动态覆盖生态。
var cache_macro_samples := false
var _sites: Dictionary[Vector2i, Vector2] = {}
var _kinds: Dictionary[Vector2i, int] = {}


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


static func biome_name_from_id(biome_id: int) -> StringName:
	match biome_id:
		BiomeId.PLAINS:
			return BIOME_PLAINS
		BiomeId.SNOW:
			return BIOME_SNOW
		BiomeId.DESERT:
			return BIOME_DESERT
		_:
			return BIOME_FOREST


static func biome_display_name(biome_id: int) -> String:
	match biome_id:
		BiomeId.PLAINS:
			return "平原"
		BiomeId.SNOW:
			return "雪地"
		BiomeId.DESERT:
			return "沙漠"
		_:
			return "森林"


static func dominant_biome_from_weights(w: Color) -> int:
	var best_id: int = BiomeId.FOREST
	var best_val: float = w.r
	if w.g > best_val:
		best_val = w.g
		best_id = BiomeId.PLAINS
	if w.b > best_val:
		best_val = w.b
		best_id = BiomeId.SNOW
	if w.a > best_val:
		best_id = BiomeId.DESERT
	return best_id


## 无状态查询世界格四生态混合权重：RGBA 依次对应 森林 / 平原 / 雪地 / 沙漠，和为 1。
func biome_weights_at(world_cell: Vector2i) -> Color:
	var wx := _noise_at(world_cell, 24, Channel.BIOME_WARP_X) * 6.5 + _noise_at(world_cell, 10, Channel.BIOME_WARP_FINE_X) * 2.5
	var wy := _noise_at(world_cell, 24, Channel.BIOME_WARP_Y) * 6.5 + _noise_at(world_cell, 10, Channel.BIOME_WARP_FINE_Y) * 2.5
	return _voronoi_weights_at(Vector2(world_cell) + Vector2(wx, wy))


func biome_id_at(world_cell: Vector2i) -> int:
	return dominant_biome_from_weights(biome_weights_at(world_cell))


func biome_at(world_cell: Vector2i) -> StringName:
	return biome_name_from_id(biome_id_at(world_cell))


## 为地表着色器生成 18×18（四边含 1 格边界余量）的 RGBA8 生态混合遮罩，保证相邻区块接缝连续。
func build_biome_mask(origin: Vector2i) -> Image:
	return Image.create_from_data(MASK_SIDE, MASK_SIDE, false, Image.FORMAT_RGBA8, _biome_mask_bytes(origin))


## 工作线程只构造字节，不创建纹理或访问渲染服务器。菜单仍复用上面的 Image 入口。
func _biome_mask_bytes(origin: Vector2i) -> PackedByteArray:
	var start := origin - Vector2i.ONE
	var warp_cx := _noise_patch(start, 24, Channel.BIOME_WARP_X)
	var warp_cy := _noise_patch(start, 24, Channel.BIOME_WARP_Y)
	var warp_fx := _noise_patch(start, 10, Channel.BIOME_WARP_FINE_X)
	var warp_fy := _noise_patch(start, 10, Channel.BIOME_WARP_FINE_Y)
	var bytes := PackedByteArray()
	bytes.resize(MASK_SIDE * MASK_SIDE * 4)
	for y in range(MASK_SIDE):
		for x in range(MASK_SIDE):
			var i := y * MASK_SIDE + x
			var cell := start + Vector2i(x, y)
			var warped := Vector2(cell) + Vector2(
				warp_cx[i] * 6.5 + warp_fx[i] * 2.5,
				warp_cy[i] * 6.5 + warp_fy[i] * 2.5
			)
			var w := _voronoi_weights_at(warped)
			var b_idx := i * 4
			bytes[b_idx] = roundi(clampf(w.r, 0.0, 1.0) * 255.0)
			bytes[b_idx + 1] = roundi(clampf(w.g, 0.0, 1.0) * 255.0)
			bytes[b_idx + 2] = roundi(clampf(w.b, 0.0, 1.0) * 255.0)
			bytes[b_idx + 3] = roundi(clampf(w.a, 0.0, 1.0) * 255.0)
	return bytes


## 逐格生态按原函数求值，避免用量化后的 RGBA8 地表遮罩判断生态边界。
## 矿点只缓存天然分布，水晶是否已破坏仍由 deposit_at 实时判断。
func prepare_stream_data(chunk: Chunk) -> void:
	chunk.biome_mask_bytes = _biome_mask_bytes(chunk.origin)
	chunk.cell_weights.resize(SIDE * SIDE)
	chunk.deposits.resize(SIDE * SIDE)
	for y in range(SIDE):
		for x in range(SIDE):
			var i := y * SIDE + x
			var cell := chunk.origin + Vector2i(x, y)
			chunk.cell_weights[i] = biome_weights_at(cell)
			chunk.deposits[i] = deposit_at(cell)


## 旧存档和传送路径也可独立查询；跨区块物件使用其真实根格计算。
func cell_weights_at(cell: Vector2i, data: Chunk) -> Color:
	var local := cell - data.origin
	if not data.cell_weights.is_empty() and Rect2i(Vector2i.ZERO, Vector2i.ONE * SIDE).has_point(local):
		return data.cell_weights[local.y * SIDE + local.x]
	return biome_weights_at(cell)


func _noise_at(cell: Vector2i, period: int, channel: int) -> float:
	var cx := floor_div(cell.x, period)
	var cy := floor_div(cell.y, period)
	var u := smoothstep(0.0, 1.0, posmod(cell.x, period) / float(period))
	var v := smoothstep(0.0, 1.0, posmod(cell.y, period) / float(period))
	var n00 := _unit(Vector2i(cx, cy), channel) * 2.0 - 1.0
	var n10 := _unit(Vector2i(cx + 1, cy), channel) * 2.0 - 1.0
	var n01 := _unit(Vector2i(cx, cy + 1), channel) * 2.0 - 1.0
	var n11 := _unit(Vector2i(cx + 1, cy + 1), channel) * 2.0 - 1.0
	return lerpf(lerpf(n00, n10, u), lerpf(n01, n11, u), v)


func _biome_cell_site(macro_cell: Vector2i) -> Vector2:
	var side := float(maxi(16, biome_cell_side))
	if macro_cell == Vector2i.ZERO:
		return Vector2.ZERO
	var jx := (_unit(macro_cell, Channel.BIOME_SITE_X) * 2.0 - 1.0) * (side * 0.24)
	var jy := (_unit(macro_cell, Channel.BIOME_SITE_Y) * 2.0 - 1.0) * (side * 0.24)
	return Vector2(macro_cell) * side + Vector2(jx, jy)


func _biome_kind_for_macro(macro_cell: Vector2i) -> int:
	if macro_biome_overrides.has(macro_cell):
		return int(macro_biome_overrides[macro_cell])
	if macro_cell == Vector2i.ZERO:
		return BiomeId.FOREST
	# 内圈 4 个正交近邻只铺设温带生态（森林/平原），避免刚出基地即被沙漠与雪地紧贴包围。
	if absi(macro_cell.x) + absi(macro_cell.y) == 1:
		var inner_pool: Array[int] = [BiomeId.FOREST, BiomeId.PLAINS, BiomeId.PLAINS, BiomeId.FOREST]
		var slot := 0
		if macro_cell == Vector2i(1, 0):
			slot = 0
		elif macro_cell == Vector2i(0, 1):
			slot = 1
		elif macro_cell == Vector2i(-1, 0):
			slot = 2
		else:
			slot = 3
		return _pick_shuffled_biome(inner_pool, slot, _word(Vector2i.ZERO, Channel.BIOME_NEIGHBOR_ORDER))
	# 次近对角 4 格保底各分布 1 处雪地与沙漠（约 4 区块外），既降低总体频次又确保任一种子均有雪地水晶与沙漠铜矿。
	if absi(macro_cell.x) == 1 and absi(macro_cell.y) == 1:
		var diag_pool: Array[int] = [BiomeId.SNOW, BiomeId.DESERT, BiomeId.FOREST, BiomeId.PLAINS]
		var d_slot := 0
		if macro_cell == Vector2i(1, 1):
			d_slot = 0
		elif macro_cell == Vector2i(-1, 1):
			d_slot = 1
		elif macro_cell == Vector2i(-1, -1):
			d_slot = 2
		else:
			d_slot = 3
		return _pick_shuffled_biome(diag_pool, d_slot, _word(Vector2i.ONE, Channel.BIOME_NEIGHBOR_ORDER))

	var wf := maxf(0.0, forest_biome_weight)
	var wp := maxf(0.0, plains_biome_weight)
	var ws := maxf(0.0, snow_biome_weight)
	var wd := maxf(0.0, desert_biome_weight)
	var w_total := wf + wp + ws + wd
	if w_total <= 0.0001:
		return BiomeId.FOREST
	var roll := _unit(macro_cell, Channel.BIOME_KIND) * w_total
	if roll < wf:
		return BiomeId.FOREST
	if roll < wf + wp:
		return BiomeId.PLAINS
	if roll < wf + wp + ws:
		return BiomeId.SNOW
	return BiomeId.DESERT


static func _pick_shuffled_biome(pool: Array[int], slot: int, perm_seed: int) -> int:
	for idx in range(pool.size() - 1, 0, -1):
		var swap_idx: int = (perm_seed >> (idx * 3)) % (idx + 1)
		var tmp: int = pool[idx]
		pool[idx] = pool[swap_idx]
		pool[swap_idx] = tmp
	return pool[slot]


func _voronoi_weights_at(warped: Vector2) -> Color:
	var side := maxi(16, biome_cell_side)
	var half_side := float(side) * 0.5
	var center_macro := Vector2i(
		floor_div(floori(floorf(warped.x + half_side)), side),
		floor_div(floori(floorf(warped.y + half_side)), side)
	)
	var dists := PackedFloat32Array()
	var kinds := PackedInt32Array()
	dists.resize(9)
	kinds.resize(9)
	var min_dist: float = INF
	var idx: int = 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var mc := center_macro + Vector2i(dx, dy)
			if cache_macro_samples and not _sites.has(mc):
				# 限制长途探索的常驻缓存。清空后仍以相同的种子和坐标计算。
				if _sites.size() >= 512:
					_sites.clear()
					_kinds.clear()
				_sites[mc] = _biome_cell_site(mc)
				_kinds[mc] = _biome_kind_for_macro(mc)
			var d := warped.distance_to(_sites[mc] if cache_macro_samples else _biome_cell_site(mc))
			dists[idx] = d
			kinds[idx] = _kinds[mc] if cache_macro_samples else _biome_kind_for_macro(mc)
			if d < min_dist:
				min_dist = d
			idx += 1
	var blend_w := maxf(0.5, biome_blend_cells)
	var accum := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for i in range(9):
		var t := clampf(1.0 - (dists[i] - min_dist) / blend_w, 0.0, 1.0)
		if t > 0.0:
			var w_smooth := t * t * (3.0 - 2.0 * t)
			accum[kinds[i]] += w_smooth
	var total: float = accum[0] + accum[1] + accum[2] + accum[3]
	if total <= 0.0001:
		return Color(1.0, 0.0, 0.0, 0.0)
	return Color(accum[0] / total, accum[1] / total, accum[2] / total, accum[3] / total)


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


func _tree_params_for_biome(biome_id: int) -> Vector2:
	# x = 树出现密度，y = 2×2 大树占比
	match biome_id:
		BiomeId.PLAINS:
			return Vector2(plains_tree_density, 0.45)
		BiomeId.SNOW:
			return Vector2(snow_tree_density, 0.42)
		BiomeId.DESERT:
			return Vector2(0.0, 0.0)
		_:
			return Vector2(tree_density, Layout.LARGE_TREE_CHANCE)


func _rock_params_for_biome(biome_id: int) -> Vector2:
	# x = 4×4 组石块生成概率，y = 大岩石（2×2）占比
	match biome_id:
		BiomeId.PLAINS:
			return Vector2(plains_rock_chance, 0.15)
		BiomeId.SNOW:
			return Vector2(snow_rock_chance, 0.35)
		BiomeId.DESERT:
			return Vector2(desert_rock_chance, 0.45)
		_:
			return Vector2(forest_rock_chance, LARGE_ROCK_CHANCE)


func _copper_chance_for_biome(biome_id: int) -> float:
	match biome_id:
		BiomeId.PLAINS:
			return plains_copper_chance
		BiomeId.SNOW:
			return 0.0
		BiomeId.DESERT:
			return desert_copper_chance
		_:
			return forest_copper_chance


func _crystal_chance_for_biome(biome_id: int) -> float:
	match biome_id:
		BiomeId.PLAINS:
			return plains_crystal_chance
		BiomeId.SNOW:
			return snow_crystal_chance
		BiomeId.DESERT:
			return 0.0
		_:
			return forest_crystal_chance


func _place_trees(chunk: Chunk) -> void:
	var area := Rect2i(chunk.origin, Vector2i.ONE * SIDE)
	var step := Layout.TREE_CANDIDATE_STEP
	# 2×2 大树可以从北边或西边伸入一格。从边界外多枚举候选，本区块也能登记跨界占用。
	var first := area.position - Vector2i(2, 2)
	for gy in range(floor_div(first.y, step), floor_div(area.end.y - 1, step) + 1):
		for gx in range(floor_div(first.x, step), floor_div(area.end.x - 1, step) + 1):
			var candidate := Vector2i(gx, gy)
			var root := candidate * step + Vector2i(
				_word(candidate, Channel.TREE_X) & 1, _word(candidate, Channel.TREE_Y) & 1)
			var root_biome := biome_id_at(root)
			if root_biome == BiomeId.DESERT:
				continue
			var params := _tree_params_for_biome(root_biome)
			if _unit(candidate, Channel.TREE_PRESENCE) >= params.x:
				continue
			var large := _unit(candidate, Channel.TREE_SIZE) < params.y
			var extent := Vector2i(2, 2) if large else Vector2i.ONE
			var footprint := Rect2i(root, extent)
			if not footprint.intersects(area) or footprint.intersects(SPAWN_CLEAR):
				continue
			_register_tree(chunk, area, footprint, large, _word(candidate, Channel.TREE_ART) & 3, root_biome == BiomeId.FOREST)


func _register_tree(chunk: Chunk, area: Rect2i, footprint: Rect2i, large: bool, variant: int, check_moss: bool) -> void:
	# 森林保持林间空地苔量阈值；平原与雪地树可分布于各自草甸或积雪覆盖面。
	if check_moss:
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
	# 草与低矮地被按生态特征散布，沙漠仅生成枯枝灌、旱草与干枯漂木（不含仙人掌）。
	for y in range(SIDE):
		for x in range(SIDE):
			var local := Vector2i(x, y)
			var cell := chunk.origin + local
			var i := y * SIDE + x
			if chunk.tree_index[i] != 0 or SPAWN_CLEAR.has_point(cell):
				continue
			var biome_id := biome_id_at(cell)
			var roll := _word(cell, Channel.GRASS_ART)
			var presence := _unit(cell, Channel.GRASS_PRESENCE)
			if biome_id == BiomeId.FOREST:
				var moss := chunk.moss_at(local)
				var edge := 1.0 - clampf(absf(moss - 0.52) / 0.30, 0.0, 1.0)
				var base := 0.42 if moss > 0.52 else 0.07
				if presence < grass_density * (base + edge * 0.55):
					var variant := roll % 3 if moss > 0.52 else 2 + (roll & 1)
					chunk.grass[i] = variant + 1
			elif biome_id == BiomeId.PLAINS:
				if presence < grass_density * 0.48:
					chunk.grass[i] = (roll & 3) + 1
			elif biome_id == BiomeId.SNOW:
				if presence < grass_density * 0.30:
					chunk.grass[i] = (roll & 3) + 1
			elif biome_id == BiomeId.DESERT:
				if presence < grass_density * 0.22:
					chunk.grass[i] = (roll & 3) + 1


## 新区块和旧档升级共用同一过程。候选组只在区块内部落地，载入顺序不会影响占格。
func place_rocks(chunk: Chunk) -> void:
	if chunk.rocks_initialized:
		return
	for y in range(0, SIDE, ROCK_CANDIDATE_SIDE):
		for x in range(0, SIDE, ROCK_CANDIDATE_SIDE):
			var group := chunk.origin + Vector2i(x, y)
			var biome_id := biome_id_at(group + Vector2i(1, 1))
			var rock_params := _rock_params_for_biome(biome_id)
			if _unit(group, Channel.ROCK_PRESENCE) >= rock_params.x:
				continue
			var kind := Layout.Kind.LARGE_ROCK if _unit(group, Channel.ROCK_SIZE) < rock_params.y else Layout.Kind.SMALL_ROCK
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


## 世界与地图传入所属区块，先检查破碎记录，再推算矿点（包括出生保底水晶）。
## 开始界面只展示原始地形，不传玩家区块。移除的格子不参与后续建造或碰撞判断。
func deposit_at(world_cell: Vector2i, data: Chunk = null) -> int:
	if data != null and not data.removed_crystals.is_empty():
		var local := world_cell - data.origin
		if data.removed_crystals.has(local.y * SIDE + local.x):
			return DepositKind.NONE
	if data != null and not data.deposits.is_empty():
		var relative := world_cell - data.origin
		if Rect2i(Vector2i.ZERO, Vector2i.ONE * SIDE).has_point(relative):
			return data.deposits[relative.y * SIDE + relative.x]
	if world_cell == SPAWN_BLUE_CRYSTAL:
		return DepositKind.BLUE_CRYSTAL
	if world_cell in SPAWN_COPPER_CELLS:
		return DepositKind.COPPER_ORE
	if SPAWN_CLEAR.has_point(world_cell):
		return DepositKind.NONE

	# 铜矿按 8×8 格组采样成簇（3～5 格），保持在组内 [1..6] 避免跨组粘连，并以簇中心判定所属生态。
	var group := Vector2i(floor_div(world_cell.x, COPPER_GROUP_SIDE), floor_div(world_cell.y, COPPER_GROUP_SIDE))
	var shape_roll := _word(group, Channel.COPPER_SHAPE)
	var ox := 1 + (shape_roll % 5)
	var oy := 1 + ((shape_roll >> 4) % 5)
	var base := group * COPPER_GROUP_SIDE + Vector2i(ox, oy)
	var rel := world_cell - base
	var shape_id := (shape_roll >> 8) & 3
	if _copper_shape_has(shape_id, rel):
		var copper_chance := _copper_chance_for_biome(biome_id_at(base))
		if copper_chance > 0.0 and _unit(group, Channel.COPPER_PRESENCE) < copper_chance:
			return DepositKind.COPPER_ORE

	# 保留原候选的位置和采样通道，雪地追加候选使用独立的出现概率。
	var chunk_coord := cell_to_chunk(world_cell)
	var pos_roll := _word(chunk_coord, Channel.CRYSTAL_POS)
	var lx := 2 + (pos_roll % 12)
	var ly := 2 + ((pos_roll >> 8) % 12)
	var crystal_cell := chunk_coord * SIDE + Vector2i(lx, ly)
	if world_cell == crystal_cell:
		var crystal_chance := _crystal_chance_for_biome(biome_id_at(crystal_cell))
		if crystal_chance > 0.0 and _unit(chunk_coord, Channel.CRYSTAL_PRESENCE) < crystal_chance:
			return DepositKind.BLUE_CRYSTAL
	# 沿 X 平移半个候选区域并回绕，保证两点不重合，同时维持相同的位置分布。
	# 两个候选都先经过出生区和铜矿判定，追加矿点只在自身所属生态为雪地时生成。
	if data == null or data.extra_snow_crystals:
		var extra_cell := chunk_coord * SIDE + Vector2i(2 + ((lx - 2 + 6) % 12), ly)
		if world_cell == extra_cell and biome_id_at(extra_cell) == BiomeId.SNOW:
			var extra_chance := snow_crystal_chance * clampf(snow_crystal_density_multiplier - 1.0, 0.0, 1.0)
			if _unit(chunk_coord, Channel.SNOW_CRYSTAL_EXTRA) < extra_chance:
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
