extends GutTest
## DsUiImages against docs/formats/ds-ui-images.md, with bytes built by hand.

const B := preload("res://test/fixtures/ds_builders.gd")


static func _ends(sizes: Array) -> PackedByteArray:
	var out := PackedByteArray()
	var end := 0
	for size: int in sizes:
		end += size
		out.append_array(B.u32(end))
	return out


## 4 x 3 at 4 bits: row 0 empty; row 1 one span x 1 length 2 (indexes 1, 2);
## row 2 two spans x 0 len 1 and x 3 len 1 (indexes 3, 0).
static func _shape() -> PackedByteArray:
	var table := PackedByteArray([0])
	table.append_array(PackedByteArray([1]) + B.u16(0) + PackedByteArray([1, 2]))
	table.append_array(PackedByteArray([2]) + B.u16(2) + PackedByteArray([0, 1, 3, 1]))
	var out := PackedByteArray([4]) + B.u16(4) + B.u16(3) + B.u16(table.size()) + table
	out.append_array(PackedByteArray([0x21, 0x03])) # low nibble first: 1, 2, 3, 0
	return out


## Four colours: black, red, green, blue.
static func _palette() -> PackedByteArray:
	return PackedByteArray([4]) + B.u16(0) + B.u16(0x001F) + B.u16(0x03E0) + B.u16(0x7C00)


func _images() -> DsUiImages:
	var shape := _shape()
	var palette := _palette()
	var other := PackedByteArray([1]) + B.u16(0x7FFF)
	return DsUiImages.from_bytes(shape, _ends([shape.size()]), other + palette, _ends([other.size(), palette.size()]))


func test_spans_draw_their_pixels_and_leave_the_rest_clear() -> void:
	var image := _images().image(0, 1)
	assert_eq(image.get_size(), Vector2i(4, 3))
	assert_eq(image.get_pixel(0, 0).a, 0.0, "row 0 has no spans")
	assert_eq(image.get_pixel(1, 1), Color.RED)
	assert_eq(image.get_pixel(2, 1), Color(0, 1, 0))
	assert_eq(image.get_pixel(0, 2), Color.BLUE)
	assert_eq(image.get_pixel(3, 2), Color.BLACK)
	assert_eq(image.get_pixel(1, 2).a, 0.0, "between spans")


func test_the_id_chooses_the_palette() -> void:
	var image := _images().image(0, 0)
	assert_eq(image.get_pixel(3, 2), Color.WHITE, "index 0: palette 0's only colour")
	assert_eq(image.get_pixel(1, 1).a, 0.0, "index past the palette: not drawn")


func test_out_of_range_numbers_give_null() -> void:
	assert_null(_images().image(1, 0))
	assert_null(_images().image(0, 2))
