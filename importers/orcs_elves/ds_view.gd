class_name DsView
extends RefCounted
## Reads the 3D view's projection out of the DS ARM9 code: the vertical field
## of view and the screen's aspect.

## The perspective call's argument instructions per ARM9 payload SHA-256: the
## sine literal load, the move and reverse-subtract giving the cosine, and the
## aspect literal load.
const KNOWN_CODE: Dictionary[String, Dictionary] = {
	"8e29f3bc68f1a8c002e2b5d767bbf626b71a20520057cf30f9477ad75feceea7": {
		"sin": 0x02047A1C,
		"one": 0x02047A08,
		"cos": 0x02047A24,
		"aspect": 0x02047A20,
	},
}
const MOV := 0xD
const RSB := 0x3


## Vector2(vertical field of view in degrees, aspect width / height).
static func read(arm9: PackedByteArray, load_address: int) -> DecodeResult:
	var code: Dictionary = KNOWN_CODE.get(ReleaseCheck.arm9_layout(arm9), { })
	if code.is_empty():
		return DecodeResult.failure("view: unknown ARM9 payload")
	var sine_at: int = code["sin"]
	var aspect_at: int = code["aspect"]
	var one_at: int = code["one"]
	var cosine_at: int = code["cos"]
	var sine := _literal(arm9, load_address, sine_at)
	var aspect := _literal(arm9, load_address, aspect_at)
	var one := DsItemRules.immediate(_word(arm9, load_address, one_at), MOV)
	var cosine := DsItemRules.immediate(_word(arm9, load_address, cosine_at), RSB)
	if sine <= 0 or aspect <= 0 or one < 0 or cosine <= one:
		return DecodeResult.failure("view: unexpected instructions at the perspective call")
	return DecodeResult.success_value(Vector2(rad_to_deg(2.0 * atan2(sine, cosine - one)), aspect / 4096.0))


static func _word(arm9: PackedByteArray, load_address: int, address: int) -> int:
	var offset := address - load_address
	return arm9.decode_u32(offset) if offset >= 0 and offset + 4 <= arm9.size() else 0


## The word an `ldr rX, [pc, #offset]` at `address` loads, or -1.
static func _literal(arm9: PackedByteArray, load_address: int, address: int) -> int:
	var word := _word(arm9, load_address, address)
	if word & 0x0F7F0000 != 0x051F0000:
		return -1
	var offset := word & 0xFFF
	return _word(arm9, load_address, address + 8 + (offset if word & 0x800000 else -offset))
