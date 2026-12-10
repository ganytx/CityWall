extends StaticBody2D

const GRID_SIZE: int = 32
const FIELD_COLOR: Color = Color("#34473b")
const PATH_COLOR: Color = Color("#455446")
const GRID_COLOR: Color = Color("#3f5245")
const MARKER_BORDER: Color = Color("#202e26")


func _draw() -> void:
	# 四个顶点按左上、右上、右下、左下排列，地面与碰撞轮廓共用边界。
	var boundary := get_node("Boundary") as CollisionPolygon2D
	var points := boundary.polygon
	var area := Rect2(points[0], points[2] - points[0])
	draw_rect(area.grow(640.0), MARKER_BORDER)
	draw_rect(area, FIELD_COLOR)
	draw_rect(Rect2(area.position.x, -16.0, area.size.x, 32.0), PATH_COLOR)
	draw_rect(Rect2(-16.0, area.position.y, 32.0, area.size.y), PATH_COLOR)
	for x in range(int(area.position.x), int(area.end.x), GRID_SIZE):
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), GRID_COLOR, 1.0)
	for y in range(int(area.position.y), int(area.end.y), GRID_SIZE):
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), GRID_COLOR, 1.0)
	draw_rect(area.grow(-2.0), MARKER_BORDER, false, 4.0)

	# 地砖参照物随地图滑动，便于观察相机追赶与反向跟随。
	_draw_marker(Vector2(-128, 0), Color("#ad8762"))
	_draw_marker(Vector2(128, 0), Color("#89a76d"))
	_draw_marker(Vector2(0, -128), Color("#76959d"))
	_draw_marker(Vector2(0, 128), Color("#b6a674"))


func _draw_marker(center: Vector2, accent: Color) -> void:
	var square := Rect2(center - Vector2(12, 12), Vector2(24, 24))
	draw_rect(square, MARKER_BORDER)
	draw_rect(square.grow(-2.0), accent, false, 2.0)
	draw_rect(Rect2(center - Vector2(2, 2), Vector2(4, 4)), accent)
