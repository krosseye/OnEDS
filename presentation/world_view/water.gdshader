// The water sheet: scrolling textures and ripples.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D water : filter_nearest, repeat_enable;
uniform float height;          // tiles above the floor
uniform float phase;           // ripple clock term, 0–4096
uniform bool bobbing;
uniform vec2 scroll;           // texture offset in texture widths
uniform vec2 window_min;       // tile centres of the drawn window's corners
uniform vec2 window_max;

varying vec2 ground;

void vertex() {
	// Vertices sit on tile centres; x + y counts tiles.
	vec2 tile = VERTEX.xz - 0.5;
	float ripple = bobbing ? 24.0 / 512.0 * sin(TAU * (phase + 512.0 * (tile.x + tile.y + 1.0)) / 4096.0) : 0.0;
	VERTEX.y = height + ripple;
	ground = VERTEX.xz;
	UV = VERTEX.xz + scroll;
}

void fragment() {
	if (any(lessThan(ground, window_min)) || any(greaterThan(ground, window_max))) {
		discard;
	}
	ALBEDO = texture(water, UV).rgb;
}
