shader_type canvas_item;
render_mode unshaded;

#include "res://scenes/forest_preview/forest_depth.gdshaderinc"

uniform vec4 shadow_color : source_color = vec4(0.10, 0.16, 0.24, 1.0);
uniform float shadow_opacity : hint_range(0.0, 0.7) = 0.38;
uniform float silhouette_height = 100.0;
uniform float root_local_y = 0.0;
uniform bool height_fade = true;
varying float height_fraction;
varying float ground_y;

void vertex() {
	height_fraction = clamp((root_local_y - VERTEX.y) / max(silhouette_height, 1.0), 0.0, 1.0);
	ground_y = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).y;
}

void fragment() {
	// Only the silhouette alpha casts a shadow; the sprite RGB is irrelevant.
	float fade = height_fade ? mix(1.0, 0.48, height_fraction) : 1.0;
	COLOR = vec4(apply_forest_depth(shadow_color.rgb, ground_y), COLOR.a * shadow_opacity * fade);
}
