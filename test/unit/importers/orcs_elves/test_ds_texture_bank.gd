extends GutTest
## DsTextureBank and DsGeometryReader against synthetic data.

const Builders := preload("res://test/fixtures/ds_builders.gd")


func _bank(tile: int = 451) -> DsTextureBank:
	var fixture := Builders.texture_set(tile)
	var result := DsTextureBank.open(fixture[0], fixture[1], fixture[2])
	assert_true(result.ok, result.error)
	return result.value


func test_image_uses_palette_and_transparency() -> void:
	var bank := _bank()
	assert_true(bank.has_tile(451))
	assert_true(bank.is_cutout(451))
	assert_eq(bank.allocated_size(451), Vector2i(8, 8))
	var image := bank.image_for_tile(451)
	assert_eq(image.get_size(), Vector2i(8, 8))
	assert_eq(image.get_pixel(0, 0).a, 0.0, "index 0 is transparent")
	assert_eq(image.get_pixel(1, 0).r8, 16, "index 1 -> 5-bit red 2 -> 8-bit 16")
	assert_eq(image.get_pixel(0, 1).r8, 33, "index 2 -> red 4 -> 33")
	assert_eq(image.get_pixel(5, 5).a, 0.0, "outside the stored area")


func test_alpha_formats_keep_colour_0() -> void:
	# A5I3 (format 6) with the colour-0 flag: its own alpha decides, even for
	# colour 0, and asking for colour 0 transparent changes nothing.
	var fixture := Builders.texture_set(11)
	var shaders: PackedByteArray = fixture[0]
	shaders[16] = 0x86
	var texels := Builders.lz10_literals(PackedByteArray([0xF8, 0x80, 0x00, 0x09]))
	shaders.encode_u32(16 + 5, texels.size())
	var bank: DsTextureBank = DsTextureBank.open(shaders, fixture[1], texels).value
	var image := bank.image_for_tile(11, 0, true)
	assert_eq(image.get_pixel(0, 0).a, 1.0, "colour 0 at alpha 31")
	assert_almost_eq(image.get_pixel(1, 0).a, 16.0 / 31.0, 0.01, "colour 0 at alpha 16")
	assert_eq(image.get_pixel(0, 1).a, 0.0, "alpha 0")
	assert_eq(image.get_pixel(1, 1).r8, 16, "colour 1")


func test_unknown_tile() -> void:
	var bank := _bank()
	assert_false(bank.has_tile(12))
	assert_null(bank.image_for_tile(12))


## A geometry chunk holding one built display list (from Builders.quad_list) for `tile`.
func _chunk(built: Array, tile: int) -> PackedByteArray:
	var list: PackedByteArray = built[0]
	var chunk := PackedByteArray()
	for v: int in [24, list.size(), 1, built[1], built[1] + 4, tile]:
		chunk.append_array(Builders.u32(v))
	return chunk + list


func test_geometry_reader_builds_one_surface_per_tile() -> void:
	var chunk := _chunk(Builders.quad_list(Vector3(3, 4, 0)), 451)
	var result := DsGeometryReader.read(chunk + chunk, _bank(451))
	assert_true(result.ok, result.error)
	var surfaces: Array = result.value
	assert_eq(surfaces.size(), 1)
	var surface: LevelSurface = surfaces[0]
	assert_eq(surface.tile, 451)
	assert_eq(surface.positions.size(), 12, "two chunks, one quad each")
	assert_eq(surface.uvs[2], Vector2(1, 1), "8 texels over an 8-texel allocation")
	assert_not_null(surface.image)


func test_geometry_reader_draws_quads_on_block_faces_front_only() -> void:
	# A wall quad on the line y = 0, x 0..1, facing south (+y) by its winding.
	var chunk := _chunk(
		Builders.quad_list(Vector3.ZERO, 0.0, [Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0), Vector3(0, 0, 1)]),
		451,
	)
	var bank := _bank(451)
	var on_block: LevelSurface = DsGeometryReader.read(chunk, bank, PackedVector4Array([Vector4(0, 0, 1, 0)])).value[0]
	assert_eq(on_block.positions.size(), 6)
	assert_true(on_block.front_only, "on a block face")
	var elsewhere: LevelSurface = DsGeometryReader.read(chunk, bank, PackedVector4Array([Vector4(0, 1, 1, 1)])).value[0]
	assert_false(elsewhere.front_only, "off the block face")


func test_geometry_reader_rejects_bad_header() -> void:
	assert_false(DsGeometryReader.read(Builders.u32(99) + Builders.u32(0) + Builders.u32(1), _bank()).ok)


## A bank whose only entry (frame 0 of `tile`) has `body`.
func _bank_with_body(tile: int, body: PackedByteArray) -> DsTextureBank:
	var fixture := Builders.texture_set(tile)
	var shaders: PackedByteArray = fixture[0]
	shaders[shaders.size() - 1] = body.size()
	var result := DsTextureBank.open(shaders + body, fixture[1], fixture[2])
	assert_true(result.ok, result.error)
	return result.value


func test_animations_torch_layout() -> void:
	# Stand (static frame 0), then the flame cycling frames 1-4.
	var body := PackedByteArray([0x17]) + Builders.u16(136) + PackedByteArray([0, 0, 0, 0, 0x01, 0x1C, 0xFF])
	body += PackedByteArray([0x17]) + Builders.u16(136) + PackedByteArray(
		[1, 1, 5, 15, 0x01, 0x0E, 0, 0x9F, 0x9F, 0, 0x1C, 0xFF]
	)
	var animations := _bank_with_body(136, body).animations(136)
	assert_eq(animations.size(), 1, "the static part is not an animation")
	var flame: DsTextureBank.SpriteAnimation = animations[0]
	assert_eq([flame.part, flame.tile, flame.first, flame.end, flame.frame_ms], [1, 136, 1, 5, 120])
	assert_true(flame.is_sprite, "its part ends with 0x1C 0xFF")


func test_parts_wall_torch_layout() -> void:
	# m02's wall torch: a bracket lifted 22, then a flame moved out 5,
	# up 16 more and scaled 11/64; op 0x1B starts afresh.
	var body := PackedByteArray([0x17]) + Builders.u16(1) + PackedByteArray(
		[0, 0, 0, 0, 0x18, 0x0E, 0, 0x96, 0x96, 0, 0x0C, 0, 0x7F, 0x7F, 0, 0x1C, 0x39]
	)
	body += PackedByteArray([0x17]) + Builders.u16(234) + PackedByteArray(
		[1, 0, 4, 15, 0x01, 0x0C, 0, 0x85, 0x85, 0, 0x0E, 0, 0x90, 0x90, 0, 0x0B, 0, 0x0B, 0x0B, 0, 0x1C, 0xFF]
	)
	body += PackedByteArray([0x1B, 0x0E, 0, 0x90, 0x90, 0, 0x1C, 0xFE])
	var parts := _bank_with_body(1, body).parts(1)
	assert_eq(parts.size(), 3)
	assert_almost_eq(parts[0].transform.origin * 64, Vector3(-1, 0, 22), Vector3.ONE * 0.001)
	assert_almost_eq(parts[1].transform.origin * 64, Vector3(4, 0, 38), Vector3.ONE * 0.001, "carried from the bracket")
	assert_almost_eq(parts[1].transform.basis.x.length(), 11.0 / 64.0, 0.0001)
	assert_almost_eq(parts[2].transform.origin * 64, Vector3(0, 0, 16), Vector3.ONE * 0.001, "op 0x1B resets")
	assert_almost_eq(parts[2].transform.basis.x.length(), 1.0, 0.0001)
	var animations := _bank_with_body(1, body).animations(1)
	assert_eq(
		[animations[0].part, animations[0].tile, animations[0].end],
		[1, 234, 4],
		"the 0x18 is op 0x17's last byte, not an op",
	)


func test_parts_turn_in_128ths_and_carry() -> void:
	# Campfire layout: spit turned 0x90 about z, then the meat lifted.
	var body := PackedByteArray([0x17]) + Builders.u16(116) + PackedByteArray(
		[0, 0, 0, 0, 0x18, 0x12, 0, 0x90, 0x90, 0, 0x1C, 0xFE, 0x0E, 0, 0x9C, 0x9C, 0, 0x1C, 0xFE]
	)
	var parts := _bank_with_body(116, body).parts(116)
	assert_almost_eq(
		parts[0].transform.basis.x,
		Vector3(cos(TAU / 8), DsTextureBank.TURN_SIGN * sin(TAU / 8), 0),
		Vector3.ONE * 0.001,
		"1/8 turn",
	)
	assert_almost_eq(parts[1].transform.origin, Vector3(0, 0, 28.0 / 64.0), Vector3.ONE * 0.001)
	assert_eq(parts[1].tile, 116, "keeps the tile named earlier")


func test_texture_ops_move_the_texture_not_the_part() -> void:
	# Tile 9's layout: scale 2, about texel (16, 16) a turn every 4 s, then
	# 0x19; the first part has no 0x18, the second starts 0x1B 0x18 0x1A.
	var spin := PackedByteArray(
		[0x14, 0, 0x80, 0x80, 0, 0x15, 0, 0x90, 0x90, 0, 0x12, 0x01, 0x80, 0x00, 0x7D, 0x15, 0, 0x70, 0x70, 0, 0x19]
	)
	var body := PackedByteArray([0x17]) + Builders.u16(9) + PackedByteArray([0, 1, 1, 0, 0x18]) + spin
	body += PackedByteArray([0x0E, 0, 0x84, 0x84, 0, 0x1C, 0xFE, 0x1B, 0x18, 0x1A]) + spin + PackedByteArray(
		[0x1C, 0xFE]
	)
	var bank := _bank_with_body(9, body)
	var parts := bank.parts(9)
	assert_eq(parts.size(), 2)
	assert_almost_eq(
		parts[0].transform.origin * 64,
		Vector3(0, 0, 4),
		Vector3.ONE * 0.001,
		"only the lift moves the part",
	)
	assert_almost_eq(parts[0].transform.basis.x, Vector3.RIGHT, Vector3.ONE * 0.001, "the turn is not the part's")
	assert_false(parts[0].motion.is_animated())
	# A quarter of the cycle in: a quarter turn about the pivot, then doubled.
	var at := parts[0].texture_motion.transform_at(1000.0)
	var turned := Vector3(1, 0, 0).rotated(Vector3.BACK, DsTextureBank.TURN_SIGN * -TAU / 4)
	assert_almost_eq(at * Vector3(16, 16, 0), Vector3(32, 32, 0), Vector3.ONE * 0.001, "the pivot stays")
	assert_almost_eq(at * Vector3(17, 16, 0), Vector3(32, 32, 0) + turned * 2, Vector3.ONE * 0.001)
	assert_eq(parts[1].texture_motion.steps, parts[0].texture_motion.steps, "0x1A starts the second part's afresh")
	var patches := bank.texture_patches(9)
	assert_eq(patches.size(), 2, "one quad per spinning sprite part, frame 0 for the missing frame 1")
	assert_eq(patches[0].positions.size(), 6)
	assert_eq(patches[0].uvs[2], Vector2(2, 2), "texels of the stored area")
	assert_true(patches[0].texture_motion.is_animated())


func test_animations_single_part_and_none() -> void:
	var body := PackedByteArray([0x16, 2, 0, 0x1F, 0x1F, 0, 0x17]) + Builders.u16(234) + PackedByteArray(
		[1, 0, 4, 15, 0x01, 0x1C, 0xFF]
	)
	var animations := _bank_with_body(130, body).animations(130)
	assert_eq(animations.size(), 1)
	assert_eq([animations[0].part, animations[0].tile, animations[0].first, animations[0].end], [0, 234, 0, 4])
	assert_eq(_bank().animations(451).size(), 0, "no body")


## A bank from Builders.model_set: `tile`'s texture and `model_tile`'s model body after `before`.
func _model_bank(tile: int, model_tile: int, before := PackedByteArray()) -> DsTextureBank:
	var fixture := Builders.model_set(tile, model_tile, before)
	var result := DsTextureBank.open(fixture[0], fixture[1], fixture[2], fixture[3])
	assert_true(result.ok, result.error)
	return result.value


func test_model_reference_and_skin() -> void:
	var bank := _model_bank(451, 134)
	assert_eq(bank.model_for_tile(134), 0)
	assert_eq(bank.skin_for_tile(134), 451)
	assert_eq(bank.model_for_tile(451), -1, "no body: billboard")
	var surface := bank.model_surface(134)
	assert_not_null(surface)
	assert_eq(surface.positions.size(), 6)
	assert_eq(surface.positions[2], Vector3(1, 1, 0))
	assert_not_null(surface.image)
	assert_null(bank.model_surface(451))


func test_skin_is_the_tile_named_in_the_model_part() -> void:
	# Campfire layout: an animated flame sprite part naming another
	# tile, then the model part naming its own skin.
	var flame := PackedByteArray([0x17]) + Builders.u16(134) + PackedByteArray([1, 0, 4, 15, 0x01, 0x1C, 0xFF])
	var bank := _model_bank(451, 134, flame)
	assert_eq(bank.model_for_tile(134), 0)
	assert_eq(bank.skin_for_tile(134), 451, "not the flame part's tile")


func test_parts_with_another_tile_get_their_own_surface_and_alpha() -> void:
	# A lever's handle or a potion's glass: the first model part names the skin;
	# a later one names another tile after op 0x16 alpha 0x10.
	var first := PackedByteArray([0x17]) + Builders.u16(134) + PackedByteArray(
		[0, 0, 0, 0, 0x18, 0x1C, 0, 0x16, 0x12, 0, 0x10, 0x10, 0]
	)
	var bank := _model_bank(451, 134, first)
	assert_eq(bank.skin_for_tile(134), 134)
	assert_eq(
		[bank.model_surface(134).positions.size(), bank.model_surface(134).opacity],
		[6, 1.0],
		"only the skin's part",
	)
	var others := bank.model_frame_surfaces(134)
	assert_eq(others.size(), 1)
	assert_eq([others[0].tile, others[0].positions.size()], [451, 6])
	assert_almost_eq(others[0].opacity, 16.0 / 31.0, 0.0001)
	# Op 0x16's flag byte 0x12: bits 0-1 = 2, front faces only.
	assert_eq([bank.model_surface(134).front_only, others[0].front_only], [false, true])


func test_an_animated_part_gets_its_own_surface_and_motion() -> void:
	# Op 0x11: turn about y, ramp (mode 1) from 128 to 0, period 125 (4 s).
	var spin := PackedByteArray([0x11, 0x01, 0x80, 0x00, 0x7D])
	var bank := _model_bank(134, 134, spin)
	assert_true(bank.model_surface(134).positions.is_empty(), "not in the still mesh")
	var moving := bank.model_frame_surfaces(134)
	assert_eq(moving.size(), 1)
	assert_eq(moving[0].positions.size(), 6, "the model, untransformed")
	assert_true(moving[0].motion.is_animated())


## Op 0x16 starts a part's colour (unlit white; bit 4 lit) and 0x00–0x03 set it.
func test_colour_ops_give_a_part_its_own_tinted_surface() -> void:
	# Unlit (flags 0x03), alpha 31; op 0x03 all three channels sine 128–255, period 40.
	var pulse := PackedByteArray([0x16, 0x03, 0, 0x1F, 0x1F, 0, 0x03, 0x02, 0x80, 0xFF, 0x28])
	var bank := _model_bank(134, 134, pulse)
	assert_true(bank.model_surface(134).positions.is_empty(), "not in the still mesh")
	var tinted := bank.model_frame_surfaces(134)
	assert_eq(tinted.size(), 1)
	assert_false(tinted[0].tint.lit)
	assert_true(tinted[0].tint.is_animated())
	assert_almost_eq(tinted[0].tint.colour_at(320.0).r, 1.0, 0.001, "40 × 32 ms cycle, peak a quarter in")
	# Lit (bit 4) with alpha 16 that pulses: still a separate, lit surface.
	var glass := PackedByteArray([0x16, 0x12, 0x02, 0x10, 0x1F, 0x3E])
	tinted = _model_bank(134, 134, glass).model_frame_surfaces(134)
	assert_true(tinted[0].tint.lit and tinted[0].tint.alpha_animates())
