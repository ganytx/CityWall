// 借鉴 sprite-lamp-godot 的像素风阶梯漫反射光照函数：
// 对 N·L 角度与光源衰减分别做阶梯量化，使 2.5D 像素精灵与地面拥有明确的受光面与明暗分界。
uniform float light_shade_levels : hint_range(2.0, 12.0) = 5.0;
uniform float light_attenuation_bands : hint_range(2.0, 16.0) = 6.0;
// 收紧法线包角至 0.10，使背光面保持干净剪影而不被背面光源漏照到正面。
uniform float light_normal_wrap : hint_range(0.0, 0.5) = 0.10;

vec4 compute_pixel_light(vec4 base_color, vec3 normal_dir, vec3 light_dir, vec4 light_color, float light_energy) {
	float steps = max(1.0, light_shade_levels - 1.0);
	float ndotl = clamp((dot(normalize(normal_dir), normalize(light_dir)) + light_normal_wrap) / (1.0 + light_normal_wrap), 0.0, 1.0);
	float q_angle = floor(ndotl * steps + 0.5) / steps;

	float atten = clamp(light_color.a, 0.0, 1.0);
	float b_steps = max(1.0, light_attenuation_bands - 1.0);
	float q_atten = mix(atten, floor(atten * b_steps + 0.35) / b_steps, 0.55) * smoothstep(0.0, 0.12, atten);
	return vec4(base_color.rgb * light_color.rgb * light_energy * q_angle, q_atten * base_color.a);
}
