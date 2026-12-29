class_name OeItemRules
extends RefCounted
## Orcs & Elves pickups and monster drops. The numbers come from the
## player's ROM (DsItemRules).

## Item subtypes (docs/formats/ds-entities.md).
const COINS := 4
const FOOD := 5
const ARMOUR := 7
const WAND_SPELL := 11
## A spell gift of this count opens the spell's page; any other count teaches it.
const SPELL_PAGE_COUNT := 2
## Wand charges that come with a new spell (the wand's capacity still applies).
const SPELL_CHARGES := 100
## Level-script opcode of a loot entry (docs/formats/oe-map-scripts.md).
const LOOT_ENTRY := 47
## Potions (kind 0) and ammunition (kind 3) are carried up to this many each.
const CARRY_LIMIT := 99


## Whether the player already carries as many of a potion or ammunition as they can.
static func is_full(world: GridWorld, kind: int, parameter: int) -> bool:
	return kind in [OeCombatRules.POTION_ITEM, OeCombatRules.AMMO_ITEM] \
			and world.inventory.count(kind, parameter) >= CARRY_LIMIT


static func armour_tier(rules: ItemRuleData, tier: int) -> ItemRuleData.ArmourTier:
	if rules == null or tier < 0 or tier >= rules.armour_tiers.size():
		return null
	return rules.armour_tiers[tier]


## The most charge the wand holds; it grows with each map reached.
static func charge_capacity(world: GridWorld, crystal: ItemRuleData.Crystal) -> int:
	return mini(crystal.charge_capacity + crystal.charge_capacity_step * world.player.furthest_map, CARRY_LIMIT)


## Adds wand charge up to its capacity, to which any gain on the refill map
## (the hub) fills it. Returns the charge gained.
static func add_charge(world: GridWorld, crystal: ItemRuleData.Crystal, amount: int) -> int:
	var held := world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE)
	var capacity := charge_capacity(world, crystal)
	var fills := OeLevels.number_for(world.level.id) == crystal.refill_map
	var gained := maxi((capacity if fills else mini(capacity, held + amount)) - held, 0)
	world.inventory.add(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, gained)
	return gained


static func give(world: GridWorld, rules: ItemRuleData, kind: int, parameter: int, amount: int) -> void:
	if amount <= 0:
		return
	var armour := armour_tier(rules, parameter) if kind == ARMOUR else null
	if armour != null:
		world.player.armour_tier = parameter
		world.player.armour = armour.capacity
	elif (
		rules != null and rules.crystal != null \
				and kind == OeCombatRules.AMMO_ITEM
		and parameter == OeCombatRules.WAND_CHARGE
	):
		add_charge(world, rules.crystal, amount)
	elif kind in [OeCombatRules.POTION_ITEM, OeCombatRules.AMMO_ITEM]:
		# Past the limit the rest is lost.
		world.inventory.add(kind, parameter, mini(amount, CARRY_LIMIT - world.inventory.count(kind, parameter)))
	elif kind == WAND_SPELL:
		if amount == SPELL_PAGE_COUNT:
			return
		if world.inventory.count(kind, parameter) == 0:
			world.inventory.add(kind, parameter, 1)
		give(world, rules, OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, SPELL_CHARGES)
	else:
		world.inventory.add(kind, parameter, amount)


## The player picks up what lies at the centre of their tile.
static func pick_up(world: GridWorld, rules: ItemRuleData, sounds: SoundCueData = null) -> void:
	var tile := world.player_tile
	for index in world.items_at(tile):
		var thing := world.level.things[index]
		var kind := thing.item_key >> 8
		var parameter := thing.item_key & 0xFF
		if kind == COINS:
			var amount := thing.amount if thing.amount > 0 else loot_gold(world.level, tile)
			world.player.gold += amount
			world.player.gold_found += amount
			_taken(world, index, amount)
		elif kind == FOOD:
			if rules == null or not rules.food_heal.has(parameter):
				continue # food with its own rule (Gaya's Egg): not ported
			if world.player.health >= world.player.max_health:
				world.emit(WorldEvent.scripted(WorldEvent.Kind.HEALTH_FULL, tile, index))
				continue
			var gained := world.heal_player(rules.food_heal[parameter])
			world.set_thing_hidden(index, true, tile)
			world.emit(WorldEvent.scripted(WorldEvent.Kind.HEALED, tile, gained, index))
		elif kind == OeCombatRules.POTION_ITEM and is_full(world, kind, parameter):
			# One more is refused, and the potion stays where it is.
			world.emit(WorldEvent.scripted(WorldEvent.Kind.ITEM_REFUSED, tile, index))
			continue
		else:
			give(world, rules, kind, parameter, 1)
			_taken(world, index, 0)
		if sounds != null:
			var cue: int = sounds.pickups_by_key.get(
				thing.item_key,
				sounds.pickups_by_kind.get(kind, sounds.pickup_default),
			)
			if cue >= 0:
				world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, tile, cue))


static func _taken(world: GridWorld, index: int, coins: int) -> void:
	world.set_thing_hidden(index, true, world.player_tile)
	world.emit(WorldEvent.scripted(WorldEvent.Kind.ITEM_PICKED, world.player_tile, index, coins))


## A broken container's loot entries go straight to the player, in entry order,
## each reported as ITEM_GIVEN (coins: the coins' key and amount).
static func loot(world: GridWorld, tile: Vector2i, rules: ItemRuleData = null) -> void:
	for script in world.level.scripts:
		if script.tile != tile:
			continue
		for command in script.commands:
			if command.op != LOOT_ENTRY:
				continue
			var kind := command.arg & 0xFF
			if kind == COINS:
				var amount := (command.arg >> 8) & 0xFF
				world.player.gold += amount
				world.player.gold_found += amount
				world.emit(WorldEvent.scripted(WorldEvent.Kind.ITEM_GIVEN, tile, Inventory.key(COINS, 0), amount))
			else:
				var parameter := (command.arg >> 8) & 0xFF
				var count := (command.arg >> 16) & 0xFF
				# A single potion to a full slot is refused, yet still listed.
				var refused := kind == OeCombatRules.POTION_ITEM and count == 1 and is_full(world, kind, parameter)
				give(world, rules, kind, parameter, count)
				world.emit(WorldEvent.scripted(WorldEvent.Kind.ITEM_GIVEN, tile, Inventory.key(kind, parameter), count))
				if refused:
					world.emit(
						WorldEvent.scripted(WorldEvent.Kind.ITEM_REFUSED, tile, -1, Inventory.key(kind, parameter))
					)


## Coins in a tile's loot entries (kind 4: the next byte is the amount).
static func loot_gold(level: LevelData, tile: Vector2i) -> int:
	var total := 0
	for script in level.scripts:
		if script.tile != tile:
			continue
		for command in script.commands:
			if command.op == LOOT_ENTRY and command.arg & 0xFF == COINS:
				total += (command.arg >> 8) & 0xFF
	return total


## The monster flag of a thief, who drops the gold stolen in the level.
const THIEF_FLAG := 8
const THIEF_FAMILY := 1


## What a dying monster leaves on its tile.
static func drop(world: GridWorld, rules: ItemRuleData, index: int) -> void:
	var stats := world.level.things[index].stats
	if rules == null or stats == null or not rules.drops.has(stats.family):
		return
	var d: ItemRuleData.Drop = rules.drops[stats.family]
	var tile := world.thing_tile(index)
	if stats.family == THIEF_FAMILY and world.stolen_gold > 0 and world.monster_flags(index) & THIEF_FLAG:
		var pile: LevelThing = world.level.drop_templates.get(d.coin_sprite)
		if pile != null and tile.x >= 0:
			world.spawn_thing(pile, tile, world.stolen_gold, tile)
			world.stolen_gold = 0
			return
	var tier := clampi(stats.tier, 0, 2)
	var skip_roll := d.tier_zero_always and tier == 0
	if d.none_below >= 0 and not skip_roll and _roll(world) < d.none_below:
		return
	var sprite := -1
	var amount := 0
	match d.kind:
		ItemRuleData.Drop.Kind.COINS:
			sprite = d.coin_sprite
			amount = _roll(world) % 4 + d.coin_base[tier]
		ItemRuleData.Drop.Kind.POTION:
			sprite = _potion(world, d, tier)
		ItemRuleData.Drop.Kind.POTION_OR_COINS:
			if _roll(world) < d.potion_below:
				sprite = _potion(world, d, tier)
			else:
				sprite = d.coin_sprite
				amount = _roll(world) % 4 + d.coin_base[tier]
		ItemRuleData.Drop.Kind.ITEM:
			sprite = d.item_sprite
	var template: LevelThing = world.level.drop_templates.get(sprite)
	if template != null and tile.x >= 0:
		world.spawn_thing(template, tile, amount, tile)


static func _potion(world: GridWorld, d: ItemRuleData.Drop, tier: int) -> int:
	if tier == 2 or (tier == 1 and _roll(world) & 1 == 1):
		return d.large_sprite
	return d.small_sprite


static func _roll(world: GridWorld) -> int:
	return world.rng.randi_range(0, 255)
