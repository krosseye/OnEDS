class_name OeRings
extends RefCounted
## Orcs & Elves rings: owned as items of kind 2, one worn at a time.

const RING_ITEM := 2
const STRENGTH := 1
const ACCURACY := 2
const DEFENSE := 3
## The Heirloom: carried from the start, no effect.
const HEIRLOOM := 9


## Ring numbers whose rule is ported for these item rules.
static func is_supported(items: ItemRuleData, ring: int) -> bool:
	return ring in [STRENGTH, ACCURACY, DEFENSE, HEIRLOOM] \
			or (items != null and items.regeneration_heal > 0 and ring == items.regeneration_ring)


## Inventory keys of the owned rings, in ring order.
static func owned(world: GridWorld, items: ItemRuleData) -> Array[int]:
	var out: Array[int] = []
	for key in world.inventory.keys():
		if key >> 8 == RING_ITEM and is_supported(items, key & 0xFF):
			out.append(key)
	out.sort()
	return out


## Wears an owned ring. No turn passes. False when nothing changed.
static func wear(world: GridWorld, items: ItemRuleData, ring: int) -> bool:
	if world.player.ring == ring or world.inventory.count(RING_ITEM, ring) <= 0 or not is_supported(items, ring):
		return false
	world.player.ring = ring
	OePotions.recompute(world.player)
	world.emit(WorldEvent.scripted(WorldEvent.Kind.RING_WORN, world.player_tile, ring))
	return true


## What the worn ring adds to accuracy, strength and defense (by OePotions kind).
static func boost(fighter: Fighter) -> Dictionary:
	return {
		OePotions.ACCURACY: fighter.accuracy / 4 if fighter.ring == ACCURACY else 0,
		OePotions.STRENGTH: fighter.strength / 4 if fighter.ring == STRENGTH else 0,
		OePotions.DEFENSE: fighter.defense / 4 if fighter.ring == DEFENSE else 0,
	}


## At the end of a turn after the poison: health gained (0 when none).
static func regenerate(world: GridWorld, items: ItemRuleData) -> int:
	if items == null or items.regeneration_heal <= 0 or world.player.ring != items.regeneration_ring:
		return 0
	return world.heal_player(items.regeneration_heal)
