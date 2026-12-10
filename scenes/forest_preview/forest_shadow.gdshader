shader_type canvas_item;
render_mode unshaded, skip_vertex_transform;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"
#include "res://scenes/forest_preview/forest_perspective.gdshaderinc"

uniform vec4 shadow_color : source_color = vec4(0.10, 0.16, 0.24, 1.0);
uniform float shadow_opacity : hint_range(0.0, 0.7) = 0.38;
uniform float silhouette_height = 100.0;
uniform float root_local_y = 0.0;
uniform bool height_fade = true;
uniform bool clip_tree_shadow = false;
varying vec4 vertex_tint;
varying vec2 uv_times_weight;
varying float height_times_weight;
varying float perspective_weight;
varying float projected_y;

void vertex() {
	float local_y = VERTEX.y;
	vec2 sample_uv = UV;
	vec2 point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	if (clip_tree_shadow && perspective_strength > 0.0) {
		// 放大后长树影可能跨过地面的屏外截线。沿贴图自己的 Y 轴截短几何，并移动对应 UV。
		// 树影使用完整 PNG，只作水平翻转，故局部 Y 每移动 1 px，UV.y 就移动一个纹素。
		float limit_y = view_center.y + max(view_height, 1.0);
		float shift_y = (min(point.y, limit_y) - point.y) / MODEL_MATRIX[1].y;
		point += MODEL_MATRIX[1].xy * shift_y;
		local_y += shift_y;
		sample_uv.y += shift_y * TEXTURE_PIXEL_SIZE.y;
	}
	float height_fraction = clamp((root_local_y - local_y) / max(silhouette_height, 1.0), 0.0, 1.0);
	perspective_weight = forest_perspective_weight(point.y);
	// 阴影贴在地面上，整条轮廓参与透视。UV 与高度按同一分母传递，避免阴影在对角线错位。
	uv_times_weight = sample_uv * perspective_weight;
	height_times_weight = height_fraction * perspective_weight;
	vertex_tint = COLOR;
	VERTEX = forest_project_plane(point);
	projected_y = VERTEX.y;
}

void fragment() {
	// 投影使用纹理的 alpha。没有纹理的接触阴影使用绘制图元自身的透明度。
	float height_fraction = height_times_weight / perspective_weight;
	float alpha = vertex_tint.a * texture(TEXTURE, uv_times_weight / perspective_weight).a;
	float ground_y = forest_unproject_plane(vec2(view_center.x, projected_y)).y;
	float fade = height_fade ? mix(1.0, 0.48, height_fraction) : 1.0;
	COLOR = vec4(apply_forest_depth(shadow_color.rgb, ground_y), alpha * shadow_opacity * fade);
}
