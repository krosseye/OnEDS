class_name DsTextureBank
extends RefCounted
## Decodes DS textures by tile number. Implements docs/formats/ds-textures.md.

const FORMAT_A3I5 := 1
const FORMAT_16 := 3
const FORMAT_256 := 4
const FORMAT_A5I3 := 6
const BITS: Dictionary[int, int] = { FORMAT_A3I5: 8, FORMAT_16: 4, FORMAT_256: 8, FORMAT_A5I3: 8 }


class TextureRecord:
	var format: int
	var transparent_zero: bool
	var alloc_size: Vector2i
	var size: Vector2i
	var start: int
	var end: int


var _texels: PackedByteArray
var _palette_data: PackedByteArray
var _textures: Array[TextureRecord] = []
var _palette_spans: Array[Vector2i] = []
## Shader key (tile * 16 + frame) -> Vector2i(palette, texture).
var _entries: Dictionary[int, Vector2i] = { }
var _cache: Dictionary[String, Image] = { }
## Shader key -> entry body bytes.
var _bodies: Dictionary[int, PackedByteArray] = { }
var _models: PackedByteArray
var _model_spans: Array[Vector2i] = []

## Body op lengths including the op byte (docs/formats/ds-textures.md);
## unlisted ops are taken as 5 bytes (provisional).
const BODY_OP_LENGTHS: Dictionary[int, int] = { 0x16: 6, 0x17: 8, 0x18: 1, 0x19: 1, 0x1A: 1, 0x1B: 1, 0x1C: 2 }
const OP_SCALE := 0x0B
## Ops 0x00–0x02 set red, green, blue; 0x03 all three.
const OP_GREY := 0x03
const OP_SCALE_X := 0x08
const OP_MOVE_X := 0x0C
const OP_ROTATE_X := 0x10
## Direction of the body's turns in our model space.
const TURN_SIGN := 1.0
## An animated value's cycle is its period byte times this.
const CYCLE_MS_PER_UNIT := 32.0
## Ops 0x14 and 0x15 scale and move s and t together (the texture matrix).
const OP_TEXTURE_SCALE := 0x14
const OP_TEXTURE_MOVE := 0x15
const OP_POLYGON := 0x16
const OP_TILE := 0x17
## Matrix mode: 0x18 the texture matrix, 0x19 back; 0x1A identity.
const OP_TEXTURE_MODE := 0x18
const OP_POSITION_MODE := 0x19
const OP_IDENTITY := 0x1A
const OP_RESET := 0x1B
const OP_MODEL := 0x1C
## Op 0x1C's sprite upright in the part's own matrix.
const UPRIGHT_SPRITE := 0xFE
## Rate byte 15 gives one frame per 120 ms (8 ms per step is a
## hypothesis from that one rate).
const FRAME_MS_PER_RATE := 8


## `shaders` and `palettes` decompressed; `texels` as stored.
static func open(
	shaders: PackedByteArray,
	palettes: PackedByteArray,
	texels: PackedByteArray,
	models: PackedByteArray = PackedByteArray(),
) -> DecodeResult:
	if shaders.size() < 16:
		return DecodeResult.failure("shaders: file too small")
	var bank := DsTextureBank.new()
	bank._texels = texels
	bank._palette_data = palettes
	bank._models = models
	var palette_count := shaders.decode_u32(0)
	var texture_count := shaders.decode_u32(4)
	var model_count := shaders.decode_u32(8)
	var entry_count := shaders.decode_u32(12)
	var pos := 16
	var previous_end := 0
	for i in texture_count:
		var r := TextureRecord.new()
		var format_byte := shaders[pos]
		r.format = format_byte & 7
		r.transparent_zero = (format_byte & 0x80) != 0
		r.alloc_size = Vector2i(8 << shaders[pos + 1], 8 << shaders[pos + 2])
		r.size = Vector2i(shaders[pos + 3] if shaders[pos + 3] else 256, shaders[pos + 4] if shaders[pos + 4] else 256)
		r.start = previous_end
		r.end = shaders.decode_u32(pos + 5)
		previous_end = r.end
		bank._textures.append(r)
		pos += 11
	previous_end = 0
	for i in palette_count:
		var end := shaders.decode_u32(pos)
		bank._palette_spans.append(Vector2i(previous_end, end))
		previous_end = end
		pos += 4
	previous_end = 0
	for i in model_count:
		var end := shaders.decode_u32(pos)
		bank._model_spans.append(Vector2i(previous_end, end))
		previous_end = end
		pos += 4
	for i in entry_count:
		if pos + 8 > shaders.size():
			return DecodeResult.failure("shaders: entry %d runs past the end" % i)
		var key := shaders.decode_u16(pos + 1)
		bank._entries[key] = Vector2i(shaders.decode_u16(pos + 3), shaders.decode_u16(pos + 5))
		bank._bodies[key] = shaders.slice(pos + 8, pos + 8 + shaders[pos + 7])
		pos += 8 + shaders[pos + 7]
	return DecodeResult.success_value(bank)


func has_tile(tile: int, frame: int = 0) -> bool:
	return _entries.has(tile * 16 + frame)


## Allocated (power-of-two) size of the tile's texture, which texture
## coordinates are measured against.
func allocated_size(tile: int, frame: int = 0) -> Vector2i:
	var entry: Vector2i = _entries.get(tile * 16 + frame, Vector2i(-1, -1))
	return _textures[entry.y].alloc_size if entry.y >= 0 else Vector2i.ONE


## Stored size in pixels (record bytes 3 and 4): the area a sprite quad
## shows.
func stored_size(tile: int, frame: int = 0) -> Vector2i:
	var entry: Vector2i = _entries.get(tile * 16 + frame, Vector2i(-1, -1))
	return _textures[entry.y].size if entry.y >= 0 else Vector2i.ONE


## True when the tile's texture treats colour 0 as transparent: the textures
## used for billboard sprites (docs/formats/ds-textures.md).
func is_cutout(tile: int, frame: int = 0) -> bool:
	var entry: Vector2i = _entries.get(tile * 16 + frame, Vector2i(-1, -1))
	return entry.y >= 0 and _textures[entry.y].transparent_zero


## Model number named by the tile's frame-0 body, or -1 (billboard).
func model_for_tile(tile: int) -> int:
	return _body_operand(tile, OP_MODEL)


## A body part that cycles a tile's frames (docs/formats/ds-textures.md).
class SpriteAnimation:
	## Which part of the body (parts end with op 0x1C), from 0.
	var part: int
	var tile: int
	var first: int
	## One past the last frame.
	var end: int
	var frame_ms: int
	## True when the part is a sprite (op 0x1C 0xFD-0xFF), false for a model's skin.
	var is_sprite := false


## The animated parts of one of the tile's bodies (frame 0 unless given): op
## 0x17 with its first operand byte set (then first frame, end frame, rate).
func animations(tile: int, body_frame: int = 0) -> Array[SpriteAnimation]:
	var found: Array[SpriteAnimation] = []
	var body: PackedByteArray = _bodies.get(tile * 16 + body_frame, PackedByteArray())
	var part := 0
	var i := 0
	while i < body.size():
		var op := body[i]
		if op == OP_TILE and i + 6 < body.size() and body[i + 3] != 0:
			var animation := SpriteAnimation.new()
			animation.part = part
			animation.tile = body.decode_u16(i + 1)
			animation.first = body[i + 4]
			animation.end = body[i + 5]
			animation.frame_ms = body[i + 6] * FRAME_MS_PER_RATE
			found.append(animation)
		elif op == OP_MODEL:
			if not found.is_empty() and found[-1].part == part and i + 1 < body.size():
				found[-1].is_sprite = body[i + 1] >= 0xFD
			part += 1
		i += BODY_OP_LENGTHS.get(op, 5)
	return found


## Where a body part is drawn, relative to its thing.
class BodyPart:
	## Model space in tiles (x, y, z up): the part's moves, turns and scales.
	var transform := Transform3D.IDENTITY
	## Model the part draws, or -1 for a sprite.
	var model := -1
	## Op 0x1C's byte: a model number, or 0xFD–0xFF for the sprite's shape.
	var drawn := -1
	## Tile last named by op 0x17 (the part's texture).
	var tile := -1
	## That tile's frame: the start byte of op 0x17's value.
	var frame := 0
	## Polygon alpha from op 0x16's value start, 1 = opaque.
	var alpha := 1.0
	## Op 0x16's flag byte, bits 0–1, says which faces are drawn: 2 = front only.
	var front_only := false
	## The same scales, moves and turns with their values over time.
	var motion := BodyMotion.new()
	## The texture matrix's steps (ops between 0x18 and 0x19), in texels.
	var texture_motion := BodyMotion.new()
	## Colour and alpha over time: op 0x16 starts it, 0x00–0x03 set it.
	var tint := BodyTint.make(false, 31)


## The tile's frame-0 body parts in order. The ops act on one matrix in order,
## carried into later parts until op 0x1B: 0x08-0x0A scale an axis and 0x0B all
## three by value / 64; 0x0C-0x0E move along an axis by value − 0x80 (1/64
## tile); 0x10-0x12 turn about an axis by value − 0x80 in 128ths of a turn.
## Animated values use their start. Between ops 0x18 and 0x19 they act on the
## texture matrix instead (texture_motion).
func parts(tile: int, body_frame: int = 0) -> Array[BodyPart]:
	var found: Array[BodyPart] = []
	var body: PackedByteArray = _bodies.get(tile * 16 + body_frame, PackedByteArray())
	var part := BodyPart.new()
	var on_texture := false
	var i := 0
	while i < body.size():
		var op := body[i]
		var value := body[i + 2] if i + 2 < body.size() else 0x80
		if op == OP_TEXTURE_SCALE or op == OP_TEXTURE_MOVE:
			# Only ever used on the texture matrix: tile 9's first part has
			# them without an op 0x18 and spins its texture on the DS (observed).
			on_texture = true
		if on_texture and op >= OP_SCALE_X and op <= OP_TEXTURE_MOVE:
			_record_motion(part.texture_motion, op, body, i, 1.0)
			i += BODY_OP_LENGTHS.get(op, 5)
			continue
		_record_motion(part.motion, op, body, i)
		if op == OP_TEXTURE_MODE:
			on_texture = true
		elif op == OP_POSITION_MODE:
			on_texture = false
		elif op == OP_IDENTITY and on_texture:
			part.texture_motion = BodyMotion.new()
		elif op >= OP_SCALE_X and op <= OP_SCALE_X + 2:
			var by := Vector3.ONE
			by[op - OP_SCALE_X] = value / 64.0
			part.transform = part.transform.scaled_local(by)
		elif op == OP_SCALE:
			part.transform = part.transform.scaled_local(Vector3.ONE * value / 64.0)
		elif op >= OP_MOVE_X and op <= OP_MOVE_X + 2:
			var by := Vector3.ZERO
			by[op - OP_MOVE_X] = (value - 0x80) / 64.0
			part.transform = part.transform.translated_local(by)
		elif op >= OP_ROTATE_X and op <= OP_ROTATE_X + 2:
			var axis := Vector3.ZERO
			axis[op - OP_ROTATE_X] = 1.0
			part.transform = part.transform.rotated_local(axis, TURN_SIGN * (value - 0x80) * TAU / 128.0)
		elif op == OP_TILE and i + 2 < body.size():
			part.tile = body.decode_u16(i + 1)
			part.frame = body[i + 4] if i + 4 < body.size() else 0
		elif op == OP_POLYGON and i + 5 < body.size():
			part.alpha = body[i + 3] / 31.0
			part.front_only = body[i + 1] & 3 == 2
			part.tint = BodyTint.make(body[i + 1] & 0x10 != 0, body[i + 3])
			part.tint.set_channel(
				3,
				body[i + 2] & 0xF,
				body[i + 2] >> 4,
				body[i + 3],
				body[i + 4],
				body[i + 5] * CYCLE_MS_PER_UNIT,
			)
		elif op <= OP_GREY and i + 4 < body.size():
			# 0x00–0x02 one of red, green, blue; 0x03 all three.
			for channel: int in ([0, 1, 2] if op == OP_GREY else [op]):
				part.tint.set_channel(
					channel,
					body[i + 1] & 0xF,
					body[i + 1] >> 4,
					body[i + 2],
					body[i + 3],
					body[i + 4] * CYCLE_MS_PER_UNIT,
				)
		elif op == OP_RESET:
			# Back to the base matrix only: the polygon alpha stays.
			var alpha := part.alpha
			var front_only := part.front_only
			var tint := part.tint
			var texture_motion := part.texture_motion
			part = BodyPart.new()
			part.alpha = alpha
			part.front_only = front_only # and a fresh motion, like the matrix
			part.tint = tint
			part.texture_motion = texture_motion # op 0x1B restores the position matrix only (assumed)
		elif op == OP_MODEL and i + 1 < body.size():
			part.model = body[i + 1] if body[i + 1] < _model_spans.size() else -1
			part.drawn = body[i + 1]
			found.append(part)
			var next := BodyPart.new()
			next.transform = part.transform
			next.tile = part.tile
			next.frame = part.frame
			next.alpha = part.alpha
			next.front_only = part.front_only
			next.motion.steps = part.motion.steps.duplicate() # its own copy: later ops add to it
			next.texture_motion.steps = part.texture_motion.steps.duplicate()
			next.tint = BodyTint.new()
			next.tint.lit = part.tint.lit
			next.tint.channels = part.tint.channels.duplicate()
			part = next
		i += BODY_OP_LENGTHS.get(op, 5)
	return found


## Sprite parts whose texture moves (tile 9: insects crawling on a wall), one
## quad each in the part's own space: upright across its y and up its z (op 0x1C
## 0xFE), with the part's motion and its texture's. Texture coordinates are in
## texels of the stored image, s = 0 at the quad's +y edge and t = 0 at its foot
## (sprites are stored upside down).
func texture_patches(tile: int) -> Array[LevelSurface]:
	var found: Array[LevelSurface] = []
	# The texture last named stays bound across op 0x1B (tile 9's later parts name none).
	var named := Vector2i(tile, 0)
	for part in parts(tile):
		if part.tile >= 0:
			named = Vector2i(part.tile, part.frame)
		if part.drawn != UPRIGHT_SPRITE or not part.texture_motion.is_animated() or not has_tile(named.x):
			continue
		# Tile 9's parts name frame 1, which it lacks; the DS shows frame 0's insects (observed).
		var frame := named.y if has_tile(named.x, named.y) else 0
		var size := Vector2(stored_size(named.x, frame))
		var per_tile := 96.0 if is_cutout(named.x, frame) else 64.0
		var half := size.x / 2.0 / per_tile
		var height := (size.y - 1.0) / per_tile
		var surface := LevelSurface.new()
		surface.tile = named.x
		surface.image = image_for_tile(named.x, frame, true)
		# s runs towards -y: the DS's rings sit where that puts the pivots (observed).
		var corners: Array[Vector3] = [
			Vector3(0, half, 0),
			Vector3(0, -half, 0),
			Vector3(0, -half, height),
			Vector3(0, half, height),
		]
		var texels: Array[Vector2] = [Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(0, size.y)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			surface.positions.append(corners[k])
			surface.uvs.append(texels[k])
		surface.opacity = part.alpha
		surface.motion = part.motion
		surface.texture_motion = part.texture_motion
		found.append(surface)
	return found


## Adds a scale, move or turn op (0x08–0x12, 0x14, 0x15) to `motion` with its value's
## curve: byte 0's low nibble the curve, high nibble the phase, then start,
## end, and the period in units of 32 ms. Moves are `move_factor` per unit:
## 1/64 tile on the geometry, a texel on the texture.
static func _record_motion(
	motion: BodyMotion,
	op: int,
	body: PackedByteArray,
	i: int,
	move_factor := 1.0 / 64.0,
) -> void:
	if op < OP_SCALE_X or op > OP_TEXTURE_MOVE or op == OP_ROTATE_X + 3 or i + 4 >= body.size():
		return
	var curve := body[i + 1] & 0xF
	var phase := body[i + 1] >> 4
	var start := float(body[i + 2])
	var end := float(body[i + 3])
	var cycle := body[i + 4] * CYCLE_MS_PER_UNIT
	if op <= OP_SCALE:
		motion.add_step(BodyMotion.Kind.SCALE, op - OP_SCALE_X, curve, phase, start, end, cycle, 0.0, 1.0 / 64.0)
	elif op < OP_ROTATE_X:
		motion.add_step(BodyMotion.Kind.MOVE, op - OP_MOVE_X, curve, phase, start, end, cycle, -0x80, move_factor)
	elif op <= OP_ROTATE_X + 2:
		motion.add_step(
			BodyMotion.Kind.TURN,
			op - OP_ROTATE_X,
			curve,
			phase,
			start,
			end,
			cycle,
			-0x80,
			TAU / 128.0,
			TURN_SIGN,
		)
	elif op == OP_TEXTURE_SCALE:
		# s and t (all three here: a texture coordinate's third is 0).
		motion.add_step(BodyMotion.Kind.SCALE, 3, curve, phase, start, end, cycle, 0.0, 1.0 / 64.0)
	else:
		motion.add_step(BodyMotion.Kind.MOVE, 3, curve, phase, start, end, cycle, -0x80, move_factor)


## Tile whose texture a model is drawn with: the last op 0x17 tile before the
## op 0x1C naming the model (earlier parts may be sprites with their own
## tiles), else the tile itself.
func skin_for_tile(tile: int) -> int:
	var body: PackedByteArray = _bodies.get(tile * 16, PackedByteArray())
	var named := -1
	var i := 0
	while i < body.size():
		var op := body[i]
		if op == OP_TILE and i + 2 < body.size():
			named = body.decode_u16(i + 1)
		elif op == OP_MODEL and i + 1 < body.size() and body[i + 1] < _model_spans.size():
			break
		i += BODY_OP_LENGTHS.get(op, 5)
	return named if named >= 0 and has_tile(named) else tile


## The tile's model as a surface in tile units centred on (0, 0), standing on
## z = 0, textured with its skin. Null when the tile has no model.
func model_surface(tile: int) -> LevelSurface:
	var model := model_for_tile(tile)
	if model < 0 or model >= _model_spans.size() or _models.is_empty():
		return null
	var span := _model_spans[model]
	var decoded := GxDisplayList.decode(_models, span.x, span.y, { } as Dictionary[int, int])
	if not decoded.ok:
		return null
	var skin := skin_for_tile(tile)
	var surface := LevelSurface.new()
	surface.tile = tile
	var frame := main_frame(tile)
	surface.image = image_for_tile(skin, frame)
	var size := Vector2(allocated_size(skin, frame))
	# Every model part drawn with the skin's main frame (the campfire's spit and meat).
	for part in parts(tile):
		if part.model < 0 or _on_its_own(part) or _part_texture(part, Vector2i(skin, frame)) != Vector2i(skin, frame):
			continue
		surface.opacity = minf(surface.opacity, part.alpha)
		surface.front_only = surface.front_only or part.front_only
		_add_part(surface, part, size)
	return surface


## Model parts drawn with another tile or frame than the main surface (a
## shackle's chains; a lever's handle, a potion's glass):
## one surface per tile, frame and alpha. Frames other than 0 have colour 0
## see-through (our choice).
func model_frame_surfaces(tile: int) -> Array[LevelSurface]:
	var found: Array[LevelSurface] = []
	var skin := skin_for_tile(tile)
	if model_for_tile(tile) < 0:
		return found
	var main := Vector2i(skin, main_frame(tile))
	var by_key: Dictionary[String, LevelSurface] = { }
	for part in parts(tile):
		var texture := _part_texture(part, main)
		if part.model >= 0 and _on_its_own(part) and has_tile(texture.x, texture.y):
			found.append(_moving_surface(part, texture))
			continue
		if part.model < 0 or texture == main or not has_tile(texture.x, texture.y):
			continue
		var key := "%s:%f:%s" % [texture, part.alpha, part.front_only]
		if not by_key.has(key):
			var surface := LevelSurface.new()
			surface.tile = texture.x
			surface.image = image_for_tile(texture.x, texture.y, texture.y != 0)
			surface.opacity = part.alpha
			surface.front_only = part.front_only
			by_key[key] = surface
			found.append(surface)
		_add_part(by_key[key], part, Vector2(allocated_size(texture.x, texture.y)))
	return found


## A part that moves, changes colour or alpha, or has a colour of its own is
## drawn on its own.
static func _on_its_own(part: BodyPart) -> bool:
	return part.motion.is_animated() or not part.tint.is_plain() or part.tint.alpha_animates()


## A model part on its own: its vertices in the part's own space, its motion
## giving the transform (over time, when animated) and its tint the colour.
func _moving_surface(part: BodyPart, texture: Vector2i) -> LevelSurface:
	var surface := LevelSurface.new()
	surface.tile = texture.x
	surface.image = image_for_tile(texture.x, texture.y, texture.y != 0)
	surface.opacity = part.alpha
	surface.front_only = part.front_only
	surface.motion = part.motion
	if not part.tint.is_plain() or part.tint.alpha_animates():
		surface.tint = part.tint
	var local := BodyPart.new()
	local.model = part.model
	local.tint = part.tint
	_add_part(surface, local, Vector2(allocated_size(texture.x, texture.y)))
	return surface


## The skin's frame the tile's first model part names (the wall torch's
## bracket uses frame 1); 0 when none names the skin.
func main_frame(tile: int) -> int:
	var skin := skin_for_tile(tile)
	for part in parts(tile):
		if part.model >= 0 and part.tile == skin and has_tile(skin, part.frame):
			return part.frame
	return 0


## The tile and frame a model part is drawn with; parts naming no tile (or a
## missing one) use the main surface's.
func _part_texture(part: BodyPart, main: Vector2i) -> Vector2i:
	if part.tile < 0 or not has_tile(part.tile):
		return main
	return Vector2i(part.tile, part.frame)


func _add_part(surface: LevelSurface, part: BodyPart, size: Vector2) -> void:
	if part.model >= _model_spans.size():
		return
	var span := _model_spans[part.model]
	var decoded := GxDisplayList.decode(_models, span.x, span.y, { } as Dictionary[int, int])
	if not decoded.ok:
		return
	var batches: Dictionary = decoded.value
	for slot: int in batches:
		var batch: GxDisplayList.Batch = batches[slot]
		for p in batch.positions:
			surface.positions.append(part.transform * p)
		for n in batch.normals:
			surface.normals.append((part.transform.basis * n).normalized() if part.tint.lit else Vector3.ZERO)
		surface.colors.append_array(batch.colors)
		for texel in batch.texels:
			surface.uvs.append(texel / size)


func _body_operand(tile: int, op_wanted: int) -> int:
	var body: PackedByteArray = _bodies.get(tile * 16, PackedByteArray())
	var i := 0
	while i < body.size():
		var op := body[i]
		var length: int = BODY_OP_LENGTHS.get(op, 5)
		if op == op_wanted and i + 1 < body.size():
			if op == OP_MODEL:
				if body[i + 1] < _model_spans.size():
					return body[i + 1]
			elif i + 2 < body.size():
				return body.decode_u16(i + 1)
		i += length
	return -1


## RGBA image of the tile's texture at its allocated size (pixels outside the
## stored area are transparent). Null if the tile has no entry.
func image_for_tile(tile: int, frame: int = 0, force_transparent_zero: bool = false) -> Image:
	var key := tile * 16 + frame
	if not _entries.has(key):
		return null
	var cache_key := "%d:%s" % [key, force_transparent_zero]
	if _cache.has(cache_key):
		return _cache[cache_key]
	var entry: Vector2i = _entries[key]
	var record := _textures[entry.y]
	var raw := Lz10.decompress(_texels.slice(record.start, record.end))
	if not raw.ok:
		return null
	var palette := _palette(entry.x)
	# Pure magenta as colour 0 is the transparency key even without the flag
	# (docs/formats/ds-textures.md, "Transparency").
	var magenta_key := not palette.is_empty() and palette[0] == Color8(255, 0, 255)
	var transparent_zero := record.transparent_zero or force_transparent_zero or magenta_key
	# Each stored value's pixel, worked out once: a texture has far more pixels than values.
	var is_nibbles := record.format == FORMAT_16
	var swatch := Image.create_empty(16 if is_nibbles else 256, 1, false, Image.FORMAT_RGBA8)
	for value in swatch.get_width():
		var index := value
		var alpha := 1.0
		match record.format:
			FORMAT_A3I5:
				index = value & 0x1F
				alpha = (value >> 5) / 7.0
			FORMAT_A5I3:
				index = value & 0x07
				alpha = (value >> 3) / 31.0
		# The alpha formats carry their own alpha; colour 0 is not a key there.
		if transparent_zero and index == 0 and record.format != FORMAT_A3I5 and record.format != FORMAT_A5I3:
			alpha = 0.0
		var color: Color = palette[index] if index < palette.size() else Color.MAGENTA
		color.a = alpha
		swatch.set_pixel(value, 0, color)
	var pixel_of := swatch.get_data().to_int32_array()
	var pixels := PackedInt32Array()
	pixels.resize(record.alloc_size.x * record.alloc_size.y)
	var data := raw.data
	for y in record.size.y:
		var from := y * record.size.x
		var to := y * record.alloc_size.x
		for x in record.size.x:
			var i := from + x
			pixels[to + x] = pixel_of[(data[i >> 1] >> (4 * (i & 1))) & 0xF if is_nibbles else data[i]]
	var image := Image.create_from_data(
		record.alloc_size.x,
		record.alloc_size.y,
		false,
		Image.FORMAT_RGBA8,
		pixels.to_byte_array(),
	)
	_cache[cache_key] = image
	return image


func _palette(index: int) -> PackedColorArray:
	var span := _palette_spans[index]
	var colors := PackedColorArray()
	for at in range(span.x, span.y, 2):
		var c := _palette_data.decode_u16(at)
		colors.append(Color8(_expand(c & 31), _expand((c >> 5) & 31), _expand((c >> 10) & 31)))
	return colors


static func _expand(five_bits: int) -> int:
	return (five_bits << 3) | (five_bits >> 2)
