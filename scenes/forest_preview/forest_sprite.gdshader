shader_type canvas_item;
render_mode skip_vertex_transform;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"
#include "res://scenes/forest_preview/forest_light.gdshaderinc"
#include "res://scenes/forest_preview/forest_perspective.gdshaderinc"

uniform vec4 sprite_rect = vec4(-16.0, -64.0, 32.0, 64.0);
uniform float root_offset_y = 0.0;
uniform float form_shading : hint_range(0.0, 0.4) = 0.18;
// 太阳/月亮在屏幕横轴的照射方向：-1 为左侧受光（与旧样板一致），0 为正顶，+1 为右侧受光。
uniform float sun_side : hint_range(-1.0, 1.0) = -1.0;
uniform vec4 light_highlight_tint : source_color = vec4(1.20, 1.10, 0.90, 1.0);
uniform vec4 light_shade_tint : source_color = vec4(0.70, 0.82, 0.92, 1.0);
uniform float normal_strength : hint_range(0.0, 1.0) = 0.85;
// 将直立精灵像素相对脚底的屏幕高度按比例映射到 LIGHT_VERTEX.z，与 PointLight2D.height 量纲匹配。
uniform float upright_height_scale : hint_range(0.0, 1.0) = 0.45;
// 未受损精灵共用零磨损材质。受损时由 MiningSystem 按需复制材质，避免所有树草
// 都占用渲染器的全局实例参数池。四个分量依次为左上、右上、左下、右下。
uniform vec4 mining_wear = vec4(0.0);
uniform vec4 mining_anchors = vec4(0.0);
uniform float mining_darkness : hint_range(0.0, 0.85) = 0.78;
varying vec2 local_uv;
varying float root_y;
varying vec2 root_relative_position;
varying vec2 light_root_offset;

void vertex() {
	local_uv = (VERTEX - sprite_rect.xy) / sprite_rect.zw;
	vec2 root = (MODEL_MATRIX * vec4(0.0, root_offset_y, 0.0, 1.0)).xy;
	vec2 point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	root_y = root.y;
	root_relative_position = point - root;
	// 树根或脚底决定整张立绘的倍率，取占地中心这一行的地格宽度变化。
	// 每个顶点都以同一个根为中心，用同一个倍率缩放宽和高，树冠和树干的原始比例随之保留。
	float root_scale = forest_perspective_weight(root_y);
	vec2 projected_root = forest_project_plane(root);
	VERTEX = projected_root + (point - root) * root_scale;
	// 与 Godot 内部 LIGHT_VERTEX.xy = (CANVAS_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy 保持同一画布坐标系，
	// 供 fragment() 把直立精灵受光落点的 Y 锚回脚底地面位置，并将高度转入 LIGHT_VERTEX.z。
	vec2 root_canvas = (CANVAS_MATRIX * vec4(projected_root, 0.0, 1.0)).xy;
	vec2 point_canvas = (CANVAS_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	light_root_offset = root_canvas - point_canvas;
}

float mining_mask(vec2 target) {
	vec2 distance_px = root_relative_position - target;
	return 1.0 - smoothstep(0.2, 1.0, length(distance_px / vec2(13.0, 12.0)));
}

void fragment() {
	vec4 texel = COLOR;
	if (depth_enabled) {
		// 用分档的明暗强调树冠体积并跟随日/月东升西落切换受光侧，同时保持像素边缘。
		float horiz = mix(local_uv.x, 1.0 - local_uv.x, (sun_side + 1.0) * 0.5);
		float light = clamp(1.0 - horiz * 0.65 - local_uv.y * 0.65, 0.0, 1.0);
		light = floor(light * 6.0) / 6.0;
		vec3 shade = mix(light_shade_tint.rgb, light_highlight_tint.rgb, light);
		texel.rgb *= mix(vec3(1.0), shade, form_shading);
	}
	if (dot(mining_wear, vec4(1.0)) > 0.0) {
		vec4 masks = vec4(
			mining_mask(mining_anchors.xz), mining_mask(mining_anchors.yz),
			mining_mask(mining_anchors.xw), mining_mask(mining_anchors.yw));
		texel.rgb *= 1.0 - mining_darkness * clamp(dot(mining_wear, masks) * 2.0, 0.0, 1.0);
	}
	COLOR = vec4(apply_forest_depth(texel.rgb, root_y), texel.a);
	// 将 2.5D 直立精灵的光照采样点 Y 锚回地面脚底落点，仅保留水平 X 分布并把竖直高度转入 Z，
	// 避免站在光源南侧（背对光源）时因头顶在 2D 屏幕上重叠光源而被错误照亮正面。
	LIGHT_VERTEX.y += light_root_offset.y;
	LIGHT_VERTEX.z += max(0.0, light_root_offset.y) * upright_height_scale;
}

void light() {
	// 2D 屏幕/画布坐标系：+X 朝东（右）、+Y 朝南（下，面向镜头）、+Z 朝上（离地）。
	// 直立精灵的可见正面整体朝南（+Y），左右两侧沿圆柱弧面偏西/偏东，发顶/树冠略带 +Z 受光；
	// 在 light() 内直接用 LIGHT_POSITION - LIGHT_VERTEX 计算指向光源方向，避免 NORMAL_MAP.g 的 Y 轴约定歧义。
	float nx = clamp(local_uv.x * 2.0 - 1.0, -1.0, 1.0) * 0.72 * normal_strength;
	float top_factor = clamp(1.0 - local_uv.y, 0.0, 1.0);
	float ny = mix(0.92, 0.84, top_factor) * normal_strength;
	float nz = mix(0.20, 0.30, top_factor) + (1.0 - normal_strength) * 0.85;
	vec3 surf_n = normalize(vec3(nx, ny, nz));
	vec3 l_vec = LIGHT_IS_DIRECTIONAL ? LIGHT_DIRECTION : (LIGHT_POSITION - LIGHT_VERTEX);
	vec3 l_dir = length(l_vec) > 0.0001 ? normalize(l_vec) : vec3(0.0, 0.0, 1.0);
	LIGHT = compute_pixel_light(COLOR, surf_n, l_dir, LIGHT_COLOR, LIGHT_ENERGY);
}
