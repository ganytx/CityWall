shader_type canvas_item;
render_mode unshaded, skip_vertex_transform;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"
#include "res://scenes/forest_preview/forest_perspective.gdshaderinc"

uniform vec4 sprite_rect = vec4(-16.0, -64.0, 32.0, 64.0);
uniform float root_offset_y = 0.0;
uniform float form_shading : hint_range(0.0, 0.4) = 0.18;
// 共用贴图的物件各自保管受损值。四个分量对应占地的左上、右上、左下、右下格。
instance uniform vec4 mining_wear = vec4(0.0);
instance uniform vec4 mining_anchors = vec4(0.0);
uniform float mining_darkness : hint_range(0.0, 0.85) = 0.78;
varying vec2 local_uv;
varying float root_y;
varying vec2 root_relative_position;

void vertex() {
	local_uv = (VERTEX - sprite_rect.xy) / sprite_rect.zw;
	vec2 root = (MODEL_MATRIX * vec4(0.0, root_offset_y, 0.0, 1.0)).xy;
	vec2 point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	root_y = root.y;
	root_relative_position = point - root;
	// 树根或脚底决定整张立绘的倍率，取占地中心这一行的地格宽度变化。
	// 每个顶点都以同一个根为中心，用同一个倍率缩放宽和高，树冠和树干的原始比例随之保留。
	float root_scale = forest_perspective_weight(root_y);
	VERTEX = forest_project_plane(root) + (point - root) * root_scale;
}

float mining_mask(vec2 target) {
	vec2 distance_px = root_relative_position - target;
	return 1.0 - smoothstep(0.2, 1.0, length(distance_px / vec2(13.0, 12.0)));
}

void fragment() {
	vec4 texel = COLOR;
	if (depth_enabled) {
		// 用分档的明暗强调树冠体积，保持源贴图与像素边缘。
		float light = clamp(1.0 - local_uv.x * 0.65 - local_uv.y * 0.65, 0.0, 1.0);
		light = floor(light * 6.0) / 6.0;
		vec3 shade = mix(vec3(0.70, 0.82, 0.92), vec3(1.20, 1.10, 0.90), light);
		texel.rgb *= mix(vec3(1.0), shade, form_shading);
	}
	if (dot(mining_wear, vec4(1.0)) > 0.0) {
		vec4 masks = vec4(
			mining_mask(mining_anchors.xz), mining_mask(mining_anchors.yz),
			mining_mask(mining_anchors.xw), mining_mask(mining_anchors.yw));
		texel.rgb *= 1.0 - mining_darkness * clamp(dot(mining_wear, masks) * 2.0, 0.0, 1.0);
	}
	COLOR = vec4(apply_forest_depth(texel.rgb, root_y), texel.a);
}
