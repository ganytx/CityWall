extends RefCounted
## 根部血条、头顶血条和弹药共用一格深色轮廓与上沿高光。
## 调用方负责位置和显示时机。这里只在绘制时取整，实体坐标和实际数值不受影响。


static func draw_meter(canvas: CanvasItem, bounds: Rect2, fraction: float, tint: Color, frame: Color = Color("#14191f")) -> void:
	var outline := Rect2(bounds.position.round(), bounds.size.round().max(Vector2(3, 3)))
	var track := outline.grow(-1)
	canvas.draw_rect(outline, frame)
	canvas.draw_rect(track, tint.darkened(0.77))
	if fraction <= 0:
		return
	# 极低的剩余量仍保留一格。透视缩小到只有一格高时，直接用主色保证可读性。
	var fill_width := clampi(roundi(fraction * track.size.x), 1, int(track.size.x))
	canvas.draw_rect(Rect2(track.position, Vector2(fill_width, track.size.y)), tint)
	if track.size.y >= 2:
		canvas.draw_rect(Rect2(track.position, Vector2(fill_width, 1)), tint.lightened(0.22))
