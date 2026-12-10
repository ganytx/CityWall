shader_type canvas_item;
render_mode unshaded, skip_vertex_transform;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"
#include "res://scenes/forest_preview/forest_perspective.gdshaderinc"

uniform sampler2D dirt_texture : source_color, filter_nearest, repeat_disable;
uniform sampler2D moss_texture : source_color, filter_nearest, repeat_disable;
uniform sampler2D terrain_mask : filter_linear, repeat_disable;
uniform sampler2D wood_floor_texture : source_color, filter_nearest, repeat_enable;
uniform sampler2D stone_floor_texture : source_color, filter_nearest, repeat_enable;
uniform sampler2D floor_mask : filter_nearest, repeat_disable;
uniform float chunk_pixels;
uniform vec2 chunk_display_size;
uniform float mask_inner_side;
uniform vec2 texture_phase;
uniform vec2 grain_phase;
uniform float canopy_phase;
uniform float woodland_shade;
varying flat vec2 chunk_origin;
varying vec2 projected_position;

void vertex() {
	vec2 ground_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	chunk_origin = MODEL_MATRIX[3].xy;
	if (perspective_strength > 0.0) {
		// 地面矩形只保留透视分母连续的部分。截线在可见范围外，相邻区块用同一截线。
		ground_position.y = min(ground_position.y, view_center.y + max(view_height, 1.0));
	}
	VERTEX = forest_project_plane(ground_position);
	projected_position = VERTEX;
}

void fragment() {
	// 梯形内直接插值 UV 会在两个三角形的对角线上变形。反投影每个像素，再查原始地表贴图。
	vec2 ground_position = forest_unproject_plane(projected_position);
	vec2 ground_uv = clamp((ground_position - chunk_origin) / chunk_display_size, vec2(0.0), vec2(1.0));
	vec2 local_pixel = min(floor(ground_uv * chunk_pixels), vec2(chunk_pixels - 1.0)) + vec2(0.5);

	// 已铺设地板的格子直接替换为对应建筑地板纹理，其余保持泥苔过渡和林地遮阴。
	vec2 cell_coord = min(floor(ground_uv * mask_inner_side), vec2(mask_inner_side - 1.0));
	vec2 floor_uv = (cell_coord + vec2(0.5)) / mask_inner_side;
	int floor_id = int(round(texture(floor_mask, floor_uv).r * 255.0));
	vec3 base;
	if (floor_id == 1) {
		vec2 floor_size = vec2(textureSize(wood_floor_texture, 0));
		base = texture(wood_floor_texture, mod(local_pixel, floor_size) / floor_size).rgb;
	} else if (floor_id == 2) {
		vec2 floor_size = vec2(textureSize(stone_floor_texture, 0));
		base = texture(stone_floor_texture, mod(local_pixel, floor_size) / floor_size).rgb;
	} else {
		vec2 swatch_size = vec2(textureSize(dirt_texture, 0));
		vec2 swatch_uv = 1.0 - abs(mod((local_pixel + texture_phase) / swatch_size, 2.0) - 1.0);
		vec3 dirt = texture(dirt_texture, swatch_uv).rgb;
		vec3 moss = texture(moss_texture, swatch_uv).rgb;

		// 每块遮罩都包含边界另一侧的格中心。相邻区块从同一组采样点插值，泥苔过渡不会在边缘被截断。
		vec2 mask_uv = (ground_uv * mask_inner_side + vec2(1.0)) / (mask_inner_side + 2.0);
		vec2 cluster = floor(mod(local_pixel + grain_phase, 1024.0) / 2.0);
		float speckle = fract(sin(dot(cluster, vec2(12.9898, 78.233))) * 43758.5453);
		float forest = texture(terrain_mask, mask_uv).r;
		float edge = smoothstep(0.43, 0.59, forest + (speckle - 0.5) * 0.13);
		base = mix(dirt, moss, edge);
		if (depth_enabled) {
			float canopy = 0.75 + 0.25 * sin(dot(local_pixel, vec2(0.031, 0.019)) + canopy_phase);
			base *= 1.0 - edge * woodland_shade * canopy;
		}
	}
	COLOR = vec4(apply_forest_depth(base, ground_position.y), 1.0);
}
