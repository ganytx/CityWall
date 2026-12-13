extends Control
## 只负责显示。轴序从正上方顺时针，与右侧五类建筑的阅读顺序相同。
## 这张图不接收点击；选择类别、核价和实际升级仍由工坊处理。

const Progression = preload("res://scenes/chunk_world/progression_system.gd")
const AXES: Array[String] = [
	Progression.WALL, Progression.TRANSPORT, Progression.PRODUCTION, Progression.POWER, Progression.GUN,
]
const LABELS: Array[String] = ["墙门", "运输", "生产", "电力", "机枪"]
const LABEL_SIZE := 10
const EDGE_PAD := 24.0

var _base := 1
var _levels := PackedInt64Array()
var _selected := ""


## 双列按钮与轴保持相同简称，详情仍显示原有完整名称。
static func short_title(group: String) -> String:
	var index := AXES.find(group)
	return LABELS[index] if index >= 0 else String(Progression.TITLES[group])


## 仓库或经验变化也会刷新升级页。仅当等级或选中项变化时重新提交绘制命令。
func update_levels(progress: Progression, selected: String) -> void:
	var values := PackedInt64Array()
	for key in AXES:
		values.append(progress.level(key))
	if progress.base_level == _base and values == _levels and selected == _selected:
		return
	_base = maxi(1, progress.base_level)
	_levels = values
	_selected = selected
	queue_redraw()


func _draw() -> void:
	if _levels.size() != AXES.size():
		return
	# 正五边形的下顶点只有 cos(36°) 倍半径。按实际包围盒居中，横纵用同一半径。
	var radius := minf((size.x * 0.5 - 12.0) / sin(TAU / 5.0),
		(size.y - EDGE_PAD * 2.0) / (1.0 + cos(PI / 5.0)))
	if radius <= 0.0:
		return
	var center := Vector2(size.x * 0.5, (size.y + radius * (1.0 - cos(PI / 5.0))) * 0.5)
	var gold := get_theme_color(&"accent", &"CityWallSkin")
	var cyan := get_theme_color(&"water", &"CityWallSkin")
	var paper := get_theme_color(&"paper", &"CityWallSkin")
	var ink := get_theme_color(&"ink", &"CityWallSkin")
	var rim := PackedVector2Array()
	var points := PackedVector2Array()
	for i in range(AXES.size()):
		var spoke := Vector2.UP.rotated(TAU * i / AXES.size()) * radius
		rim.append(center + spoke)
		# 直接除以当前主基地等级，一级也有真实长度。切勿按已升级次数或五轴最大值归一化。
		var ratio := clampf(float(_levels[i]) / float(_base), 0.0, 1.0)
		points.append(center + spoke * ratio)

	draw_style_box(get_theme_stylebox(&"panel", &"WorkshopInset"), Rect2(Vector2.ZERO, size))
	draw_colored_polygon(rim, Color(ink, 0.53))
	# 固定四等分作为比例参照，避免高等级存档逐级绘制数千圈。
	for step in range(1, 4):
		var ring := PackedVector2Array()
		for vertex in rim:
			ring.append(center.lerp(vertex, step / 4.0))
		_outline(ring, Color(gold, 0.32), 1.0)
	for i in range(AXES.size()):
		var chosen := AXES[i] == _selected
		draw_line(center, rim[i], gold if chosen else Color(paper, 0.38), 2.0 if chosen else 1.0)
	# 每个扇区单独填充，兼容差距很大的凹五边形。面积不足一个像素时只保留轮廓。
	for i in range(AXES.size()):
		var a := points[i]
		var b := points[(i + 1) % AXES.size()]
		if absf((a - center).cross(b - center)) >= 1.0:
			draw_colored_polygon(PackedVector2Array([center, a, b]), Color(cyan, 0.32))
	# 同级时青线压在较宽的金线上，仍能看出当前值已到达上限。
	_outline(rim, gold, 3.0 if _selected == Progression.BASE else 2.0)
	_outline(points, cyan, 1.2)
	for i in range(AXES.size()):
		var chosen := AXES[i] == _selected
		if not chosen:
			_draw_mark(points[i], ink, cyan, 2.0)
		_draw_label(i, rim[i], gold if chosen else paper)
	# 高等级基地可能把多个低级类别挤到中心，最后绘制所选项，避免被其他点盖住。
	var active := AXES.find(_selected)
	if active >= 0:
		_draw_mark(points[active], ink, gold, 3.0)


func _draw_mark(point: Vector2, border: Color, fill: Color, half: float) -> void:
	var mark := point.round()
	draw_rect(Rect2(mark - Vector2.ONE * (half + 1.0), Vector2.ONE * (2.0 * half + 2.0)), border)
	draw_rect(Rect2(mark - Vector2.ONE * half, Vector2.ONE * 2.0 * half), fill)


func _outline(vertices: PackedVector2Array, color: Color, width: float) -> void:
	var closed := vertices.duplicate()
	closed.append(vertices[0])
	draw_polyline(closed, color, width, true)


## 标签锚定在外圈，低等级时仍分得开。超长数字保留在右侧详情，避免两侧标签相撞。
func _draw_label(index: int, vertex: Vector2, tint: Color) -> void:
	var font := get_theme_default_font()
	var caption := "%s %d" % [LABELS[index], _levels[index]]
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
	if width > size.x * 0.34:
		caption = LABELS[index]
		width = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
	var x := clampf(vertex.x - width * 0.5, 5.0, size.x - width - 5.0)
	var y := vertex.y + 8.0
	if index == 0:
		y = vertex.y - 19.0
	elif index == 1 or index == 4:
		y = vertex.y - 29.0 - maxf(0.0, width - 32.0) * 0.75
	var baseline := Vector2(x, y + font.get_ascent(LABEL_SIZE)).round()
	draw_string(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, tint)
