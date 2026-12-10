shader_type canvas_item;
render_mode unshaded;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"

uniform vec4 sprite_rect = vec4(-16.0, -64.0, 32.0, 64.0);
uniform float root_offset_y = 0.0;
uniform float form_shading : hint_range(0.0, 0.4) = 0.18;
varying vec2 local_uv;
varying float root_y;

void vertex() {
	local_uv = (VERTEX - sprite_rect.xy) / sprite_rect.zw;
	root_y = (MODEL_MATRIX * vec4(0.0, root_offset_y, 0.0, 1.0)).y;
}

void fragment() {
	vec4 texel = COLOR;
	if (depth_enabled) {
		// Broad stepped light reinforces the painted canopy volume, without
		// adding noisy normal-map highlights or touching the source artwork.
		float light = clamp(1.0 - local_uv.x * 0.65 - local_uv.y * 0.65, 0.0, 1.0);
		light = floor(light * 6.0) / 6.0;
		vec3 shade = mix(vec3(0.70, 0.82, 0.92), vec3(1.20, 1.10, 0.90), light);
		texel.rgb *= mix(vec3(1.0), shade, form_shading);
	}
	COLOR = vec4(apply_forest_depth(texel.rgb, root_y), texel.a);
}
