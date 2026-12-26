class_name DsMonsterSizes
extends RefCounted
## Reads monster sprite sizes out of the DS ARM9 spawn code.

## Where the size cases live, per ARM9 payload SHA-256.
const KNOWN_CODE: Dictionary[String, Vector2i] = {
	"8e29f3bc68f1a8c002e2b5d767bbf626b71a20520057cf30f9477ad75feceea7": Vector2i(0x0202434C, 0x02024444),
}
const SIZE_FIELD := 0x15
const RANK_FIELD := 0x10
## Size at which a monster's texture is drawn 96 texels per tile (hypothesis).
const UNIT := 64
const TEXELS_AT_UNIT := 96.0


## Sizes found in the code: a default and the cases that change it.
class Sizes:
	var default_size := UNIT
	## Vector3i(family, rank or -1 for every rank, size), in code order.
	var cases: Array[Vector3i] = []


	func size_for(family: int, rank: int) -> int:
		var written := written_size(family, rank)
		return written if written > 0 else default_size


	## The size the spawn code writes for this monster; 0 when no case matches.
	func written_size(family: int, rank: int) -> int:
		for c in cases:
			if c.x == family and (c.y < 0 or c.y == rank):
				return c.z
		return 0


	## Texels per tile to draw a monster's sprite with.
	func texels_per_tile(family: int, rank: int) -> float:
		return TEXELS_AT_UNIT * UNIT / maxf(size_for(family, rank), 1.0)


static func read(arm9: PackedByteArray, load_address: int) -> DecodeResult:
	var code: Vector2i = KNOWN_CODE.get(ReleaseCheck.arm9_layout(arm9), Vector2i.ZERO)
	if code == Vector2i.ZERO:
		return DecodeResult.failure("monster sizes: unknown ARM9 payload")
	return read_range(arm9, load_address, code.x, code.y)


## The walk described in the format doc, over [start, end).
static func read_range(arm9: PackedByteArray, load_address: int, start: int, end: int) -> DecodeResult:
	if start < load_address or end - load_address > arm9.size():
		return DecodeResult.failure("monster sizes: range outside the payload")
	var sizes := Sizes.new()
	var family := -1
	var rank_zero := false
	var value := -1
	var loaded := false
	var default_found := false
	for address in range(start, end, 4):
		var w := arm9.decode_u32(address - load_address)
		var op := (w >> 20) & 0xFF
		if op == 0x35 and (w >> 16) & 0xF == 2: # compare r2: the next family
			family = _immediate(w)
			rank_zero = false
			value = -1
		elif op == 0x1D and (w & 0xF0) == 0xF0 and ((w >> 4) & 0xF0 | w & 0xF) == RANK_FIELD:
			rank_zero = true # load signed halfword at 0x10: the rank test
		elif op == 0x3A: # move immediate
			value = _immediate(w)
		elif op == 0x5C and w & 0xFFF == SIZE_FIELD and value >= 0 and family >= 0:
			sizes.cases.append(Vector3i(family, 0 if rank_zero else -1, value))
		elif op == 0x5D and w & 0xFFF == SIZE_FIELD:
			loaded = true
		elif op == 0x35 and loaded and not default_found:
			sizes.default_size = _immediate(w)
			default_found = true
	if sizes.cases.is_empty() or not default_found:
		return DecodeResult.failure("monster sizes: no cases found")
	return DecodeResult.success_value(sizes)


static func _immediate(w: int) -> int:
	var rotate := ((w >> 8) & 0xF) * 2
	var value := w & 0xFF
	return ((value >> rotate) | (value << (32 - rotate))) & 0xFFFFFFFF if rotate else value
