extends RefCounted
## 统一管理平面世界的斜俯视纵向压缩、相机近大远小透视与可视化裁剪外扩。
## 逻辑坐标、碰撞与存档始终保持未投影的原世界格坐标，本类仅负责显示平面换算。

var y_scale: float = 1.0
var perspective_strength: float = 0.0
var view_center := Vector2.ZERO
var view_height: float = 324.0


## 同步当前相机的中心与可视高度，使鼠标反投影与 Shader 透视分母保持一致。
func update_camera_view(center: Vector2, height: float) -> void:
	view_center = center
	view_height = maxf(height, 1.0)


func ground_to_view(point: Vector2) -> Vector2:
	return point * Vector2(1.0, y_scale)


func view_to_ground(point: Vector2) -> Vector2:
	return point / Vector2(1.0, y_scale)


func rect_to_view(rect: Rect2) -> Rect2:
	return Rect2(ground_to_view(rect.position), ground_to_view(rect.size))


## 与 forest_perspective.gdshaderinc 中的 forest_perspective_weight 保持相同分母与近端截断。
func drawn_scale_at(view_y: float) -> float:
	var h := maxf(view_height, 1.0)
	var depth := minf((view_y - view_center.y) / h, 1.0)
	return 1.0 / (1.0 - perspective_strength * depth)


## 将局部平面坐标（已做地面纵向压缩）投影到受透视影响的显示位置。
func project_drawn(view_position: Vector2) -> Vector2:
	return view_center + (view_position - view_center) * drawn_scale_at(view_position.y)


## 与 forest_unproject_plane 使用同一个反投影，用于鼠标屏幕拾取与视口边缘估算。
func unproject_drawn(visual_position: Vector2) -> Vector2:
	var h := maxf(view_height, 1.0)
	var relative := visual_position - view_center
	var persp_scale := minf(1.0 + perspective_strength * relative.y / h, 1.0 / (1.0 - perspective_strength))
	return view_center + relative / maxf(persp_scale, 0.001)


## Godot 的 CPU 裁剪看不到顶点着色器位移，需要按画面外扩距离反算局部包围盒。
static func set_visual_bounds(item: CanvasItem, bounds: Rect2, cull_padding: Vector2) -> void:
	if cull_padding.is_zero_approx():
		RenderingServer.canvas_item_set_custom_rect(item.get_canvas_item(), false)
		return
	var inverse := item.get_global_transform().affine_inverse()
	var padding := inverse.x.abs() * cull_padding.x + inverse.y.abs() * cull_padding.y
	var expanded := Rect2(bounds.position - padding, bounds.size + padding * 2.0)
	RenderingServer.canvas_item_set_custom_rect(item.get_canvas_item(), true, expanded)
