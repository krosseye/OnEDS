class_name GxDisplayList
extends RefCounted
## Decodes DS geometry-engine display lists into textured quads.
## Implements the command subset in docs/formats/ds-geometry.md.

## Parameter word counts per command (docs/formats/ds-geometry.md).
const PARAMS: Dictionary[int, int] = {
	0x00: 0,
	0x1B: 3,
	0x1C: 3,
	0x20: 1,
	0x21: 1,
	0x22: 1,
	0x24: 1,
	0x29: 1,
	0x2A: 1,
	0x2B: 1,
	0x40: 1,
	0x41: 0,
}
const QUADS := 1


## Quads grouped by material slot. Positions are in tiles (x east, y south,
## z up); texture coordinates in texels; colours 0..1.
class Batch:
	var positions := PackedVector3Array()
	var texels := PackedVector2Array()
	var colors := PackedColorArray()
	## Unit normals in model space (0x21; zero before the first).
	var normals := PackedVector3Array()
	## Lowest polygon alpha seen (0..1); below 1 means translucent quads.
	var min_alpha := 1.0


## `materials` maps the byte offset (within `bytes`) of a texture-image
## parameter word to a material slot. Returns DecodeResult whose value is
## Dictionary[int, Batch] keyed by slot.
static func decode(bytes: PackedByteArray, start: int, end: int, materials: Dictionary[int, int]) -> DecodeResult:
	var batches: Dictionary[int, Batch] = { }
	var translation := Vector3.ZERO
	var color := Color.WHITE
	var normal := Vector3.ZERO
	var texel := Vector2.ZERO
	var alpha := 1.0
	var slot := -1
	var primitive := -1
	var pending: Array[Array] = []
	var pos := start
	while pos + 4 <= end:
		var packed := bytes.decode_u32(pos)
		pos += 4
		for i in 4:
			var command := (packed >> (8 * i)) & 0xFF
			if command == 0:
				continue
			if not PARAMS.has(command):
				return DecodeResult.failure("display list: unsupported command 0x%02X at %d" % [command, pos])
			var count: int = PARAMS[command]
			if pos + 4 * count > end:
				return DecodeResult.failure("display list: parameters run past the end at %d" % pos)
			var p := bytes.decode_u32(pos) if count > 0 else 0
			match command:
				0x1C:
					translation = Vector3(
						_fixed(bytes.decode_u32(pos), 32, 12),
						_fixed(bytes.decode_u32(pos + 4), 32, 12),
						_fixed(bytes.decode_u32(pos + 8), 32, 12),
					)
				0x20:
					color = Color((p & 31) / 31.0, ((p >> 5) & 31) / 31.0, ((p >> 10) & 31) / 31.0)
				0x21:
					normal = Vector3(_fixed(p, 10, 9), _fixed(p >> 10, 10, 9), _fixed(p >> 20, 10, 9))
				0x22:
					texel = Vector2(_fixed(p, 16, 4), _fixed(p >> 16, 16, 4))
				0x24:
					var vertex := Vector3(_fixed(p, 10, 6), _fixed(p >> 10, 10, 6), _fixed(p >> 20, 10, 6))
					pending.append([vertex + translation, texel, color, normal])
					if primitive == QUADS and pending.size() == 4:
						_emit_quad(batches, slot, pending, alpha)
						pending.clear()
				0x29:
					alpha = ((p >> 16) & 31) / 31.0
				0x2A:
					slot = materials.get(pos, slot)
				0x40:
					primitive = p & 3
					pending.clear()
					if primitive != QUADS:
						return DecodeResult.failure("display list: primitive type %d not supported" % primitive)
				0x41:
					pending.clear()
			pos += 4 * count
	return DecodeResult.success_value(batches)


static func _emit_quad(batches: Dictionary[int, Batch], slot: int, quad: Array[Array], alpha: float) -> void:
	if not batches.has(slot):
		batches[slot] = Batch.new()
	var batch: Batch = batches[slot]
	batch.min_alpha = minf(batch.min_alpha, alpha)
	for i: int in [0, 1, 2, 0, 2, 3]:
		var corner := quad[i]
		var position: Vector3 = corner[0]
		var texel: Vector2 = corner[1]
		var colour: Color = corner[2]
		var normal: Vector3 = corner[3]
		batch.positions.append(position)
		batch.texels.append(texel)
		batch.colors.append(colour)
		batch.normals.append(normal)


## Sign-extends the low `bits` of `value` and divides by 2^fraction.
static func _fixed(value: int, bits: int, fraction: int) -> float:
	var v := value & ((1 << bits) - 1)
	if v >> (bits - 1):
		v -= 1 << bits
	return float(v) / float(1 << fraction)
