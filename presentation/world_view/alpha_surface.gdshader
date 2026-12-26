// textured_surface.gdshader for textures with their own alpha (DS formats 1
// and 6: webs, mist): blended by the texel's alpha, no depth write.
// uv_transform moves texture coordinates measured in texels (wall insects).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform vec3 fade_color : source_color = vec3(0.027, 0.031, 0.043);
uniform float fade_density = 0.12;
uniform float brightness = 1.15;
uniform mat4 uv_transform = mat4(1.0);
uniform vec2 texture_texels = vec2(1.0);
// Moving textures show one copy: nothing outside the texture.
uniform bool clip_outside = false;

void fragment() {
	vec2 uv = (uv_transform * vec4(UV * texture_texels, 0.0, 1.0)).xy / texture_texels;
	if (clip_outside && (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0))))) {
		discard;
	}
	vec4 texel = texture(albedo_texture, uv);
	if (texel.a <= 0.0) {
		discard;
	}
	vec3 lit = texel.rgb * COLOR.rgb * brightness;
	float visibility = exp(-fade_density * length(VERTEX));
	ALBEDO = mix(fade_color, lit, visibility);
	ALPHA = texel.a;
}
