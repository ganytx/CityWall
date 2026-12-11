// Shared by terrain, shadows and upright sprites. World-space lighting stays fixed;
// only atmospheric attenuation uses distance from the actual camera center.
uniform bool depth_enabled = true;
uniform vec2 view_center = vec2(0.0);
uniform float view_height = 324.0;
uniform vec4 haze_color : source_color = vec4(0.38, 0.48, 0.52, 1.0);
uniform float haze_strength : hint_range(0.0, 0.5) = 0.28;
uniform float near_shade : hint_range(0.0, 0.3) = 0.10;
uniform vec4 ambient_light : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 ambient_tint_add : source_color = vec4(0.0, 0.0, 0.0, 0.0);

vec3 apply_forest_depth(vec3 base, float ground_y) {
	// 先乘以全局昼夜光色并叠加极微弱的晨暮/深夜底色（默认 1.0 / 0.0 与原样板完全一致）。
	vec3 lit = clamp(base * ambient_light.rgb + ambient_tint_add.rgb, vec3(0.0), vec3(1.5));
	if (!depth_enabled) {
		return lit;
	}
	float depth_offset = (view_center.y - ground_y) / max(view_height, 1.0);
	float far_amount = smoothstep(-0.05, 0.48, depth_offset);
	float near_amount = smoothstep(0.10, 0.55, -depth_offset);
	float luminance = dot(lit, vec3(0.299, 0.587, 0.114));
	lit = mix(lit, vec3(luminance), far_amount * haze_strength * 0.5);
	lit *= 1.0 - near_amount * near_shade;
	return mix(lit, haze_color.rgb, far_amount * haze_strength);
}
