// DS-style surface: nearest-filtered texture times baked vertex colour,
// alpha-tested, fading into darkness with distance.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform vec3 fade_color : source_color = vec3(0.027, 0.031, 0.043);
uniform float fade_density = 0.12;
uniform float brightness = 1.15;
// A part's colour: unlit parts scale it, lit parts add a glow.
uniform vec3 colour_scale = vec3(1.0);
uniform vec3 glow = vec3(0.0);
// Front faces only, as in translucent_surface.gdshader (y and z swapped: a mirror).
uniform bool front_only = false;

// A lit model part (UV2.x = 1), as the DS lights it: texture x min(1,
// light x (31/32 x level + 16/32) + glow). The light travels along the
// camera's level forward direction and 45 degrees down: in view space always
// (0, -1, -1), from above and behind the eye (docs/formats/ds-light.md).
uniform vec3 ds_light = vec3(1.0);
// Unshaded shaders get no fragment NORMAL in the Compatibility renderer.
varying vec3 view_normal;

void vertex() {
	view_normal = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

vec3 ds_lit(vec3 texel, vec3 normal, vec3 scale, vec3 add) {
	float level = max(dot(normalize(normal), normalize(vec3(0.0, 1.0, 1.0))), 0.0);
	vec3 shade = min(ds_light * (31.0 / 32.0 * level + 0.5) * scale + add, vec3(1.0));
	return texel * shade;
}

void fragment() {
	if (front_only && FRONT_FACING) {
		discard;
	}
	vec4 texel = texture(albedo_texture, UV);
	if (texel.a < 0.5) {
		discard;
	}
	vec3 lit = texel.rgb * (COLOR.rgb * brightness * colour_scale + glow);
	if (UV2.x > 0.5) {
		lit = ds_lit(texel.rgb, view_normal, colour_scale, glow);
	}
	float visibility = exp(-fade_density * length(VERTEX));
	ALBEDO = mix(fade_color, lit, visibility);
}
