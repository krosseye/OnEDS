class_name MapScriptReader
extends RefCounted
## Reads the level-script section of a DS .bsp file into TileScripts. Implements
## docs/formats/oe-map-scripts.md (layout, event word, command flags).

## Bytes after the section: the tile flag map (docs/formats/oe-map-bsp.md), then the texture grids.
const TAIL_BYTES := 2 * 256 + 2048
const COMMAND_SIZE := 9

## Command flag bits for "enter moving <dir>" and "leave moving <dir>", by GridDir.
const _ENTER_BITS: Array[int] = [4, 8, 1, 2]
const _LEAVE_BITS: Array[int] = [0x10, 0x20, 0x40, 0x80]
## Command flag bits for "used while facing <dir>", by GridDir.
const _USE_BITS: Array[int] = [0x4000, 0x8000, 0x1000, 0x2000]
const USE_BITS := 0xF000
## Command flag bits for "entered while facing <dir>", by GridDir.
const _ENTERED_FACING_BITS: Array[int] = [0x10000000, 0x20000000, 0x40000000, 0x80000000]
const ONCE_BIT := 0x200
const STATE_SHIFT := 16
const STATE_MASK := 0x1FF
const NO_PLAYER_BIT := 1 << 31


## The level's sound list at the start of the section
## (docs/formats/ds-sounds.md, "Level sound lists"): bits 5–9 the full-volume
## radius, bits 0–4 the hearing radius. Radius -1: take the sound's own
## defaults.
static func sound_list(bytes: PackedByteArray, start: int) -> Array[AmbientSound]:
	var list: Array[AmbientSound] = []
	var count := bytes.decode_u32(start)
	for i in count:
		var at := start + 4 + i * 8
		if at + 8 > bytes.size():
			break
		var word := bytes.decode_u32(at + 4)
		var tile := Vector2i((word >> 15) & 0x1F, (word >> 10) & 0x1F)
		list.append(
			AmbientSound.make(
				bytes.decode_u32(at),
				Vector2i(-1, -1) if tile == Vector2i.ZERO else tile,
				word & 0x1F if word & 0x3FF != 0 else -1,
				(word >> 5) & 0x1F,
			)
		)
	return list


## Reads the section starting at `start` (the end of the thing table).
## The value is an Array[TileScript].
static func read(bytes: PackedByteArray, start: int) -> DecodeResult:
	var end := bytes.size() - TAIL_BYTES
	var pos := start
	if pos + 4 > end:
		return DecodeResult.failure("scripts: section missing")
	var prelude := bytes.decode_u32(pos)
	pos += 4 + prelude * 8
	if pos + 2 > end:
		return DecodeResult.failure("scripts: prelude runs past the section")
	var event_count := bytes.decode_u16(pos)
	pos += 2
	var tiles_at := pos
	var words_at := pos + event_count * 2
	pos = words_at + event_count * 4
	if pos + 2 > end:
		return DecodeResult.failure("scripts: event table runs past the section")
	var command_count := bytes.decode_u16(pos)
	pos += 2
	var commands_at := pos
	if commands_at + command_count * COMMAND_SIZE != end:
		return DecodeResult.failure(
			"scripts: commands end at %d, expected %d" % [commands_at + command_count * COMMAND_SIZE, end]
		)

	var commands: Array[ScriptCommand] = []
	for i in command_count:
		var at := commands_at + i * COMMAND_SIZE
		commands.append(command_from(bytes[at], bytes.decode_u32(at + 1), bytes.decode_u32(at + 5)))

	var scripts: Array[TileScript] = []
	for i in event_count:
		var index := bytes.decode_u16(tiles_at + i * 2)
		var word := bytes.decode_u32(words_at + i * 4)
		var first := (word >> 9) & 0x7FF
		var count := (word >> 20) & 0x7F
		if first + count > command_count:
			return DecodeResult.failure("scripts: event %d names commands past the end" % i)
		var tile := Vector2i(index % LevelData.SIZE, index / LevelData.SIZE)
		var own: Array[ScriptCommand] = []
		own.assign(commands.slice(first, first + count))
		scripts.append(TileScript.make(tile, own, (word >> 27) & 0xF, word & NO_PLAYER_BIT == 0))
	return DecodeResult.success_value(scripts)


## Converts one command's flags into engine terms.
static func command_from(op: int, arg: int, flags: int) -> ScriptCommand:
	var triggers := 0
	for dir in 4:
		if flags & _ENTER_BITS[dir]:
			triggers |= ScriptTrigger.enter(dir)
		if flags & _LEAVE_BITS[dir]:
			triggers |= ScriptTrigger.leave(dir)
		if flags & _USE_BITS[dir]:
			triggers |= ScriptTrigger.use(dir)
		if flags & _ENTERED_FACING_BITS[dir]:
			triggers |= ScriptTrigger.entered_facing(dir)
	var raw_states := (flags >> STATE_SHIFT) & STATE_MASK
	var states := 1 if raw_states == 0 else raw_states << 1
	return ScriptCommand.make(op, arg, triggers, states, flags & ONCE_BIT != 0)
