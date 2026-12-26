class_name OeShop
extends RefCounted
## Orcs & Elves regular shop: which listings can be bought, and buying one.
## Gaya's judgement of an offer is OeBarter's.

enum Status {
	AVAILABLE,
	UNSUPPORTED,
	OWNED,
	FULL,
}


## Whether the port can give what `offer` sells.
static func supports(rules: OeCombatRules, offer: ItemRuleData.ShopOffer) -> bool:
	match offer.kind:
		OeCombatRules.POTION_ITEM:
			return OePotions.is_supported(rules.items, offer.parameter)
		OeItemRules.ARMOUR:
			return OeItemRules.armour_tier(rules.items, offer.parameter) != null
		OeRings.RING_ITEM:
			return OeRings.is_supported(rules.items, offer.parameter)
		OeCombatRules.WEAPON_ITEM:
			return rules.records.has(OeCombatRules.record_number(offer.parameter))
		OeCombatRules.AMMO_ITEM:
			for number in rules.records:
				var record := rules.records[number]
				if (
					(number < OeCombatRules.FIRST_MONSTER_ATTACK or number == OeCombatRules.WAND_LEVEL_1_RECORD) \
							and record.ammo_kind == offer.parameter
					and record.ammo_per_attack > 0
				):
					return true
	return false


static func status(rules: OeCombatRules, world: GridWorld, offer: ItemRuleData.ShopOffer) -> Status:
	if offer.quantity <= 0 or offer.price < 0 or not supports(rules, offer):
		return Status.UNSUPPORTED
	if offer.kind in [OeCombatRules.WEAPON_ITEM, OeRings.RING_ITEM] and world.inventory.count(
			offer.kind,
			offer.parameter,
		) > 0:
		return Status.OWNED
	if offer.kind == OeItemRules.ARMOUR and offer.parameter <= world.player.armour_tier:
		return Status.OWNED
	if OeItemRules.is_full(world, offer.kind, offer.parameter):
		return Status.FULL # the original says "Cannot hold more of that item" at the offer
	return Status.AVAILABLE


## The SHOP_BUY command's detail: catalog index and the gold offered.
## shortcut: the index takes 8 bits (the catalog has 31 entries); widen if a catalog passes 255.
static func detail(offer_index: int, gold: int) -> int:
	return offer_index | gold << 8


## An offer for a listing: Gaya judges it, her mood changes, and the hub's reply
## script for the result runs.
static func buy(rules: OeCombatRules, world: GridWorld, command_detail: int) -> void:
	var offer_index := command_detail & 0xFF
	var gold := command_detail >> 8
	var items := rules.items
	if not world.shop_open or items == null or offer_index >= items.shop_offers.size():
		return
	var offer := items.shop_offers[offer_index]
	if status(rules, world, offer) != Status.AVAILABLE or gold > world.player.gold or gold > 2 * offer.price:
		return
	var mood := world.player.dragon_mood
	var verdict := OeBarter.judge(offer.price, gold, mood)
	var punished := verdict.y < 0 and mood < OeBarter.ANGRY_BELOW
	if punished:
		world.shop_open = false # she has had enough: the shop closes
		world.scripts.acknowledge(world)
	elif verdict.y != 0:
		world.trigger_detached(OeBarter.MOOD_CHANGE_TILE)
	world.player.dragon_mood = OeBarter.new_mood(mood, verdict.y)
	if world.player.dragon_mood != mood:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.MOOD_CHANGED, world.player_tile, world.player.dragon_mood))
	if verdict.x == OeBarter.REFUSED:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.SHOP_REFUSED, world.player_tile, gold))
	else:
		world.player.gold -= gold
		world.player.gold_spent += gold
		OeItemRules.give(world, items, offer.kind, offer.parameter, offer.quantity)
		var key := Inventory.key(offer.kind, offer.parameter)
		world.emit(WorldEvent.scripted(WorldEvent.Kind.ITEM_GIVEN, world.player_tile, key, offer.quantity))
		world.emit(WorldEvent.scripted(WorldEvent.Kind.SHOP_PURCHASED, world.player_tile, key, offer.quantity))
	var reply := Vector2i(verdict.x, OeBarter.band(world.player.dragon_mood))
	if punished:
		# Her punishment waits until her reply is dismissed (queued in the original).
		world.scripts.run_then(world, reply, OeBarter.PUNISHMENT_TILE, ScriptTrigger.USE_ANY)
	else:
		world.trigger_detached(reply)
