extends RefCounted
## Seeded terrain and occupancy. Coordinates here are cells, not pixels.

const CELL_SIZE: int = 32
const DIMENSIONS := Vector2i(40, 30)
const BOUNDS := Rect2i(Vector2i.ZERO, DIMENSIONS)
const SPAWN_CELL := Vector2i(20, 15)
const SPAWN_CLEAR := Rect2i(SPAWN_CELL - Vector2i(2, 2), Vector2i(5, 5))
const WORLD_SIZE := Vector2(DIMENSIONS * CELL_SIZE)
const WORLD_ORIGIN := -WORLD_SIZE * 0.5
const CLEARING_RADII := Vector2(6.0, 4.2)
const TREE_CANDIDATE_STEP: int = 3
const LARGE_TREE_CHANCE: float = 0.42
const TREE_MIN_MOSS: float = 0.56

# 已有存档使用前三个编号，新增物件追加到末尾。
enum Kind { GRASS, SMALL_TREE, LARGE_TREE, SMALL_ROCK, LARGE_ROCK }

class Placement:
	var kind: Kind
	var cells: Rect2i
	var variant: int

	func _init(p_kind: Kind, p_cells: Rect2i, p_variant: int) -> void:
		kind = p_kind
		cells = p_cells
		variant = p_variant

	func is_solid() -> bool:
		return kind != Kind.GRASS

	func is_tree() -> bool:
		return kind == Kind.SMALL_TREE or kind == Kind.LARGE_TREE

	func is_rock() -> bool:
		return kind == Kind.SMALL_ROCK or kind == Kind.LARGE_ROCK


var terrain := PackedFloat32Array()
var occupancy := PackedInt32Array()
var placements: Array[Placement] = []


func generate(world_seed: int, tree_density: float, grass_density: float) -> void:
	terrain.resize(DIMENSIONS.x * DIMENSIONS.y)
	occupancy.resize(terrain.size())
	occupancy.fill(0)
	placements.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var noise := FastNoiseLite.new()
	noise.seed = world_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.16
	noise.fractal_octaves = 3

	for y in range(DIMENSIONS.y):
		for x in range(DIMENSIONS.x):
			var cell := Vector2i(x, y)
			var radial := Vector2(cell - SPAWN_CELL) / CLEARING_RADII
			var edge := radial.length() + noise.get_noise_2d(x, y) * 0.48
			terrain[_index(cell)] = clampf(0.5 + (edge - 1.0) * 0.8, 0.0, 1.0)

	# Reserve complete tree footprints before scattering grass.
	for y in range(1, DIMENSIONS.y - 2, TREE_CANDIDATE_STEP):
		for x in range(1, DIMENSIONS.x - 2, TREE_CANDIDATE_STEP):
			var cell := Vector2i(x + rng.randi_range(0, 1), y + rng.randi_range(0, 1))
			if rng.randf() < tree_density:
				var kind := Kind.LARGE_TREE if rng.randf() < LARGE_TREE_CHANCE else Kind.SMALL_TREE
				_try_place(cell, kind, rng.randi_range(0, 3))

	for y in range(DIMENSIONS.y):
		for x in range(DIMENSIONS.x):
			var cell := Vector2i(x, y)
			var moss := terrain[_index(cell)]
			var edge_weight := 1.0 - clampf(absf(moss - 0.52) / 0.30, 0.0, 1.0)
			var base_weight := 0.42 if moss > 0.52 else 0.07
			if rng.randf() < grass_density * (base_weight + edge_weight * 0.55):
				var variant := rng.randi_range(0, 2) if moss > 0.52 else rng.randi_range(2, 3)
				_try_place(cell, Kind.GRASS, variant)


func get_occupant(cell: Vector2i) -> Placement:
	if not BOUNDS.has_point(cell):
		return null
	var object_id := occupancy[_index(cell)]
	return placements[object_id - 1] if object_id > 0 else null


func moss_at(cell: Vector2i) -> float:
	return terrain[_index(cell)]


static func cell_to_world(cell: Vector2i) -> Vector2:
	return WORLD_ORIGIN + Vector2(cell * CELL_SIZE)


static func world_to_cell(point: Vector2) -> Vector2i:
	var cell := (point - WORLD_ORIGIN) / float(CELL_SIZE)
	return Vector2i(floori(cell.x), floori(cell.y))


static func _index(cell: Vector2i) -> int:
	return cell.y * DIMENSIONS.x + cell.x


func _try_place(cell: Vector2i, kind: Kind, variant: int) -> bool:
	var cells := Rect2i(cell, footprint_size(kind))
	if not BOUNDS.encloses(cells) or SPAWN_CLEAR.intersects(cells):
		return false

	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var index := _index(Vector2i(x, y))
			if occupancy[index] != 0:
				return false
			if kind != Kind.GRASS and terrain[index] < TREE_MIN_MOSS:
				return false

	placements.append(Placement.new(kind, cells, variant))
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			occupancy[_index(Vector2i(x, y))] = placements.size()
	return true


static func footprint_size(kind: Kind) -> Vector2i:
	return Vector2i(2, 2) if kind == Kind.LARGE_TREE or kind == Kind.LARGE_ROCK else Vector2i.ONE
