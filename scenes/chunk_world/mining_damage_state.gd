extends RefCounted
## 保存一个绝对根格上的伤势和命中部位。由 MiningSystem 持有，区块退出画面时仍可回血或接受修理。
## 血量只在当前游戏会话内保存。目标被拆除、替换或完全恢复时，由 MiningSystem 丢弃这条记录。

const Layout = preload("res://scenes/forest_preview/forest_layout.gd")

var placement: Layout.Placement
var target_kind: int
var target_id: int
var max_health: int
var _health_after_hit: float
var _regeneration_delay: float
var _regeneration_rate: float
var _elapsed_since_hit: float = 0.0
var _wear_after_hit := Vector4.ZERO


func _init(target: Layout.Placement, kind: int, id: int, health: int, delay: float, rate: float) -> void:
	placement = target
	target_kind = kind
	target_id = id
	max_health = health
	_health_after_hit = float(max_health)
	_regeneration_delay = delay
	_regeneration_rate = rate


func advance(delta: float) -> void:
	_elapsed_since_hit += delta


func get_health() -> float:
	var healing_time := maxf(0.0, _elapsed_since_hit - _regeneration_delay)
	return minf(max_health, _health_after_hit + healing_time * _regeneration_rate)


## 四个分量依次对应占地左上、右上、左下、右下。已回血的部分按比例淡化。
func get_wear() -> Vector4:
	var previous_loss := max_health - _health_after_hit
	if previous_loss <= 0.0:
		return Vector4.ZERO
	return _wear_after_hit * ((max_health - get_health()) / previous_loss)


func apply_hit(damage: float, hit_cell: Vector2i) -> void:
	var wear := get_wear()
	var local := hit_cell - placement.cells.position
	# 着色器只有四个命中分量。对超过 2×2 的占地也限制索引，避免运行时越界。
	var index := clampi(local.y, 0, 1) * 2 + clampi(local.x, 0, 1)
	_health_after_hit = maxf(0.0, get_health() - damage)
	_elapsed_since_hit = 0.0
	wear[index] += damage / float(max_health)
	_wear_after_hit = wear


## 砖厂完成一次修理时，比例保持不变，只减少剩余伤势。返回 true 表示可以回收伤势记录。
func apply_heal(amount: float) -> bool:
	var previous_health := get_health()
	var previous_loss := float(max_health) - previous_health
	if previous_loss <= 0.0:
		return true
	var new_health := minf(float(max_health), previous_health + maxf(0.0, amount))
	_wear_after_hit = get_wear() * ((float(max_health) - new_health) / previous_loss)
	_health_after_hit = new_health
	_elapsed_since_hit = 0.0
	return new_health >= float(max_health)
