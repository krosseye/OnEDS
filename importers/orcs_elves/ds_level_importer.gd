class_name DsLevelImporter
extends RefCounted
## Loads a DS level (logic + title, in the given language) from an opened ROM filesystem.
## See docs/formats/nds-rom-layout.md for paths.

## The mimics' family and the chest sprite whose image they share.
const MIMIC_FAMILY := 2
## Text bytes in 0x80–0x9F that are Windows-1252 letters, not the game's symbols (docs/formats/oe-text.md).
const WINDOWS_1252 := { 0x8C: "Œ", 0x97: "—", 0x9C: "œ" }
const MIMIC_LOOK_SPRITE := 143
const LEVELS: PackedStringArray = [
	"m01",
	"m02",
	"m03",
	"m04",
	"m05",
	"m06",
	"m07",
	"m08",
	"hub",
	"bug",
	"forge",
	"lava",
]


## The weapons' held images are consecutive tiles (docs/formats/ds-textures.md,
## "Held weapons").
const HELD_WEAPON_FIRST_TILE := 209
const HELD_WEAPONS := 11
## Frame 1 is an alternate held pose for these tiles.
const HELD_WEAPON_ACTION_TILES: PackedInt32Array = [209, 210]
## The starting wand's cast: orb and landing starburst.
const CAST_ORB := Vector2i(225, 0)
const CAST_BURST := Vector2i(243, 0)
## The spells' casts are these tiles' next frames; the attack class of spell 0.
const FIRST_SPELL_CLASS := 28
## The particles' atlas.
const PARTICLE_ATLAS_TILE := 220
## The lightning a script shows before the player's eyes.
const LIGHTNING_TILE := 237
## Sprites a monster's damaging blow shows in front of the player.
const HIT_TILES: Array[int] = [231, 242, 247, 248, 249, 250, 251]
## Effects drawn as things (stored upside down, like a thing's sprite): the Slam's.
const EFFECT_TILES: Array[int] = [223]
## The wand's screen origin (128, 101) relative to the pose canvas.
const WAND_POSE_ORIGIN := Vector2(9, 37)
const HELD_POSE_SIZE := Vector2i(128, 128)

## The wand's dialogue image (docs/formats/ds-textures.md, "Dialogue image").
const WAND_DIALOGUE_STYLE := 1
const DIALOGUE_ATLAS_TILE := 603
## The title's logo, drawn over the menu level.
const TITLE_LOGO_TILE := 610
const WAND_IMAGE_RECT := Rect2i(0, 0, 12, 24)


## Map line textures are shader tiles minus 257.
const DOOR_SPRITE_OFFSET := 257
## The plain wood door and the lock-marked skins on the same model.
const PLAIN_DOOR := 16
const LOCKED_DOOR := 18
const MARKED_DOORS: PackedInt32Array = [18, 20, 21, 22]
## The water's texture.
const WATER_TILE := 459
## Floor mist uses a separate sprite opacity.
const MIST_TILE := 206
const MIST_OPACITY := 16.0 / 31.0
## Sprite -> the looping sound a thing with it gives off.
const THING_SOUNDS: Dictionary[int, int] = { 9: 29, 136: 87, 164: 44 }
## Lever sprites pair off/on; 204/205 for a lever drawn with either, else 173/174.
const LEVER_PAIRS: Array[PackedInt32Array] = [[204, 205], [173, 174]]


## Without `with_looks` the level has its rules but no images or geometry, which are
## nearly all of the cost: add_looks before showing it.
static func load_level(fs: NitroFs, map_id: String, language: String = "English", with_looks := true) -> DecodeResult:
	var bsp_path := "maps/map_%s.bsp" % map_id
	if not fs.has_file(bsp_path):
		return DecodeResult.failure("level %s: %s not found in ROM" % [map_id, bsp_path])
	var result := MapBspReader.read(fs.read(bsp_path), map_id)
	if not result.ok:
		return result
	var level: LevelData = result.value
	for thing in level.things:
		# The original compares the sprite's low byte only (sprite 420 sounds as 164).
		if THING_SOUNDS.has(thing.sprite):
			var sound := AmbientSound.make(THING_SOUNDS[thing.sprite], Vector2i(thing.position.floor()), -1)
			sound.position = thing.position
			level.thing_sounds.append(sound)
	var headers := fs.read("sounds/headers.bin") if fs.has_file("sounds/headers.bin") else PackedByteArray()
	fill_sound_radii(level.ambient_sounds, headers)
	fill_sound_radii(level.thing_sounds, headers)
	var light_path := "maps/map_%s.light" % map_id
	if fs.has_file(light_path):
		level.tile_light = light_grid(fs.read(light_path))
	var view := DsView.read(fs.arm9(), fs.header().decode_u32(0x28))
	if view.ok:
		var fov_and_aspect: Vector2 = view.value
		level.view_fov_y = fov_and_aspect.x
		level.view_aspect = fov_and_aspect.y
	var definitions := load_definitions(fs, language)
	# Things a monster can drop, made ready to place.
	var item_rules := load_item_rules(fs)
	if item_rules.ok and not definitions.is_empty():
		var rules: ItemRuleData = item_rules.value
		for sprite in rules.drop_sprites():
			level.drop_templates[sprite] = LevelThing.make(Vector2.ZERO, sprite, 0)
	if not definitions.is_empty():
		DsEntityReader.apply(level.things, definitions)
		_name_lines(level, definitions)
		mark_mood_things(level)
		# Mimics draw the Treasure Chest's image and pass for one until woken.
		var chest: DsEntityReader.Definition = definitions.get(MIMIC_LOOK_SPRITE)
		for thing in level.things:
			var definition: DsEntityReader.Definition = definitions.get(thing.sprite)
			if (
				chest != null and definition != null and definition.category == ThingCategory.Kind.MONSTER
				and definition.subtype == MIMIC_FAMILY
			):
				thing.disguise_name = chest.name.replace("-", "")
		# Thing flag 0x40 makes an undefined thing collide: grates block, rubble does not.
		# A door's own thing (m03's frames) leaves blocking to the door line.
		var door_tiles := { }
		for door in level.doors:
			door_tiles[door.tile()] = true
		for thing in level.things:
			thing.solid = (
				thing.category == ThingCategory.Kind.UNDEFINED and thing.flags & SOLID_FLAG != 0
				and not door_tiles.has(thing.occupied_tile())
			)
		var templates: Array[LevelThing] = []
		templates.assign(level.drop_templates.values())
		DsEntityReader.apply(templates, definitions)
		level.item_names = load_item_names(fs, language)
		level.item_long_names = load_item_names(fs, language, DsEntityReader.LONG_NAME)
		level.item_descriptions = load_item_names(fs, language, DsEntityReader.DESCRIPTION)
		var stats := load_monster_stats(fs)
		if stats.ok:
			var table: Dictionary[int, CombatStats] = stats.value
			DsEntityReader.apply_stats(level.things, definitions, table)
		var sizes := DsMonsterSizes.read(fs.arm9(), fs.header().decode_u32(0x28))
		if sizes.ok:
			var monster_sizes: DsMonsterSizes.Sizes = sizes.value
			for thing in level.things:
				var definition: DsEntityReader.Definition = definitions.get(thing.sprite)
				if definition != null and definition.category == ThingCategory.Kind.MONSTER:
					thing.texels_per_tile = monster_sizes.texels_per_tile(definition.subtype, definition.index)
					thing.setup_size = monster_sizes.written_size(definition.subtype, definition.index)
	if with_looks:
		add_looks(fs, level)
	var text := _map_text(fs, map_id, language)
	if text.ok:
		level.title = MapBspReader.title_from_strings(text.data)
		level.strings = strings_from(text.data)
	var chats := Lz10.decompress(fs.read("strings/%s/WandChats.bin.lz" % language))
	if chats.ok:
		level.wand_chats = wand_chat_groups(chats.data)
	var menu := Lz10.decompress(fs.read("strings/%s/MenuStrings.bin.lz" % language))
	if menu.ok:
		level.menu_strings = strings_from(menu.data)
	var code := Lz10.decompress(fs.read("strings/%s/CodeStrings.bin.lz" % language))
	if code.ok:
		level.code_strings = strings_from(code.data)
	return DecodeResult.success_value(level)


## Gives a level its images and geometry; does nothing when it has them.
static func add_looks(fs: NitroFs, level: LevelData) -> void:
	if level.has_looks:
		return
	level.has_looks = true
	var bank_result := open_texture_bank(fs)
	if bank_result.ok:
		var bank: DsTextureBank = bank_result.value
		var geometry := Lz10.decompress(fs.read("maps/map_%s.lz" % level.id))
		if geometry.ok:
			var block_faces := PackedVector4Array()
			for block in level.blocks:
				for w in block.walls:
					block_faces.append(level.walls[w])
			var surfaces := DsGeometryReader.read(geometry.data, bank, block_faces)
			if surfaces.ok:
				var found: Array = surfaces.value
				level.surfaces.assign(found)
		for weapon in HELD_WEAPONS:
			var tile := HELD_WEAPON_FIRST_TILE + weapon
			if bank.has_tile(tile):
				level.held_weapon_images[weapon] = _held_weapon_image(bank, tile, 0)
				if tile in HELD_WEAPON_ACTION_TILES:
					var action := _held_weapon_image(bank, tile, 1)
					if action != null:
						level.held_weapon_action_images[weapon] = action
		level.cast_orb_image = _effect_image(bank, CAST_ORB)
		level.cast_burst_image = _effect_image(bank, CAST_BURST)
		for spell in DsAttackRecords.SPELLS:
			var frame := Vector2i(0, spell + 1)
			level.spell_orb_images[FIRST_SPELL_CLASS + spell] = _effect_image(bank, CAST_ORB + frame)
			level.spell_burst_images[FIRST_SPELL_CLASS + spell] = _effect_image(bank, CAST_BURST + frame)
		for tile in HIT_TILES:
			var hit := _effect_image(bank, Vector2i(tile, 0))
			if hit != null:
				level.hit_images[tile] = hit
		for tile in EFFECT_TILES:
			if bank.has_tile(tile):
				level.hit_images[tile] = upright_sprite(bank.image_for_tile(tile, 0, true))
		if bank.has_tile(LIGHTNING_TILE):
			level.lightning_image = bank.image_for_tile(LIGHTNING_TILE, 0, true).get_region(
				Rect2i(Vector2i.ZERO, bank.stored_size(LIGHTNING_TILE))
			)
		var emitters := DsEmitterReader.read(fs.read("emitters.bin"))
		if emitters.ok and bank.has_tile(PARTICLE_ATLAS_TILE):
			level.particle_atlas = bank.image_for_tile(PARTICLE_ATLAS_TILE, 0, true)
			level.particle_cells = emitters.value.cells
			level.particle_emitters = emitters.value.emitters
		var dialogue_atlas := bank.image_for_tile(DIALOGUE_ATLAS_TILE, 0, true)
		if dialogue_atlas != null and Rect2i(Vector2i.ZERO, dialogue_atlas.get_size()).encloses(WAND_IMAGE_RECT):
			var wand := dialogue_atlas.get_region(WAND_IMAGE_RECT)
			wand.flip_y()
			level.dialogue_images[WAND_DIALOGUE_STYLE] = wand
		for thing: LevelThing in level.things + level.drop_templates.values():
			_dress(thing, bank)
			if thing.category == ThingCategory.Kind.LEVER:
				_dress_lever(thing, bank)
		if bank.has_tile(WATER_TILE):
			level.water_image = bank.image_for_tile(WATER_TILE)
		for block in level.blocks:
			for k in block.walls.size():
				var texture := level.wall_textures[block.walls[k]]
				# Texture 0 is a face too (tile 257); faces are opaque, colour 0 included.
				if bank.has_tile(texture + DOOR_SPRITE_OFFSET):
					block.face_images[k] = bank.image_for_tile(texture + DOOR_SPRITE_OFFSET)
		_dress_doors(level, bank)


## Gets the destination name for a saved slot without loading its geometry.
static func load_title(fs: NitroFs, map_id: String, language: String = "English") -> String:
	var text := _map_text(fs, map_id, language)
	return MapBspReader.title_from_strings(text.data) if text.ok else ""


## The title's logo, upright; null if the bank has none.
static func load_title_logo(fs: NitroFs) -> Image:
	var bank := open_texture_bank(fs)
	if not bank.ok:
		return null
	var tiles: DsTextureBank = bank.value
	if not tiles.has_tile(TITLE_LOGO_TILE):
		return null
	return upright_sprite(tiles.image_for_tile(TITLE_LOGO_TILE))


static func _map_text(fs: NitroFs, map_id: String, language: String) -> DecodeResult:
	return Lz10.decompress(fs.read("strings/%s/map_%s.bin.lz" % [language, map_id]))


static func _name_lines(level: LevelData, definitions: Dictionary[int, DsEntityReader.Definition]) -> void:
	for door in level.doors:
		# The plain and lock-marked wood skins share a name as the lock changes.
		var texture := PLAIN_DOOR if door.texture == LOCKED_DOOR else door.texture
		var definition: DsEntityReader.Definition = definitions.get(texture + DOOR_SPRITE_OFFSET)
		if definition != null:
			door.name = definition.name.replace("-", "")
	for index in level.wall_textures.size():
		var texture := level.wall_textures[index]
		if texture <= 0:
			continue
		var definition: DsEntityReader.Definition = definitions.get(texture + DOOR_SPRITE_OFFSET)
		if definition != null and not definition.name.is_empty():
			level.wall_names[index] = definition.name.replace("-", "")


## Entries without settings take their sound's defaults: bits 0–4 (full volume)
## and 5–9 (hearing) of its header's first word (docs/formats/ds-sounds.md).
static func fill_sound_radii(list: Array[AmbientSound], headers: PackedByteArray) -> void:
	for entry in list:
		var at := 4 + entry.sound * DsSoundBank.RECORD_SIZE
		if entry.radius < 0:
			var word := headers.decode_u32(at) if at + 4 <= headers.size() else 0
			entry.radius = (word >> 5) & 0x1F
			entry.inner_radius = word & 0x1F


static func _dress_lever(thing: LevelThing, bank: DsTextureBank) -> void:
	var pair := lever_pair(thing.sprite)
	if bank.has_tile(pair[0]) and bank.has_tile(pair[1]):
		thing.switch_images.assign(
			[
				upright_sprite(bank.image_for_tile(pair[0], 0, true)),
				upright_sprite(bank.image_for_tile(pair[1], 0, true)),
			]
		)
		if thing.model != null:
			# The handle is the part that differs.
			thing.switch_parts = [bank.model_frame_surfaces(pair[0]), bank.model_frame_surfaces(pair[1])]


## The off and on sprites for a lever drawn with `sprite`.
static func lever_pair(sprite: int) -> PackedInt32Array:
	return LEVER_PAIRS[0] if sprite in LEVER_PAIRS[0] else LEVER_PAIRS[1]


static func _dress_doors(level: LevelData, bank: DsTextureBank) -> void:
	var models: Dictionary[int, LevelSurface] = { }
	var skins := PackedInt32Array([PLAIN_DOOR, LOCKED_DOOR])
	for door in level.doors:
		if door.texture > 0 and not skins.has(door.texture):
			skins.append(door.texture)
	for skin in skins:
		var tile := skin + DOOR_SPRITE_OFFSET
		if bank.has_tile(tile):
			var model := bank.model_surface(tile)
			if model != null and model.image != null and not model.positions.is_empty():
				models[skin] = model

	var plain: LevelSurface = models.get(PLAIN_DOOR)
	var locked: LevelSurface = models.get(LOCKED_DOOR)
	for door in level.doors:
		var model: LevelSurface = models.get(door.texture)
		if door.texture in MARKED_DOORS:
			door.model = plain
			if model != null:
				door.locked_image = model.image
		else:
			door.model = model
			if door.texture == PLAIN_DOOR and locked != null:
				door.locked_image = locked.image


## WandChats: NUL-separated groups, each "<number>,<remark>,<remark>,…";
## returns each group as split: its chance in percent, then its remarks.
## docs/formats/oe-text.md.
static func wand_chat_groups(bytes: PackedByteArray) -> Array[PackedStringArray]:
	var groups: Array[PackedStringArray] = []
	for text in strings_from(PackedByteArray([0]) + bytes):
		var parts := text.split(",")
		if parts.size() > 1:
			groups.append(parts)
	return groups


## A per-map string file as a list indexed by string number: the strings
## between NUL bytes, starting with the empty string before the first NUL
## (docs/formats/oe-text.md). Bytes are kept as code points 0–255 (Latin-1, with
## the game's own symbols left for GameText), but for three Windows-1252 letters.
static func strings_from(bytes: PackedByteArray) -> PackedStringArray:
	var result := PackedStringArray()
	var start := 0
	for i in bytes.size() + 1:
		if i == bytes.size() or bytes[i] == 0:
			var chars := PackedStringArray()
			for j in range(start, i):
				chars.append(WINDOWS_1252.get(bytes[j], String.chr(bytes[j])))
			result.append("".join(chars))
			start = i + 1
	return result


## The level's light colours (docs/formats/ds-light.md): 3 bytes (R, G, B) per tile, tile-index order.
static func light_grid(bytes: PackedByteArray) -> PackedColorArray:
	var colors := PackedColorArray()
	if bytes.size() != LevelData.SIZE * LevelData.SIZE * 3:
		return colors
	for i in LevelData.SIZE * LevelData.SIZE:
		colors.append(Color8(bytes[i * 3], bytes[i * 3 + 1], bytes[i * 3 + 2]))
	return colors


## Ordinary monster stats from the ARM9 start-up code.
static func load_monster_stats(fs: NitroFs) -> DecodeResult:
	var header := fs.header()
	if header.size() < 0x2C:
		return DecodeResult.failure("monster stats: header too small")
	var arm9 := fs.arm9()
	var load_address := header.decode_u32(0x28)
	var stats := DsMonsterStats.read(arm9, load_address)
	if not stats.ok:
		return stats
	var family_attacks := DsAttackRecords.read_family_attacks(arm9, load_address)
	if family_attacks.ok:
		var table: Dictionary[int, CombatStats] = stats.value
		var attacks: Dictionary[int, PackedInt32Array] = family_attacks.value
		DsAttackRecords.attach(table, attacks)
	return stats


## Weapons, wand levels and monster attacks.
static func load_attack_records(fs: NitroFs) -> DecodeResult:
	var header := fs.header()
	if header.size() < 0x2C:
		return DecodeResult.failure("attack records: header too small")
	return DsAttackRecords.read(fs.arm9(), header.decode_u32(0x28))


## Entity definitions with names in `language`; empty when unavailable.
static func load_definitions(fs: NitroFs, language: String = "English") -> Dictionary[int, DsEntityReader.Definition]:
	var empty: Dictionary[int, DsEntityReader.Definition] = { }
	var entities := Lz10.decompress(fs.read("entities.bin.lz"))
	if not entities.ok:
		return empty
	var names := PackedStringArray()
	var text := Lz10.decompress(fs.read("strings/%s/EntityStrings.bin.lz" % language))
	if text.ok:
		names = strings_from(text.data)
	var result := DsEntityReader.read(entities.data, names)
	return result.value if result.ok else empty


## Item names by Inventory.key; empty when unavailable.
static func load_item_names(
	fs: NitroFs,
	language: String = "English",
	field := DsEntityReader.NAME,
) -> Dictionary[int, String]:
	var entities := Lz10.decompress(fs.read("entities.bin.lz"))
	var text := Lz10.decompress(fs.read("strings/%s/EntityStrings.bin.lz" % language))
	if not entities.ok or not text.ok:
		var empty: Dictionary[int, String] = { }
		return empty
	return DsEntityReader.item_names(entities.data, strings_from(text.data), field)


## The sound bank (docs/formats/ds-sounds.md).
static func open_sound_bank(fs: NitroFs) -> DecodeResult:
	for path: String in ["sounds/headers.bin", "sounds/data.bin"]:
		if not fs.has_file(path):
			return DecodeResult.failure("sounds: %s not found in ROM" % path)
	return DsSoundBank.open(fs.read("sounds/headers.bin"), fs.read("sounds/data.bin"))


static func load_sound_cues(fs: NitroFs) -> DecodeResult:
	return DsSoundCues.read(fs.arm9(), fs.header().decode_u32(0x28))


## Texture bank from shaders.bin.lz, textures/palettes.bin.lz and textures/texels.bin.
static func open_texture_bank(fs: NitroFs) -> DecodeResult:
	var shaders := Lz10.decompress(fs.read("shaders.bin.lz"))
	if not shaders.ok:
		return shaders
	var palettes := Lz10.decompress(fs.read("textures/palettes.bin.lz"))
	if not palettes.ok:
		return palettes
	var models := Lz10.decompress(fs.read("textures/models.bin.lz"))
	return DsTextureBank.open(
		shaders.data,
		palettes.data,
		fs.read("textures/texels.bin"),
		models.data if models.ok else PackedByteArray(),
	)


static func _effect_image(bank: DsTextureBank, at: Vector2i) -> Image:
	if not bank.has_tile(at.x, at.y):
		return null
	var image := bank.image_for_tile(at.x, at.y, true)
	return upright_sprite(image) if bank.is_cutout(at.x, at.y) else image


static func _held_weapon_image(bank: DsTextureBank, tile: int, frame: int) -> Image:
	var image := bank.image_for_tile(tile, frame, true)
	if bank.is_cutout(tile, frame):
		image = upright_sprite(image)
	if image == null or tile != HELD_WEAPON_FIRST_TILE:
		return image
	var parts := bank.parts(tile, frame)
	if parts.size() != 2:
		return image

	var pose := Image.create_empty(HELD_POSE_SIZE.x, HELD_POSE_SIZE.y, false, Image.FORMAT_RGBA8)
	var outline := parts[1]
	# Index zero carries the outline's colour. Its texels supply their own alpha.
	var glow := upright_sprite(bank.image_for_tile(outline.tile, outline.frame))
	if glow != null:
		glow = glow.get_region(_stored_sprite_rect(glow, bank.stored_size(outline.tile, outline.frame)))
		var scaled := Vector2i((Vector2(glow.get_size()) * outline.transform.basis.x.length()).round())
		glow.resize(scaled.x, scaled.y, Image.INTERPOLATE_NEAREST)
		var at := _wand_pose_offset(outline)
		pose.blit_rect(glow, Rect2i(Vector2i.ZERO, scaled), Vector2i(roundi(at.x), ceili(at.y) - 1))
	# The opaque part covers the outline, as it does in the DS render.
	var source := _stored_sprite_rect(image, bank.stored_size(tile, frame))
	pose.blend_rect(image, source, Vector2i(_wand_pose_offset(parts[0]).round()))
	return pose


static func _wand_pose_offset(part: DsTextureBank.BodyPart) -> Vector2:
	var origin := part.transform.origin
	return WAND_POSE_ORIGIN + Vector2(origin.x, origin.y) * 64.0


static func _stored_sprite_rect(image: Image, stored: Vector2i) -> Rect2i:
	return Rect2i(0, image.get_height() - stored.y, stored.x, stored.y)


const SOLID_FLAG := 0x40
const HEAD_FRAME_OP := 86


## Gives a thing its look from the texture bank: a 3D model or billboard
## frames and animations.
static func _dress(thing: LevelThing, bank: DsTextureBank) -> void:
	if not bank.has_tile(thing.sprite):
		return
	# A body that names a model means a 3D model; otherwise a billboard,
	# stored upside down.
	thing.model = bank.model_surface(thing.sprite)
	if thing.model != null:
		thing.model_frames = bank.model_frame_surfaces(thing.sprite)
		# A model centred on its origin (the boulders) rests on the floor (observed for the m01 boulder).
		var lowest := 0.0
		for p in thing.model.positions:
			lowest = minf(lowest, p.z)
		thing.lift = -lowest
	# The frame the kind starts on, when the tile has it.
	var start := thing.start_frame if bank.has_tile(thing.sprite, thing.start_frame) else 0
	# Each part's lift and scale from the body's ops.
	var parts := bank.parts(thing.sprite, start)
	if thing.model != null:
		var animations := bank.animations(thing.sprite)
		if thing.category == ThingCategory.Kind.PORTAL and animations.is_empty():
			# A lit portal is its body frame 1: the ring and a blue flame.
			animations = bank.animations(thing.sprite, 1)
			parts = bank.parts(thing.sprite, 1)
		# Animated sprite parts beside the model (the campfire's flame).
		for animation in animations:
			if animation.is_sprite and thing.overlay.is_empty():
				thing.overlay = _frames(bank, animation)
				thing.overlay_ms = animation.frame_ms
				_place_overlay(thing, parts, animation.part)
		return
	# Wall sprites use the source texture's transparency.
	var force_transparent_zero := thing.sprite < MapBspReader.WALL_SPRITE_BASE
	thing.image = upright_sprite(bank.image_for_tile(thing.sprite, start, force_transparent_zero))
	if thing.sprite == MIST_TILE:
		thing.sprite_opacity = MIST_OPACITY
	if thing.facing >= 0: # drawn against its wall; the seals (no facing) keep their billboard
		thing.texture_patches = bank.texture_patches(thing.sprite)
	# Cutout textures (record byte 0 bit 7) draw their quads at 2/3: 96 texels
	# per tile. Monsters already have it in their size.
	if bank.is_cutout(thing.sprite) and thing.category != ThingCategory.Kind.MONSTER:
		thing.texels_per_tile = DsMonsterSizes.TEXELS_AT_UNIT
	# Other frames scripts can switch to.
	thing.frames.resize(16)
	thing.frames[0] = thing.image
	if start:
		thing.frames[0] = upright_sprite(bank.image_for_tile(thing.sprite, 0, force_transparent_zero))
	for frame in range(1, 16):
		if bank.has_tile(thing.sprite, frame):
			thing.frames[frame] = upright_sprite(bank.image_for_tile(thing.sprite, frame, force_transparent_zero))
	var figure := _figure(bank, thing.sprite, 0)
	if not figure.is_empty():
		# Several still sprite parts make one figure (Gaya); every body
		# frame is kept for head-frame commands.
		var images: Array = figure[0]
		thing.part_images.assign(images)
		thing.part_offsets = figure[1]
		thing.part_frames.resize(16)
		for frame in 16:
			thing.part_frames[frame] = _figure(bank, thing.sprite, frame)
	if not parts.is_empty():
		thing.lift = parts[0].transform.origin.z
		thing.texels_per_tile /= parts[0].transform.basis.x.length()
		thing.height_scale = parts[0].transform.basis.z.length() / parts[0].transform.basis.x.length()
	# The first part animating cycles the sprite; a later one is drawn
	# on top of it (the torch's flame).
	for animation in bank.animations(thing.sprite, start):
		var images := _frames(bank, animation)
		if animation.part == 0:
			thing.cycle = images
			thing.cycle_ms = animation.frame_ms
		elif thing.overlay.is_empty():
			thing.overlay = images
			thing.overlay_ms = animation.frame_ms
			_place_overlay(thing, parts, animation.part)


## A body frame of several still sprite parts as [images, offsets], else [].
static func _figure(bank: DsTextureBank, tile: int, frame: int) -> Array:
	var parts := bank.parts(tile, frame)
	if (
		parts.size() < 2 or not bank.animations(tile, frame).is_empty()
		or not parts.all(
			func(part: DsTextureBank.BodyPart) -> bool:
				return part.model < 0 and bank.has_tile(part.tile, part.frame),
		)
	):
		return []
	# shortcut: a part's own scale is not applied; no such body is known.
	var images: Array[Image] = []
	var offsets := PackedVector3Array()
	for part in parts:
		# The quad shows the stored area only, which upright is the image's bottom-left.
		var image := upright_sprite(bank.image_for_tile(part.tile, part.frame, true))
		var stored := bank.stored_size(part.tile, part.frame)
		images.append(image.get_region(_stored_sprite_rect(image, stored)))
		offsets.append(part.transform.origin)
	return [images, offsets]


## The furniture that a level's head-frame commands (op 86: x, y in the low
## bytes) point at shows its mood while faced.
static func mark_mood_things(level: LevelData) -> void:
	for script in level.scripts:
		for command in script.commands:
			if command.op != HEAD_FRAME_OP:
				continue
			var tile := Vector2i(command.arg & 0xFF, (command.arg >> 8) & 0xFF)
			for thing in level.things:
				if thing.category == ThingCategory.Kind.FURNITURE and Vector2i(thing.position.floor()) == tile:
					thing.shows_mood = true


static func _place_overlay(thing: LevelThing, parts: Array[DsTextureBank.BodyPart], index: int) -> void:
	if index < parts.size():
		thing.overlay_lift = parts[index].transform.origin.z
		thing.overlay_offset = Vector2(parts[index].transform.origin.x, parts[index].transform.origin.y)
		thing.overlay_texels_per_tile = 64.0 / parts[index].transform.basis.x.length()


## The pickup and drop rules' numbers from the ROM.
static func load_item_rules(fs: NitroFs) -> DecodeResult:
	return DsItemRules.read(fs.arm9(), fs.header().decode_u32(0x28))


## An animated part's frames, upright.
static func _frames(bank: DsTextureBank, animation: DsTextureBank.SpriteAnimation) -> Array[Image]:
	var images: Array[Image] = []
	for frame in range(animation.first, animation.end):
		if bank.has_tile(animation.tile, frame):
			images.append(upright_sprite(bank.image_for_tile(animation.tile, frame, true)))
	return images


## Billboard sprite images (cutout textures) are stored upside down relative
## to how they appear (docs/formats/ds-textures.md). Returns an upright copy.
static func upright_sprite(image: Image) -> Image:
	if image == null:
		return null
	var copy := image.duplicate() as Image
	copy.flip_y()
	return copy
