class_name DsUiImages
extends RefCounted
## The DS interface images, decoded on request from the player's own files.
## Implements docs/formats/ds-ui-images.md.

const SHAPES := "images/UI_Shapes.bin"
const SHAPE_ENDS := "images/UI_Shape_Offset.bin"
const PALETTES := "images/UI_Palettes.bin"
const PALETTE_ENDS := "images/UI_Palette_Offset.bin"
## Destination art table by ARM9 payload.
const ENTRY_TABLES := { "8e29f3bc68f1a8c002e2b5d767bbf626b71a20520057cf30f9477ad75feceea7": 0x0206B704 }
const ENTRY_COUNT := 12
const GLYPH_TABLE := 0x0206AE64
const ROUTE_SPANS := 0x0206AEC0
const ROUTE_POINTS := 0x0206AF30
const ROUTE_POINT_COUNT := 69
const HUB := 11
const SIDE_ROUTES := [3, 4]
const ROUTE_STEP_SECONDS := 0.2
## Gallery records (image id, width, caption row; u32 each), read with the entry table.
const GALLERY_TABLE := 0x0206B868
const GALLERY_COUNT := 15
const GALLERY_RECORD := 12
## Native placement of the entry illustration over its parchment.
const ENTRY_ART_ORIGIN := Vector2i(28, 26)
## English row of the lore table: four New Game pages, then four ending pages.
const LORE_TABLE := 0x0206BA1C
const LORE_COUNT := 4

var _shapes: PackedByteArray
var _shape_ends: PackedByteArray
var _palettes: PackedByteArray
var _palette_ends: PackedByteArray
var _entry_ids := PackedInt32Array()
var _glyphs := PackedInt32Array()
var _route_spans: Array[Vector2i] = []
var _route_points: Array[Vector2i] = []
var _gallery_ids := PackedInt32Array()
var _gallery_captions := PackedInt32Array()
var _lore_ids := PackedInt32Array()


## Fails when any of the four files is missing.
static func open(fs: NitroFs) -> DecodeResult:
	for path: String in [SHAPES, SHAPE_ENDS, PALETTES, PALETTE_ENDS]:
		if not fs.has_file(path):
			return DecodeResult.failure("ui images: %s missing" % path)
	var images := from_bytes(fs.read(SHAPES), fs.read(SHAPE_ENDS), fs.read(PALETTES), fs.read(PALETTE_ENDS))
	var arm9 := fs.arm9()
	var address: int = ENTRY_TABLES.get(ReleaseCheck.arm9_layout(arm9), 0)
	var load_address := fs.header().decode_u32(0x28)
	var offset := address - load_address
	if offset >= 0 and offset + ENTRY_COUNT * 4 <= arm9.size():
		for number in ENTRY_COUNT:
			images._entry_ids.append(arm9.decode_u32(offset + number * 4))
		images._read_portal_routes(arm9, load_address)
		images._read_gallery(arm9, load_address)
		for number in LORE_COUNT:
			images._lore_ids.append(arm9.decode_u32(LORE_TABLE - load_address + number * 4))
	return DecodeResult.success_value(images)


static func from_bytes(
	shapes: PackedByteArray,
	shape_ends: PackedByteArray,
	palettes: PackedByteArray,
	palette_ends: PackedByteArray,
) -> DsUiImages:
	var images := DsUiImages.new()
	images._shapes = shapes
	images._shape_ends = shape_ends
	images._palettes = palettes
	images._palette_ends = palette_ends
	return images


func shape_count() -> int:
	return _shape_ends.size() / 4


func palette_count() -> int:
	return _palette_ends.size() / 4


func portal_map() -> Image:
	return image(70, 58)


## The status effect icons: twelve 12 x 12 rows, one per text byte 0xB3 to 0xBE.
func effect_icons() -> Image:
	return image(34, 33)


func _read_portal_routes(arm9: PackedByteArray, load_address: int) -> void:
	var glyphs := GLYPH_TABLE - load_address
	var spans := ROUTE_SPANS - load_address
	var points := ROUTE_POINTS - load_address
	if glyphs < 0 or points + ROUTE_POINT_COUNT * 4 > arm9.size():
		return
	for number in ENTRY_COUNT:
		_glyphs.append(arm9.decode_u16(glyphs + number * 2))
		_route_spans.append(Vector2i(arm9.decode_u32(spans + number * 8), arm9.decode_u32(spans + number * 8 + 4)))
	for number in ROUTE_POINT_COUNT:
		_route_points.append(Vector2i(arm9.decode_u16(points + number * 4), arm9.decode_u16(points + number * 4 + 2)))


func _read_gallery(arm9: PackedByteArray, load_address: int) -> void:
	var start := GALLERY_TABLE - load_address
	if start < 0 or start + GALLERY_COUNT * GALLERY_RECORD > arm9.size():
		return
	for number in GALLERY_COUNT:
		_gallery_ids.append(arm9.decode_u32(start + number * GALLERY_RECORD))
		_gallery_captions.append(arm9.decode_u32(start + number * GALLERY_RECORD + 8))


func gallery_count() -> int:
	return _gallery_ids.size()


## Gallery image `number`, or null out of range.
func gallery_image(number: int) -> Image:
	if number < 0 or number >= _gallery_ids.size():
		return null
	var id := _gallery_ids[number]
	return image(id & 0xFFFF, id >> 16)


## The menu string row naming gallery image `number`, or -1.
func gallery_caption(number: int) -> int:
	return _gallery_captions[number] if number >= 0 and number < _gallery_captions.size() else -1


## Positions and timing of layers over the 256 × 192 map.
func portal_map_animation(source: int, destination: int, known_locations: int) -> Dictionary[Vector2i, SpriteFrames]:
	var layers: Dictionary[Vector2i, SpriteFrames] = { }
	var ratling := _portal_character(330, 309, 0.25)
	var orc := _portal_character(270, 255, 0.75)
	if ratling != null:
		layers[Vector2i(29, 63)] = ratling
	if orc != null:
		layers[Vector2i(204, 70)] = orc
	if destination >= 0 and destination < _route_spans.size():
		_add_portal_route(layers, source, destination, known_locations)
	return layers


## Inclusive route points. Ordinary hub trips have a single point; the two
## side routes have their own segments when leaving the hub.
func _portal_route(source: int, destination: int) -> Vector2i:
	var span := _route_spans[destination]
	if destination in SIDE_ROUTES:
		var end := span.x + span.y - 1
		return Vector2i(span.x if source == HUB else end, end)
	var start := span.x
	if destination != HUB and source >= 0 and source < HUB and source not in SIDE_ROUTES:
		start = _route_spans[source].x
	return Vector2i(start, span.x)


func _add_portal_route(
	layers: Dictionary[Vector2i, SpriteFrames],
	source: int,
	destination: int,
	known_locations: int,
) -> void:
	var atlas := image(316, 295)
	if atlas == null or atlas.get_width() < 14 or atlas.get_height() < ENTRY_COUNT * 2 * 9:
		return
	var route := _portal_route(source, destination)
	var steps := absi(route.y - route.x)
	var direction := signi(route.y - route.x)
	var dot_image := image(69, 57)
	if dot_image != null and steps > 1:
		var dot := ImageTexture.create_from_image(dot_image)
		var clear := ImageTexture.create_from_image(
			Image.create_empty(dot_image.get_width(), dot_image.get_height(), false, Image.FORMAT_RGBA8)
		)
		for step in range(1, steps):
			var frames := _new_loop()
			frames.set_animation_loop(&"default", false)
			frames.add_frame(&"default", clear, step * ROUTE_STEP_SECONDS)
			frames.add_frame(&"default", dot)
			layers[_route_points[route.x + step * direction] + Vector2i(37, -7)] = frames

	for number in _route_spans.size():
		if number == destination or (number != source and known_locations & (1 << number) == 0):
			continue
		var span := _route_spans[number]
		var point := span.x + span.y - 1 if number in SIDE_ROUTES else span.x
		layers[_route_points[point] + Vector2i(33, -8)] = _portal_still_marker(atlas, _glyphs[number])

	var normal := _portal_glyph(atlas, _glyphs[destination])
	var highlighted := _portal_glyph(atlas, _glyphs[destination] + ENTRY_COUNT)
	var arrival := _new_loop()
	var pulse := &"default"
	if steps > 0:
		if destination in SIDE_ROUTES:
			layers[_route_points[route.x] + Vector2i(33, -8)] = _portal_still_marker(atlas, _glyphs[destination])
		arrival.set_animation_loop(&"default", false)
		arrival.add_frame(&"default", normal, steps * ROUTE_STEP_SECONDS)
		pulse = &"pulse"
		arrival.add_animation(pulse)
		arrival.set_animation_speed(pulse, 1.0)
	arrival.add_frame(pulse, highlighted, ROUTE_STEP_SECONDS)
	arrival.add_frame(pulse, normal, ROUTE_STEP_SECONDS)
	layers[_route_points[route.y] + Vector2i(33, -8)] = arrival


static func _portal_still_marker(atlas: Image, row: int) -> SpriteFrames:
	var marker := _new_loop()
	marker.set_animation_loop(&"default", false)
	marker.add_frame(&"default", _portal_glyph(atlas, row))
	return marker


static func _portal_glyph(atlas: Image, row: int) -> Texture2D:
	return ImageTexture.create_from_image(atlas.get_region(Rect2i(0, row * 9, 14, 9)))


func _portal_character(first_shape: int, first_palette: int, initial_hold: float) -> SpriteFrames:
	var frames := _new_loop()
	for index in 3:
		var pose := image(first_shape + index, first_palette + index)
		if pose == null:
			return null
		frames.add_frame(&"default", ImageTexture.create_from_image(pose), initial_hold if index == 0 else 0.25)
	# Splitting the idle hold gives the first cycle a shorter lead-in.
	frames.add_frame(&"default", frames.get_frame_texture(&"default", 0), 2.0)
	return frames


static func _new_loop() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", 1.0)
	return frames


func entry_illustration(map_number: int) -> Image:
	if map_number < 0 or map_number >= _entry_ids.size():
		return null
	var id := _entry_ids[map_number]
	return image(id & 0xFFFF, id >> 16)


## The Entry page art on its parchment, before the travel panel scales it.
func entry_preview(map_number: int) -> Image:
	return _on_parchment(entry_illustration(map_number), ENTRY_ART_ORIGIN)


func lore_count() -> int:
	return _lore_ids.size()


## New Game lore page `number` (the last is "the journey begins") on its parchment, or null.
func lore_page(number: int) -> Image:
	if number < 0 or number >= _lore_ids.size():
		return null
	var id := _lore_ids[number]
	return _on_parchment(image(id & 0xFFFF, id >> 16), Vector2i.ZERO)


## `art` multiplied onto parchment 33/32 at `origin`; `art` alone when it does not fit.
func _on_parchment(art: Image, origin: Vector2i) -> Image:
	if art == null:
		return null
	var parchment := image(33, 32)
	var art_rect := Rect2i(origin, art.get_size())
	if parchment == null or not Rect2i(Vector2i.ZERO, parchment.get_size()).encloses(art_rect):
		return art
	for y in art.get_height():
		for x in art.get_width():
			var ink := art.get_pixel(x, y)
			if ink.a == 0.0:
				continue
			var at := origin + Vector2i(x, y)
			var paper := parchment.get_pixelv(at)
			parchment.set_pixelv(
				at,
				Color8(
					_ink_channel(paper.r8, ink.r8),
					_ink_channel(paper.g8, ink.g8),
					_ink_channel(paper.b8, ink.b8),
					paper.a8,
				),
			)
	return parchment


static func _ink_channel(paper: int, ink: int) -> int:
	# The DS multiplies and rounds in RGB555, then we expand for display.
	var channel := ((paper >> 3) * ((ink >> 3) + 1)) >> 5
	return channel * 255 / 31


## Shape `shape` drawn with palette `palette` (RGBA, undrawn pixels clear),
## or null when either number is out of range or the data is short.
func image(shape: int, palette: int) -> Image:
	if shape < 0 or shape >= shape_count() or palette < 0 or palette >= palette_count():
		return null
	var colours := _colours(palette)
	var data := _entry(_shapes, _shape_ends, shape)
	if data.size() < 7:
		return null
	var depth := data[0]
	var width := data.decode_u16(1)
	if width == 0:
		width = 256
	var height := data.decode_u16(3)
	var pixels_at := 7 + data.decode_u16(5)
	var out := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	var pos := 7
	for y in height:
		if pos >= pixels_at:
			return null
		var count := data[pos]
		pos += 1
		if count == 0:
			continue
		var offset := data.decode_u16(pos)
		pos += 2
		for i in count:
			var x := data[pos]
			var length := data[pos + 1]
			if length == 0:
				length = 256
			pos += 2
			for k in length:
				var index := _index(data, pixels_at, depth, offset + k)
				if index < 0:
					return null
				if x + k < width and index < colours.size():
					out.set_pixel(x + k, y, colours[index])
			offset += length
	return out


static func _index(data: PackedByteArray, start: int, depth: int, n: int) -> int:
	var at := start + (n if depth == 8 else n >> 1)
	if at >= data.size():
		return -1
	if depth == 8:
		return data[at]
	return data[at] >> 4 if n & 1 else data[at] & 0xF


func _colours(palette: int) -> PackedColorArray:
	var data := _entry(_palettes, _palette_ends, palette)
	var colours := PackedColorArray()
	if data.is_empty():
		return colours
	var count := data[0] if data[0] != 0 else 256
	for i in mini(count, (data.size() - 1) / 2):
		var c := data.decode_u16(1 + 2 * i)
		colours.append(Color8((c & 31) * 255 / 31, (c >> 5 & 31) * 255 / 31, (c >> 10 & 31) * 255 / 31))
	return colours


static func _entry(data: PackedByteArray, ends: PackedByteArray, index: int) -> PackedByteArray:
	var start := 0 if index == 0 else ends.decode_u32((index - 1) * 4)
	var end := ends.decode_u32(index * 4)
	return data.slice(start, end)
