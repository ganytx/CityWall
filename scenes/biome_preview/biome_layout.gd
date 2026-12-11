extends RefCounted
## 四生态（森林 / 平原 / 雪地 / 沙漠）独立样板生成器：按格计算混合权重、植被岩石与裸露矿脉。

const CELL_SIZE: int = 32
const DIMENSIONS := Vector2i(48, 36)
const BOUNDS := Rect2i(Vector2i.ZERO, DIMENSIONS)
const SPAWN_CELL := Vector2i(24, 18)
const SPAWN_CLEAR := Rect2i(SPAWN_CELL - Vector2i(2, 2), Vector2i(5, 5))
const WORLD_SIZE := Vector2(DIMENSIONS * CELL_SIZE)
const WORLD_ORIGIN := -WORLD_SIZE * 0.5

enum Biome { FOREST = 0, PLAINS = 1, SNOW = 2, DESERT = 3 }
enum ViewMode { ALL_FOUR = 0, PLAINS = 1, SNOW = 2, DESERT = 3, FOREST = 4 }
enum Kind { TREE_LARGE, TREE_SMALL, ROCK_LARGE, ROCK_SMALL, FLORA, COPPER, CRYSTAL }


class Placement:
	var biome: int
	var kind: int
	var cells: Rect2i
	var variant: int

	func _init(p_biome: int, p_kind: int, p_cells: Rect2i, p_variant: int) -> void:
		biome = p_biome
		kind = p_kind
		cells = p_cells
		variant = p_variant

	func is_solid() -> bool:
		return kind in [Kind.TREE_LARGE, Kind.TREE_SMALL, Kind.ROCK_LARGE, Kind.ROCK_SMALL, Kind.CRYSTAL]

	func is_tree() -> bool:
		return kind == Kind.TREE_LARGE or kind == Kind.TREE_SMALL


var biome_weights := PackedColorArray()
var detail_field := PackedFloat32Array()
var occupancy := PackedInt32Array()
var placements: Array[Placement] = []


func generate(world_seed: int, mode: int = ViewMode.ALL_FOUR) -> void:
	var cell_count := DIMENSIONS.x * DIMENSIONS.y
	biome_weights.resize(cell_count)
	detail_field.resize(cell_count)
	occupancy.resize(cell_count)
	occupancy.fill(0)
	placements.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var noise_detail := FastNoiseLite.new()
	noise_detail.seed = world_seed
	noise_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_detail.frequency = 0.14
	noise_detail.fractal_octaves = 3

	var noise_border := FastNoiseLite.new()
	noise_border.seed = world_seed + 137
	noise_border.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_border.frequency = 0.08
	noise_border.fractal_octaves = 2

	for y in range(DIMENSIONS.y):
		for x in range(DIMENSIONS.x):
			var cell := Vector2i(x, y)
			var idx := _index(cell)
			var w := _compute_biome_weights(cell, mode, noise_border)
			biome_weights[idx] = w
			var b := _dominant_from_weights(w)
			var raw_n := clampf(0.5 + 0.5 * noise_detail.get_noise_2d(x, y), 0.0, 1.0)
			if b == Biome.PLAINS:
				detail_field[idx] = clampf(raw_n - 0.14, 0.0, 1.0)
			elif b == Biome.SNOW:
				detail_field[idx] = clampf(raw_n - 0.12, 0.0, 1.0)
			elif b == Biome.FOREST and mode == ViewMode.FOREST:
				var radial := (Vector2(cell - SPAWN_CELL) / Vector2(7.0, 5.0)).length()
				var clearing := clampf(0.5 + (radial + noise_detail.get_noise_2d(x, y) * 0.4 - 1.0) * 0.8, 0.0, 1.0)
				detail_field[idx] = lerpf(clearing, raw_n, smoothstep(1.0, 2.0, radial))
			else:
				detail_field[idx] = raw_n

	# 1. 先按 3×3 步长尝试放置各生态大/小树木（沙漠不生树与仙人掌）。
	for y in range(1, DIMENSIONS.y - 2, 3):
		for x in range(1, DIMENSIONS.x - 2, 3):
			var cell := Vector2i(x + rng.randi_range(0, 1), y + rng.randi_range(0, 1))
			if not BOUNDS.has_point(cell):
				continue
			var b := dominant_biome_at(cell)
			var tree_chance := 0.0
			var large_chance := 0.45
			if b == Biome.FOREST:
				tree_chance = 0.64
				large_chance = 0.58
			elif b == Biome.SNOW:
				tree_chance = 0.34
				large_chance = 0.40
			elif b == Biome.PLAINS:
				tree_chance = 0.16
				large_chance = 0.45
			if rng.randf() < tree_chance:
				var kind := Kind.TREE_LARGE if rng.randf() < large_chance else Kind.TREE_SMALL
				_try_place(b, cell, kind, rng.randi_range(0, 3))

	# 2. 放置矿脉与生态特色岩石（沙漠集中铜矿，雪地少量蓝水晶，平原极少量双矿）。
	for y in range(2, DIMENSIONS.y - 2, 4):
		for x in range(2, DIMENSIONS.x - 2, 4):
			var group_cell := Vector2i(x + rng.randi_range(-1, 1), y + rng.randi_range(-1, 1))
			if not BOUNDS.has_point(group_cell):
				continue
			var b := dominant_biome_at(group_cell)
			var roll := rng.randf()
			if b == Biome.DESERT:
				if roll < 0.24:
					_place_copper_cluster(b, group_cell, rng)
				elif roll < 0.56:
					var rk := Kind.ROCK_LARGE if rng.randf() < 0.46 else Kind.ROCK_SMALL
					_try_place(b, group_cell, rk, rng.randi_range(0, 2))
			elif b == Biome.SNOW:
				if roll < 0.12:
					_try_place(b, group_cell, Kind.CRYSTAL, 0)
				elif roll < 0.40:
					var rk := Kind.ROCK_LARGE if rng.randf() < 0.42 else Kind.ROCK_SMALL
					_try_place(b, group_cell, rk, rng.randi_range(0, 1))
			elif b == Biome.FOREST:
				if roll < 0.34:
					var rk := Kind.ROCK_LARGE if rng.randf() < 0.36 else Kind.ROCK_SMALL
					_try_place(b, group_cell, rk, rng.randi_range(0, 1))
			elif b == Biome.PLAINS:
				if roll < 0.03:
					_try_place(b, group_cell, Kind.COPPER, 0)
				elif roll < 0.055:
					_try_place(b, group_cell, Kind.CRYSTAL, 0)
				elif roll < 0.19:
					_try_place(b, group_cell, Kind.ROCK_SMALL, 0)

	# 3. 铺设各生态地表矮草/枯木枝等非碰撞细节。
	for y in range(DIMENSIONS.y):
		for x in range(DIMENSIONS.x):
			var cell := Vector2i(x, y)
			if occupancy[_index(cell)] != 0 or SPAWN_CLEAR.has_point(cell):
				continue
			var b := dominant_biome_at(cell)
			var flora_chance := 0.16
			if b == Biome.FOREST:
				flora_chance = 0.28
			elif b == Biome.PLAINS:
				flora_chance = 0.22
			elif b == Biome.SNOW:
				flora_chance = 0.09
			elif b == Biome.DESERT:
				flora_chance = 0.10
			if rng.randf() < flora_chance:
				_try_place(b, cell, Kind.FLORA, rng.randi_range(0, 3))


func dominant_biome_at(cell: Vector2i) -> int:
	if not BOUNDS.has_point(cell):
		return Biome.FOREST
	return _dominant_from_weights(biome_weights[_index(cell)])


static func biome_label(biome_id: int) -> String:
	match biome_id:
		Biome.FOREST:
			return "森林 (多树 · 中石)"
		Biome.PLAINS:
			return "平原 (少树少石 · 极少铜/水晶)"
		Biome.SNOW:
			return "雪地 (少量蓝水晶 · 无沙漠植物)"
		Biome.DESERT:
			return "沙漠 (无仙人掌 · 中量铜矿)"
		_:
			return "未知"


static func footprint_size(kind: int) -> Vector2i:
	if kind == Kind.TREE_LARGE or kind == Kind.ROCK_LARGE:
		return Vector2i(2, 2)
	return Vector2i.ONE


static func cell_to_world(cell: Vector2i) -> Vector2:
	return WORLD_ORIGIN + Vector2(cell * CELL_SIZE)


static func world_to_cell(point: Vector2) -> Vector2i:
	return Vector2i(((point - WORLD_ORIGIN) / CELL_SIZE).floor())


func _compute_biome_weights(cell: Vector2i, mode: int, noise_border: FastNoiseLite) -> Color:
	if mode == ViewMode.FOREST:
		return Color(1.0, 0.0, 0.0, 0.0)
	if mode == ViewMode.PLAINS:
		return Color(0.0, 1.0, 0.0, 0.0)
	if mode == ViewMode.SNOW:
		return Color(0.0, 0.0, 1.0, 0.0)
	if mode == ViewMode.DESERT:
		return Color(0.0, 0.0, 0.0, 1.0)

	# 全景四生态模式：NW=森林, NE=雪地, SW=平原, SE=沙漠，带自然噪声边界过渡。
	var warp := Vector2(
		noise_border.get_noise_2d(float(cell.x), float(cell.y)) * 5.0,
		noise_border.get_noise_2d(float(cell.x) + 120.0, float(cell.y) - 80.0) * 4.5
	)
	var p := Vector2(cell) - Vector2(SPAWN_CELL) + warp
	var blend := 2.4
	var w_west := clampf(0.5 - p.x / blend, 0.0, 1.0)
	var w_east := 1.0 - w_west
	var w_north := clampf(0.5 - p.y / blend, 0.0, 1.0)
	var w_south := 1.0 - w_north
	return Color(
		w_west * w_north,
		w_west * w_south,
		w_east * w_north,
		w_east * w_south
	)


static func _dominant_from_weights(w: Color) -> int:
	var best_b := Biome.FOREST
	var best_v := w.r
	if w.g > best_v:
		best_v = w.g
		best_b = Biome.PLAINS
	if w.b > best_v:
		best_v = w.b
		best_b = Biome.SNOW
	if w.a > best_v:
		best_b = Biome.DESERT
	return best_b


func _place_copper_cluster(biome_id: int, center: Vector2i, rng: RandomNumberGenerator) -> void:
	var offsets: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1)]
	if rng.randf() < 0.5:
		offsets.append(Vector2i(1, 1))
	for off in offsets:
		_try_place(biome_id, center + off, Kind.COPPER, 0)


func _try_place(biome_id: int, root: Vector2i, kind: int, variant: int) -> void:
	var fp := Rect2i(root, footprint_size(kind))
	if not BOUNDS.encloses(fp) or fp.intersects(SPAWN_CLEAR):
		return
	for y in range(fp.position.y, fp.end.y):
		for x in range(fp.position.x, fp.end.x):
			if occupancy[_index(Vector2i(x, y))] != 0:
				return
	var entry := Placement.new(biome_id, kind, fp, variant)
	placements.append(entry)
	var pid := placements.size()
	for y in range(fp.position.y, fp.end.y):
		for x in range(fp.position.x, fp.end.x):
			occupancy[_index(Vector2i(x, y))] = pid


func _index(cell: Vector2i) -> int:
	return cell.y * DIMENSIONS.x + cell.x
