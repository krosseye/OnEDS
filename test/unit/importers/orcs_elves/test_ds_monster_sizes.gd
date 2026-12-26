extends GutTest
## DsMonsterSizes against a hand-encoded instruction stream (format doc, "Sprite size").

const B := preload("res://test/fixtures/ds_builders.gd")
const LOAD := 0x02000000


func _sizes() -> DsMonsterSizes.Sizes:
	var code := B.words(
		[
			0xE3520012,
			0x03A00058,
			0x05C40015, # family 18 -> 88, every rank
			0xE3520001,
			0x01D101F0,
			0x03500000,
			0x03A0002C,
			0x05C40015, # family 1 rank 0 -> 44
			0xE5D40015,
			0xE3500040, # default 64
		]
	)
	var result := DsMonsterSizes.read_range(code, LOAD, LOAD, LOAD + code.size())
	assert_true(result.ok, result.error)
	return result.value


func test_cases_and_default() -> void:
	var sizes := _sizes()
	assert_eq(sizes.cases, [Vector3i(18, -1, 88), Vector3i(1, 0, 44)] as Array[Vector3i])
	assert_eq(sizes.default_size, 64)


func test_rank_zero_only() -> void:
	var sizes := _sizes()
	assert_eq(sizes.size_for(1, 0), 44)
	assert_eq(sizes.size_for(1, 1), 64, "other ranks keep the default")
	assert_eq(sizes.size_for(18, 2), 88)
	assert_eq(sizes.size_for(0, 0), 64)


func test_texels_per_tile() -> void:
	var sizes := _sizes()
	assert_eq(sizes.texels_per_tile(0, 0), 96.0, "default: 96 texels per tile")
	assert_almost_eq(sizes.texels_per_tile(1, 0), 96.0 * 64 / 44, 0.001)


func test_no_cases_fails() -> void:
	var code := B.words([0xE1A00000])
	assert_false(DsMonsterSizes.read_range(code, LOAD, LOAD, LOAD + 4).ok)
