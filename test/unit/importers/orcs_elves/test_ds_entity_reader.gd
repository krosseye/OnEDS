extends GutTest
## DsEntityReader against hand-built data laid out per docs/formats/ds-entities.md.


func _record(sprite: int, name_index: int, type: int, subtype: int = 0) -> PackedByteArray:
	var r := PackedByteArray()
	r.resize(16)
	r.encode_u16(0, sprite)
	r.encode_u16(6, name_index)
	r.encode_u16(8, name_index)
	r[12] = type
	r[13] = subtype
	return r


func _file(records: Array[PackedByteArray]) -> PackedByteArray:
	var b := PackedByteArray([0, 0])
	b.encode_u16(0, records.size())
	for r in records:
		b.append_array(r)
	return b


func test_reads_definitions_keyed_by_sprite() -> void:
	var names := PackedStringArray(["", "Grub", "Stool", "Thing-a-ma-jig"])
	var bytes := _file([_record(20, 1, 2), _record(134, 2, 7), _record(0, 3, 6), _record(300, 3, 99)])
	var result := DsEntityReader.read(bytes, names)
	assert_true(result.ok, result.error)
	var defs: Dictionary = result.value
	assert_eq(defs.size(), 3, "sprite 0 entries are skipped")
	assert_eq(defs[20].category, ThingCategory.Kind.MONSTER)
	assert_eq(defs[20].name, "Grub")
	assert_eq(defs[134].category, ThingCategory.Kind.FURNITURE)
	assert_eq(defs[300].category, ThingCategory.Kind.OTHER, "unknown types map to OTHER")


func test_rejects_size_mismatch() -> void:
	var bytes := _file([_record(1, 0, 2)])
	bytes.append(0)
	assert_false(DsEntityReader.read(bytes, PackedStringArray()).ok)


func test_string_files_keep_the_leading_empty_string_and_decode_ds_text() -> void:
	# Latin-1 letters, Windows-1252 Œ and —, a rune byte kept for GameText.
	var bytes := PackedByteArray([0]) + "Wand".to_ascii_buffer() + PackedByteArray(
		[0, 0x45, 0x70, 0xE9, 0x65, 0x20, 0x8C, 0x97, 0x81, 0xA1, 0]
	)
	assert_eq(DsLevelImporter.strings_from(bytes).slice(0, 3), PackedStringArray(["", "Wand", "Epée Œ—\u0081¡"]))


func test_apply_sets_category_and_name_without_hyphenation() -> void:
	var definition := DsEntityReader.Definition.new()
	definition.sprite = 50
	definition.category = ThingCategory.Kind.ITEM
	definition.name = "Po-tion"
	var defs: Dictionary[int, DsEntityReader.Definition] = { 50: definition }
	var things: Array[LevelThing] = [
		LevelThing.make(Vector2(1.5, 1.5), 50, 0),
		LevelThing.make(Vector2(2.5, 1.5), 51, 0),
	]
	DsEntityReader.apply(things, defs)
	assert_eq(things[0].category, ThingCategory.Kind.ITEM)
	assert_eq(things[0].name, "Potion")
	assert_eq(things[1].category, ThingCategory.Kind.UNDEFINED)
