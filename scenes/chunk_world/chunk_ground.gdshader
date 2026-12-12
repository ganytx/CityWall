shader_type canvas_item;
render_mode skip_vertex_transform;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"
#include "res://scenes/forest_preview/forest_light.gdshaderinc"
#include "res://scenes/forest_preview/forest_perspective.gdshaderinc"

uniform sampler2D dirt_texture : source_color, filter_nearest, repeat_disable;
uniform sampler2D moss_texture : source_color, filter_nearest, repeat_disable;
uniform sampler2D plains_a : source_color, filter_nearest, repeat_disable;
uniform sampler2D plains_b : source_color, filter_nearest, repeat_disable;
uniform sampler2D snow_a : source_color, filter_nearest, repeat_disable;
uniform sampler2D snow_b : source_color, filter_nearest, repeat_disable;
uniform sampler2D desert_a : source_color, filter_nearest, repeat_enable;
uniform sampler2D desert_b : source_color, filter_nearest, repeat_enable;
uniform sampler2D terrain_mask : filter_linear, repeat_disable;
uniform sampler2D biome_mask : filter_linear, repeat_disable;
uniform sampler2D wood_floor_texture : source_color, filter_nearest, repeat_enable;
uniform sampler2D stone_floor_texture : source_color, filter_nearest, repeat_enable;
uniform sampler2D floor_mask : filter_nearest, repeat_disable;
uniform float chunk_pixels;
uniform vec2 chunk_display_size;
// 菜单在 CPU 端把梯形写入 Polygon2D，让裁剪器看到真实轮廓。
// 游戏世界仍用原始 ColorRect，由本着色器投影。两条路径共用反投影采样。
uniform bool preprojected_ground = false;
uniform float mask_inner_side;
uniform vec2 texture_phase;
uniform vec2 grain_phase;
uniform float canopy_phase;
uniform float woodland_shade;
uniform float normal_strength : hint_range(0.0, 1.0) = 0.85;
varying flat vec2 chunk_origin;
varying vec2 projected_position;

void vertex() {
	vec2 ground_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	chunk_origin = MODEL_MATRIX[3].xy;
	if (!preprojected_ground && perspective_strength > 0.0) {
		// 地面矩形只保留透视分母连续的部分。截线在可见范围外，相邻区块用同一截线。
		ground_position.y = min(ground_position.y, view_center.y + max(view_height, 1.0));
	}
	VERTEX = preprojected_ground ? ground_position : forest_project_plane(ground_position);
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
	vec3 ground_n = vec3(0.0, 0.0, 1.0);
	if (floor_id == 1) {
		vec2 floor_size = vec2(textureSize(wood_floor_texture, 0));
		vec2 tile_px = mod(local_pixel, floor_size);
		base = texture(wood_floor_texture, tile_px / floor_size).rgb;
		// 木板纵向缝隙微凹凸法线。
		float plank = sin(tile_px.x / max(floor_size.x, 1.0) * 18.849556);
		ground_n = normalize(vec3(plank * 0.24 * normal_strength, -0.08 * normal_strength, 1.0));
	} else if (floor_id == 2) {
		vec2 floor_size = vec2(textureSize(stone_floor_texture, 0));
		vec2 tile_px = mod(local_pixel, floor_size);
		base = texture(stone_floor_texture, tile_px / floor_size).rgb;
		// 石砖边缘微斜角法线。
		vec2 brick_uv = (tile_px / max(floor_size, vec2(1.0))) * 2.0 - 1.0;
		float edge_mask = smoothstep(0.65, 0.98, max(abs(brick_uv.x), abs(brick_uv.y)));
		ground_n = normalize(vec3(brick_uv.x * edge_mask * 0.34 * normal_strength, -brick_uv.y * edge_mask * 0.34 * normal_strength, 1.0));
	} else {
		vec2 swatch_size = vec2(textureSize(dirt_texture, 0));
		vec2 swatch_uv = 1.0 - abs(mod((local_pixel + texture_phase) / swatch_size, 2.0) - 1.0);
		vec3 dirt = texture(dirt_texture, swatch_uv).rgb;
		vec3 moss = texture(moss_texture, swatch_uv).rgb;

		// 每块遮罩都包含边界另一侧的格中心。相邻区块从同一组采样点插值，生态与泥苔过渡不会在边缘被截断。
		vec2 mask_uv = (ground_uv * mask_inner_side + vec2(1.0)) / (mask_inner_side + 2.0);
		vec2 cluster = floor(mod(local_pixel + grain_phase, 1024.0) / 2.0);
		float speckle = fract(sin(dot(cluster, vec2(12.9898, 78.233))) * 43758.5453);
		float forest = texture(terrain_mask, mask_uv).r;
		float edge = smoothstep(0.43, 0.59, forest + (speckle - 0.5) * 0.13);
		float edge_snow = smoothstep(0.32, 0.50, forest + (speckle - 0.5) * 0.13);
		float edge_desert = smoothstep(0.45, 0.56, forest + (speckle - 0.5) * 0.14);
		vec2 desert_uv = fract((local_pixel + texture_phase) / swatch_size);

		vec3 c_forest = mix(dirt, moss, edge);
		vec3 c_plains = mix(texture(plains_b, swatch_uv).rgb, texture(plains_a, swatch_uv).rgb, edge);
		vec3 c_snow = mix(texture(snow_b, swatch_uv).rgb, texture(snow_a, swatch_uv).rgb, edge_snow);
		vec3 c_desert = mix(texture(desert_b, desert_uv).rgb, texture(desert_a, desert_uv).rgb, edge_desert);

		vec4 raw_w = texture(biome_mask, mask_uv);
		float purity = max(max(raw_w.r, raw_w.g), max(raw_w.b, raw_w.a));
		float border_band = 1.0 - smoothstep(0.86, 0.99, purity);
		// 仅对当前交界实际存在的生态通道叠加分块抖动，防止无关生态在交界处串色。
		vec4 active_ch = step(vec4(0.004), raw_w);
		vec4 ch_noise = vec4(
			fract(sin(dot(cluster + vec2(1.0, 0.0), vec2(12.9898, 78.233))) * 43758.5453),
			fract(sin(dot(cluster + vec2(7.0, 3.0), vec2(12.9898, 78.233))) * 43758.5453),
			fract(sin(dot(cluster + vec2(13.0, 9.0), vec2(12.9898, 78.233))) * 43758.5453),
			fract(sin(dot(cluster + vec2(19.0, 15.0), vec2(12.9898, 78.233))) * 43758.5453)
		);
		vec4 jittered = max(vec4(0.0), raw_w + active_ch * (ch_noise - 0.5) * (0.24 * border_band));
		jittered *= jittered;
		float w_sum = max(0.0001, jittered.r + jittered.g + jittered.b + jittered.a);
		vec4 bw = jittered / w_sum;

		base = c_forest * bw.r + c_plains * bw.g + c_snow * bw.b + c_desert * bw.a;
		if (depth_enabled) {
			float canopy = 0.75 + 0.25 * sin(dot(local_pixel, vec2(0.031, 0.019)) + canopy_phase);
			float shade_w = bw.r * edge * woodland_shade + (bw.g + bw.b + bw.a) * 0.04;
			base *= 1.0 - shade_w * canopy;
		}
		float g_x = (speckle - 0.5) * 0.24 * normal_strength;
		float g_y = (edge - 0.5) * 0.16 * normal_strength - 0.06 * normal_strength;
		ground_n = normalize(vec3(g_x, g_y, 1.0));
	}
	COLOR = vec4(apply_forest_depth(base, ground_position.y), 1.0);
	NORMAL_MAP = ground_n * 0.5 + 0.5;
}

void light() {
	LIGHT = compute_pixel_light(COLOR, NORMAL, LIGHT_DIRECTION, LIGHT_COLOR, LIGHT_ENERGY);
}
