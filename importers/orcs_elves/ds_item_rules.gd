class_name DsItemRules
extends RefCounted
## Reads the numbers of the pickup and monster-drop rules out of the DS ARM9
## code: food healing, drop chances, coin amounts and dropped sprites.
## OeItemRules applies them.

const MOV := 0xD
const CMP := 0xA
const ADD := 0x4
const ORR := 0xC
const SUB := 0x2
const TST := 0x8
## Full-recharge map is stored as an internal level ID.
const LEVEL_ID_BASE := 6000
const LITERAL := -1
const SHOP_ADDRESS := 0x0206BADC
const SHOP_RECORD_SIZE := 16
const SHOP_GROUP_ENDS := [11, 15, 19, 31]
const ARMOUR_ADDRESS := 0x0206B200
const ARMOUR_TIERS := 4

## Instruction addresses per ARM9 payload SHA-256. Each entry:
## name -> [address, expected opcode].
const KNOWN_CODE: Dictionary[String, Dictionary] = {
	"8e29f3bc68f1a8c002e2b5d767bbf626b71a20520057cf30f9477ad75feceea7": {
		"meat_heal": [0x02025028, MOV],
		"roast_heal": [0x0202502C, MOV],
		"f1_none_below": [0x02026B88, CMP],
		"f1_base_2": [0x02026BE8, ADD],
		"f1_base_1": [0x02026C34, ADD],
		"f1_base_0": [0x02026C70, ADD],
		"f1_sprite": [0x02026CA4, MOV],
		"f2_none_below": [0x02026E60, CMP],
		"f2_potion_below": [0x02026EAC, CMP],
		"f2_large": [0x02026F28, MOV],
		"f2_small": [0x02026F58, MOV],
		"f2_base_2": [0x02026FA8, ADD],
		"f2_base_1": [0x02026FF4, ADD],
		"f2_base_0": [0x02027038, ADD],
		"f2_sprite": [0x02027064, MOV],
		"f7_none_below": [0x02026D08, CMP],
		"f7_sprite": [0x02026D40, MOV],
		"f8_none_below": [0x02026D84, CMP],
		"f8_large": [0x02026DE4, MOV],
		"f8_small": [0x02026DF0, MOV],
		"f16_sprite": [0x020270D0, MOV],
		"f17_sprite": [0x02027108, MOV],
		"f18_sprite": [0x02027098, MOV],
		"f20_sprite": [0x0202713C, MOV],
		"potion_heal_0": [0x0203D638, MOV],
		"potion_heal_1": [0x0203D650, MOV],
		"kit_repair": [0x0203D9C8, MOV],
		"regeneration_ring": [0x0203BF08, CMP],
		"regeneration_heal": [0x0203BF14, MOV],
		"quick_large_above": [0x02017FE8, CMP],
		"p2_kind": [0x0203D668, MOV],
		"p2_amount": [0x0203D66C, MOV],
		"p2_turns": [0x0203D670, MOV],
		"p3_kind": [0x0203D690, MOV],
		"p3_amount": [0x0203D694, MOV],
		"p3_turns": [0x0203D698, MOV],
		"p4_kind": [0x0203D6B8, MOV],
		"p4_amount": [0x0203D6BC, MOV],
		"p4_turns": [0x0203D6C0, MOV],
		"ale_heal": [0x0203D708, MOV],
		"ale_kind": [0x0203D750, MOV],
		"p16_turns": [0x0203D724, MOV],
		"p16_amount": [0x0203D728, MOV],
		"p17_amount": [0x0203D738, MOV],
		"ale_turns": [0x0203D740, MOV],
		"p18_amount": [0x0203D744, MOV],
		"p7_kind": [0x0203D6E0, MOV],
		"p7_amount": [0x0203D6E4, MOV],
		"p7_turns": [0x0203D6E8, MOV],
		"p8_heal": [0x0203D804, MOV],
		"p8_kind_0": [0x0203D81C, MOV],
		"p8_amount_0": [0x0203D820, MOV],
		"p8_turns_0": [0x0203D824, MOV],
		"p8_kind_1": [0x0203D838, MOV],
		"p8_amount_1": [0x0203D83C, MOV],
		"p8_turns_1": [0x0203D840, MOV],
		"p8_kind_2": [0x0203D854, MOV],
		"p8_amount_2": [0x0203D858, MOV],
		"p8_turns_2": [0x0203D85C, MOV],
		"p9_kind": [0x0203D924, MOV],
		"p9_amount": [0x0203D928, MOV],
		"p9_turns": [0x0203D92C, MOV],
		"p10_kind": [0x0203D95C, MOV],
		"sconce_subtype": [0x020179B0, CMP],
		"sconce_out_frame": [0x020179FC, ORR],
		"flee_family": [0x020258E8, CMP],
		"flee_notice": [0x020259B0, MOV],
		"flee_tile_y": [0x020259DC, MOV],
		"boss_death_families": [0x02026454, TST],
		"boss_death_tile_y": [0x02026468, MOV],
		"p11_kind": [0x0203D988, MOV],
		"p11_amount": [0x0203D98C, MOV],
		"p11_turns": [0x0203D990, MOV],
		"haste_kind": [0x0203D8A0, MOV],
		"haste_turns": [0x0203D8A4, MOV],
		"remedy_above": [0x0203D8BC, CMP],
		"remedy_kind": [0x0203D908, MOV],
		"remedy_turns": [0x0203D90C, MOV],
		"crystal_health": [0x0205131C, MOV],
		"crystal_charge": [0x020512B0, MOV],
		"crystal_capacity": [0x0203F744, ADD],
		"capacity_step": [0x0203F738, MOV],
		"crystal_refill_map_id": [0x0203F778, LITERAL],
		"crystal_full_notice": [0x020512F0, MOV],
		"crystal_heal_notice": [0x0203CB58, MOV],
		"crystal_sound": [0x0205135C, MOV],
		"poison_class": [0x02020258, CMP],
		"poison_kind": [0x020202F0, MOV],
		"poison_less": [0x020202F4, SUB],
		"poison_turns": [0x020202F8, MOV],
		"poison_refresh": [0x020202D8, MOV],
		"poison_notice": [0x0202030C, MOV],
		"poison_resisted": [0x020202B8, MOV],
		"poison_damage_notice": [0x0203BDB8, MOV],
		"drain_class": [0x02020328, CMP],
		"drain_kind": [0x02020358, MOV],
		"drain_less": [0x0202035C, SUB],
		"drain_turns": [0x02020360, MOV],
		"drain_notice": [0x02020424, MOV],
		"drain_resisted": [0x02020344, MOV],
		"drain_grow_below": [0x0202039C, ADD],
		"drain_grow": [0x020203B8, ADD],
	},
}


static func read(arm9: PackedByteArray, load_address: int) -> DecodeResult:
	var code: Dictionary = KNOWN_CODE.get(ReleaseCheck.arm9_layout(arm9), { })
	if code.is_empty():
		return DecodeResult.failure("item rules: unknown ARM9 payload")
	var v: Dictionary[String, int] = { }
	for name: String in code:
		var address: int = code[name][0]
		var offset := address - load_address
		if offset < 0 or offset + 4 > arm9.size():
			return DecodeResult.failure("item rules: %s outside the payload" % name)
		var word := arm9.decode_u32(offset)
		var opcode: int = code[name][1]
		var value := word if opcode == LITERAL else immediate(word, opcode)
		if value < 0:
			return DecodeResult.failure("item rules: unexpected instruction for %s" % name)
		v[name] = value
	var rules := ItemRuleData.new()
	var armour_offset := ARMOUR_ADDRESS - load_address
	if armour_offset < 0 or armour_offset + ARMOUR_TIERS * 4 > arm9.size():
		return DecodeResult.failure("item rules: armour table outside the payload")
	for tier in ARMOUR_TIERS:
		var at := armour_offset + tier * 4
		var armour := ItemRuleData.ArmourTier.new()
		armour.protection = arm9.decode_u16(at)
		armour.capacity = arm9.decode_u16(at + 2)
		rules.armour_tiers.append(armour)
	rules.kit_repair = v["kit_repair"]
	rules.regeneration_ring = v["regeneration_ring"]
	rules.regeneration_heal = v["regeneration_heal"]
	rules.invisibility = v["p10_kind"]
	rules.sconce_subtype = v["sconce_subtype"]
	rules.sconce_out_frame = v["sconce_out_frame"] >> 8 # the frame field is bits 8–11
	rules.flee_family = v["flee_family"]
	rules.flee_notice = v["flee_notice"]
	rules.flee_tile_y = v["flee_tile_y"]
	rules.boss_death_families = v["boss_death_families"]
	rules.boss_death_tile_y = v["boss_death_tile_y"]
	rules.food_heal = { 1: v["meat_heal"], 0: v["roast_heal"] }
	rules.potion_heal = { 0: v["potion_heal_0"], 1: v["potion_heal_1"] }
	rules.quick_large_above = v["quick_large_above"]
	for index: int in [2, 3, 4, 7, 9, 11]:
		rules.potion_effects[index] = PackedInt32Array(
			[v["p%d_kind" % index], v["p%d_amount" % index], v["p%d_turns" % index]]
		)
	var champion := PackedInt32Array()
	for i in 3:
		champion.append_array([v["p8_kind_%d" % i], v["p8_amount_%d" % i], v["p8_turns_%d" % i]])
	rules.potion_effects[8] = champion
	rules.effect_heal = { 8: v["p8_heal"], 16: v["ale_heal"], 17: v["ale_heal"], 18: v["ale_heal"] }
	rules.haste = PackedInt32Array([v["haste_kind"], v["haste_turns"]])
	rules.remedy = PackedInt32Array([v["remedy_kind"], v["remedy_turns"], v["remedy_above"]])
	rules.potion_effects[16] = PackedInt32Array([v["ale_kind"], v["p16_amount"], v["p16_turns"]])
	rules.potion_effects[17] = PackedInt32Array([v["ale_kind"], v["p17_amount"], v["ale_turns"]])
	rules.potion_effects[18] = PackedInt32Array([v["ale_kind"], v["p18_amount"], v["ale_turns"]])
	var crystal := ItemRuleData.Crystal.new()
	crystal.health = v["crystal_health"]
	crystal.charge = v["crystal_charge"]
	crystal.charge_capacity = v["crystal_capacity"]
	crystal.charge_capacity_step = v["capacity_step"]
	crystal.refill_map = v["crystal_refill_map_id"] - LEVEL_ID_BASE
	crystal.full_notice = v["crystal_full_notice"]
	crystal.heal_notice = v["crystal_heal_notice"]
	crystal.sound = v["crystal_sound"]
	rules.crystal = crystal
	# The amount is coded as the kind less a constant.
	var poison := ItemRuleData.AttackEffect.new()
	poison.attack_class = v["poison_class"]
	poison.kind = v["poison_kind"]
	poison.amount = v["poison_kind"] - v["poison_less"]
	poison.turns = v["poison_turns"]
	poison.refresh_turns = v["poison_refresh"]
	poison.notice = v["poison_notice"]
	poison.resisted = v["poison_resisted"]
	poison.damage_notice = v["poison_damage_notice"]
	rules.poison = poison
	var drain := ItemRuleData.AttackEffect.new()
	drain.attack_class = v["drain_class"]
	drain.kind = v["drain_kind"]
	drain.amount = v["drain_kind"] - v["drain_less"]
	drain.turns = v["drain_turns"]
	drain.notice = v["drain_notice"]
	drain.resisted = v["drain_resisted"]
	drain.grow_below = v["drain_grow_below"]
	drain.grow = v["drain_grow"]
	rules.drain = drain
	var f1 := ItemRuleData.Drop.new()
	f1.kind = ItemRuleData.Drop.Kind.COINS
	f1.none_below = v["f1_none_below"]
	f1.coin_base = PackedInt32Array([v["f1_base_0"], v["f1_base_1"], v["f1_base_2"]])
	f1.coin_sprite = v["f1_sprite"]
	rules.drops[1] = f1
	var f2 := ItemRuleData.Drop.new()
	f2.kind = ItemRuleData.Drop.Kind.POTION_OR_COINS
	f2.none_below = v["f2_none_below"]
	f2.tier_zero_always = true
	f2.potion_below = v["f2_potion_below"]
	f2.small_sprite = v["f2_small"]
	f2.large_sprite = v["f2_large"]
	f2.coin_base = PackedInt32Array([v["f2_base_0"], v["f2_base_1"], v["f2_base_2"]])
	f2.coin_sprite = v["f2_sprite"]
	rules.drops[2] = f2
	var f7 := ItemRuleData.Drop.new()
	f7.kind = ItemRuleData.Drop.Kind.ITEM
	f7.none_below = v["f7_none_below"]
	f7.item_sprite = v["f7_sprite"]
	rules.drops[7] = f7
	var f8 := ItemRuleData.Drop.new()
	f8.kind = ItemRuleData.Drop.Kind.POTION
	f8.none_below = v["f8_none_below"]
	f8.small_sprite = v["f8_small"]
	f8.large_sprite = v["f8_large"]
	rules.drops[8] = f8
	for family: int in [16, 17, 18, 20]:
		var boss := ItemRuleData.Drop.new()
		boss.kind = ItemRuleData.Drop.Kind.ITEM
		boss.item_sprite = v["f%d_sprite" % family]
		rules.drops[family] = boss
	rules.shop_offers = _read_shop(arm9, SHOP_ADDRESS - load_address)
	return DecodeResult.success_value(rules)


static func _read_shop(arm9: PackedByteArray, offset: int) -> Array[ItemRuleData.ShopOffer]:
	var offers: Array[ItemRuleData.ShopOffer] = []
	if offset < 0 or offset + SHOP_GROUP_ENDS.back() * SHOP_RECORD_SIZE > arm9.size():
		return offers
	var first := 0
	for group in SHOP_GROUP_ENDS.size():
		var end: int = SHOP_GROUP_ENDS[group]
		for row in range(first, end):
			var at := offset + row * SHOP_RECORD_SIZE
			var offer := ItemRuleData.ShopOffer.new()
			offer.group = group as ItemRuleData.ShopOffer.Group
			offer.kind = arm9.decode_u32(at)
			offer.parameter = arm9.decode_u32(at + 4)
			offer.price = arm9.decode_u32(at + 8)
			offer.quantity = arm9.decode_u32(at + 12)
			offers.append(offer)
		first = end
	return offers


## The immediate operand of an ARM data-processing instruction with opcode
## `opcode` (immediate form), or -1 when `word` is something else.
static func immediate(word: int, opcode: int) -> int:
	if (word >> 25) & 7 != 1 or (word >> 21) & 0xF != opcode:
		return -1
	var rotate := ((word >> 8) & 0xF) * 2
	var value := word & 0xFF
	return ((value >> rotate) | (value << (32 - rotate))) & 0xFFFFFFFF if rotate else value
