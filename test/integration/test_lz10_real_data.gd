extends GutTest
## Optional check against the player's own extracted DS files.
## Set OE_NDS_FS to a folder of the DS filesystem in which each *.lz has
## its decompressed reference file beside it (made by an independent decoder).
## Each must decompress to exactly that file. Skipped when OE_NDS_FS is unset.

const ENV_VAR := "OE_NDS_FS"


func _collect_lz_files(dir_path: String, found: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_collect_lz_files(dir_path.path_join(sub), found)
	for file in dir.get_files():
		if file.ends_with(".lz"):
			found.append(dir_path.path_join(file))


func test_all_lz_files_match_reference_decoder() -> void:
	var root := OS.get_environment(ENV_VAR)
	if root.is_empty():
		pending("Set %s to run this test against your own extracted files" % ENV_VAR)
		return

	var files := PackedStringArray()
	_collect_lz_files(root, files)
	assert_gt(files.size(), 0, "no .lz files under %s" % root)

	for path in files:
		var reference_path := path.trim_suffix(".lz")
		if not FileAccess.file_exists(reference_path):
			fail_test("missing reference output for %s" % path)
			continue
		var result := Lz10.decompress(FileAccess.get_file_as_bytes(path))
		assert_true(result.ok, "%s: %s" % [path.get_file(), result.error])
		assert_eq(result.data, FileAccess.get_file_as_bytes(reference_path), path.get_file())
