shader_type canvas_item;
render_mode unshaded;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"

uniform sampler2D dirt_texture : source_color, filter_nearest, repeat_disable;
uniform sampler2D moss_texture : source_color, filter_nearest, repeat_disable;
uniform sampler2D terrain_mask : filter_linear, repeat_disable;
uniform float chunk_pixels;
uniform float mask_inner_side;
uniform vec2 texture_phase;
uniform vec2 grain_phase;
uniform float canopy_phase;
uniform float woodland_shade;
varying float ground_y;

void vertex() {
	ground_y = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).y;
}

void fragment() {
	vec2 local_pixel = floor(UV * chunk_pixels) + vec2(0.5);
	vec2 swatch_size = vec2(textureSize(dirt_texture, 0));
	vec2 swatch_uv = 1.0 - abs(mod((local_pixel + texture_phase) / swatch_size, 2.0) - 1.0);
	vec3 dirt = texture(dirt_texture, swatch_uv).rgb;
	vec3 moss = texture(moss_texture, swatch_uv).rgb;

	// 每块遮罩都包含边界另一侧的格中心。相邻区块从同一组采样点插值，泥苔过渡不会在边缘被截断。
	vec2 mask_uv = (UV * mask_inner_side + vec2(1.0)) / (mask_inner_side + 2.0);
	vec2 cluster = floor(mod(local_pixel + grain_phase, 1024.0) / 2.0);
	float speckle = fract(sin(dot(cluster, vec2(12.9898, 78.233))) * 43758.5453);
	float forest = texture(terrain_mask, mask_uv).r;
	float edge = smoothstep(0.43, 0.59, forest + (speckle - 0.5) * 0.13);
	vec3 base = mix(dirt, moss, edge);
	if (depth_enabled) {
		float canopy = 0.75 + 0.25 * sin(dot(local_pixel, vec2(0.031, 0.019)) + canopy_phase);
		base *= 1.0 - edge * woodland_shade * canopy;
	}
	COLOR = vec4(apply_forest_depth(base, ground_y), 1.0);
}
