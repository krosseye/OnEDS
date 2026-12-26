extends GutTest
## NitroFs against a tiny hand-built image laid out per docs/formats/nitrofs.md.
## Layout: root holds "a.txt" (file 0) and dir "Sub" (0xF001) holding "B.bin" (file 1).

const DsBuilders := preload("res://test/fixtures/ds_builders.gd")


func test_lists_paths_with_directories() -> void:
	var result := NitroFs.open(DsBuilders.nitrofs_image())
	assert_true(result.ok, result.error)
	var fs: NitroFs = result.value
	assert_eq(fs.paths(), PackedStringArray(["Sub/B.bin", "a.txt"]))


func test_reads_files_case_insensitively() -> void:
	var fs: NitroFs = NitroFs.open(DsBuilders.nitrofs_image()).value
	assert_eq(fs.read("a.txt").get_string_from_ascii(), "hello")
	assert_eq(fs.read("sub/b.BIN"), PackedByteArray([1, 2, 3]))
	assert_true(fs.has_file("SUB/B.BIN"))


func test_missing_file_reads_empty() -> void:
	var fs: NitroFs = NitroFs.open(DsBuilders.nitrofs_image()).value
	assert_false(fs.has_file("nope"))
	assert_eq(fs.read("nope").size(), 0)


func test_rejects_tables_outside_image() -> void:
	var image := DsBuilders.nitrofs_image()
	image.encode_u32(0x48, image.size() + 100)
	assert_false(NitroFs.open(image).ok)


func test_rejects_tiny_image() -> void:
	assert_false(NitroFs.open(PackedByteArray([1, 2, 3])).ok)
