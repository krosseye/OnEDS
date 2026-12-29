class_name DsAttackRecords
extends RefCounted
## Reads attack records and each monster family's attacks out of the DS ARM9
## payload.

const RECORD_SIZE := 36
const FAMILIES := 22
const BYTES_PER_TIER := 3
## The wand's spells have a table of their own; here they follow the last record.
const FIRST_SPELL := 57
const SPELLS := 4

const KNOWN_CODE: Dictionary[String, Dictionary] = {
	"8e29f3bc68f1a8c002e2b5d767bbf626b71a20520057cf30f9477ad75feceea7": {
		"start": 0x0201BE94,
		"end": 0x0201D560,
		"initialiser": 0x02024104,
		"table_offset": 0xC8,
		"family_attacks": 0x0206B138,
		"spells_start": 0x020696A4,
		"spells_end": 0x0206982C,
		"spells": 0x02093C38,
		"runes": 0x0206BD1E,
	},
}

const _SLOTS: Array[int] = [0x00, 0x04, 0x08, 0x0C, 0x10, 0x14, 0x18, 0x1C]


## Returns DecodeResult whose value is Dictionary[int, AttackRecord] by number.
static func read(arm9: PackedByteArray, load_address: int) -> DecodeResult:
	var code: Dictionary = KNOWN_CODE.get(ReleaseCheck.arm9_layout(arm9), { })
	if code.is_empty():
		return DecodeResult.failure("attack records: unknown ARM9 payload")
	var start: int = code["start"]
	var end: int = code["end"]
	var initialiser: int = code["initialiser"]
	var table_offset: int = code["table_offset"]
	var result := read_range(arm9, load_address, start, end, initialiser, table_offset)
	if not result.ok:
		return result
	start = code["spells_start"]
	end = code["spells_end"]
	table_offset = code["spells"]
	var spells := read_range(arm9, load_address, start, end, initialiser, table_offset, FIRST_SPELL)
	if not spells.ok:
		return spells
	var records: Dictionary[int, AttackRecord] = result.value
	var spell_records: Dictionary[int, AttackRecord] = spells.value
	var runes: int = code["runes"]
	for spell in SPELLS:
		var at := runes - load_address + spell * RECORD_SIZE
		if not spell_records.has(FIRST_SPELL + spell) or at < 0 or at + 4 > arm9.size():
			return DecodeResult.failure("attack records: spell %d is missing" % spell)
		spell_records[FIRST_SPELL + spell].runes = arm9.slice(at, at + 4)
	records.merge(spell_records)
	return DecodeResult.success_value(records)


static func read_range(
	arm9: PackedByteArray,
	load_address: int,
	start: int,
	end: int,
	initialiser: int,
	table_offset: int,
	first_number := 0,
) -> DecodeResult:
	var walked := ArmConstantCalls.walk(arm9, load_address, start, end, initialiser)
	if not walked.ok:
		return walked
	var records: Dictionary[int, AttackRecord] = { }
	for found: ArmConstantCalls.Call in walked.value:
		var v := found.values(_SLOTS)
		if v.is_empty():
			return DecodeResult.failure("attack records: call at 0x%08X has unknown values" % found.address)
		var offset: int = v[0] - table_offset
		if offset < 0 or offset % RECORD_SIZE != 0:
			return DecodeResult.failure("attack records: call at 0x%08X is not on a record" % found.address)
		var record := AttackRecord.new()
		record.number = first_number + offset / RECORD_SIZE
		record.min_damage = v[1]
		record.max_damage = v[2]
		record.min_range = v[3] & 0xFF
		record.max_range = v[4] & 0xFF
		record.hit_value = v[5]
		record.ammo_kind = v[6]
		record.ammo_per_attack = v[7]
		record.protection_scale = v[8]
		record.attack_class = v[9] & 0xFF
		record.strikes = v[10] & 0xFF
		record.unknown_1e = v[11] & 0xFF
		records[record.number] = record
	if records.is_empty():
		return DecodeResult.failure("attack records: none found")
	return DecodeResult.success_value(records)


## Each family and tier's two attack numbers and the value beside them.
## Returns DecodeResult whose value is Dictionary[int, PackedInt32Array]
## keyed by DsMonsterStats.key(family, tier): [first, second, value].
static func read_family_attacks(arm9: PackedByteArray, load_address: int) -> DecodeResult:
	var code: Dictionary = KNOWN_CODE.get(ReleaseCheck.arm9_layout(arm9), { })
	if code.is_empty():
		return DecodeResult.failure("family attacks: unknown ARM9 payload")
	var table_address: int = code["family_attacks"]
	return family_attacks_at(arm9, table_address - load_address)


static func family_attacks_at(arm9: PackedByteArray, offset: int) -> DecodeResult:
	var size := FAMILIES * DsMonsterStats.TIERS * BYTES_PER_TIER
	if offset < 0 or offset + size > arm9.size():
		return DecodeResult.failure("family attacks: table outside the ARM9 payload")
	var table: Dictionary[int, PackedInt32Array] = { }
	for family in FAMILIES:
		for tier in DsMonsterStats.TIERS:
			var at := offset + DsMonsterStats.key(family, tier) * BYTES_PER_TIER
			table[DsMonsterStats.key(family, tier)] = PackedInt32Array([arm9[at], arm9[at + 1], arm9[at + 2]])
	return DecodeResult.success_value(table)


## Puts each family's attacks on its stats (non-zero attack numbers only).
static func attach(stats: Dictionary[int, CombatStats], family_attacks: Dictionary[int, PackedInt32Array]) -> void:
	for key: int in stats:
		var entry: PackedInt32Array = family_attacks.get(key, PackedInt32Array())
		if entry.size() < 3:
			continue
		var attacks := PackedInt32Array()
		for n: int in [entry[0], entry[1]]:
			if n != 0:
				attacks.append(n)
		stats[key].attacks = attacks
		stats[key].attack_value = entry[2]
