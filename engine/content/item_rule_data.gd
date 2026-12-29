class_name ItemRuleData
extends RefCounted
## Decoded item and monster drop data consumed by the game rules.


## What a family drops when it dies.
class Drop:
	enum Kind {
		COINS,
		POTION,
		POTION_OR_COINS,
		ITEM,
	}
	var kind: Kind
	## A roll 0–255 below this drops nothing; -1 = always drops.
	var none_below := -1
	## POTION_OR_COINS: tier 0 skips the first roll.
	var tier_zero_always := false
	## POTION_OR_COINS: a second roll below this gives a potion, else coins.
	var potion_below := 0
	## Coins: amount = roll % 4 + base[tier].
	var coin_base := PackedInt32Array([0, 0, 0])
	var coin_sprite := -1
	## Potions: small at tier 0, large at tier 2, either at tier 1.
	var small_sprite := -1
	var large_sprite := -1
	## ITEM: the sprite dropped.
	var item_sprite := -1


## Decoded healing crystal settings.
class Crystal:
	var health: int
	var charge: int
	## The wand holds this much charge, plus the step for each map reached past the first.
	var charge_capacity: int
	var charge_capacity_step: int
	var refill_map: int
	var full_notice: int
	var heal_notice: int
	var sound: int


## Food item index -> health restored.
var food_heal: Dictionary[int, int] = { }
## Monster family -> Drop.
var drops: Dictionary[int, Drop] = { }
## Potion index -> health restored when drunk.
var potion_heal: Dictionary[int, int] = { }
## Quick drink takes the large potion when more health than this is missing.
var quick_large_above := 0
## Potion index -> the effects it adds, as [effect kind, amount, turns] triples.
var potion_effects: Dictionary[int, PackedInt32Array] = { }
## Potion index -> health it restores before its effects (the ales, Champion's Brew).
var effect_heal: Dictionary[int, int] = { }
## Haste (potion 5): [effect kind, turns]; empty when unknown.
var haste := PackedInt32Array()
## Remedy (potion 6): [protection kind, turns, refused above this many turns of it].
var remedy := PackedInt32Array()
var crystal: Crystal
## Monster attacks that poison or drain the player; null when unknown.
var poison: AttackEffect
var drain: AttackEffect
var shop_offers: Array[ShopOffer] = []
var armour_tiers: Array[ArmourTier] = []
var kit_repair := 0
## The ring that heals at the end of each turn and by how much; 0 when unknown.
var regeneration_ring := 0
var regeneration_heal := 0
## The effect kind that hides the player from monsters (Invisibility); 0 when unknown.
var invisibility := 0
## The furniture subtype a use puts out (the sconce) and the frame it then
## shows; -1 when unknown.
var sconce_subtype := -1
var sconce_out_frame := -1
## The boss family that flees below half health, its notice (CodeStrings row)
## and the y of the tile (0, y) then run in state y; -1 when unknown.
var flee_family := -1
var flee_notice := -1
var flee_tile_y := -1
## Families whose death runs tile (0, boss_death_tile_y) in state 0, as bits;
## 0 / -1 when unknown.
var boss_death_families := 0
var boss_death_tile_y := -1


class ArmourTier:
	var protection: int
	var capacity: int


class ShopOffer:
	enum Group {
		WEAPONS,
		ARMOUR,
		RINGS,
		POTIONS,
	}
	var group: Group
	var kind: int
	var parameter: int
	var price: int
	var quantity: int


## What a hit by an attack of one class does to the player.
class AttackEffect:
	## The attack record's class (+0x1C) that carries it.
	var attack_class: int
	var kind: int
	var amount: int
	var turns: int
	## CodeStrings shown when it takes hold and when protection resists it.
	var notice: int
	var resisted: int
	## Poison: turns set when already poisoned; the per-turn damage notice.
	var refresh_turns := -1
	var damage_notice := -1
	## Drain: the monster gains `grow` defense, strength and accuracy while its
	## accuracy is below its base + `grow_below`.
	var grow_below := -1
	var grow := 0


## Every sprite a drop can create.
func drop_sprites() -> Array[int]:
	var out: Array[int] = []
	for drop: Drop in drops.values():
		for sprite: int in [drop.coin_sprite, drop.small_sprite, drop.large_sprite, drop.item_sprite]:
			if sprite >= 0 and sprite not in out:
				out.append(sprite)
	return out
