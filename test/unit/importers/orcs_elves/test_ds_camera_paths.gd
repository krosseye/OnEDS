extends GutTest
## DsCameraPaths against docs/formats/oe-map-scripts.md, "Camera paths".
## Commands are built by hand from the documented layout.


func _cmd(op: int, arg: int) -> ScriptCommand:
	return ScriptCommand.make(op, arg, ScriptTrigger.USE_ANY)


func _script(commands: Array[ScriptCommand]) -> TileScript:
	return TileScript.make(Vector2i(1, 1), commands)


## 55: x bits 0–10, y 11–21, z 22–29 − 128.
static func _position_arg(x: int, y: int, z: int) -> int:
	return x | (y << 11) | ((z + 128) << 22)


func test_position_and_angle_keys_take_the_time_before_them() -> void:
	var angles := _cmd(56, 900 | (700 << 10) | (30 << 20))
	var commands: Array[ScriptCommand] = [
		_cmd(62, 1),
		_cmd(53, 7000),
		_cmd(55, _position_arg(1000, 500, 50)),
		angles,
		_cmd(55, _position_arg(1000, 900, 50)),
		_cmd(56, 700 << 10),
		_cmd(63, 0),
	]
	var paths := DsCameraPaths.build([_script(commands)])
	assert_eq(paths.size(), 1)
	var path := paths[0]
	assert_eq(path.times_ms, PackedInt32Array([7000, 7000]))
	assert_eq(path.positions[0], Vector3(1000, 500, 50))
	assert_eq(path.angles[0], Vector3i(900, 700, 30))
	assert_false(path.loops)
	assert_eq([angles.op, angles.arg], [54, 0x0000], "rewritten: path 0, key 0")
	assert_eq([commands[5].op, commands[5].arg], [54, 0x0100], "path 0, key 1")


func test_tile_keys_and_copy_flags() -> void:
	# Tile (11, 25), z 40, direction 2, copy x and yaw (bits 31 and 28).
	var arg := 11 | (25 << 5) | (40 << 10) | (2 << 18) | (1 << 31) | (1 << 28)
	var commands: Array[ScriptCommand] = [_cmd(62, 0), _cmd(54, arg), _cmd(54, 3 | (0xF0 << 10)), _cmd(63, 0)]
	var path := DsCameraPaths.build([_script(commands)])[0]
	assert_eq(path.positions[0], Vector3(11 * 64 + 32, 25 * 64 + 32, 40))
	assert_eq(path.angles[0], Vector3i(0, 256, 0))
	assert_eq(path.copy_flags[0], 1 | 8)
	assert_eq(path.positions[1].z, -16.0, "z is a signed byte")
	assert_eq(path.times_ms[0], 1000, "default time")
	assert_eq(commands[2].arg, 0x0100)


func test_paths_are_numbered_in_load_order_and_events_reset() -> void:
	var first: Array[ScriptCommand] = [_cmd(62, 0), _cmd(53, 500), _cmd(54, 0), _cmd(63, 0)]
	var second: Array[ScriptCommand] = [_cmd(62, 0), _cmd(57, 1), _cmd(54, 0), _cmd(54, 1)]
	var third: Array[ScriptCommand] = [_cmd(62, 0), _cmd(54, 0), _cmd(63, 0)]
	var paths := DsCameraPaths.build([_script(first), _script(second), _script(third)])
	assert_eq(paths.size(), 2, "a path still open at the end of its event is dropped")
	assert_eq(paths[1].times_ms[0], 1000, "time resets per event")
	assert_eq(third[1].arg, 0x0001, "third event's key is on path 1")
	assert_eq(second[2].op, 54)


func test_commands_outside_a_path_are_left_alone() -> void:
	var commands: Array[ScriptCommand] = [_cmd(54, 0x0201), _cmd(55, 7), _cmd(56, 9)]
	assert_eq(DsCameraPaths.build([_script(commands)]).size(), 0)
	assert_eq([commands[0].op, commands[0].arg, commands[1].op, commands[2].op], [54, 0x0201, 55, 56])
