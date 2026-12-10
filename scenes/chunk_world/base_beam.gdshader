shader_type canvas_item;
render_mode blend_add, unshaded;

uniform vec4 beam_color : source_color = vec4(0.19, 0.79, 1.0, 1.0);
uniform float beam_intensity : hint_range(0.0, 1.0) = 0.83;

void fragment() {
	// 只有横向衰减。矩形的上边由相机每帧贴到视口顶端，光线没有固定的世界高度。
	float across = abs(UV.x * 2.0 - 1.0);
	float halo = 1.0 - smoothstep(0.05, 1.0, across);
	float inner = 1.0 - smoothstep(0.09, 0.34, across);
	float core = 1.0 - smoothstep(0.035, 0.16, across);
	float pulse = 0.94 + 0.06 * sin(TIME * 2.4);
	vec3 tint = mix(beam_color.rgb, vec3(0.86, 0.98, 1.0), 0.75 * core);
	COLOR = vec4(tint, (0.24 * halo * halo + 0.42 * inner + 0.34 * core) * pulse * beam_intensity);
}
