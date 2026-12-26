extends MeshInstance3D
## The water sheet of a flooded level. The world keeps the height; this node shows height changes
## over their duration and the ripples, drawn by water.gdshader.

const SHADER := preload("res://presentation/world_view/water.gdshader")
## Tiles drawn around the player's tile.
const WINDOW := 7
## Ripple clock step per millisecond, and the texture scroll periods.
const PHASE_PER_MS := 1.456
const SCROLL_X_MS := 16384.0
const SCROLL_Y_MS := 32768.0

var player_tile := Vector2i.ZERO
var _from := 0.0
var _to := 0.0
var _change_ms := 0.0
var _elapsed_ms := 0.0
var _clock_ms := 0.0
var _bobbing := false
var _material := ShaderMaterial.new()


func _init(image: Image, height: int) -> void:
	var plane := PlaneMesh.new()
	# Vertices on the centres of tiles 0–31.
	plane.size = Vector2(31, 31)
	plane.subdivide_width = 30
	plane.subdivide_depth = 30
	plane.center_offset = Vector3(16, 0, 16)
	mesh = plane
	_material.shader = SHADER
	_material.set_shader_parameter(&"water", ImageTexture.create_from_image(image))
	material_override = _material
	set_height(height, 0)
	_update()


## Show `height` (1/64 tile), moving from what is shown over `duration_ms`.
func set_height(height: int, duration_ms: int) -> void:
	_from = shown_height()
	_to = height
	_change_ms = duration_ms
	_elapsed_ms = 0.0


func set_bobbing(on: bool) -> void:
	_bobbing = on


## The height on screen now, a whole number of 1/64 tile (the
## straight-line value rounded down).
func shown_height() -> float:
	if _elapsed_ms >= _change_ms:
		return _to
	return floorf(lerpf(_from, _to, _elapsed_ms / _change_ms))


func _process(delta: float) -> void:
	_clock_ms += delta * 1000.0
	_elapsed_ms += delta * 1000.0
	_update()


func _update() -> void:
	visible = shown_height() > 0.0
	_material.set_shader_parameter(&"height", shown_height() / 64.0)
	_material.set_shader_parameter(&"bobbing", _bobbing)
	_material.set_shader_parameter(&"phase", fmod(PHASE_PER_MS * _clock_ms, 4096.0))
	_material.set_shader_parameter(
		&"scroll",
		Vector2(fmod(_clock_ms, SCROLL_X_MS) / SCROLL_X_MS, fmod(_clock_ms, SCROLL_Y_MS) / SCROLL_Y_MS),
	)
	var low := Vector2(player_tile - Vector2i(WINDOW, WINDOW)).clampf(0, 31) + Vector2(0.5, 0.5)
	var high := Vector2(player_tile + Vector2i(WINDOW, WINDOW)).clampf(0, 31) + Vector2(0.5, 0.5)
	_material.set_shader_parameter(&"window_min", low)
	_material.set_shader_parameter(&"window_max", high)
