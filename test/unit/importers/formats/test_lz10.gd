extends GutTest
## Tests for Lz10 against docs/formats/lz10.md. All inputs are constructed by
## hand or by the fixture's literal-only encoder; none come from game files.

const B := preload("res://test/fixtures/ds_builders.gd")


func test_doc_example_pattern_copy_stops_mid_block() -> void:
	var result := Lz10.decompress(
		PackedByteArray([0x10, 0x08, 0x00, 0x00, 0x18, 0x41, 0x42, 0x43, 0x00, 0x02, 0x00, 0x02])
	)
	assert_true(result.ok, result.error)
	assert_eq(result.data, "ABCABCAB".to_ascii_buffer())


func test_doc_example_overlapping_copy() -> void:
	var result := Lz10.decompress(PackedByteArray([0x10, 0x05, 0x00, 0x00, 0x40, 0x41, 0x10, 0x00]))
	assert_true(result.ok, result.error)
	assert_eq(result.data, "AAAAA".to_ascii_buffer())


func test_empty_output_needs_no_body() -> void:
	var result := Lz10.decompress(PackedByteArray([0x10, 0x00, 0x00, 0x00]))
	assert_true(result.ok, result.error)
	assert_eq(result.data.size(), 0)


func test_trailing_padding_is_ignored() -> void:
	var result := Lz10.decompress(PackedByteArray([0x10, 0x02, 0x00, 0x00, 0x00, 0x61, 0x62, 0x00, 0x00, 0x00]))
	assert_true(result.ok, result.error)
	assert_eq(result.data, "ab".to_ascii_buffer())


func test_maximum_length_and_distance() -> void:
	# 4096 literal bytes, then one reference of length 18 at distance 4096.
	var source := PackedByteArray()
	for i in 4096:
		source.append(i % 251)
	var encoded := B.lz10_literals(source)
	var total := source.size() + 18
	encoded[1] = total & 0xFF
	encoded[2] = (total >> 8) & 0xFF
	encoded[3] = (total >> 16) & 0xFF
	encoded.append_array(PackedByteArray([0x80, 0xFF, 0xFF])) # flag: reference; length 15+3, distance 0xFFF+1

	var result := Lz10.decompress(encoded)
	assert_true(result.ok, result.error)
	assert_eq(result.data.size(), total)
	assert_eq(result.data.slice(4096), source.slice(0, 18))


func test_round_trip_random_literals() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261126
	for size: int in [1, 7, 8, 9, 100, 1000]:
		var data := PackedByteArray()
		for i in size:
			data.append(rng.randi_range(0, 255))
		var result := Lz10.decompress(B.lz10_literals(data))
		assert_true(result.ok, result.error)
		assert_eq(result.data, data, "size %d" % size)


func test_rejects_wrong_type_byte() -> void:
	var result := Lz10.decompress(PackedByteArray([0x11, 0x01, 0x00, 0x00, 0x00, 0x41]))
	assert_false(result.ok)
	assert_string_contains(result.error, "type byte")


func test_rejects_short_header() -> void:
	assert_false(Lz10.decompress(PackedByteArray([0x10, 0x01])).ok)


func test_rejects_reference_before_start() -> void:
	var result := Lz10.decompress(PackedByteArray([0x10, 0x04, 0x00, 0x00, 0x40, 0x41, 0x00, 0x01]))
	assert_false(result.ok)
	assert_string_contains(result.error, "before the start")


func test_rejects_truncated_input() -> void:
	var result := Lz10.decompress(PackedByteArray([0x10, 0x05, 0x00, 0x00, 0x00, 0x41, 0x42]))
	assert_false(result.ok)
	assert_string_contains(result.error, "ended")
