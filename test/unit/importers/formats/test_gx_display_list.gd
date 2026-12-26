extends GutTest
## GxDisplayList against hand-built display lists (docs/formats/ds-geometry.md).

const Builders := preload("res://test/fixtures/ds_builders.gd")


func test_decodes_one_quad_into_two_triangles() -> void:
	var built := Builders.quad_list(Vector3(10, 20, 1))
	var bytes: PackedByteArray = built[0]
	var slots: Dictionary[int, int] = { built[1]: 7 }
	var result := GxDisplayList.decode(bytes, 0, bytes.size(), slots)
	assert_true(result.ok, result.error)
	var batches: Dictionary = result.value
	assert_eq(batches.keys(), [7])
	var batch: GxDisplayList.Batch = batches[7]
	assert_eq(batch.positions.size(), 6)
	assert_eq(batch.positions[0], Vector3(10, 20, 1), "vertex + translation, in tiles")
	assert_eq(batch.positions[2], Vector3(11, 21, 1))
	assert_eq(batch.texels[2], Vector2(8, 8))
	assert_almost_eq(batch.colors[0].g, 16.0 / 31.0, 0.001)
	assert_eq(batch.min_alpha, 1.0)


func test_normals_are_three_signed_tenths_with_nine_fraction_bits() -> void:
	# Normal (0, -1, 0.5): y = -512 (0x200 in 10 bits), z = 256.
	var normal := (0x200 << 10) | (256 << 20)
	var bytes := PackedByteArray([0x40, 0x21, 0x24, 0x24]) + Builders.u32(1) + Builders.u32(normal)
	bytes += Builders.u32(0) + Builders.u32(0) + PackedByteArray([0x24, 0x24, 0, 0]) + Builders.u32(0) + Builders.u32(0)
	var batch: GxDisplayList.Batch = GxDisplayList.decode(bytes, 0, bytes.size(), { } as Dictionary[int, int]).value[-1]
	assert_eq(batch.normals.size(), batch.positions.size())
	assert_eq(batch.normals[0], Vector3(0, -1, 0.5))


func test_negative_coordinates_are_sign_extended() -> void:
	var built := Builders.quad_list(Vector3(5, 5, 0), -0.5)
	var bytes: PackedByteArray = built[0]
	var batch: GxDisplayList.Batch = GxDisplayList.decode(bytes, 0, bytes.size(), { built[1]: 0 }
	as Dictionary[int, int]).value[0]
	assert_eq(batch.positions[0].z, -0.5)


func test_rejects_unsupported_command() -> void:
	var bytes := PackedByteArray([0x16, 0, 0, 0])
	assert_false(GxDisplayList.decode(bytes, 0, bytes.size(), { } as Dictionary[int, int]).ok)


func test_rejects_non_quad_primitives() -> void:
	var bytes := PackedByteArray([0x40, 0, 0, 0]) + Builders.u32(0)
	var result := GxDisplayList.decode(bytes, 0, bytes.size(), { } as Dictionary[int, int])
	assert_false(result.ok)
	assert_string_contains(result.error, "primitive")
