extends GutTest
## Loads every DS level from the player's own ROM. Set OE_ROM to the .nds path.
## Checks importer output and representative script behavior. Skipped when OE_ROM is unset.

const ENV_VAR := "OE_ROM"
const TravelPanel := preload("res://presentation/panels/travel_panel.gd")

var _fs: NitroFs
var _rom_error := ""
var _levels: Dictionary[String, DecodeResult] = { }


# No return type: once Godot has inferred the parent's as bool, "-> Variant" fails to parse.
func should_skip_script():
	if OS.get_environment(ENV_VAR).is_empty():
		return "Set %s to your DS ROM to run" % ENV_VAR
	return false


func before_all() -> void:
	var path := OS.get_environment(ENV_VAR)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_rom_error = "Could not open %s: %s" % [ENV_VAR, error_string(FileAccess.get_open_error())]
		return
	var opened := NitroFs.open(file.get_buffer(file.get_length()))
	if not opened.ok:
		_rom_error = "Could not parse %s: %s" % [ENV_VAR, opened.error]
		return
	_fs = opened.value


## A set but unreadable ROM fails every test rather than skipping them.
func before_each() -> void:
	if _fs == null:
		fail_test(_rom_error)


## Keep one imported fixture per map for read-only checks.
func _level(id: String) -> LevelData:
	var result: DecodeResult = _levels.get(id)
	if result == null:
		result = DsLevelImporter.load_level(_fs, id)
		_levels[id] = result
	if not result.ok:
		fail_test("%s: %s" % [id, result.error])
		return null
	return result.value


## Gameplay can change the level's things and camera paths.
func _fresh_world(level: LevelData, seed_value: int = 0) -> GridWorld:
	return GridWorld.new(level.duplicate(true) as LevelData, OeScriptHandler.new(), seed_value)


func test_portal_art_loads_from_the_rom_by_destination() -> void:
	var result := DsUiImages.open(_fs)
	assert_true(result.ok, result.error)
	if not result.ok:
		return
	var images: DsUiImages = result.value
	assert_eq(images.portal_map().get_size(), Vector2i(256, 192))
	var paper := images.image(33, 32)
	var art_rect := Rect2i(28, 26, 200, 140)
	var paper_art := paper.get_region(art_rect).get_data()
	for number in 12:
		var art := images.entry_illustration(number)
		assert_not_null(art, "destination %d has art" % number)
		if art != null:
			assert_eq(art.get_size(), Vector2i(200, 140))
		var preview := images.entry_preview(number)
		assert_not_null(preview, "destination %d has a parchment preview" % number)
		if preview != null:
			assert_eq(preview.get_size(), Vector2i(256, 192))
			assert_eq(preview.get_pixel(128, 12), paper.get_pixel(128, 12))
			var printed := preview.get_region(art_rect).get_data()
			assert_ne(printed, paper_art, "the preview has ink")
			if art != null:
				assert_ne(printed, art.get_data(), "the ink blends with the parchment")
	assert_null(images.entry_illustration(12), "title has no portal illustration")
	assert_null(images.entry_preview(12))


func test_gallery_images_and_captions_load_from_the_rom() -> void:
	var images: DsUiImages = DsUiImages.open(_fs).value
	assert_eq(images.gallery_count(), 15)
	var captions := []
	for number in 15:
		var art := images.gallery_image(number)
		assert_not_null(art, "image %d" % number)
		if art != null:
			assert_eq(art.get_height(), 115)
		captions.append(images.gallery_caption(number))
	assert_eq(images.gallery_image(0).get_width(), 163)
	assert_eq(captions, [264, 265, 266, 267, 268, 269, 270, 271, 272, 273, 274, 275, 276, 11, 277])
	assert_null(images.gallery_image(15))


func test_portal_scroll_plays_rom_layers_only_on_the_save_prompt() -> void:
	var result := DsUiImages.open(_fs)
	assert_true(result.ok, result.error)
	if not result.ok:
		return
	var images: DsUiImages = result.value
	var layers := images.portal_map_animation(-1, 11, 0)
	var left := Vector2i(29, 63)
	var right := Vector2i(204, 70)
	var marker := Vector2i(119, 60)
	assert_eq(layers.keys(), [left, right, marker])
	if layers.size() != 3:
		return
	assert_eq(images.portal_map_animation(-1, -1, 0).keys(), [left, right])
	var scroll := images.portal_map()
	for origin: Vector2i in [left, right]:
		var frames: SpriteFrames = layers[origin]
		assert_eq(frames.get_frame_count(&"default"), 4)
		assert_eq(frames.get_frame_texture(&"default", 1).get_size(), Vector2(30, 30))
		assert_eq(frames.get_frame_texture(&"default", 0), frames.get_frame_texture(&"default", 3))
		assert_eq(frames.get_frame_duration(&"default", 3), 2.0)
		var idle := frames.get_frame_texture(&"default", 0).get_image()
		var expected := scroll.get_region(Rect2i(origin, idle.get_size())).get_data()
		var actual := idle.get_data()
		var difference := 0
		for i in actual.size():
			difference += absi(actual[i] - expected[i])
		assert_lt(
			float(difference) / (idle.get_width() * idle.get_height()),
			2.0,
			"the idle character patch matches the original parchment at %s" % origin,
		)
	assert_eq(layers[left].get_frame_duration(&"default", 0), 0.25)
	assert_eq(layers[right].get_frame_duration(&"default", 0), 0.75)
	assert_eq(layers[marker].get_frame_texture(&"default", 0).get_size(), Vector2(14, 9))
	assert_almost_eq(layers[marker].get_frame_duration(&"default", 0), 0.2, 0.00001)

	var panel := TravelPanel.new()
	add_child_autofree(panel)
	var map := ImageTexture.create_from_image(scroll)
	var level := _level("m02")
	if level == null:
		return
	panel.offer_portal("Destination", map, map, level.menu_strings, [""], layers)
	assert_false(panel._detail.text.is_empty())
	assert_false(panel._detail.text.contains("\n"), "the panel wraps the travel prompt")
	assert_true(panel._map_sprites.visible)
	for sprite: AnimatedSprite2D in panel._map_sprites.get_children():
		assert_true(sprite.is_playing())
	panel._show_slots(true)
	assert_false(panel._map_sprites.visible)
	panel.cancel()
	assert_true(panel._map_sprites.visible)
	panel.show_entry()
	assert_false(panel._map_sprites.visible)
	for sprite: AnimatedSprite2D in panel._map_sprites.get_children():
		assert_false(sprite.is_playing())


func test_every_portal_destination_uses_its_rom_glyph() -> void:
	var images: DsUiImages = DsUiImages.open(_fs).value
	assert_not_null(images)
	if images == null:
		return
	var positions := [
		Vector2i(99, 81),
		Vector2i(136, 81),
		Vector2i(142, 105),
		Vector2i(197, 139),
		Vector2i(65, 96),
		Vector2i(84, 116),
		Vector2i(58, 135),
		Vector2i(142, 124),
		Vector2i(160, 137),
		Vector2i(109, 146),
		Vector2i(58, 156),
		Vector2i(119, 60),
	]
	var rows: Array[int] = [0, 1, 2, 10, 11, 3, 4, 5, 6, 7, 8, 9]
	var atlas := images.image(316, 295)
	for destination in positions.size():
		var layers := images.portal_map_animation(11, destination, 1)
		var active: SpriteFrames = layers.get(positions[destination])
		assert_not_null(active, "destination %d has a marker" % destination)
		if active == null:
			continue
		var pulse: StringName = &"pulse" if destination in [3, 4] else &"default"
		var expected := atlas.get_region(Rect2i(0, (rows[destination] + 12) * 9, 14, 9))
		assert_eq(active.get_frame_texture(pulse, 0).get_image().get_data(), expected.get_data())
		assert_eq(active.get_frame_count(pulse), 2)


func test_direct_routes_reverse_dot_order_and_delay_the_pulse() -> void:
	var images: DsUiImages = DsUiImages.open(_fs).value
	assert_not_null(images)
	if images == null:
		return
	var forward := images.portal_map_animation(0, 1, 0)
	var reverse := images.portal_map_animation(1, 0, 0)
	var first := Vector2i(114, 82)
	var last := Vector2i(130, 82)
	assert_almost_eq(forward[first].get_frame_duration(&"default", 0), 0.2, 0.00001)
	assert_almost_eq(reverse[last].get_frame_duration(&"default", 0), 0.2, 0.00001)
	assert_almost_eq(forward[last].get_frame_duration(&"default", 0), 0.6, 0.00001)
	assert_almost_eq(reverse[first].get_frame_duration(&"default", 0), 0.6, 0.00001)
	assert_almost_eq(forward[Vector2i(136, 81)].get_frame_duration(&"default", 0), 0.8, 0.00001)
	var via_hub := images.portal_map_animation(11, 1, 1)
	assert_false(via_hub.has(first), "fire portal jumps to the destination")
	assert_eq(via_hub[Vector2i(99, 81)].get_frame_count(&"default"), 1, "known locations stay dark")
	var burrows := images.portal_map_animation(11, 4, 0)
	assert_eq(burrows[Vector2i(66, 98)].get_frame_count(&"default"), 1, "the branch starts at its own marker")
	assert_almost_eq(burrows[Vector2i(65, 96)].get_frame_duration(&"default", 0), 1.2, 0.00001)


func test_dialogue_portrait_uses_the_wand_crop_from_the_rom() -> void:
	var level := _level("m01")
	if level == null:
		return
	assert_eq(level.dialogue_images.keys(), [1])
	var portrait: Image = level.dialogue_images.get(1)
	assert_not_null(portrait)
	if portrait != null:
		assert_eq(portrait.get_size(), Vector2i(12, 24))
		assert_true(portrait.detect_alpha() != Image.ALPHA_NONE)
		assert_gt(portrait.get_used_rect().size.y, 20)


func test_wand_and_sword_action_images_load_without_resource_storage() -> void:
	var level := _level("m01")
	if level == null:
		return
	assert_eq(level.held_weapon_action_images.keys(), [OeCombatRules.WAND, OeCombatRules.SWORD])
	for weapon: int in [OeCombatRules.WAND, OeCombatRules.SWORD]:
		var idle: Image = level.held_weapon_images.get(weapon)
		var action: Image = level.held_weapon_action_images.get(weapon)
		assert_not_null(idle)
		assert_not_null(action)
		if idle != null and action != null:
			if weapon == OeCombatRules.WAND:
				for pose: Image in [idle, action]:
					assert_eq(pose.get_size(), Vector2i(128, 128))
					assert_eq(pose.detect_alpha(), Image.ALPHA_BLEND, "the wand outline has partial alpha")
			else:
				assert_eq(action.get_size(), Vector2i(64, 64))
				assert_true(action.detect_alpha() != Image.ALPHA_NONE)
			assert_ne(action.get_data(), idle.get_data())

	for property in level.get_property_list():
		if property.name in ["held_weapon_images", "held_weapon_action_images"]:
			assert_eq(property.usage & PROPERTY_USAGE_STORAGE, 0)
	var world := GridWorld.new(level)
	var revisit := world.copy_level_state()
	assert_eq(revisit.level.held_weapon_images, level.held_weapon_images)
	assert_eq(revisit.level.held_weapon_action_images, level.held_weapon_action_images)


func test_looks_added_after_a_visits_progress_match_a_full_load() -> void:
	var full := _level("m02")
	var loaded := DsLevelImporter.load_level(_fs, "m02", "English", false)
	assert_true(loaded.ok, loaded.error)
	if full == null or not loaded.ok:
		return
	var played := _fresh_world(full)
	var dropped: int = full.drop_templates.keys()[0]
	played.spawn_thing(full.drop_templates[dropped], Vector2i(3, 3), 1, Vector2i(3, 3))
	var late: LevelData = loaded.value
	assert_true(late.surfaces.is_empty(), "no geometry yet")
	assert_true(GridWorld.new(late, OeScriptHandler.new()).load_level_progress(played.save_level_progress()))
	for i in 2: # the second time changes nothing
		DsLevelImporter.add_looks(_fs, late)
	assert_eq(late.surfaces.size(), full.surfaces.size())
	assert_eq(late.hit_images.keys(), full.hit_images.keys())
	assert_eq(late.things.size(), full.things.size() + 1)
	for i in late.things.size():
		var thing := late.things[i]
		var want := full.things[i] if i < full.things.size() else full.drop_templates[dropped]
		assert_eq(thing.sprite, want.sprite)
		assert_eq(thing.texels_per_tile, want.texels_per_tile, "thing %d size" % i)
		assert_eq(thing.model == null, want.model == null, "thing %d model" % i)
		assert_eq(thing.image == null, want.image == null, "thing %d image" % i)
		if thing.image != null and want.image != null:
			assert_eq(thing.image.get_data() == want.image.get_data(), true, "thing %d pixels" % i)


func test_every_level_loads_with_sane_contents() -> void:
	for id in DsLevelImporter.LEVELS:
		var level := _level(id)
		if level == null:
			continue
		assert_false(level.title.is_empty(), "%s has a title" % id)
		assert_true(LevelData.in_bounds(level.start_tile), "%s start in bounds" % id)
		assert_gt(level.walls.size(), 0, "%s has walls" % id)
		assert_eq(level.tile_light.size(), 1024, "%s light grid" % id)
		assert_ne(
			level.tile_light[level.start_tile.y * 32 + level.start_tile.x],
			Color.BLACK,
			"%s start tile is lit" % id,
		)
		assert_false(level.is_solid(level.start_tile), "%s start tile not solid" % id)
		assert_gt(level.surfaces.size(), 0, "%s has textured geometry" % id)
		for surface in level.surfaces:
			assert_not_null(surface.image, "%s tile %d has an image" % [id, surface.tile])
			assert_eq(surface.positions.size(), surface.uvs.size())
		var sprites := level.things.filter(
			func(t: LevelThing) -> bool:
				return t.image != null,
		)
		var models := level.things.filter(
			func(t: LevelThing) -> bool:
				return t.model != null,
		)
		for m: LevelThing in models:
			# All of a model may move: then its geometry is in its moving parts.
			var still := m.model_frames.filter(
				func(f: LevelSurface) -> bool:
					return not f.positions.is_empty(),
			)
			assert_false(
				m.model.positions.is_empty() and still.is_empty(),
				"%s model for sprite %d has geometry" % [id, m.sprite],
			)
		assert_gt(sprites.size(), 0, "%s has billboard sprites" % id)
		var defined := level.things.filter(
			func(t: LevelThing) -> bool:
				return t.category != ThingCategory.Kind.UNDEFINED,
		)
		assert_gt(defined.size(), 0, "%s: some things have a definition" % id)
		var world := GridWorld.new(level)
		var reach := world.reachable_from(level.start_tile)
		assert_false(
			reach.any(
				func(t: Vector2i) -> bool:
					return t.x == 0 or t.y == 0 or t.x == 31 or t.y == 31,
			),
			"%s: start area does not reach the map edge" % id,
		)
		var free := 0
		for dir in 4:
			if world.can_step(level.start_tile, level.start_tile + GridDir.offset(dir)):
				free += 1
		assert_gt(free, 0, "%s start tile has an open neighbour" % id)
		for door in level.doors:
			var s := door.segment
			var mid := Vector2((s.x + s.z) / 2.0, (s.y + s.w) / 2.0)
			assert_eq(mid - mid.floor(), Vector2(0.5, 0.5), "%s door through a tile centre" % id)


## docs/formats/oe-map-scripts.md against every level.
func test_every_level_has_scripts_that_name_real_doors_and_strings() -> void:
	for id in DsLevelImporter.LEVELS:
		var level := _level(id)
		if level == null:
			continue
		assert_gt(level.scripts.size(), 0, "%s has scripts" % id)
		assert_eq(level.start_script_tile, Vector2i(0, 0), "%s has a set-up script" % id)
		assert_gt(level.strings.size(), 1, "%s has strings" % id)
		var door_ids := { }
		for door in level.doors:
			door_ids[door.id] = true
		for script in level.scripts:
			for command in script.commands:
				if command.op in [
					OeScriptHandler.Op.OPEN_DOOR,
					OeScriptHandler.Op.CLOSE_DOOR,
					OeScriptHandler.Op.LOCK,
					OeScriptHandler.Op.UNLOCK,
					OeScriptHandler.Op.TOGGLE_LOCK,
				]:
					assert_true(door_ids.has(command.arg), "%s: door op names door %d" % [id, command.arg])
		var world := _fresh_world(level)
		var events := world.apply(WorldCommand.Kind.START)
		for event in events:
			if event.kind in [WorldEvent.Kind.MESSAGE, WorldEvent.Kind.DIALOG]:
				assert_lt(event.value, level.strings.size(), "%s: start text in range" % id)
		assert_eq(world.player_tile, level.start_tile, "%s: starting does not move the player" % id)


## Replays are exact on real levels: play the start of every level for ten
## seconds with uneven frames, then replay it.
func test_every_level_start_replays_identically() -> void:
	for id in DsLevelImporter.LEVELS:
		var level := _level(id)
		if level == null:
			continue
		var world := _fresh_world(level, 5)
		var replay := Replay.for_world(world)
		var clock := WorldClock.new(world)
		var live := world.apply(WorldCommand.Kind.START)
		for i in 300:
			live.append_array(clock.feed(0.01 + (i % 7) * 0.009))
			if i % 40 == 0:
				live.append_array(world.apply(WorldCommand.Kind.ACKNOWLEDGE))
		var again := replay.play(_fresh_world(level, replay.seed_value))
		assert_eq(_lines(again), _lines(live), "%s replays identically" % id)


static func _lines(events: Array[WorldEvent]) -> PackedStringArray:
	var lines := PackedStringArray()
	for event in events:
		lines.append(event.describe())
	return lines


func test_sound_bank_decodes() -> void:
	var result := DsLevelImporter.open_sound_bank(_fs)
	assert_true(result.ok, result.error)
	if not result.ok:
		return
	var bank: DsSoundBank = result.value
	assert_eq(bank.count(), 292, "bank count")
	for number: int in [0, OeScriptHandler.SOUND_DOOR_CLOSE, OeScriptHandler.SOUND_DOOR_OPEN, 291]:
		var clip := bank.clip(number)
		assert_not_null(clip, "sound %d" % number)
		if clip == null:
			continue
		assert_true(clip.rate in [8000, 11025, 16000])
		assert_between(clip.duration_seconds(), 0.05, 30.0)


## docs/formats/release-identity.md: the player's image is a known release.
func test_rom_is_a_known_release() -> void:
	var id := ReleaseCheck.identify(_fs, ReleaseCheck.load_known())
	assert_eq(id.status, ReleaseCheck.Status.KNOWN, "differs in: %s" % ", ".join(id.differing))
	assert_has(["ds-eur-r0", "ds-usa-r0"], id.release.get("source"))
	assert_eq(id.facts["game_code"], id.release.get("game_code"))


## The title's logo: upright, the screen's width, see-through round the lettering.
func test_title_logo_loads_upright_from_the_rom() -> void:
	var logo := DsLevelImporter.load_title_logo(_fs)
	assert_not_null(logo)
	if logo == null:
		return
	assert_eq(logo.get_size(), Vector2i(256, 64))
	assert_eq(logo.get_pixel(255, 63).a, 0.0, "a corner is clear")
	# Textures are stored upside down; the logo is the stored one flipped.
	var tiles: DsTextureBank = DsLevelImporter.open_texture_bank(_fs).value
	var stored := tiles.image_for_tile(DsLevelImporter.TITLE_LOGO_TILE)
	assert_ne(logo.get_data(), stored.get_data())
	var flipped := stored.duplicate() as Image
	flipped.flip_y()
	assert_eq(logo.get_data(), flipped.get_data())


## Each decoded block has four walls (docs/formats/oe-map-bsp.md), and only
## those close its tile: once it moves away the player can step there.
func test_blocks_have_four_walls_and_leave_an_open_tile() -> void:
	var total := 0
	for id in DsLevelImporter.LEVELS:
		var level := _level(id)
		if level == null:
			continue
		for block in level.blocks:
			assert_eq(block.walls.size(), 4, "%s block at %s" % [id, block.tile])
			assert_false(level.is_solid(block.tile), "%s block at %s" % [id, block.tile])
			total += 1
	assert_gt(total, 0)


## Every block face is drawn, texture 0 included, and opaque.
func test_block_faces_are_opaque() -> void:
	var level := _level("m01")
	assert_gt(level.blocks.size(), 0)
	for block in level.blocks:
		for image in block.face_images:
			assert_not_null(image, "m01 block at %s" % block.tile)
			if image != null:
				assert_eq(image.detect_alpha(), Image.ALPHA_NONE, "m01 block at %s" % block.tile)


## After the intro, using the hall door wakes two monsters.
func test_m01_hall_door_wakes_monsters() -> void:
	var level := _level("m01")
	if level == null:
		return
	var world := _fresh_world(level, 1)
	world.apply(WorldCommand.Kind.START)
	for i in 200:
		world.apply(WorldCommand.Kind.ACKNOWLEDGE)
		world.advance(100)
	assert_false(world.is_player_locked(), "intro finished")
	world.player_tile = Vector2i(5, 8)
	world.player_facing = GridDir.EAST
	var woke: Array[int] = []
	for event in world.apply(WorldCommand.Kind.USE):
		if event.kind == WorldEvent.Kind.MONSTER_WOKE:
			woke.append(event.value)
	assert_eq(woke, [0x19, 0x28] as Array[int])
	assert_true(world.is_door_open(460))


## Walking west off m01's exit asks for m02 at (28, 6).
func test_m01_west_exit_script_requests_m02() -> void:
	var level := _level("m01")
	if level == null:
		return
	var world := _fresh_world(level, 1)
	world.player_tile = Vector2i(3, 12)
	world.player_facing = GridDir.WEST
	var change: WorldEvent = null
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	for i in 100: # the exit script plays a short cinematic with a wait first
		events.append_array(world.advance(100))
	for event in events:
		if event.kind == WorldEvent.Kind.LEVEL_CHANGE:
			change = event
	assert_not_null(change, "leaving (3,12) westwards changes level")
	if change:
		assert_eq(OeLevels.id_for(change.value), "m02")
		assert_eq(change.to_tile, Vector2i(28, 6))


func test_every_level_link_arrives_inside_a_level() -> void:
	var count := 0
	for id in DsLevelImporter.LEVELS:
		var level := _level(id)
		if level == null:
			continue
		for script in level.scripts:
			for command in script.commands:
				if command.op != OeScriptHandler.Op.CHANGE_MAP:
					continue
				var number := command.arg & 0xFF
				var target := OeLevels.id_for(number)
				if target.is_empty():
					fail_test("%s: change-map references unknown map %d" % [id, number])
					continue
				var other := _level(target)
				if other == null:
					continue
				var tile := (command.arg >> 8) & 0x3FF
				assert_false(
					other.is_solid(Vector2i(tile % 32, tile / 32)),
					"%s -> %s arrives on open floor" % [id, target],
				)
				count += 1
	assert_gt(count, 0, "at least one decoded change-map link")


func test_monster_stats_cover_every_monster() -> void:
	var stats := DsLevelImporter.load_monster_stats(_fs)
	assert_true(stats.ok, stats.error)
	if not stats.ok:
		return
	var table: Dictionary = stats.value
	assert_eq(table.size(), 47, "one record per monster entity")
	for id in DsLevelImporter.LEVELS:
		var level := _level(id)
		if level == null:
			continue
		for thing in level.things:
			if thing.category == ThingCategory.Kind.MONSTER:
				assert_not_null(thing.stats, "%s: %s has stats" % [id, thing.name])
				if thing.stats != null:
					assert_gt(thing.stats.health, 0)


func test_attack_records_are_consistent() -> void:
	var result := DsLevelImporter.load_attack_records(_fs)
	assert_true(result.ok, result.error)
	if not result.ok:
		return
	var records: Dictionary = result.value
	assert_eq(records.size(), 59, "records 1-60 except 24")
	assert_false(records.has(24))
	for n: int in records:
		var record: AttackRecord = records[n]
		assert_between(n, 1, 60)
		assert_true(record.min_damage <= record.max_damage, "record %d damage" % n)
		assert_true(record.min_range <= record.max_range, "record %d range" % n)
	var lightning: AttackRecord = records[OeCombatRules.FIRST_SPELL_RECORD + 2]
	assert_eq([lightning.min_damage, lightning.ammo_per_attack, lightning.attack_class], [80, 35, 30])
	assert_eq(lightning.runes, PackedByteArray([3, 1, 0, 2]), "right, down, up, left, as in the original")
	var decoded := DsLevelImporter.load_monster_stats(_fs)
	assert_true(decoded.ok, decoded.error)
	if not decoded.ok:
		return
	var stats: Dictionary = decoded.value
	for key: int in stats:
		var monster: CombatStats = stats[key]
		for n in monster.attacks:
			assert_true(records.has(n), "family %d attack %d exists" % [monster.family, n])


func test_item_names_cover_given_items() -> void:
	var names := DsLevelImporter.load_item_names(_fs)
	for key: int in [Inventory.key(1, 4), Inventory.key(3, 2), Inventory.key(7, 3)]:
		assert_true(names.has(key) and not names[key].is_empty(), "item %d has a name" % key)
	assert_eq(names.get(Inventory.key(0, 16), ""), "Elven Ale", "a drink (type 11)")
	assert_eq(
		DsLevelImporter.load_item_names(_fs, "English", DsEntityReader.LONG_NAME).get(Inventory.key(0, 2), ""),
		"Potion of Strength",
		"the long name the chest box shows",
	)
	var description: String = DsLevelImporter.load_item_names(_fs, "English", DsEntityReader.DESCRIPTION).get(
		Inventory.key(0, 2),
		"",
	)
	assert_true(description.contains("-"), "a description keeps its hyphen marks")


func test_gayas_shop_opens_from_hub_dialogue_and_buys_rom_stock() -> void:
	var items_result := DsLevelImporter.load_item_rules(_fs)
	var attacks_result := DsLevelImporter.load_attack_records(_fs)
	assert_true(items_result.ok, items_result.error)
	assert_true(attacks_result.ok, attacks_result.error)
	if not items_result.ok or not attacks_result.ok:
		return
	var attacks: Dictionary[int, AttackRecord] = attacks_result.value
	var rules := OeCombatRules.new(attacks)
	rules.items = items_result.value
	assert_eq(rules.items.shop_offers.size(), 31, "shop offers")

	var world := _fresh_world(_level("hub"))
	world.turn_rules = rules
	world.player_tile = Vector2i(11, 16)
	world.player_facing = GridDir.SOUTH
	world.apply(WorldCommand.Kind.USE)
	for page in 20:
		if world.shop_open or not world.is_player_locked():
			break
		world.apply(WorldCommand.Kind.ACKNOWLEDGE)
	assert_true(world.shop_open)
	if not world.shop_open:
		return

	var index := rules.items.shop_offers.find_custom(
		func(candidate: ItemRuleData.ShopOffer) -> bool:
			return candidate.kind == OeCombatRules.POTION_ITEM and candidate.parameter == 0,
	)
	assert_gte(index, 0)
	if index < 0:
		return
	var offer := rules.items.shop_offers[index]
	world.player.gold = offer.price
	world.apply(WorldCommand.Kind.SHOP_BUY, OeShop.detail(index, offer.price))
	world.apply(WorldCommand.Kind.ACKNOWLEDGE) # Gaya's reply
	assert_eq(world.player.gold, 0)
	assert_eq(world.inventory.count(offer.kind, offer.parameter), offer.quantity)

	var kit_index := rules.items.shop_offers.find_custom(
		func(row: ItemRuleData.ShopOffer) -> bool:
			return row.kind == OeCombatRules.POTION_ITEM and row.parameter == OePotions.ARMOUR_KIT,
	)
	var armour_index := rules.items.shop_offers.find_custom(
		func(row: ItemRuleData.ShopOffer) -> bool:
			return row.kind == OeItemRules.ARMOUR and row.parameter == 1,
	)
	assert_gte(kit_index, 0)
	assert_gte(armour_index, 0)
	if kit_index < 0 or armour_index < 0:
		return
	var kit := rules.items.shop_offers[kit_index]
	var upgrade := rules.items.shop_offers[armour_index]
	world.player.gold = upgrade.price * 2 + kit.price
	world.player.armour = 5
	world.apply(WorldCommand.Kind.SHOP_BUY, OeShop.detail(kit_index, kit.price))
	world.apply(WorldCommand.Kind.ACKNOWLEDGE) # Gaya's reply
	assert_eq(world.player.armour, 5, "a kit is carried for later")
	world.apply(WorldCommand.Kind.SHOP_BUY, OeShop.detail(armour_index, upgrade.price))
	world.apply(WorldCommand.Kind.ACKNOWLEDGE) # Gaya's reply
	world.apply(WorldCommand.Kind.SHOP_BUY, OeShop.detail(armour_index, upgrade.price))
	assert_eq(world.player.gold, upgrade.price, "no second charge for the equipped tier")
	assert_eq(world.player.armour, rules.items.armour_tiers[1].capacity)
	assert_eq(world.inventory.count(OeItemRules.ARMOUR, 1), 0)
	assert_eq(world.player.copy().armour_tier, 1, "the tier survives a checkpoint copy")
	world.apply(WorldCommand.Kind.CANCEL)
	assert_false(world.shop_open)
	world.apply(WorldCommand.Kind.NEXT_POTION)
	assert_eq(rules.selected_potion(world), OePotions.ARMOUR_KIT)
	world.apply(WorldCommand.Kind.DRINK_SELECTED)
	assert_eq(world.inventory.count(kit.kind, kit.parameter), kit.quantity, "refused at full durability")
	world.player.armour -= 5
	world.apply(WorldCommand.Kind.DRINK_SELECTED)
	assert_eq(world.inventory.count(kit.kind, kit.parameter), 0)
	assert_eq(world.player.armour, rules.items.armour_tiers[1].capacity, "repair stops at the tier's capacity")


func test_monster_sizes_read_from_the_rom() -> void:
	var result := DsMonsterSizes.read(_fs.arm9(), _fs.header().decode_u32(0x28))
	assert_true(result.ok, result.error)
	if not result.ok:
		return
	var sizes: DsMonsterSizes.Sizes = result.value
	assert_eq(sizes.cases.size(), 6, "size cases")
	assert_eq(sizes.default_size, 64)
	assert_eq(sizes.size_for(1, 0), 44, "Ratling")
	assert_eq(sizes.size_for(0, 0), 64, "Orc Recruit")


func test_view_from_the_rom() -> void:
	var result := DsView.read(_fs.arm9(), _fs.header().decode_u32(0x28))
	assert_true(result.ok, result.error)
	if not result.ok:
		return
	var view: Vector2 = result.value
	assert_almost_eq(view.x, 53.13, 0.02, "tan(half) = 0.5")
	assert_almost_eq(view.y, 4.0 / 3.0, 0.001, "4:3")


func test_item_rules_from_the_rom() -> void:
	var result := DsLevelImporter.load_item_rules(_fs)
	assert_true(result.ok, result.error)
	if not result.ok:
		return
	var rules: ItemRuleData = result.value
	assert_eq(rules.food_heal[1], 20, "Hunk of Meat (observed)")
	assert_eq(rules.potion_heal[0], 40, "Health potion (observed)")
	assert_eq(rules.potion_heal[1], 80, "Lg. Health, as its description")
	assert_eq(rules.quick_large_above, 40)
	assert_eq([rules.regeneration_ring, rules.regeneration_heal], [4, 2], "Regeneration ring")
	assert_eq(rules.invisibility, 5, "Invisibility's effect kind")
	assert_eq([rules.flee_family, rules.flee_notice, rules.flee_tile_y], [18, 139, 1], "Sonya flees")
	assert_eq([rules.boss_death_families, rules.boss_death_tile_y], [0x3F0000, 2], "a boss family's death")
	assert_eq([rules.sconce_subtype, rules.sconce_out_frame], [8, 4], "sconces")
	assert_eq(rules.potion_effects[2], PackedInt32Array([8, 10, 30]), "Strength +10 for 30 turns")
	assert_eq(rules.potion_effects[16], PackedInt32Array([12, 5, 15]), "Elven Ale")
	assert_eq(rules.effect_heal, { 8: 30, 16: 20, 17: 20, 18: 20 }, "Champion's Brew and the ales")
	assert_eq(rules.potion_effects[7], PackedInt32Array([6, 5, 30]), "Troll's Blood")
	assert_eq(rules.potion_effects[8], PackedInt32Array([7, 15, 30, 8, 15, 30, 9, 15, 30]), "Champion's Brew")
	assert_eq(rules.potion_effects[9], PackedInt32Array([2, 4, 30]), "Avoidance")
	assert_eq(rules.potion_effects[11], PackedInt32Array([11, 0, 30]), "Parasitic Brew")
	assert_eq(rules.haste, PackedInt32Array([4, 20]), "Haste: kind 4 for 20 turns")
	assert_eq(rules.remedy, PackedInt32Array([3, 5, 10]), "Remedy: protection 5 turns, refused above 10")
	var poison := [
		rules.poison.attack_class,
		rules.poison.kind,
		rules.poison.amount,
		rules.poison.turns,
		rules.poison.refresh_turns,
		rules.poison.notice,
		rules.poison.resisted,
		rules.poison.damage_notice,
	]
	assert_eq(poison, [21, 1, -6, 5, 5, 108, 107, 183], "poison")
	var drain := [
		rules.drain.attack_class,
		rules.drain.kind,
		rules.drain.amount,
		rules.drain.turns,
		rules.drain.notice,
		rules.drain.resisted,
		rules.drain.grow_below,
		rules.drain.grow,
	]
	assert_eq(drain, [23, 13, -5, 5, 110, 109, 30, 3], "drain")
	assert_not_null(rules.crystal)
	if rules.crystal != null:
		assert_eq(rules.crystal.health, 20, "crystal health gain")
		assert_eq(rules.crystal.charge, 5)
		assert_eq([rules.crystal.charge_capacity, rules.crystal.charge_capacity_step], [10, 13])
		assert_eq(OeLevels.id_for(rules.crystal.refill_map), "hub")
	var level := _level("m01")
	if level == null:
		return
	for sprite in rules.drop_sprites():
		assert_true(level.drop_templates.has(sprite), "template for drop sprite %d" % sprite)
		assert_true(level.drop_templates[sprite].item_key >= 0, "drop sprite %d is an item" % sprite)


func test_audio_cues_select_playable_rom_samples() -> void:
	var result := DsLevelImporter.load_sound_cues(_fs)
	var opened := DsLevelImporter.open_sound_bank(_fs)
	assert_true(result.ok, result.error)
	assert_true(opened.ok, opened.error)
	if not result.ok or not opened.ok:
		return
	var cues: SoundCueData = result.value
	var bank: DsSoundBank = opened.value
	assert_eq(cues.title_music, 146, "observed title cue")
	assert_eq(cues.weapon_attacks[OeCombatRules.SWORD], 231)
	assert_eq(cues.weapon_breaks[OeCombatRules.SWORD], 234)
	assert_eq(cues.block_slide, 186)
	assert_eq([cues.drink, cues.drink_kit, cues.drink_ale], [244, 12, 243], "drink sounds")
	assert_eq(cues.ring_worn, 163, "ring worn")
	assert_eq(
		[cues.menu_select, cues.menu_cursor, cues.map_open, cues.notice_party, cues.notice],
		[37, 36, 196, 53, 52],
		"interface sounds, as heard in the original",
	)
	assert_eq(cues.help_page, 51, "a help page appearing")
	assert_eq(cues.secret_discovery, PackedInt32Array([228, 197]))
	assert_eq([cues.rune_symbol, cues.code_right, cues.code_wrong], [190, 194, 189], "the rune prompt")
	assert_eq([cues.code_right_ms, cues.code_wrong_ms], [3000, 1100])
	assert_eq(cues.sconce_out, 195, "a sconce put out")
	assert_eq([cues.spell_chosen, cues.spell_rune, cues.spell_ready, cues.spell_wrong], [217, 219, 218, 216])
	assert_eq(cues.spell_casts, { 0: 251, 1: 250, 2: 252, 3: 253 } as Dictionary[int, int])
	assert_eq(cues.monster_attacks[1], 263)
	assert_eq(cues.pickups_by_kind[OeItemRules.COINS], 48)
	assert_eq(cues.pickups_by_kind[OeItemRules.FOOD], 161)
	for number: int in [
		cues.title_music,
		cues.player_hurt,
		cues.monster_defeated,
		cues.weapon_breaks[OeCombatRules.SWORD],
		cues.block_slide,
		cues.pickups_by_key[LevelData.item_key(OeCombatRules.POTION_ITEM, 0)],
	]:
		var clip := bank.clip(number)
		assert_not_null(clip, "sound %d decodes" % number)
		if clip != null:
			assert_gt(clip.duration_seconds(), 0.0)


## docs/formats/ds-textures.md: model parts keep the frame they name;
## sprite parts keep their offset from the wall.
func test_shackle_chains_and_torch_flame_from_the_rom() -> void:
	var level := _level("m02")
	var shackle := level.things[106]
	var torch := level.things[120]
	assert_eq([shackle.sprite, torch.sprite], [183, 1])
	assert_true(
		not shackle.model_frames.is_empty()
		and shackle.model_frames.all(
			func(f: LevelSurface) -> bool:
				return f.tile == 183,
		),
		"the chains, frame 1 of the mount's tile (a moving one on its own)",
	)
	assert_false(shackle.model.positions.is_empty(), "the mount itself")
	assert_true(
		torch.model_frames.is_empty() and not torch.model.positions.is_empty(),
		"the bracket's frame is its main surface",
	)
	assert_almost_eq(torch.overlay_offset.x, 4.0 / 64.0, 0.001, "the flame sits out on the bracket")
	assert_true(
		level.ambient_sounds.size() == 4 and level.ambient_sounds[0].tile == Vector2i(-1, -1),
		"m02's sound list",
	)


func test_menu_mist_keeps_texel_alpha_and_sprite_opacity() -> void:
	var mist := _level("menu").things.filter(
		func(thing: LevelThing) -> bool:
			return thing.sprite == 206,
	)
	assert_eq(mist.size(), 23)
	for thing: LevelThing in mist:
		assert_eq(thing.image.detect_alpha(), Image.ALPHA_BLEND)
		assert_almost_eq(thing.sprite_opacity, 16.0 / 31.0, 0.0001)


func test_prison_retreat_weaver_wakes_at_the_visible_leaf_corner() -> void:
	var world := _fresh_world(_level("m02"))
	var combat := OeCombatRules.new()
	world.turn_rules = combat
	world.place_player(Vector2i(28, 19), GridDir.SOUTH)
	world.set_thing_hidden(186, true, world.player_tile)
	world.set_thing_hidden(12, false, world.player_tile)
	assert_false(world.player_sees(Vector2(29.5, 24.5)), "The corner covers its centre")
	assert_true(world.player_sees(Vector2(28.5, 24.5)), "The same leaf opens onto the corridor")
	combat.player_looked(world)
	assert_true(world.is_awake(12))


func test_other_tile_model_parts_and_thing_sounds_from_the_rom() -> void:
	var level := _level("m02")
	var by_sprite: Dictionary[int, LevelThing] = { }
	for thing in level.things:
		by_sprite[thing.sprite] = thing
	var lever: LevelThing = by_sprite[173]
	assert_eq(lever.switch_parts.size(), 2, "off and on handles")
	var handle: LevelSurface = lever.switch_parts[1][0]
	assert_eq(handle.tile, 174)
	assert_true(
		by_sprite[164].model_frames.any(
			func(f: LevelSurface) -> bool:
				return f.tile == 167,
		),
		"the cage's chain",
	)
	var glass: LevelSurface = by_sprite[98].model_frames[0]
	assert_true(glass.tile == 0 and glass.opacity < 1.0, "the potion's glass")
	assert_true(glass.front_only, "the glass draws front faces only")
	var ghost: LevelThing = _level("m01").things.filter(
		func(t: LevelThing) -> bool:
			return t.name == "Dwarven Ghost",
	)[0]
	var sway: LevelSurface = ghost.model_frames[0] # all of him sways
	assert_eq(
		[ghost.sprite, sway.front_only, sway.motion.is_animated()],
		[66, true, true],
		"the ghost: half see-through, front faces only",
	)
	assert_almost_eq(sway.opacity, 16.0 / 31.0, 0.0001)
	var spit: LevelThing = _level("m01").things.filter(
		func(t: LevelThing) -> bool:
			return t.sprite == 116,
	)[0]
	var meat: Array = spit.model_frames.filter(
		func(f: LevelSurface) -> bool:
			return f.motion != null,
	)
	assert_eq(meat.size(), 1, "the meat turns on its spit; the spit stays")
	var sounds := { }
	for entry in level.thing_sounds:
		sounds[entry.sound] = sounds.get(entry.sound, 0) + 1
	assert_eq(level.thing_sounds.size(), 23, "m02's things' channels")
	assert_eq(
		sounds.keys().map(
			func(k: int) -> int:
				return k,
		).filter(
			func(k: int) -> bool:
				return not k in [29, 44, 87],
		),
		[],
	)
	assert_eq(_level("m01").thing_sounds.size(), 25, "m01's")
	var torch: AmbientSound = level.thing_sounds.filter(
		func(e: AmbientSound) -> bool:
			return e.sound == 87,
	)[0]
	assert_eq([torch.inner_radius, torch.radius], [0, 2], "full volume nowhere, heard within 2")
	var bank: DsSoundBank = DsLevelImporter.open_sound_bank(_fs).value
	var cage := bank.clip(44)
	assert_eq([bank.clip(87).volume, bank.clip(29).volume, cage.volume], [0.125, 0.125, 0.0625], "quiet")
	assert_eq(
		[cage.gap_min, cage.gap_max, cage.variants],
		[0.1, 4.0, PackedInt32Array([44, 45, 46, 47])],
		"the cage's gap and variants",
	)
	assert_eq(bank.clip(87).gap_max, 0.0, "the torchiere loops without a gap")
