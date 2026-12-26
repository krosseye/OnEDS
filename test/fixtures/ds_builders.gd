extends RefCounted
## Builders for synthetic DS data used by tests (never game data).


## A tiny NitroFS image with root and nested files.
static func nitrofs_image() -> PackedByteArray:
	var fnt := PackedByteArray()
	fnt.resize(16) # two directory entries
	# Root entry list.
	var root_list := fnt.size()
	fnt.append_array(PackedByteArray([5]) + "a.txt".to_ascii_buffer())
	fnt.append_array(PackedByteArray([0x80 | 3]) + "Sub".to_ascii_buffer() + PackedByteArray([0x01, 0xF0]))
	fnt.append(0)
	var sub_list := fnt.size()
	fnt.append_array(PackedByteArray([5]) + "B.bin".to_ascii_buffer())
	fnt.append(0)
	fnt.encode_u32(0, root_list)
	fnt.encode_u16(4, 0) # first file id
	fnt.encode_u16(6, 2) # total directories
	fnt.encode_u32(8, sub_list)
	fnt.encode_u16(12, 1)
	fnt.encode_u16(14, 0xF000) # parent

	var data_a := "hello".to_ascii_buffer()
	var data_b := PackedByteArray([1, 2, 3])
	var image := PackedByteArray()
	image.resize(0x200)
	var fnt_at := 0x200
	image.append_array(fnt)
	var fat_at := image.size()
	var fat := PackedByteArray()
	fat.resize(16)
	image.append_array(fat)
	var a_at := image.size()
	image.append_array(data_a)
	var b_at := image.size()
	image.append_array(data_b)
	image.encode_u32(0x40, fnt_at)
	image.encode_u32(0x44, fnt.size())
	image.encode_u32(0x48, fat_at)
	image.encode_u32(0x4C, 16)
	image.encode_u32(fat_at, a_at)
	image.encode_u32(fat_at + 4, a_at + data_a.size())
	image.encode_u32(fat_at + 8, b_at)
	image.encode_u32(fat_at + 12, b_at + data_b.size())
	return image


static func u32(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, v)
	return b


static func u16(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(2)
	b.encode_u16(0, v)
	return b


## `code` as little-endian words, zero-padded to at least `size` bytes.
static func words(code: Array[int], size := 0) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(maxi(size, code.size() * 4))
	for i in code.size():
		b.encode_u32(i * 4, code[i])
	return b


## Always-executed instructions, for the readers that decode code.
static func mov(rd: int, value: int) -> int:
	return 0xE3A00000 | (rd << 12) | value


static func mov_reg(rd: int, rm: int) -> int:
	return 0xE1A00000 | (rd << 12) | rm


static func add(rd: int, rn: int, value: int) -> int:
	return 0xE2800000 | (rn << 16) | (rd << 12) | value


static func str_sp(rd: int, offset: int) -> int:
	return 0xE58D0000 | (rd << 12) | offset


static func ldr(rd: int, rn: int) -> int:
	return 0xE5900000 | (rn << 16) | (rd << 12)


static func bl(at: int, target: int) -> int:
	return 0xEB000000 | (((target - at - 8) >> 2) & 0xFFFFFF)


## LZ10 stream using literals only.
static func lz10_literals(data: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray([0x10, data.size() & 0xFF, (data.size() >> 8) & 0xFF, (data.size() >> 16) & 0xFF])
	for i in range(0, data.size(), 8):
		out.append(0)
		for j in mini(8, data.size() - i):
			out.append(data[i + j])
	return out


## Fixed point helpers matching docs/formats/ds-geometry.md.
static func vtx10(x: float, y: float, z: float) -> int:
	return (roundi(x * 64) & 0x3FF) | ((roundi(y * 64) & 0x3FF) << 10) | ((roundi(z * 64) & 0x3FF) << 20)


static func texcoord(s: float, t: float) -> int:
	return (roundi(s * 16) & 0xFFFF) | ((roundi(t * 16) & 0xFFFF) << 16)


static func fx12(v: float) -> int:
	return roundi(v * 4096) & 0xFFFFFFFF


## A display list drawing one quad (unit square at height `z`, texels 0..8)
## translated to `at`. Returns [bytes, offset of the texture-image parameter word].
## `corners`: four Vector3 (tiles, before `at`); default a floor quad at height `z`.
static func quad_list(at: Vector3, z: float = 0.0, corners: Array = []) -> Array:
	var b := PackedByteArray()
	b.append_array(PackedByteArray([0x1B, 0x1C, 0x2A, 0x2B]))
	for i in 3:
		b.append_array(u32(fx12(64.0)))
	b.append_array(u32(fx12(at.x)))
	b.append_array(u32(fx12(at.y)))
	b.append_array(u32(fx12(at.z)))
	var image_word := b.size()
	b.append_array(u32((1 << 16) | (1 << 17) | (1 << 29)))
	b.append_array(u32(0))
	b.append_array(PackedByteArray([0x29, 0x40, 0x00, 0x00]))
	b.append_array(u32(31 << 16 | 0xC0))
	b.append_array(u32(1))
	if corners.is_empty():
		corners = [Vector3(0, 0, z), Vector3(1, 0, z), Vector3(1, 1, z), Vector3(0, 1, z)]
	for c: Vector3 in corners:
		b.append_array(PackedByteArray([0x20, 0x22, 0x24, 0x00]))
		b.append_array(u32(31 | (16 << 5)))
		b.append_array(u32(texcoord(c.x * 8, c.y * 8)))
		b.append_array(u32(vtx10(c.x, c.y, c.z)))
	b.append_array(PackedByteArray([0x41, 0x00, 0x00, 0x00]))
	return [b, image_word]


## shaders.bin with one 16-colour 2x2 texture (alloc 8x8, colour 0 transparent),
## one palette and one entry for `tile`. Returns [shaders, palettes, texels].
static func texture_set(tile: int) -> Array[PackedByteArray]:
	var texels := lz10_literals(PackedByteArray([0x10, 0x32])) # pixels 0,1 / 2,3
	var palettes := PackedByteArray()
	for i in 16:
		palettes.append_array(u16(i * 2)) # red ramp: colour i has red 2*i
	var s := PackedByteArray()
	s.append_array(u32(1)) # palettes
	s.append_array(u32(1)) # textures
	s.append_array(u32(0)) # models
	s.append_array(u32(1)) # entries
	s.append_array(PackedByteArray([0x83, 0, 0, 2, 2]))
	s.append_array(u32(texels.size()))
	s.append_array(PackedByteArray([0, 0]))
	s.append_array(u32(palettes.size()))
	s.append_array(PackedByteArray([0]) + u16(tile * 16) + u16(0) + u16(0) + PackedByteArray([0]))
	return [s, palettes, texels]


## Like texture_set, plus one model and a second entry for `model_tile` whose
## body names model 0 and skin `tile`, after the parts in `before`.
## Returns [shaders, palettes, texels, models].
static func model_set(tile: int, model_tile: int, before := PackedByteArray()) -> Array[PackedByteArray]:
	var base := texture_set(tile)
	var shaders: PackedByteArray = base[0]
	var model: PackedByteArray = quad_list(Vector3.ZERO)[0]
	# Header: 1 model, 2 entries; insert the model end offset after the palette table.
	shaders.encode_u32(8, 1)
	shaders.encode_u32(12, 2)
	var palette_table_end := 16 + 11 + 4
	var with_model := shaders.slice(0, palette_table_end) + u32(model.size()) + shaders.slice(palette_table_end)
	var body := before + PackedByteArray([0x17]) + u16(tile) + PackedByteArray([0, 0, 0, 0, 0x18, 0x1C, 0])
	with_model.append_array(
		PackedByteArray([1]) + u16(model_tile * 16) + u16(0) + u16(0) + PackedByteArray([body.size()]) + body
	)
	return [with_model, base[1], base[2], model]
