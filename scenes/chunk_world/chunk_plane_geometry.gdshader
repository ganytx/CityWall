shader_type canvas_item;
render_mode unshaded, skip_vertex_transform;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"
#include "res://scenes/forest_preview/forest_perspective.gdshaderinc"

void vertex() {
	// F3 格线、临时碰撞边缘和玩家脚边接触阴影是地面图元，和地形用相同的透视。
	vec2 point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	if (perspective_strength > 0.0) {
		// 调试线可能跨一整个区块。复用地面的屏外截线，避免长竖线跨过分母变化点。
		point.y = min(point.y, view_center.y + max(view_height, 1.0));
	}
	VERTEX = forest_project_plane(point);
}
