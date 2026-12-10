shader_type canvas_item;
render_mode unshaded;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"

uniform sampler2D dirt_texture : source_color, filter_nearest, repeat_disable;
uniform sampler2D moss_texture : source_color, filter_nearest, repeat_disable;
uniform sampler2D terrain_mask : filter_linear, repeat_disable;
uniform vec2 world_size = vec2(1280.0, 960.0);
uniform float woodland_shade : hint_range(0.0, 0.4) = 0.18;
varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 pixel = floor(UV * world_size) + vec2(0.5);
	vec2 tile_size = vec2(textureSize(dirt_texture, 0));
	// Mirror alternating repeats to avoid abrupt seams across large patches.
	vec2 swatch_uv = 1.0 - abs(mod(pixel / tile_size, 2.0) - 1.0);
	vec3 dirt = texture(dirt_texture, swatch_uv).rgb;
	vec3 moss = texture(moss_texture, swatch_uv).rgb;

	vec2 cluster = floor(pixel / 2.0);
	float speckle = fract(sin(dot(cluster, vec2(12.9898, 78.233))) * 43758.5453);
	float forest = texture(terrain_mask, UV).r;
	float edge = smoothstep(0.43, 0.59, forest + (speckle - 0.5) * 0.13);
	vec3 ground = mix(dirt, moss, edge);
	if (depth_enabled) {
		// Stable broad variation on the ground; no screen-space moving light.
		float canopy = 0.75 + 0.25 * sin(pixel.x * 0.031 + pixel.y * 0.019);
		ground *= 1.0 - edge * woodland_shade * canopy;
	}
	COLOR = vec4(apply_forest_depth(ground, world_position.y), 1.0);
}
