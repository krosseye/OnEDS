class_name MapBspReader
extends RefCounted
## Converts a level .bsp file into LevelData.
## Implements docs/formats/oe-map-bsp.md (header, nodes, walls, things, tile
## grids) and docs/formats/oe-map-scripts.md through MapScriptReader.

const REVISION_DS := 0x46
const UNITS_PER_TILE := 8.0
const GRID_BYTES := 1024
## The tile flag map before the texture grids: 4 bits a tile; bit 0 = solid.
const TILE_FLAG_BYTES := 512
const SOLID_TILE_BIT := 0x1
## Wall flags whose low three bits are 0b101 mark door lines.
const DOOR_MASK := 0x7
const DOOR_BITS := 0x5
## Door state in wall flags.
const DOOR_OPEN := 0x40
const DOOR_LOCKED := 0x400
## Walls of movable blocks.
const BLOCK_WALL := 0x80000
## The DS level's set-up script sits on tile (0, 0) (hypothesis).
const START_SCRIPT_TILE := Vector2i(0, 0)
## DS things: the 16-bit kind's low byte is the sprite, plus 257 when this bit
## is set (the wall texture's tile); bits 8–11 are the starting frame.
const WALL_SPRITE := 0x4000
const WALL_SPRITE_BASE := 257
## DS thing flags: raise the sprite quad by one tile.
const RAISED_SPRITE := 0x0400
## DS things: this bit of the 16-bit kind marks a thing that starts hidden.
const STARTS_HIDDEN := 0x1000

## Facing: bits 15–18 of (kind field | flags << 16) are one-hot north, south,
## east, west. For plain DS records the kind field is the kind byte plus the
## following byte as bits 8–15.
const _FACINGS := { 1: GridDir.NORTH, 2: GridDir.SOUTH, 4: GridDir.EAST, 8: GridDir.WEST }

## Original start-direction values 0..3 (west, east, north, south) -> GridDir.
const _DIRECTIONS: Array[int] = [GridDir.WEST, GridDir.EAST, GridDir.NORTH, GridDir.SOUTH]


## Returns DecodeResult whose value is a LevelData, or an error.
static func read(bytes: PackedByteArray, id: String = "") -> DecodeResult:
	if bytes.size() < 32 + 2 * GRID_BYTES:
		return DecodeResult.failure("map: file too small")
	if bytes[4] != REVISION_DS:
		return DecodeResult.failure("map: unknown revision byte 0x%02X" % bytes[4])

	var level := LevelData.new()
	level.id = id
	var pos := 5 + 2 # title reference; the title comes from the string file
	level.floor_color = Color8(bytes[pos], bytes[pos + 1], bytes[pos + 2])
	level.ceiling_color = Color8(bytes[pos + 3], bytes[pos + 4], bytes[pos + 5])
	pos += 6 + 4
	var start := bytes.decode_u16(pos)
	level.start_tile = Vector2i(start % LevelData.SIZE, start / LevelData.SIZE)
	var dir := bytes[pos + 2]
	if dir >= _DIRECTIONS.size():
		return DecodeResult.failure("map: start direction %d out of range" % dir)
	level.start_facing = _DIRECTIONS[dir]
	level.water_height = bytes[pos + 5]
	pos += 8

	var node_count := bytes.decode_u16(pos)
	pos += 2
	if node_count == 0 or pos + node_count * 10 > bytes.size():
		return DecodeResult.failure("map: node table empty or runs past the end")
	var nodes := bytes.slice(pos, pos + node_count * 10)
	pos += node_count * 10
	var leaf_tiles: Dictionary[int, PackedVector2Array] = { }
	for y in LevelData.SIZE:
		for x in LevelData.SIZE:
			var centre := Vector2(x, y) + Vector2(0.5, 0.5)
			var leaf := _leaf_at(nodes, centre * UNITS_PER_TILE)
			level.set_solid(Vector2i(x, y), leaf < 0)
			if leaf >= 0:
				var tiles: PackedVector2Array = leaf_tiles.get(leaf, PackedVector2Array())
				tiles.append(centre)
				leaf_tiles[leaf] = tiles
	for tiles: PackedVector2Array in leaf_tiles.values():
		for centre in tiles:
			level.bsp_leaf_tiles[Vector2i(centre)] = tiles

	var line_size := 10
	if pos + 2 > bytes.size():
		return DecodeResult.failure("map: truncated before the wall table")
	var line_count := bytes.decode_u16(pos)
	pos += 2
	if pos + line_count * line_size > bytes.size():
		return DecodeResult.failure("map: wall table runs past the end")
	var flags_at := 6
	var block_walls: Dictionary[Vector2i, PackedInt32Array] = { }
	for i in line_count:
		var at := pos + i * line_size
		var from := Vector2(bytes[at], bytes[at + 1]) / UNITS_PER_TILE
		var to := Vector2(bytes[at + 2], bytes[at + 3]) / UNITS_PER_TILE
		var flags := bytes.decode_u32(at + flags_at)
		if (flags & DOOR_MASK) == DOOR_BITS:
			level.doors.append(
				LevelDoor.make(from, to, i, bytes[at + 4], flags & DOOR_LOCKED != 0, flags & DOOR_OPEN != 0)
			)
		else:
			if flags & BLOCK_WALL:
				var tile := block_tile_of(from, to)
				if not block_walls.has(tile):
					block_walls[tile] = PackedInt32Array()
				block_walls[tile].append(level.walls.size())
			level.add_wall(from, to, bytes[at + 4])
	pos += line_count * line_size
	mark_diagonal_solids(level)
	for tile: Vector2i in block_walls:
		level.blocks.append(LevelBlock.make(tile, block_walls[tile]))

	var plain_size := 6
	var plain_count := bytes.decode_u16(pos)
	var extended_count := bytes.decode_u16(pos + 2)
	pos += 4
	if pos + plain_count * plain_size + extended_count * 7 > bytes.size() - 2 * GRID_BYTES:
		return DecodeResult.failure("map: thing table runs into the tile grids")
	for i in plain_count:
		var at := pos + i * plain_size
		var flags := bytes.decode_u16(at + plain_size - 2)
		var thing := LevelThing.make(Vector2(bytes[at], bytes[at + 1]) / UNITS_PER_TILE, bytes[at + 2], flags)
		var kind_field := bytes[at + 2] | (bytes[at + 3] << 8)
		_set_ds_kind(thing, kind_field)
		thing.facing = facing_from(kind_field, flags)
		thing.starts_hidden = kind_field & STARTS_HIDDEN != 0
		level.things.append(thing)
	pos += plain_count * plain_size
	for i in extended_count:
		var at := pos + i * 7
		var kind := bytes.decode_u16(at + 3)
		var thing := LevelThing.make(
			Vector2(bytes[at], bytes[at + 1]) / UNITS_PER_TILE,
			kind,
			bytes.decode_u16(at + 5),
			bytes[at + 2],
		)
		_set_ds_kind(thing, kind)
		thing.facing = facing_from(kind, thing.flags)
		thing.starts_hidden = kind & STARTS_HIDDEN != 0
		level.things.append(thing)
	pos += extended_count * 7

	var scripts := MapScriptReader.read(bytes, pos)
	if not scripts.ok:
		return scripts
	var found: Array = scripts.value
	level.scripts.assign(found)
	level.camera_paths = DsCameraPaths.build(level.scripts)
	level.ambient_sounds = MapScriptReader.sound_list(bytes, pos)
	for script in level.scripts:
		if script.tile == START_SCRIPT_TILE:
			level.start_script_tile = START_SCRIPT_TILE

	var grids := bytes.size() - 2 * GRID_BYTES
	level.floor_textures = bytes.slice(grids, grids + GRID_BYTES)
	level.ceiling_textures = bytes.slice(grids + GRID_BYTES)
	var tile_flags := grids - TILE_FLAG_BYTES
	for i in LevelData.SIZE * LevelData.SIZE:
		if (bytes[tile_flags + i / 2] >> (4 * (i % 2))) & SOLID_TILE_BIT:
			level.set_solid(Vector2i(i % LevelData.SIZE, i / LevelData.SIZE))
	for block in level.blocks: # its walls close its tile; the tile is open once it moves away
		level.set_solid(block.tile, false)
	return DecodeResult.success_value(level)


## The tile a block wall belongs to: the one on its left-hand side, going
## from `from` to `to` (docs/formats/oe-map-bsp.md, "Blocks").
static func block_tile_of(from: Vector2, to: Vector2) -> Vector2i:
	var along := (to - from).normalized()
	var left := Vector2(along.y, -along.x)
	return Vector2i(((from + to) / 2.0 + left * 0.25).floor())


## Sprite, starting frame and draw offset for a DS thing.
static func _set_ds_kind(thing: LevelThing, kind_field: int) -> void:
	var byte := kind_field & 0xFF
	if kind_field & WALL_SPRITE:
		thing.sprite = WALL_SPRITE_BASE + byte
	else:
		thing.sprite = byte
	thing.start_frame = (kind_field >> 8) & 0xF
	thing.sprite_draw_offset = 1.0 if thing.flags & RAISED_SPRITE else 0.0


## Facing from a DS thing's kind field (16 bits) and flags; -1 for none or
## for values that are not a single direction.
static func facing_from(kind_field: int, flags: int) -> int:
	return _FACINGS.get(((kind_field | (flags << 16)) >> 15) & 0xF, -1)


## A tile whose centre lies on a diagonal wall is solid. Walls are in tile
## units.
static func mark_diagonal_solids(level: LevelData) -> void:
	for wall in level.walls:
		var a := Vector2(wall.x, wall.y)
		var b := Vector2(wall.z, wall.w)
		if a.x == b.x or a.y == b.y:
			continue
		for y in range(int(minf(a.y, b.y)), int(ceilf(maxf(a.y, b.y)))):
			for x in range(int(minf(a.x, b.x)), int(ceilf(maxf(a.x, b.x)))):
				var centre := Vector2(x + 0.5, y + 0.5)
				var inside := centre.x >= minf(a.x, b.x) and centre.x <= maxf(a.x, b.x)
				if inside and is_zero_approx((b - a).cross(centre - a)):
					level.set_solid(Vector2i(x, y))


## Whether a point is inside the node tree (docs/formats/oe-map-bsp.md,
## "Finding whether a point is inside the tree").
## `nodes` holds the raw 10-byte node records; `point` is in map units.
static func point_in_tree(nodes: PackedByteArray, point: Vector2) -> bool:
	return _leaf_at(nodes, point) >= 0


static func _leaf_at(nodes: PackedByteArray, point: Vector2) -> int:
	var count := nodes.size() / 10
	var index := 0
	for i in count:
		var at := index * 10
		if point.x < nodes[at] or point.y < nodes[at + 1] or point.x > nodes[at + 2] or point.y > nodes[at + 3]:
			return -1
		var kind := nodes[at + 4]
		if kind == 0:
			return index
		var coordinate := point.x if kind == 1 else point.y
		index = nodes.decode_u16(at + 6) if coordinate >= nodes[at + 5] else nodes.decode_u16(at + 8)
		if index >= count:
			return -1
	return -1


## Title of a DS level from its (decompressed) per-map string file:
## a zero byte, then the title as the first NUL-terminated string.
static func title_from_strings(bytes: PackedByteArray) -> String:
	if bytes.size() < 2:
		return ""
	var end := bytes.find(0, 1)
	return bytes.slice(1, end if end >= 0 else bytes.size()).get_string_from_ascii()
