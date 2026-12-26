class_name DsMonsterStats
extends RefCounted
## Reads ordinary monster stats out of the DS ARM9 start-up code.

const RECORD_STRIDE := 24
const TIERS := 3

## Where the stat set-up code lives, per ARM9 payload SHA-256.
const KNOWN_CODE: Dictionary[String, Dictionary] = {
	"8e29f3bc68f1a8c002e2b5d767bbf626b71a20520057cf30f9477ad75feceea7": {
		"start": 0x0201BE94,
		"end": 0x0201D560,
		"initialiser": 0x02023268,
	},
}

const _SLOTS: Array[int] = [0, 4]


## Key for a family and tier, as used by the returned dictionary.
static func key(family: int, tier: int) -> int:
	return family * TIERS + tier


## Stats from the player's ARM9 payload. `load_address` comes from the cartridge
## header. Returns DecodeResult whose value is Dictionary[int, CombatStats]
## keyed by key(family, tier).
static func read(arm9: PackedByteArray, load_address: int) -> DecodeResult:
	var code: Dictionary = KNOWN_CODE.get(ReleaseCheck.arm9_layout(arm9), { })
	if code.is_empty():
		return DecodeResult.failure("monster stats: unknown ARM9 payload")
	var start: int = code["start"]
	var end: int = code["end"]
	var initialiser: int = code["initialiser"]
	return read_range(arm9, load_address, start, end, initialiser)


## The walk described in the format doc, over [start, end).
static func read_range(
	arm9: PackedByteArray,
	load_address: int,
	start: int,
	end: int,
	initialiser: int,
) -> DecodeResult:
	var walked := ArmConstantCalls.walk(arm9, load_address, start, end, initialiser)
	if not walked.ok:
		return walked
	var first_block := -1
	var table: Dictionary[int, CombatStats] = { }
	for found: ArmConstantCalls.Call in walked.value:
		var values := found.values(_SLOTS)
		if values.is_empty():
			return DecodeResult.failure("monster stats: call at 0x%08X has unknown values" % found.address)
		if first_block < 0:
			first_block = values[0]
		var family: int = values[1]
		var tier := (values[0] - first_block) / RECORD_STRIDE - family * TIERS
		if tier < 0 or tier >= TIERS:
			return DecodeResult.failure("monster stats: call at 0x%08X gives tier %d" % [found.address, tier])
		var stats := CombatStats.make(values[2], values[3] & 0xFF, values[4] & 0xFF, values[5] & 0xFF)
		stats.family = family
		stats.tier = tier
		table[key(family, tier)] = stats
	if table.is_empty():
		return DecodeResult.failure("monster stats: no records found")
	return DecodeResult.success_value(table)
