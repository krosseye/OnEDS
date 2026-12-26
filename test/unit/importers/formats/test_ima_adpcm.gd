extends GutTest
## ImaAdpcm.decode_ds against hand-worked values (docs/formats/ds-sounds.md).


func _samples(result: DecodeResult) -> Array[int]:
	var out: Array[int] = []
	for i in range(0, result.data.size(), 2):
		out.append(result.data.decode_s16(i))
	return out


func test_low_nibble_first() -> void:
	# First sample 100, index 0. Byte 0x07: low nibble 7 at step 7 adds 0+1+3+7 = 11 -> 111,
	# index 0+8 = 8; high nibble 0 at step 16 adds 2 -> 113, index 7.
	var result := ImaAdpcm.decode_ds(PackedByteArray([100, 0, 0, 0, 0x07]))
	assert_true(result.ok, result.error)
	assert_eq(_samples(result), [111, 113] as Array[int])


func test_sign_bit_subtracts() -> void:
	# Byte 0x0F: low nibble 15 = 8|7 subtracts 11 -> 89.
	var result := ImaAdpcm.decode_ds(PackedByteArray([100, 0, 0, 0, 0x0F]))
	assert_eq(_samples(result)[0], 89)


func test_saturates() -> void:
	var start := PackedByteArray([0, 0, 88, 0, 0x77, 0x77])
	start.encode_s16(0, 32000)
	var samples := _samples(ImaAdpcm.decode_ds(start))
	assert_eq(samples.max(), 32767)


func test_rejects_bad_headers() -> void:
	assert_false(ImaAdpcm.decode_ds(PackedByteArray([0, 0, 89, 0])).ok, "step index above 88")
	assert_false(ImaAdpcm.decode_ds(PackedByteArray([0, 0])).ok, "too short")
