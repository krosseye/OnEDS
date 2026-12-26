extends GutTest
## ReleaseCheck against a tiny hand-built image (docs/formats/release-identity.md).

const DsBuilders := preload("res://test/fixtures/ds_builders.gd")


func _image(game_code: String = "YOEP", data_a: String = "hello") -> PackedByteArray:
	var image: PackedByteArray = DsBuilders.nitrofs_image()
	var title := "TEST GAME".to_ascii_buffer()
	for i in title.size():
		image[i] = title[i]
	var code := game_code.to_ascii_buffer()
	for i in 4:
		image[0x0C + i] = code[i]
	image[0x1E] = 2
	# A 4-byte "ARM9" at 0x100 and an empty ARM7.
	image.encode_u32(0x20, 0x100)
	image.encode_u32(0x2C, 4)
	for i in 4:
		image[0x100 + i] = 0xA0 + i
	if data_a != "hello":
		var at := image.find("hello".to_ascii_buffer()[0], 0x200)
		var replacement := data_a.to_ascii_buffer()
		for i in replacement.size():
			image[at + i] = replacement[i]
	return image


func _fs(image: PackedByteArray) -> NitroFs:
	return NitroFs.open(image).value


func test_release_id_matches_the_written_rule() -> void:
	var fs := _fs(_image())
	var entries := ReleaseCheck.manifest(fs)
	assert_eq(entries.keys().size(), 4, ":arm9, :arm7 and two files")
	assert_eq(entries[":arm9"], ReleaseCheck.sha256(PackedByteArray([0xA0, 0xA1, 0xA2, 0xA3])))
	assert_eq(entries["a.txt"], ReleaseCheck.sha256("hello".to_ascii_buffer()))
	var expected := ""
	for path: String in [":arm7", ":arm9", "Sub/B.bin", "a.txt"]:
		expected += "%s  %s\n" % [entries[path], path]
	assert_eq(ReleaseCheck.release_id(entries), ReleaseCheck.sha256(expected.to_utf8_buffer()))


func test_facts_from_the_header() -> void:
	var facts := ReleaseCheck.facts(_fs(_image()))
	assert_eq(facts["title"], "TEST GAME")
	assert_eq(facts["game_code"], "YOEP")
	assert_eq(facts["region"], "Europe")
	assert_eq(facts["revision"], 2)


func test_known_partial_and_unknown() -> void:
	var fs := _fs(_image())
	var entries := ReleaseCheck.manifest(fs)
	var known := [
		{ "platform": "nds", "game_code": "YOEP", "release_id": ReleaseCheck.release_id(entries), "entries": entries }
	]
	assert_eq(ReleaseCheck.identify(fs, known).status, ReleaseCheck.Status.KNOWN)

	var changed := _fs(_image("YOEP", "jello"))
	var partial := ReleaseCheck.identify(changed, known)
	assert_eq(partial.status, ReleaseCheck.Status.PARTIAL)
	assert_eq(partial.differing, PackedStringArray(["a.txt"]))

	assert_eq(
		ReleaseCheck.identify(_fs(_image("ABCE", "jello")), known).status,
		ReleaseCheck.Status.UNKNOWN,
		"another game with other contents",
	)
	assert_eq(
		ReleaseCheck.identify(_fs(_image("ABCE")), known).status,
		ReleaseCheck.Status.KNOWN,
		"the header is not part of the payload: same contents = same release",
	)


func test_known_releases_file_loads() -> void:
	var known := ReleaseCheck.load_known()
	assert_gt(known.size(), 0)
	for release: Dictionary in known:
		assert_true(release.has("release_id"))
		assert_false(JSON.stringify(release).to_lower().contains("http"), "no URLs")
