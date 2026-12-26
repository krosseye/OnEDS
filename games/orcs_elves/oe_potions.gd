class_name OePotions
extends RefCounted
## Orcs & Elves potions and their timed effects.
## The numbers per potion come from the player's ROM (DsItemRules).

## Effect kinds kept on the player, each as turns left, amount, doses.
const KINDS := 16
## Bonuses an effect kind adds, by kind: kinds 1–9 add to their own bonus;
## 7 is accuracy, 8 strength, 9 defense. 12 (the ales) adds its amount to
## strength and defense and takes 1.5 times it off accuracy; 13 adds it to all three.
const ACCURACY := 7
const STRENGTH := 8
const DEFENSE := 9
const ALE := 12
## Haste: its amount counts turns instead of adding to a stat.
const HASTE := 4
const ALL_THREE := 13
## Doses of one kind that can be taken at once.
const MAX_DOSES := 4
const LIMIT := 99
## Turns left at which an effect starts warning that it is wearing off.
const WARN_TURNS := 5
const HEALTH := 0
const LARGE_HEALTH := 1
const HASTE_POTION := 5
const REMEDY_POTION := 6
const ARMOUR_KIT := 12
## Effect kinds a Remedy clears: poison, weakness, the ales.
const POISON := 1
const WEAKNESS := 13
## Potions whose effects act outside the stats.
const TROLLS_BLOOD := 7
const AVOIDANCE := 9
const PARASITIC := 11
## What each ale (Elven Ale, Sarbok's Brew, Dwarven Ale) adds to the drink level.
const DRINK_LEVEL := { 16: 10, 17: 80, 18: 40 }


## Drinks potion `index` if the player carries one. True when it was drunk
## (one is used and a turn passes); false when refused, after saying why.
static func drink(world: GridWorld, items: ItemRuleData, index: int) -> bool:
	if items == null or world.inventory.count(OeCombatRules.POTION_ITEM, index) <= 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_POTIONS, world.player_tile, 0))
		return false
	var player := world.player
	var used := false
	if index == HASTE_POTION and items.haste.size() == 2:
		# Refused while hasted; the dose itself is not checked.
		if is_hasted(player):
			world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_EFFECT, world.player_tile, index))
			return false
		add_effect(player, items.haste[0], 0, items.haste[1])
	elif index == REMEDY_POTION and items.remedy.size() == 3:
		# Refused with more than the limit of protection left.
		_ensure(player)
		if player.effects[items.remedy[0] * 3] > items.remedy[2]:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_EFFECT, world.player_tile, index))
			return false
		for kind: int in [WEAKNESS, POISON, ALE]:
			clear(player, kind)
		player.drink_level = 0
		add_effect(player, items.remedy[0], 0, items.remedy[1])
	elif index == ARMOUR_KIT:
		var tier := OeItemRules.armour_tier(items, player.armour_tier)
		if tier == null or items.kit_repair <= 0 or player.armour >= tier.capacity:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_EFFECT, world.player_tile, index))
			return false
		var repair := mini(items.kit_repair, tier.capacity - player.armour)
		player.armour += repair
		world.emit(WorldEvent.scripted(WorldEvent.Kind.ARMOUR_REPAIRED, world.player_tile, repair))
	elif items.potion_heal.has(index):
		if player.health >= player.max_health:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_EFFECT, world.player_tile, index))
			return false
		world.emit(
			WorldEvent.scripted(
				WorldEvent.Kind.HEALED,
				world.player_tile,
				world.heal_player(items.potion_heal[index]),
				-1,
			)
		)
		used = true
	elif items.potion_effects.has(index):
		var effects := items.potion_effects[index]
		# An effect of amount 0 (Parasitic Brew) is refused while it runs.
		if effects.size() == 3 and effects[1] == 0 and running(player, effects[0]):
			world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_EFFECT, world.player_tile, index))
			return false
		if items.effect_heal.has(index) and player.health < player.max_health:
			world.emit(
				WorldEvent.scripted(
					WorldEvent.Kind.HEALED,
					world.player_tile,
					world.heal_player(items.effect_heal[index]),
					-1,
				)
			)
			used = true
		for at in range(0, effects.size() - 2, 3):
			if add_effect(player, effects[at], effects[at + 1], effects[at + 2]):
				used = true
				world.emit(
					WorldEvent.scripted(WorldEvent.Kind.EFFECT_ADDED, world.player_tile, effects[at], effects[at + 1])
				)
		if not used:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_EFFECT, world.player_tile, index))
			return false
		player.drink_level += DRINK_LEVEL.get(index, 0)
	else:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_EFFECT, world.player_tile, index))
		return false
	world.inventory.take(OeCombatRules.POTION_ITEM, index, 1)
	return true


## Adds a dose of effect `kind`. Later doses add less (the amount less amount ×
## (doses + 1) / 5, rounded), up to 4 doses; the bonus stays within ±99; the
## effect lasts the longer of what is left and `turns` + 1 (kinds 1, 4, 13:
## `turns`). False when refused.
static func add_effect(fighter: Fighter, kind: int, amount: int, turns: int) -> bool:
	_ensure(fighter)
	var at := kind * 3
	var doses := fighter.effects[at + 2]
	if doses >= MAX_DOSES:
		return false
	if kind not in [1, 4, ALL_THREE]:
		turns += 1
	if amount != 0 and doses > 0:
		var size := absi(amount)
		var fifth := ((size << 16) * 0x66666667) >> 32 >> 9 # size / 5 in 1/256 steps, as the original
		var less := size - ((((fifth * ((doses + 1) << 8)) >> 8) + 0x80) >> 8)
		if less <= 0:
			return false
		if (amount > 0 and fighter.effects[at + 1] == LIMIT) or (amount < 0 and fighter.effects[at + 1] == -LIMIT):
			return false
		amount = less if amount > 0 else -less
	fighter.effects[at + 1] = clampi(fighter.effects[at + 1] + amount, -LIMIT, LIMIT)
	if kind == 3:
		fighter.effects[at] = (fighter.effects[at] + turns) & 0xFF
	elif fighter.effects[at] < turns:
		fighter.effects[at] = turns
	fighter.effects[at + 2] = doses + 1
	recompute(fighter)
	return true


## Ends effect `kind` at once.
static func clear(fighter: Fighter, kind: int) -> void:
	_ensure(fighter)
	for i in 3:
		fighter.effects[kind * 3 + i] = 0
	recompute(fighter)


## A hit by a poisoning or draining attack. Resisted while protection
## (`protection` kind) runs; poison already running only has its turns reset.
## Returns the CodeStrings notice to show.
static func afflict(fighter: Fighter, effect: ItemRuleData.AttackEffect, protection: int) -> int:
	_ensure(fighter)
	if fighter.effects[protection * 3] > 0:
		return effect.resisted
	var at := effect.kind * 3
	if effect.refresh_turns >= 0 and fighter.effects[at] > 0:
		fighter.effects[at] = effect.refresh_turns
		fighter.effects[at + 2] = 1
	else:
		add_effect(fighter, effect.kind, effect.amount, effect.turns)
	return effect.notice


## The health a running poison takes this turn (0 when none).
static func poison_damage(fighter: Fighter) -> int:
	if fighter.effects.size() != KINDS * 3 or fighter.effects[POISON * 3] == 0:
		return 0
	return -clampi(fighter.effects[POISON * 3 + 1], -LIMIT, LIMIT)


## Whether effect `kind` has turns left.
static func running(fighter: Fighter, kind: int) -> bool:
	return fighter.effects.size() == KINDS * 3 and kind >= 0 and kind < KINDS and fighter.effects[kind * 3] > 0


## The effect kind potion `index` adds first, or -1.
static func effect_kind(items: ItemRuleData, index: int) -> int:
	return items.potion_effects[index][0] if items != null and items.potion_effects.has(index) else -1


## At the end of a turn after the countdown: Troll's Blood's heal (0 when none).
static func troll_heal(world: GridWorld, items: ItemRuleData) -> int:
	var kind := effect_kind(items, TROLLS_BLOOD)
	if not running(world.player, kind):
		return 0
	return world.heal_player(world.player.effects[kind * 3 + 1])


## A monster attack on the player is avoided while charges remain; one is spent,
## and the effect ends with the last.
static func avoid(fighter: Fighter, items: ItemRuleData) -> bool:
	var kind := effect_kind(items, AVOIDANCE)
	if not running(fighter, kind) or fighter.effects[kind * 3 + 1] <= 0:
		return false
	fighter.effects[kind * 3 + 1] -= 1
	if fighter.effects[kind * 3 + 1] == 0:
		clear(fighter, kind)
	return true


## Health a player hit for `damage` gives back (0 when none).
static func parasitic_heal(world: GridWorld, items: ItemRuleData, damage: int) -> int:
	if damage <= 0 or not running(world.player, effect_kind(items, PARASITIC)):
		return 0
	return world.heal_player((damage + 1) / 2)


static func is_hasted(fighter: Fighter) -> bool:
	return fighter.effects.size() == KINDS * 3 and fighter.effects[HASTE * 3] > 0


## Once a turn before the countdown: while hasted the effect's amount
## counts turns; true on the odd ones, when most monsters wait.
static func haste_turn(fighter: Fighter) -> bool:
	if not is_hasted(fighter):
		return false
	var count := fighter.effects[HASTE * 3 + 1] + 1
	fighter.effects[HASTE * 3 + 1] = count
	return count % 2 != 0


## Once a turn every effect counts down; one with 1 turn left ends.
## Returns true when an effect is in its last turns (the original warns).
static func tick(fighter: Fighter) -> bool:
	if fighter.effects.is_empty():
		return false
	var warn := false
	for kind in KINDS:
		var at := kind * 3
		var turns := fighter.effects[at]
		if turns == 0:
			continue
		# Kinds 1 and 14 warn with a sound of their own instead (not ported).
		if turns <= WARN_TURNS and kind not in [POISON, 14, 15]:
			warn = true
		if turns == 1:
			fighter.effects[at] = 0
			fighter.effects[at + 1] = 0
			fighter.effects[at + 2] = 0
			if kind == ALE:
				fighter.drink_level = 0 # sober once the ales wear off
		else:
			fighter.effects[at] = turns - 1
	recompute(fighter)
	return warn


## The stat bonuses from the effects now (kinds 7, 8, 9, 12, 13; the others'
## bonuses are not ported) and from the worn ring.
static func recompute(fighter: Fighter) -> void:
	var bonus: Dictionary[int, int] = { ACCURACY: 0, STRENGTH: 0, DEFENSE: 0 }
	for kind in KINDS:
		var at := kind * 3
		if fighter.effects.is_empty() or fighter.effects[at] == 0:
			continue
		var amount := fighter.effects[at + 1]
		match kind:
			ACCURACY, STRENGTH, DEFENSE:
				bonus[kind] = clampi(bonus[kind] + amount, -LIMIT, LIMIT)
			ALE:
				bonus[STRENGTH] = clampi(bonus[STRENGTH] + amount, -LIMIT, LIMIT)
				bonus[DEFENSE] = clampi(bonus[DEFENSE] + amount, -LIMIT, LIMIT)
				bonus[ACCURACY] = clampi(bonus[ACCURACY] - (amount + int(amount / 2.0)), -LIMIT, LIMIT)
			ALL_THREE:
				for stat: int in [ACCURACY, STRENGTH, DEFENSE]:
					bonus[stat] = clampi(bonus[stat] + amount, -LIMIT, LIMIT)
	var ring := OeRings.boost(fighter) # the ring counts outside the ±99 limit
	fighter.accuracy_bonus = bonus[ACCURACY] + ring[ACCURACY]
	fighter.strength_bonus = bonus[STRENGTH] + ring[STRENGTH]
	fighter.defense_bonus = bonus[DEFENSE] + ring[DEFENSE]


## Potions the player carries that can be drunk here, in index order.
static func carried(world: GridWorld, items: ItemRuleData) -> Array[int]:
	var out: Array[int] = []
	for key in world.inventory.keys():
		var index := key & 0xFF
		if key >> 8 == OeCombatRules.POTION_ITEM and is_supported(items, index):
			out.append(index)
	return out


static func is_supported(items: ItemRuleData, index: int) -> bool:
	return (
		items != null
		and (
			items.potion_heal.has(index) or items.potion_effects.has(index) \
					or (index == ARMOUR_KIT and items.kit_repair > 0 and not items.armour_tiers.is_empty()) \
					or (index == HASTE_POTION and not items.haste.is_empty()) \
					or (index == REMEDY_POTION and not items.remedy.is_empty())
		)
	)


static func _ensure(fighter: Fighter) -> void:
	if fighter.effects.size() != KINDS * 3:
		fighter.effects.resize(KINDS * 3)
		fighter.effects.fill(0)
