class_name DsCameraPaths
extends RefCounted
## Builds a DS level's camera paths from its script commands and rewrites the
## commands that made keys into camera-key commands, as the original does when
## a level loads. Implements docs/formats/oe-map-scripts.md, "Camera paths".

const START_CINEMATIC := 62
const END_CINEMATIC := 63
const CAMERA_TIME := 53
const CAMERA_KEY := 54
const KEY_POSITION := 55
const KEY_ANGLES := 56
const LOOP := 57
const DEFAULT_TIME_MS := 1000
## Yaw (1/1024 turn) for each direction number of a tile key.
const DIRECTION_YAW: Array[int] = [512, 0, 256, 768, 128, 384, 896, 640]


## Paths in load order. Commands in `scripts` are changed in place.
static func build(scripts: Array[TileScript]) -> Array[CameraPath]:
	var paths: Array[CameraPath] = []
	for script in scripts:
		var path: CameraPath = null
		var time_ms := DEFAULT_TIME_MS
		for command in script.commands:
			var arg := command.arg
			match command.op:
				START_CINEMATIC:
					if path == null:
						path = CameraPath.new()
				END_CINEMATIC:
					if path != null:
						paths.append(path)
						path = null
				CAMERA_TIME:
					time_ms = arg
				LOOP:
					if path != null:
						path.loops = arg != 0
				KEY_POSITION:
					if path != null:
						path.add_key(time_ms, Vector3(arg & 0x7FF, (arg >> 11) & 0x7FF, ((arg >> 22) & 0xFF) - 0x80))
				KEY_ANGLES:
					if path != null and path.size() > 0:
						path.angles[-1] = Vector3i(arg & 0x3FF, (arg >> 10) & 0x3FF, (arg >> 20) & 0x3FF)
						_rewrite(command, paths.size(), path.size() - 1)
				CAMERA_KEY:
					if path != null:
						path.add_key(
							time_ms,
							_tile_key_position(arg),
							Vector3i(0, _tile_key_yaw(arg), 0),
							_copy_flags(arg),
						)
						_rewrite(command, paths.size(), path.size() - 1)
	return paths


static func _rewrite(command: ScriptCommand, path_number: int, index: int) -> void:
	command.op = CAMERA_KEY
	command.arg = (path_number & 0xFF) | ((index & 0xFF) << 8)


static func _tile_key_position(arg: int) -> Vector3:
	var z := (arg >> 10) & 0xFF
	return Vector3((arg & 0x1F) * 64 + 32, ((arg >> 5) & 0x1F) * 64 + 32, z - 256 if z & 0x80 else z)


static func _tile_key_yaw(arg: int) -> int:
	var direction := (arg >> 18) & 0x1F
	# shortcut: directions above 7 are not in the original's table (no level uses one); yaw 0 then.
	return DIRECTION_YAW[direction] if direction < DIRECTION_YAW.size() else 0


## Bits 31, 30, 29, 28 -> copy x (1), y (2), z (4), yaw (8).
static func _copy_flags(arg: int) -> int:
	var flags := 0
	for i in 4:
		if arg & (1 << (31 - i)):
			flags |= 1 << i
	return flags
