// Vertex-coloured, unlit surfaces that fade into darkness with distance,
// standing in for textures and the original's depth fade.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 fade_color : source_color = vec3(0.027, 0.031, 0.043);
uniform float fade_density = 0.16;

void fragment() {
	float distance_to_eye = length(VERTEX);
	float visibility = exp(-fade_density * distance_to_eye);
	ALBEDO = mix(fade_color, COLOR.rgb, visibility);
}
