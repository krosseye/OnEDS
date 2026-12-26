extends MultiMeshInstance3D
## One particle burst: each particle is a billboard of an atlas cell moving at a
## fixed velocity, falling 1.875 t² tiles, shown whole for its life, then fading
## over FADE_S; it also fades within FLOOR_FADE of height 0 and is hidden below
## it. Frees itself when done.

const FADE_S := 0.4
const GRAVITY := 1.875 ## tiles, times t² in seconds
const FLOOR_FADE := 0.25 ## tiles
## shortcut: matched by eye to one DS capture; work out the DS's draw scale to settle it.
const TEXEL_TILES := 1.0 / 96.0
const UNITS := 64.0 ## offsets and velocities are in 1/64 tile

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D atlas : filter_nearest, source_color;
varying vec4 region;
void vertex() {
	region = INSTANCE_CUSTOM;
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * scale.x, INV_VIEW_MATRIX[1] * scale.y,
		INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec4 texel = texture(atlas, region.xy + UV * region.zw);
	ALBEDO = texel.rgb * COLOR.rgb;
	ALPHA = texel.a * COLOR.a;
}
"""

static var _shader: Shader

var _start: PackedVector3Array = []
var _velocity: PackedVector3Array = []
var _life: PackedFloat32Array = []
var _size: PackedVector2Array = []
var _colour: Color
var _falls := true
var _age := 0.0


## Starts the burst at `at` (x, height, y in tiles).
func start(
	emitter: ParticleEmitter,
	colour: Color,
	at: Vector3,
	atlas: Texture2D,
	cells: Array[Rect2i],
	rng := RandomNumberGenerator.new(),
) -> void:
	var V := ParticleEmitter.Value
	_colour = colour
	_falls = emitter.falls
	var count := maxi(emitter.roll(V.COUNT, rng), 0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = count
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter(&"atlas", atlas)
	material_override = material
	var atlas_size := Vector2(atlas.get_size())
	for i in count:
		var cell := cells[clampi(emitter.roll(V.CELL, rng), 0, cells.size() - 1)]
		var offset := Vector3(
			emitter.roll(V.OFFSET_X, rng),
			emitter.roll(V.OFFSET_Z, rng),
			emitter.roll(V.OFFSET_Y, rng),
		)
		_start.append(at + offset / UNITS)
		_velocity.append(
			Vector3(emitter.roll(V.VELOCITY_X, rng), emitter.roll(V.VELOCITY_Z, rng), emitter.roll(V.VELOCITY_Y, rng))
			/ UNITS
		)
		_life.append(emitter.roll(V.LIFE, rng) / 1000.0)
		_size.append(Vector2(cell.size) * TEXEL_TILES)
		multimesh.set_instance_custom_data(
			i,
			Color(
				cell.position.x / atlas_size.x,
				cell.position.y / atlas_size.y,
				cell.size.x / atlas_size.x,
				cell.size.y / atlas_size.y,
			),
		)
	_place()


func _process(delta: float) -> void:
	_age += delta
	if not _place():
		queue_free()


## Puts every particle where it is at this age; false once all have faded.
func _place() -> bool:
	var any := false
	for i in _start.size():
		var at := particle_at(i)
		var alpha := particle_alpha(i)
		any = any or alpha > 0.0
		alpha *= clampf(at.y / FLOOR_FADE, 0.0, 1.0)
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(_size[i].x, _size[i].y, 1.0)), at))
		multimesh.set_instance_color(i, Color(_colour, _colour.a * alpha))
	return any


## Where particle `i` is at the burst's age.
func particle_at(i: int) -> Vector3:
	var at := _start[i] + _velocity[i] * _age
	if _falls:
		at.y -= GRAVITY * _age * _age
	return at


## Particle `i`'s strength from its life and fade, before the floor fade.
func particle_alpha(i: int) -> float:
	return clampf(1.0 - (_age - _life[i]) / FADE_S, 0.0, 1.0)
