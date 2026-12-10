extends RefCounted
## Flat ground uses logical coordinates; upright sprites keep their original size.
## Physics shapes receive projected dimensions, never a scaled physics parent.

var y_scale: float = 1.0


func ground_to_view(point: Vector2) -> Vector2:
	return point * Vector2(1.0, y_scale)


func view_to_ground(point: Vector2) -> Vector2:
	return point / Vector2(1.0, y_scale)


func rect_to_view(rect: Rect2) -> Rect2:
	return Rect2(ground_to_view(rect.position), ground_to_view(rect.size))
