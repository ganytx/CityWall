shader_type canvas_item;
render_mode unshaded;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"

uniform sampler2D forest_a : source_color, filter_nearest, repeat_disable;
uniform sampler2D forest_b : source_color, filter_nearest, repeat_disable;
uniform sampler2D plains_a : source_color, filter_nearest, repeat_disable;
uniform sampler2D plains_b : source_color, filter_nearest, repeat_disable;
uniform sampler2D snow_a : source_color, filter_nearest, repeat_disable;
uniform sampler2D snow_b : source_color, filter_nearest, repeat_disable;
uniform sampler2D desert_a : source_color, filter_nearest, repeat_disable;
uniform sampler2D desert_b : source_color, filter_nearest, repeat_disable;

uniform sampler2D biome_mask : filter_linear, repeat_disable;
uniform sampler2D detail_mask : filter_linear, repeat_disable;
uniform vec2 world_size = vec2(1536.0, 1152.0);
uniform float woodland_shade : hint_range(0.0, 0.4) = 0.16;
varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

vec2 mirror_uv(vec2 pixel, sampler2D tex) {
	vec2 tile_size = vec2(textureSize(tex, 0));
	return 1.0 - abs(mod(pixel / tile_size, 2.0) - 1.0);
}

void fragment() {
	vec2 pixel = floor(UV * world_size) + vec2(0.5);
	vec2 uv_f = mirror_uv(pixel, forest_a);
	vec2 uv_p = mirror_uv(pixel, plains_a);
	vec2 uv_s = mirror_uv(pixel, snow_a);
	vec2 uv_d = mirror_uv(pixel, desert_a);

	vec2 cluster = floor(pixel / 2.0);
	float speckle = fract(sin(dot(cluster, vec2(12.9898, 78.233))) * 43758.5453);
	float detail = texture(detail_mask, UV).r;
	float edge = smoothstep(0.40, 0.60, detail + (speckle - 0.5) * 0.14);

	vec3 c_forest = mix(texture(forest_a, uv_f).rgb, texture(forest_b, uv_f).rgb, edge);
	vec3 c_plains = mix(texture(plains_a, uv_p).rgb, texture(plains_b, uv_p).rgb, edge);
	vec3 c_snow = mix(texture(snow_a, uv_s).rgb, texture(snow_b, uv_s).rgb, edge);
	vec3 c_desert = mix(texture(desert_a, uv_d).rgb, texture(desert_b, uv_d).rgb, edge);

	vec4 raw_w = texture(biome_mask, UV);
	// 在生态交界带叠加轻微像素抖动，避免多生态混合形成平滑模糊渐变边。
	vec4 jittered = max(vec4(0.0), raw_w + vec4((speckle - 0.5) * 0.22));
	float w_sum = max(0.0001, jittered.r + jittered.g + jittered.b + jittered.a);
	vec4 w = jittered / w_sum;

	vec3 ground = c_forest * w.r + c_plains * w.g + c_snow * w.b + c_desert * w.a;
	if (depth_enabled) {
		float canopy = 0.75 + 0.25 * sin(pixel.x * 0.031 + pixel.y * 0.019);
		float shade_weight = w.r * edge * woodland_shade + w.g * 0.03 + w.b * 0.03 + w.a * 0.03;
		ground *= 1.0 - shade_weight * canopy;
	}
	COLOR = vec4(apply_forest_depth(ground, world_position.y), 1.0);
}
