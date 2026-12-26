class_name OeParticles
extends RefCounted
## What a hit or a smashed breakable shows: particle bursts and the monster's
## flash. A burst is {"emitter": id, "colour": Color, "at": Vector3 (x, height,
## y in tiles)}.

## The flash's light: green and blue (red and green when parasitic) cut to a third.
const FLASH := Color(1.0, 1.0 / 3.0, 1.0 / 3.0)
const PARASITIC_FLASH := Color(1.0 / 3.0, 1.0 / 3.0, 1.0)
const FLASH_MS := 100
const PARASITIC_FLASH_MS := 300
const NO_FLASH_FAMILY := 17

## Moved this far toward the player on each axis (48/64 tile), except emitter 10.
const NUDGE := 0.75
const NO_NUDGE_EMITTER := 10
const UNITS := 64.0
const WHITE := Color(1, 1, 1)
const DUST := Color8(0x84, 0x5D, 0x39)
const GREEN := Color8(0x13, 0x3B, 0x00)
const SPARKS := Color8(0xF3, 0x97, 0x0C)
const RED := Color8(0xBB, 0x00, 0x00)
## Blood by monster family; GREEN otherwise (family 4 tier 1 is SLIME_BLUE).
const BLOOD := {
	2: Color8(0x86, 0x74, 0x59),
	4: Color8(0x91, 0x6A, 0x10),
	5: Color8(0xDA, 0xDA, 0xDA),
	13: Color8(0xCE, 0x6F, 0x31),
}
const SLIME_BLUE := Color8(0x25, 0x36, 0xA5)
const SLIME_FAMILY := 4
const MIMIC_FAMILY := 2
## Height of the hit burst, 1/64 tile, by family; 38 otherwise.
const HIT_HEIGHT := { 2: 32, 6: 32, 3: 28 }
const DEFAULT_HIT_HEIGHT := 38
## Breakable subtype -> [[emitter, colour, height (1/64 tile; -1: the thing's + 16)], ...].
const BREAKS := {
	1: [[8, DUST, 32], [10, DUST, 32]],
	4: [[11, SPARKS, -1]],
	5: [[8, GREEN, 32], [4, WHITE, 32]],
	6: [[2, Color8(0xAA, 0xAA, 0xAA), 32]],
	7: [[7, SPARKS, 28]],
	8: [[7, RED, DEFAULT_HIT_HEIGHT]],
	9: [[7, Color8(0x39, 0xA1, 0x3E), -1]],
	10: [[7, Color8(0x39, 0xA1, 0x3E), -1]],
}
## Other breakables (chests, chairs, tables, rubble): wood and dust at the tile's centre.
const OTHER_BREAK := [[3, WHITE, 30], [8, DUST, 30]]
## The original's script colour table, by number.
const SCRIPT_COLOURS := [
	0xFFFFFF,
	0xFF8000,
	0x133B00,
	0x00FF00,
	0xD1AF94,
	0xFDAF12,
	0xBE3C57,
	0x80FF80,
	0x373737,
	0xB4805F,
	0x808080,
	0x6A4827,
	0xE77201,
	0x0377C2,
	0xC20DB5,
]


static func for_event(world: GridWorld, event: WorldEvent) -> Array[Dictionary]:
	var bursts: Array[Dictionary] = []
	if event.kind == WorldEvent.Kind.THING_BROKEN:
		var thing := world.level.things[event.value]
		var tile := Vector2(Vector2i(thing.position.floor())) + Vector2(0.5, 0.5)
		var place := thing.position
		var recipe: Array = BREAKS.get(thing.entity_subtype, [])
		if recipe.is_empty():
			recipe = OTHER_BREAK
			place = tile
		for entry: Array in recipe:
			var height: float = entry[2] if entry[2] >= 0 else world.thing_position(event.value).z + 16
			var emitter: int = entry[0]
			var colour: Color = entry[1]
			bursts.append(_burst(world, emitter, colour, place, height))
	elif event.kind == WorldEvent.Kind.PARTICLES:
		var rgb: int = SCRIPT_COLOURS[event.detail] if event.detail < SCRIPT_COLOURS.size() else 0
		var colour := Color8((rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF)
		bursts.append(
			{
				"emitter": event.value,
				"colour": colour,
				"at": Vector3(event.target.x, event.target.z / UNITS, event.target.y),
			}
		)
	elif event.kind == WorldEvent.Kind.CORPSE_GIBBED and event.detail == 1:
		# A blow on a corpse throws a kill's blood.
		var stats := world.level.things[event.value].stats
		var family := stats.family if stats != null else -1
		var colour: Color = SLIME_BLUE if family == SLIME_FAMILY and stats.tier == 1 else BLOOD.get(family, GREEN)
		var height: float = HIT_HEIGHT.get(family, DEFAULT_HIT_HEIGHT)
		bursts.append(_burst(world, 9, colour, Vector2(event.to_tile) + Vector2(0.5, 0.5), height))
	elif (
		event.kind == WorldEvent.Kind.ATTACKED and event.value >= 0 and event.detail > 0 \
				and event.facing != WorldEvent.AttackResult.MISS
		and world.is_monster(event.value)
	):
		var monster := world.fighter(event.value)
		var stats := world.level.things[event.value].stats
		var family := stats.family if stats != null else -1
		var killed := monster.health <= 0
		var share := event.detail * 256 / maxi(monster.max_health, 1)
		var emitter := 9 if killed or share >= 256 else 8 if share > 128 else 7 if share > 38 else 6
		var colour: Color = SLIME_BLUE if family == SLIME_FAMILY and stats.tier == 1 else BLOOD.get(family, GREEN)
		var place := Vector2(event.to_tile) + Vector2(0.5, 0.5)
		var height: int = HIT_HEIGHT.get(family, DEFAULT_HIT_HEIGHT)
		bursts.append(_burst(world, emitter, colour, place, height))
		if killed and family == MIMIC_FAMILY:
			bursts.append(_burst(world, 3, WHITE, place, height))
	return bursts


static func _burst(world: GridWorld, emitter: int, colour: Color, place: Vector2, height: float) -> Dictionary:
	if emitter != NO_NUDGE_EMITTER:
		var player := Vector2(world.player_tile) + Vector2(0.5, 0.5)
		place += Vector2(signf(player.x - place.x), signf(player.y - place.y)) * NUDGE
	return { "emitter": emitter, "colour": colour, "at": Vector3(place.x, height / UNITS, place.y) }


## The flash for a hit: {"thing": index, "colour": Color, "ms": duration}, or
## empty. `items` is null when there are no item rules (no parasitic effect).
static func hit_flash(world: GridWorld, event: WorldEvent, items: ItemRuleData) -> Dictionary:
	if (
		event.kind != WorldEvent.Kind.ATTACKED or event.value < 0 or event.detail <= 0 \
				or event.facing == WorldEvent.AttackResult.MISS
		or not world.is_monster(event.value)
	):
		return { }
	var stats := world.level.things[event.value].stats
	if stats != null and stats.family == NO_FLASH_FAMILY:
		return { }
	if items != null and OePotions.running(world.player, OePotions.effect_kind(items, OePotions.PARASITIC)):
		return { "thing": event.value, "colour": PARASITIC_FLASH, "ms": PARASITIC_FLASH_MS }
	return { "thing": event.value, "colour": FLASH, "ms": FLASH_MS }


## The sprite a monster's damaging blow shows, by the attack's class: [tile,
## alpha out of 31].
const SPLATS := {
	15: [250, 16],
	16: [248, 16],
	17: [249, 16],
	18: [250, 16],
	19: [251, 16],
	20: [242, 31],
	21: [247, 16],
	22: [250, 12],
	25: [231, 16],
	27: [249, 16],
}
## Class 22's only within this many tiles.
const CLOSE_SPLAT_CLASS := 22
## The sprite stands this far from the player toward the attacker (24/64 tile).
const SPLAT_BACK := 0.375
const SPLAT_MS := 450


## The splat for a monster's blow on the player: {"tile", "alpha" (0–1),
## "ms", "at" (x, y in tiles; the height is the view's)}, or empty.
static func player_splat(_world: GridWorld, event: WorldEvent) -> Dictionary:
	if event.kind != WorldEvent.Kind.ATTACKED or event.value != -1 or event.detail <= 0 or event.frames.is_empty():
		return { }
	var attack_class := event.frames[0]
	var splat: Array = SPLATS.get(attack_class, [])
	var away := Vector2(event.from_tile - event.to_tile)
	if splat.is_empty() or (attack_class == CLOSE_SPLAT_CLASS and away.length() > 1.0):
		return { }
	var at := Vector2(event.to_tile) + Vector2(0.5, 0.5) + away.normalized() * SPLAT_BACK
	return { "tile": splat[0], "alpha": splat[1] / 31.0, "ms": SPLAT_MS, "at": at }
