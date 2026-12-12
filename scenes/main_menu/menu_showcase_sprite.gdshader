shader_type canvas_item;
render_mode skip_vertex_transform;

// 开始界面展示世界专用的直立精灵着色器：
// 保留 2.5D 透视投影、分档日照受光与大气景深雾效，移除每实例变量（mining_wear / mining_anchors），
// 使展示世界数千个树/草/岩/矿节点占用 0 个 Forward+ 全局着色器实例缓冲槽位。
#include "res://scenes/forest_preview/forest_depth.gdshaderinc"
#include "res://scenes/forest_preview/forest_perspective.gdshaderinc"

uniform vec4 sprite_rect = vec4(-16.0, -64.0, 32.0, 64.0);
uniform float root_offset_y = 0.0;
uniform float form_shading : hint_range(0.0, 0.4) = 0.18;
uniform float sun_side : hint_range(-1.0, 1.0) = -1.0;
uniform vec4 light_highlight_tint : source_color = vec4(1.20, 1.10, 0.90, 1.0);
uniform vec4 light_shade_tint : source_color = vec4(0.70, 0.82, 0.92, 1.0);
// 保留由 WorldVisuals.register_sprite_material 写入的公共光照参数声明，避免无对应 uniform 警告。
uniform float light_shade_levels : hint_range(2.0, 12.0) = 5.0;
uniform float normal_strength : hint_range(0.0, 1.0) = 0.85;

varying vec2 local_uv;
varying float root_y;

void vertex() {
	local_uv = (VERTEX - sprite_rect.xy) / sprite_rect.zw;
	vec2 root = (MODEL_MATRIX * vec4(0.0, root_offset_y, 0.0, 1.0)).xy;
	vec2 point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	root_y = root.y;
	// 树根或脚底决定整张立绘的透视倍率，树冠/矿石保持原始比例。
	float root_scale = forest_perspective_weight(root_y);
	vec2 projected_root = forest_project_plane(root);
	VERTEX = projected_root + (point - root) * root_scale;
}

void fragment() {
	vec4 texel = COLOR;
	if (depth_enabled) {
		float horiz = mix(local_uv.x, 1.0 - local_uv.x, (sun_side + 1.0) * 0.5);
		float light = clamp(1.0 - horiz * 0.65 - local_uv.y * 0.65, 0.0, 1.0);
		light = floor(light * 6.0) / 6.0;
		vec3 shade = mix(light_shade_tint.rgb, light_highlight_tint.rgb, light);
		texel.rgb *= mix(vec3(1.0), shade, form_shading);
	}
	COLOR = vec4(apply_forest_depth(texel.rgb, root_y), texel.a);
}
