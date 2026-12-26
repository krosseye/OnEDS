extends GutTest
## MapBspReader against hand-built files laid out per docs/formats/oe-map-bsp.md.

## From the end of _build(): the extended thing, and the plain one before it.
const EXTENDED_FROM_END := 2048 + 512 + 8 + 7
const PLAIN_FROM_END := EXTENDED_FROM_END + 6


## Builds a minimal level file.
func _build(start_tile: int = 5 * 32 + 3, start_dir: int = 3) -> PackedByteArray:
	var b := PackedByteArray([0x01, 0x02, 0x03, 0x04, 0x46])
	b.append_array(PackedByteArray([1, 0]))
	b.append_array(PackedByteArray([10, 20, 30, 40, 50, 60])) # colours
	b.append_array(PackedByteArray([0, 0, 0, 0]))
	b.append_array(PackedByteArray([start_tile & 0xFF, start_tile >> 8, start_dir, 0, 0, 0, 0, 0]))
	# Root split on x at 64 (first child = high side), two leaves. Tiles with
	# centre x < 64 and y > 120 fall outside the low leaf's box.
	b.append_array(PackedByteArray([3, 0]))
	b.append_array(PackedByteArray([8, 8, 248, 248, 1, 64, 1, 0, 2, 0]))
	b.append_array(PackedByteArray([64, 8, 248, 248, 0, 0, 0, 0, 2, 0]))
	b.append_array(PackedByteArray([8, 8, 64, 120, 0, 0, 2, 0, 0, 0]))
	# Two lines: an ordinary wall (texture 53) and a door (flags & 7 == 5).
	b.append_array(PackedByteArray([2, 0]))
	for line: Array in [[24, 40, 32, 40, 53, 0x2000], [36, 40, 36, 48, 18, 0x605]]:
		b.append_array(PackedByteArray([line[0], line[1], line[2], line[3], line[4], line[4]]))
		var flags := PackedByteArray()
		flags.resize(4)
		var line_flags: int = line[5]
		flags.encode_u32(0, line_flags)
		b.append_array(flags)
	# Things: one plain, one extended.
	b.append_array(PackedByteArray([1, 0, 1, 0]))
	b.append_array(PackedByteArray([28, 44, 17, 0x10]))
	b.append_array(PackedByteArray([0x10, 0x00]))
	b.append_array(PackedByteArray([32, 36, 0x20, 0x8A, 0x00, 0x00, 0x08]))
	# (the extended kind's high bits are flags; see test_extended_sprite_masks_flag_bits)
	# An empty script section and its two tile maps.
	b.append_array(PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0]))
	var maps := PackedByteArray()
	maps.resize(512)
	b.append_array(maps)
	var grids := PackedByteArray()
	grids.resize(2048)
	grids.fill(0xC2)
	grids[1024] = 0xCD
	b.append_array(grids)
	return b


func _read() -> LevelData:
	var result := MapBspReader.read(_build(), "test")
	assert_true(result.ok, result.error)
	return result.value


func test_header_fields() -> void:
	var level := _read()
	assert_eq(level.floor_color, Color8(10, 20, 30))
	assert_eq(level.ceiling_color, Color8(40, 50, 60))
	assert_eq(level.start_tile, Vector2i(3, 5))
	assert_eq(level.start_facing, GridDir.SOUTH)


func test_start_direction_mapping() -> void:
	var expected := { 0: GridDir.WEST, 1: GridDir.EAST, 2: GridDir.NORTH, 3: GridDir.SOUTH }
	for raw: int in expected:
		var level: LevelData = MapBspReader.read(_build(0, raw)).value
		assert_eq(level.start_facing, expected[raw], "raw direction %d" % raw)


func test_walls_and_doors_in_tile_units() -> void:
	var level := _read()
	assert_eq(level.walls, PackedVector4Array([Vector4(3, 5, 4, 5)]))
	assert_eq(level.wall_textures, PackedInt32Array([53]))
	assert_eq(level.doors.size(), 1)
	assert_eq(level.doors[0].segment, Vector4(4.5, 5, 4.5, 6))
	assert_eq(level.doors[0].id, 1, "door id = wall number in the file")
	assert_eq(level.doors[0].texture, 18)
	assert_true(level.doors[0].locked, "flags 0x605 include 0x400")
	assert_false(level.doors[0].open)
	assert_eq(level.doors[0].tile(), Vector2i(4, 5))


func test_things() -> void:
	var level := _read()
	assert_eq(level.things.size(), 2)
	assert_eq(level.things[0].position, Vector2(3.5, 5.5))
	assert_eq(level.things[0].kind, 17)
	assert_eq(level.things[0].flags, 0x10)
	assert_eq(level.things[0].height, -1)
	assert_eq(level.things[1].position, Vector2(4, 4.5))
	assert_eq(level.things[1].kind, 0x8A)
	assert_eq(level.things[1].sprite, 0x8A)
	assert_eq(level.things[1].height, 0x20)


func test_tile_grids_from_the_end() -> void:
	var level := _read()
	assert_eq(level.floor_textures.size(), 1024)
	assert_eq(level.floor_textures[0], 0xC2)
	assert_eq(level.ceiling_textures[0], 0xCD)


func test_solid_tiles_from_tree() -> void:
	var level := _read()
	assert_true(level.is_solid(Vector2i(0, 0)), "border tile outside the root box")
	assert_false(level.is_solid(Vector2i(10, 10)), "high-side leaf")
	assert_false(level.is_solid(Vector2i(3, 5)), "low-side leaf")
	assert_true(level.is_solid(Vector2i(3, 20)), "outside the low leaf's box")


func test_solid_tiles_from_tile_flags() -> void:
	var bytes := _build()
	# Tiles (6, 2) and (7, 2) share byte 35: low nibble 1 (solid), high nibble 2 (not).
	bytes[bytes.size() - 2048 - 512 + 35] = 0x21
	var level: LevelData = MapBspReader.read(bytes).value
	assert_true(level.is_solid(Vector2i(6, 2)), "bit 0 set")
	assert_false(level.is_solid(Vector2i(7, 2)), "only bit 1 set")


func test_point_in_tree_first_child_is_high_side() -> void:
	var nodes := PackedByteArray([0, 0, 255, 255, 2, 100, 1, 0, 2, 0])
	nodes.append_array(PackedByteArray([0, 100, 255, 255, 0, 0, 0, 0, 0, 0]))
	nodes.append_array(PackedByteArray([0, 0, 255, 50, 0, 0, 0, 0, 0, 0]))
	assert_true(MapBspReader.point_in_tree(nodes, Vector2(10, 150)), "y >= split goes to first child")
	assert_true(MapBspReader.point_in_tree(nodes, Vector2(10, 20)), "y < split goes to second child")
	assert_false(MapBspReader.point_in_tree(nodes, Vector2(10, 70)), "low side, outside second child's box")


func test_rejects_unknown_revision() -> void:
	var bytes := _build()
	bytes[4] = 0x45
	assert_false(MapBspReader.read(bytes).ok)


func test_rejects_truncated_file() -> void:
	assert_false(MapBspReader.read(_build().slice(0, 40)).ok)


func test_title_from_strings_file() -> void:
	var bytes := PackedByteArray([0]) + "Some Hall".to_ascii_buffer() + PackedByteArray([0]) + "More".to_ascii_buffer()
	assert_eq(MapBspReader.title_from_strings(bytes), "Some Hall")


func test_extended_sprite_masks_flag_bits() -> void:
	var bytes := _build()
	bytes.encode_u16(bytes.size() - EXTENDED_FROM_END + 3, 0x80CB)
	var level: LevelData = MapBspReader.read(bytes).value
	assert_eq(level.things[1].kind, 0x80CB)
	assert_eq(level.things[1].sprite, 0xCB)


## docs/formats/oe-map-bsp.md "Sprite number (DS)": low byte, + 257 with bit
## 0x4000; bits 8–11 the starting frame.
func test_ds_sprite_and_frame_from_the_kind() -> void:
	var bytes := _build()
	bytes.encode_u16(bytes.size() - EXTENDED_FROM_END + 3, 0x010B) # Sonya's web: tile 11, frame 1
	var plain := bytes.size() - PLAIN_FROM_END
	bytes[plain + 2] = 0x35 # kind byte 0x35 with 0x40 in the byte after: wall texture 53, tile 310
	bytes[plain + 3] = 0x40
	var level: LevelData = MapBspReader.read(bytes).value
	assert_eq([level.things[1].sprite, level.things[1].start_frame], [11, 1])
	assert_eq([level.things[0].sprite, level.things[0].start_frame], [310, 0])
	bytes[plain + 2] = 0 # Wall sprite with kind byte 0 uses tile 257.
	bytes[plain + 5] = 0x04 # The sprite quad is raised one tile.
	level = MapBspReader.read(bytes).value
	assert_eq(level.things[0].sprite, 257)
	assert_eq(level.things[0].sprite_draw_offset, 1.0)
	assert_eq(level.things[0].height, -1)
	assert_eq(level.things[1].sprite_draw_offset, 0.0)


## docs/formats/oe-map-bsp.md "Facing": bits 15-18 of kind field | flags << 16.
func test_facing_from_kind_field_and_flags() -> void:
	assert_eq(MapBspReader.facing_from(0x8087, 0x1000), GridDir.NORTH, "plain: byte after the kind = 0x80")
	assert_eq(MapBspReader.facing_from(0x0087, 0x1001), GridDir.SOUTH)
	assert_eq(MapBspReader.facing_from(0x0087, 0x1002), GridDir.EAST)
	assert_eq(MapBspReader.facing_from(0x0087, 0x1004), GridDir.WEST)
	assert_eq(MapBspReader.facing_from(0x0087, 0x0000), -1, "no facing")
	assert_eq(MapBspReader.facing_from(0x0087, 0x0003), -1, "not a single direction")


func test_ds_things_carry_facing() -> void:
	var bytes := _build()
	bytes[bytes.size() - PLAIN_FROM_END + 3] = 0x80 # byte after the kind
	var level: LevelData = MapBspReader.read(bytes).value
	assert_eq(level.things[0].facing, GridDir.NORTH)
	assert_eq(level.things[1].facing, -1)


## docs/formats/oe-map-bsp.md header: the third byte after the start direction.
func test_ds_header_gives_the_starting_water_height() -> void:
	var bytes := _build()
	assert_eq(MapBspReader.read(bytes).value.water_height, 0)
	bytes[22] = 18
	assert_eq(MapBspReader.read(bytes).value.water_height, 18)


## docs/formats/ds-sounds.md "Level sound lists".
func test_sound_list_entries_and_header_defaults() -> void:
	var bytes := PackedByteArray()
	bytes.resize(4 + 3 * 8)
	bytes.encode_u32(0, 3)
	bytes.encode_u32(4, 3) # no position, no settings
	bytes.encode_u32(12, 2)
	bytes.encode_u32(16, (2 << 15) | (9 << 10) | (1 << 5) | 2) # tile (2, 9), full within 1, heard within 2
	bytes.encode_u32(20, 1)
	bytes.encode_u32(24, 0x3FF) # everywhere, both settings 31
	var list := MapScriptReader.sound_list(bytes, 0)
	assert_eq(
		list.map(
			func(e: AmbientSound) -> Array:
				return [e.sound, e.tile, e.radius, e.inner_radius],
		),
		[[3, Vector2i(-1, -1), -1, 0], [2, Vector2i(2, 9), 2, 1], [1, Vector2i(-1, -1), 31, 31]],
	)
	var headers := PackedByteArray()
	headers.resize(4 + 4 * DsSoundBank.RECORD_SIZE)
	headers.encode_u32(4 + 3 * DsSoundBank.RECORD_SIZE, (4 << 5) | 1)
	DsLevelImporter.fill_sound_radii(list, headers)
	assert_eq(
		[list[0].radius, list[0].inner_radius, list[1].radius],
		[4, 1, 2],
		"only entries without settings take the header's",
	)


## docs/formats/oe-map-bsp.md "Starts hidden": bit 0x1000 of the 16-bit kind.
func test_ds_things_that_start_hidden() -> void:
	var bytes := _build()
	var level: LevelData = MapBspReader.read(bytes).value
	assert_true(level.things[0].starts_hidden, "plain: byte after the kind is 0x10")
	assert_false(level.things[1].starts_hidden, "extended kind 0x8A20")
	bytes[bytes.size() - EXTENDED_FROM_END + 4] |= 0x10
	level = MapBspReader.read(bytes).value
	assert_true(level.things[1].starts_hidden, "extended kind 0x9A20")


func test_block_walls_belong_to_the_tile_on_their_left() -> void:
	assert_eq(MapBspReader.block_tile_of(Vector2(27, 16), Vector2(27, 17)), Vector2i(27, 16), "west edge, going south")
	assert_eq(MapBspReader.block_tile_of(Vector2(28, 16), Vector2(27, 16)), Vector2i(27, 16), "north edge, going west")
	assert_eq(MapBspReader.block_tile_of(Vector2(27, 17), Vector2(28, 17)), Vector2i(27, 16), "south edge, going east")
	assert_eq(MapBspReader.block_tile_of(Vector2(28, 17), Vector2(28, 16)), Vector2i(27, 16), "east edge, going north")


func test_centre_on_diagonal_wall_is_solid() -> void:
	var level := LevelData.new()
	level.add_wall(Vector2(17, 14), Vector2(18, 15)) # through (17, 14)'s centre
	level.add_wall(Vector2(5, 5.5), Vector2(6, 5.5)) # straight, through (5, 5)'s centre
	level.add_wall(Vector2(9, 9), Vector2(9.5, 9.25)) # diagonal, misses every centre
	MapBspReader.mark_diagonal_solids(level)
	assert_true(level.is_solid(Vector2i(17, 14)))
	assert_false(level.is_solid(Vector2i(5, 5)), "straight walls never make a tile solid")
	assert_false(level.is_solid(Vector2i(9, 9)))


func test_wand_chat_groups() -> void:
	var bytes := "3,Aa,Bb".to_ascii_buffer() + PackedByteArray([0]) + "100,Cc,Dd,Ee".to_ascii_buffer()
	var groups := DsLevelImporter.wand_chat_groups(bytes)
	assert_eq(groups.size(), 2)
	assert_eq(groups[1], PackedStringArray(["100", "Cc", "Dd", "Ee"]), "the chance, then the remarks")
