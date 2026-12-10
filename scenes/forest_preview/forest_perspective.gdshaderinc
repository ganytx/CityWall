// 这个绘制变换作用于相机附近的二维坐标。输入已经做过地面纵向压缩。
// 着色器参数由 ChunkWorld 提供，固定森林样板使用默认的 0（恒等变换）。
uniform float perspective_strength : hint_range(0.0, 0.65) = 0.0;

float forest_perspective_weight(float point_y) {
	float depth = (point_y - view_center.y) / max(view_height, 1.0);
	// 正常视野内为透视除法。到画面外一整个视野高度后固定分母，避免越过奇点翻转。
	return 1.0 / (1.0 - perspective_strength * min(depth, 1.0));
}

vec2 forest_project_plane(vec2 point) {
	return view_center + (point - view_center) * forest_perspective_weight(point.y);
}

vec2 forest_unproject_plane(vec2 drawn) {
	vec2 relative = drawn - view_center;
	float drawn_depth = relative.y / max(view_height, 1.0);
	float scale = min(1.0 + perspective_strength * drawn_depth, 1.0 / (1.0 - perspective_strength));
	return view_center + relative / max(scale, 0.001);
}
