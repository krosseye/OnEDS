class_name DsSoundCues
extends RefCounted
## Audio cue references in the DS ARM9 (docs/formats/ds-sounds.md).

const ARM9_HASH := "8e29f3bc68f1a8c002e2b5d767bbf626b71a20520057cf30f9477ad75feceea7"
const FAMILY_TABLE_POINTER := 0x0202DE5C
const FAMILY_SLOTS := 12
const ATTACK_SLOT := 4
const REACTION_SLOT := 6

const WEAPON_ATTACKS: PackedInt32Array = [
	0x0201E69C,
	0x0201E7C4,
	0x0201E808,
	0x0201E844,
	0x0201E888,
	0x0201E888,
	0x0201E888,
	0x0201E8B0,
	0x0201E8D8,
	0x0201E900,
]
const WEAPON_BREAKS: Dictionary[int, int] = { 1: 0x0201E7BC, 2: 0x0201E800, 3: 0x0201E83C }
const SPELL_CASTS: PackedInt32Array = [0x0201D954, 0x0201D918, 0x0201D8DC, 0x0201D998]
const PICKUPS_BY_KIND: Dictionary[int, int] = { 0: 0x02024DF8, 3: 0x020251B0, 4: 0x02024F68, 5: 0x02025084 }


static func read(arm9: PackedByteArray, load_address: int) -> DecodeResult:
	if ReleaseCheck.arm9_layout(arm9) != ARM9_HASH:
		return DecodeResult.failure("sound cues: unknown ARM9 payload")
	var pointer := FAMILY_TABLE_POINTER - load_address
	if pointer < 0 or pointer + 4 > arm9.size():
		return DecodeResult.failure("sound cues: family table pointer outside the payload")
	var table := arm9.decode_u32(pointer) - load_address
	if table < 0 or table + DsAttackRecords.FAMILIES * FAMILY_SLOTS * 2 > arm9.size():
		return DecodeResult.failure("sound cues: family table outside the payload")

	var cues := SoundCueData.new()
	cues.title_music = _operand(arm9, load_address, 0x0201B448)
	cues.player_hurt = _operand(arm9, load_address, 0x0203D0DC)
	cues.monster_defeated = _operand(arm9, load_address, 0x02025ED0)
	cues.corpse_gibbed_by_family[15] = _operand(arm9, load_address, 0x02025EB4)
	cues.pickup_default = _operand(arm9, load_address, 0x0201AC4C)
	cues.block_slide = _operand(arm9, load_address, 0x020510C8)
	cues.step = _operand(arm9, load_address, 0x02015D74)
	cues.step_in_water = _operand(arm9, load_address, 0x02015D24)
	cues.step_hasted = _operand(arm9, load_address, 0x02015D58)
	cues.drink = _operand(arm9, load_address, 0x0203DA54)
	cues.drink_kit = _operand(arm9, load_address, 0x0203DA20)
	cues.drink_ale = _operand(arm9, load_address, 0x0203D9F4)
	cues.ring_worn = _operand(arm9, load_address, 0x0203FC60)
	cues.menu_select = _operand(arm9, load_address, 0x02062AFC)
	cues.menu_cursor = _operand(arm9, load_address, 0x0205EAF0)
	cues.map_open = _operand(arm9, load_address, 0x02062A80)
	cues.notice_party = _operand(arm9, load_address, 0x0201AC20)
	cues.notice = _operand(arm9, load_address, 0x0201AC78)
	cues.help_page = _operand(arm9, load_address, 0x0201AC4C)
	# The rune prompt: sounds, then each wait as two added immediates.
	cues.rune_symbol = _operand(arm9, load_address, 0x02017040)
	cues.sconce_out = _operand(arm9, load_address, 0x02017A40)
	cues.code_right = _operand(arm9, load_address, 0x02017198)
	cues.code_wrong = _operand(arm9, load_address, 0x020171C4)
	cues.code_right_ms = _sum(arm9, load_address, [0x0201717C, 0x02017180])
	cues.code_wrong_ms = _sum(arm9, load_address, [0x020171A8, 0x020171AC])
	cues.spell_chosen = _operand(arm9, load_address, 0x020692BC)
	cues.spell_wrong = _operand(arm9, load_address, 0x020692FC)
	cues.spell_rune = _operand(arm9, load_address, 0x02069364)
	cues.spell_ready = _operand(arm9, load_address, 0x020693A4)
	for spell in SPELL_CASTS.size():
		cues.spell_casts[spell] = _operand(arm9, load_address, SPELL_CASTS[spell])
	cues.secret_discovery = PackedInt32Array(
		[_operand(arm9, load_address, 0x020513CC), _operand(arm9, load_address, 0x020513EC)]
	)
	for weapon in WEAPON_ATTACKS.size():
		cues.weapon_attacks[weapon] = _operand(arm9, load_address, WEAPON_ATTACKS[weapon])
	for weapon: int in WEAPON_BREAKS:
		cues.weapon_breaks[weapon] = _operand(arm9, load_address, WEAPON_BREAKS[weapon])
	for kind: int in PICKUPS_BY_KIND:
		cues.pickups_by_kind[kind] = _operand(arm9, load_address, PICKUPS_BY_KIND[kind])
	var ordinary_potion := _operand(arm9, load_address, 0x02024DD0)
	var ordinary_limit := _operand(arm9, load_address, 0x02024DAC, DsItemRules.CMP)
	var special_index := _operand(arm9, load_address, 0x02024D74, DsItemRules.CMP)
	for index in ordinary_limit:
		cues.pickups_by_key[LevelData.item_key(0, index)] = ordinary_potion
	if special_index >= 0:
		cues.pickups_by_key[LevelData.item_key(0, special_index)] = _operand(arm9, load_address, 0x02024D98)
	for family in DsAttackRecords.FAMILIES:
		var row := table + family * FAMILY_SLOTS * 2
		var attack := arm9.decode_u16(row + ATTACK_SLOT * 2)
		var reaction := arm9.decode_u16(row + REACTION_SLOT * 2)
		if attack > 0:
			cues.monster_attacks[family] = attack
		if reaction > 0:
			cues.monster_hit[family] = reaction
	return DecodeResult.success_value(cues)


## The sum of the ADD immediates at `addresses`; -1 when one is not an ADD.
static func _sum(arm9: PackedByteArray, load_address: int, addresses: Array) -> int:
	var total := 0
	for address: int in addresses:
		var part := _operand(arm9, load_address, address, DsItemRules.ADD)
		if part < 0:
			return -1
		total += part
	return total


static func _operand(arm9: PackedByteArray, load_address: int, address: int, opcode := DsItemRules.MOV) -> int:
	var offset := address - load_address
	if offset < 0 or offset + 4 > arm9.size():
		return -1
	return DsItemRules.immediate(arm9.decode_u32(offset), opcode)
