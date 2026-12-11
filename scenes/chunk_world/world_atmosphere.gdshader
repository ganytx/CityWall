shader_type canvas_item;
render_mode unshaded, blend_disabled;

// 同一张世界画面上完成大气和景深效果。焦带采用最近邻采样保留像素边缘，
// WorldAtmosphere 层在 HUD 前绘制，因此屏幕采样里没有菜单、地图或文字。
uniform sampler2D world_screen : hint_screen_texture, repeat_disable, filter_nearest;
// Forward+ 为屏幕副本生成高斯模糊的 mip 层。在线性采样的相邻层之间混合，
// 让失焦区域的颜色连续过渡，较大的模糊范围也不会复制出离散轮廓。
uniform sampler2D world_screen_soft : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D cloud_field : repeat_enable, filter_linear;
uniform float cloud_strength = 0.0;
uniform vec2 cloud_density_range = vec2(0.0, 1.0);
uniform vec2 cloud_center_uv = vec2(0.0);
uniform vec2 view_extent = vec2(576.0, 324.0);
uniform float cloud_world_period_px = 1.0;
uniform float ground_y_scale = 1.0;
uniform float grade_strength = 0.0;
uniform float grade_temperature = 0.0;
uniform float night_weight = 0.0;
uniform float shaft_strength = 0.0;
uniform bool sun_from_right = true;
uniform float mist_strength = 0.0;
uniform vec4 mist_color : source_color = vec4(0.55, 0.62, 0.65, 1.0);
uniform float blur_strength = 0.0;
uniform float blur_radius_px = 0.0;
uniform float focus_y = 0.5;
// ChunkWorld 按当前视口传入逻辑像素跨度。未传值时，采样间距退回 SCREEN_PIXEL_SIZE。
uniform vec2 logical_pixel_uv = vec2(0.0);

// 把视口中心作为相对坐标原点，与地表着色器共用同一套反投影分母。
uniform vec2 view_center = vec2(0.0);
uniform float view_height = 324.0;
#include "res://scenes/forest_preview/forest_perspective.gdshaderinc"

const vec3 LUMINANCE = vec3(0.2126, 0.7152, 0.0722);
// 中间约 28% 的高度保持清晰，远端和近端分别在剩余高度内渐变。
const float FOCUS_HALF_BAND = 0.14;

float cloud_shadow_at(vec2 screen_uv) {
	vec2 relative = forest_unproject_plane((screen_uv - vec2(0.5)) * view_extent);
	vec2 ground = relative / vec2(1.0, ground_y_scale);
	// 平铺分形噪声预先由 NoiseTexture2D 烘焙，连续采样加软阈值形成云缘。
	// CPU 传入世界相位，平移镜头或迁移显示原点都不会重置云影。
	float density = texture(cloud_field, cloud_center_uv + ground / cloud_world_period_px).r;
	return smoothstep(cloud_density_range.x, cloud_density_range.y, density);
}

vec2 defocus_weights(float screen_y) {
	float far_edge = focus_y - FOCUS_HALF_BAND;
	float near_edge = focus_y + FOCUS_HALF_BAND;
	// 在焦带之外渐强，到外侧最后约 18% 的区间已达到峰值，HUD 附近也能看出柔化。
	float far_weight = smoothstep(0.0, far_edge * 0.82, far_edge - screen_y);
	float near_weight = smoothstep(0.0, (1.0 - near_edge) * 0.82, screen_y - near_edge);
	return vec2(far_weight, near_weight);
}

vec3 sample_soft_focus(vec2 uv, float radius_screen_px, float max_mip_level) {
	// 每升一级 mip，像素跨度翻倍。用对数把连续的软焦半径换算为采样层，
	// 再显式混合两层，窗口缩放或相机移动时不会整级跳变。
	float lod = min(log2(1.0 + radius_screen_px), max_mip_level);
	float base_level = floor(lod);
	vec3 fine = textureLod(world_screen_soft, uv, base_level).rgb;
	vec3 coarse = textureLod(world_screen_soft, uv, min(base_level + 1.0, max_mip_level)).rgb;
	return mix(fine, coarse, fract(lod));
}

vec3 grade_color(vec3 color) {
	// 先按亮度调饱和度，再调整中间调对比和色温。混合强度为 0 时跳过此步骤。
	float saturation = mix(1.05, 0.92, night_weight);
	vec3 saturated = mix(vec3(dot(color, LUMINANCE)), color, saturation);
	float contrast = mix(1.07, 1.025, night_weight);
	vec3 contrasted = max(vec3(0.0), (saturated - vec3(0.5)) * contrast + vec3(0.5));
	vec3 temperature_gain = vec3(1.0) + vec3(0.15, 0.025, -0.16) * grade_temperature;
	return mix(color, contrasted * temperature_gain, grade_strength);
}

float shafts_at(vec2 screen_uv) {
	// 以画面右上或左上方为光束起点。用角度分配几条宽窄不同的光带，
	// 再按距离和垂直位置衰减。用宽高比校正，窗口变宽时光束不会被横向拉扁。
	float aspect = view_extent.x / view_extent.y;
	float inward_x = sun_from_right ? 1.06 - screen_uv.x : screen_uv.x + 0.06;
	vec2 ray = vec2(inward_x * aspect, screen_uv.y + 0.19);
	float angle = atan(ray.x, ray.y);
	float bands = 0.5 + 0.33 * sin(angle * 27.0 + 0.7) + 0.17 * sin(angle * 47.0 + 2.1);
	float beam = smoothstep(0.49, 0.88, bands);
	float falloff = exp(-length(ray) * 1.55) * (1.0 - smoothstep(0.36, 1.0, screen_uv.y));
	return beam * falloff;
}

void fragment() {
	vec4 scene = textureLod(world_screen, SCREEN_UV, 0.0);
	vec3 color = scene.rgb;
	vec2 defocus = vec2(0.0);
	if (blur_strength > 0.0) {
		defocus = defocus_weights(SCREEN_UV.y);
	}
	float focus_weight = max(defocus.x, defocus.y * 0.84);
	float radius = blur_radius_px * blur_strength * focus_weight;
	if (radius > 0.0) {
		// 保持同样的逻辑像素尺度。只在刚离开焦带的过渡区混入原图，使清晰期平滑结束。
		float screen_scale = max(1.0, logical_pixel_uv.y / SCREEN_PIXEL_SIZE.y);
		float max_mip_level = floor(log2(1.0 / max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y)));
		vec3 blurred = sample_soft_focus(SCREEN_UV, radius * screen_scale, max_mip_level);
		color = mix(scene.rgb, blurred, smoothstep(0.0, 0.22, focus_weight));
	}
	if (cloud_strength > 0.0) {
		color *= 1.0 - cloud_shadow_at(SCREEN_UV) * cloud_strength;
	}
	if (grade_strength > 0.0) {
		color = grade_color(color);
	}
	if (mist_strength > 0.0) {
		// 雾层单独沿远景延伸到中景，近处只保留一层稀薄空气色。
		float far_mist = 1.0 - smoothstep(0.0, focus_y + 0.04, SCREEN_UV.y);
		float mist_amount = mist_strength * mix(0.08, 1.0, far_mist);
		color = mix(color, mist_color.rgb, mist_amount);
	}
	if (shaft_strength > 0.0) {
		vec3 light_color = sun_from_right ? vec3(1.0, 0.86, 0.66) : vec3(1.0, 0.68, 0.42);
		color += light_color * shafts_at(SCREEN_UV) * shaft_strength;
	}
	COLOR = vec4(color, scene.a);
}
