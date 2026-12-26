extends GutTest
## MapScriptReader against hand-built sections laid out per docs/formats/oe-map-scripts.md.

const B := preload("res://test/fixtures/ds_builders.gd")


## A section with a 1-record prelude, the given events (tile, word) and
## commands (op, arg, flags), followed by the tile maps and texture grids.
func _build(events: Array, commands: Array) -> PackedByteArray:
	var b := PackedByteArray([0xEE, 0xEE]) # bytes before the section
	b.append_array(B.u32(1))
	b.append_array(B.u32(0x111))
	b.append_array(B.u32(0))
	b.append_array(B.u16(events.size()))
	for e: Array in events:
		var tile: int = e[0]
		b.append_array(B.u16(tile))
	for e: Array in events:
		var word: int = e[1]
		b.append_array(B.u32(word))
	b.append_array(B.u16(commands.size()))
	for c: Array in commands:
		var op: int = c[0]
		var arg: int = c[1]
		var flags: int = c[2]
		b.append(op)
		b.append_array(B.u32(arg))
		b.append_array(B.u32(flags))
	var tail := PackedByteArray()
	tail.resize(MapScriptReader.TAIL_BYTES)
	b.append_array(tail)
	return b


static func _word(index: int, first: int, count: int, state: int = 0, no_player: bool = false) -> int:
	return index | (first << 9) | (count << 20) | (state << 27) | ((1 << 31) if no_player else 0)


func test_events_become_tile_scripts() -> void:
	var bytes := _build(
		[[0, _word(0, 0, 2, 0, true)], [3 * 32 + 7, _word(1, 2, 1, 3)]],
		[[15, 489, 0xF000], [4, 0x29, 0xF200], [16, 489, 0xB0]],
	)
	var result := MapScriptReader.read(bytes, 2)
	assert_true(result.ok, result.error)
	var scripts: Array[TileScript] = result.value
	assert_eq(scripts.size(), 2)
	assert_eq(scripts[0].tile, Vector2i(0, 0))
	assert_false(scripts[0].player_can_start)
	assert_eq(scripts[0].commands.size(), 2)
	assert_eq(scripts[0].commands[1].op, 4)
	assert_eq(scripts[0].commands[1].arg, 0x29)
	assert_true(scripts[0].commands[1].once)
	assert_eq(scripts[1].tile, Vector2i(7, 3))
	assert_eq(scripts[1].state, 3)
	assert_true(scripts[1].player_can_start)
	assert_eq(scripts[1].commands[0].op, 16)


func test_flags_to_triggers() -> void:
	# Enter bits: south 1, west 2, north 4, east 8. Leave: north 0x10, east 0x20, south 0x40, west 0x80.
	var enter_north := MapScriptReader.command_from(1, 0, 4)
	assert_eq(enter_north.triggers, ScriptTrigger.enter(GridDir.NORTH))
	var enter_south_west := MapScriptReader.command_from(1, 0, 3)
	assert_eq(enter_south_west.triggers, ScriptTrigger.enter(GridDir.SOUTH) | ScriptTrigger.enter(GridDir.WEST))
	var leave_not_south := MapScriptReader.command_from(1, 0, 0xB0)
	assert_eq(
		leave_not_south.triggers,
		ScriptTrigger.leave(GridDir.NORTH) | ScriptTrigger.leave(GridDir.EAST) | ScriptTrigger.leave(GridDir.WEST),
	)
	# Use bits by facing: south 0x1000, west 0x2000, north 0x4000, east 0x8000.
	assert_eq(MapScriptReader.command_from(1, 0, 0x4000).triggers, ScriptTrigger.use(GridDir.NORTH))
	assert_eq(MapScriptReader.command_from(1, 0, 0x8000).triggers, ScriptTrigger.use(GridDir.EAST))
	assert_eq(MapScriptReader.command_from(1, 0, 0x1000).triggers, ScriptTrigger.use(GridDir.SOUTH))
	assert_eq(MapScriptReader.command_from(1, 0, 0x2000).triggers, ScriptTrigger.use(GridDir.WEST))
	assert_eq(MapScriptReader.command_from(1, 0, 0xF000).triggers, ScriptTrigger.USE_ANY)
	# Entered while facing: north 0x10000000, east 0x20000000, south 0x40000000, west 0x80000000.
	assert_eq(
		MapScriptReader.command_from(1, 0, 0xB0000000).triggers,
		ScriptTrigger.entered_facing(GridDir.NORTH) | ScriptTrigger.entered_facing(GridDir.EAST)
		| ScriptTrigger.entered_facing(GridDir.WEST),
	)


func test_flags_to_states() -> void:
	assert_eq(MapScriptReader.command_from(1, 0, 0xF000).states, 1, "no state bits = state 0")
	assert_eq(MapScriptReader.command_from(1, 0, 0x1F000).states, 1 << 1, "bit 16 = state 1")
	assert_eq(MapScriptReader.command_from(1, 0, 0x1000000).states, 1 << 9, "bit 24 = state 9")


func test_commands_must_end_where_the_tile_maps_start() -> void:
	var bytes := _build([[0, _word(0, 0, 1)]], [[1, 0, 0]])
	bytes.remove_at(bytes.size() - 1)
	assert_false(MapScriptReader.read(bytes, 2).ok)


func test_event_past_the_command_list_is_an_error() -> void:
	var bytes := _build([[0, _word(0, 0, 5)]], [[1, 0, 0]])
	assert_false(MapScriptReader.read(bytes, 2).ok)


func test_empty_section() -> void:
	var bytes := _build([], [])
	var result := MapScriptReader.read(bytes, 2)
	assert_true(result.ok, result.error)
	var scripts: Array[TileScript] = result.value
	assert_eq(scripts.size(), 0)
