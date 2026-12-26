extends GutTest
## DsSoundBank against hand-built files (docs/formats/ds-sounds.md).

const B := preload("res://test/fixtures/ds_builders.gd")


func _headers(records: Array) -> PackedByteArray:
	var h := B.u32(records.size())
	for i in records.size():
		var rec := PackedByteArray()
		rec.resize(24)
		rec[0] = 0x81
		rec.encode_u16(6, i)
		var record: Array = records[i]
		var rate: int = record[0]
		var end: int = record[1]
		rec.encode_u32(16, rate)
		rec.encode_u32(20, end)
		h.append_array(rec)
	return h


func test_clips_follow_end_offsets() -> void:
	var data := PackedByteArray([0, 0, 0, 0, 0x00, 0, 0, 0, 0, 0x00, 0x00])
	var result := DsSoundBank.open(_headers([[8000, 5], [11025, 11]]), data)
	assert_true(result.ok, result.error)
	var bank: DsSoundBank = result.value
	assert_eq(bank.count(), 2)
	var clip := bank.clip(1)
	assert_eq(clip.rate, 11025)
	assert_eq(clip.samples.size(), 2 * 2 * 2, "2 code bytes -> 4 samples of 2 bytes")
	assert_same(bank.clip(1), clip, "decoded once")
	assert_null(bank.clip(2))


## Byte 4 the volume; the first word's gap and variants.
func test_clips_carry_volume_gap_and_variants() -> void:
	var headers := _headers([[8000, 5], [8000, 10]])
	var at := 4 + 24
	headers.encode_u32(at, (1 << 30) | (40 << 20) | (1 << 10) | (2 << 5))
	headers[at + 4] = 16
	headers.encode_u16(at + 6, 1)
	headers.encode_u16(at + 8, 0)
	var bank: DsSoundBank = DsSoundBank.open(headers, PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])).value
	var clip := bank.clip(1)
	assert_eq([clip.volume, clip.gap_min, clip.gap_max, clip.variants], [0.125, 0.1, 4.0, PackedInt32Array([1, 0])])
	assert_eq(bank.clip(0).variants.size(), 0, "no variants listed")


func test_rejects_offsets_outside_the_data() -> void:
	assert_false(DsSoundBank.open(_headers([[8000, 99]]), PackedByteArray([0, 0, 0, 0])).ok)
	var short := DsSoundBank.open(PackedByteArray([1, 0, 0, 0]), PackedByteArray())
	assert_false(short.ok, "header too short for its count")
