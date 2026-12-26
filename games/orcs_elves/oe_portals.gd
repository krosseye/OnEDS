class_name OePortals
extends RefCounted
## Orcs & Elves portals.

## Level-script opcode of a portal destination record.
const RECORD := 59
const HUB := 11
## A new game's portal mask: m01 and m02 lit in the hub (3 from the start).
const NEW_GAME_MASK := 0b11


## The player has ended a step; an active portal on their tile sends
## them to one of its records. Returns true when it did.
static func step_on(world: GridWorld) -> bool:
	var tile := world.player_tile
	if not _has_portal(world, tile):
		return false
	var records := _records(world.level, tile)
	if not _active(world, records):
		return false
	var here := OeLevels.number_for(world.level.id)
	var arg: int = records[world.rng.randi_range(0, records.size() - 1)]
	if OeLevels.id_for(arg & 0xFF).is_empty():
		return false
	if here >= 0:
		world.player.portals_used |= 1 << here
	var event := WorldEvent.scripted(
		WorldEvent.Kind.LEVEL_CHANGE,
		tile,
		arg & 0xFF,
		WorldEvent.LevelChange.FADE | WorldEvent.LevelChange.PORTAL,
	)
	event.to_tile = Vector2i((arg >> 8) & 0xFF, (arg >> 16) & 0xFF)
	event.facing = OeLevels.DIRECTIONS[(arg >> 24) & 0x3]
	world.emit(event)
	return true


## Shows each portal lit (frame 1: its flame) or dark (frame 0): lit only while active.
static func light(world: GridWorld) -> void:
	for index in world.level.things.size():
		var thing := world.level.things[index]
		if thing.category == ThingCategory.Kind.PORTAL:
			var tile := Vector2i(thing.position.floor())
			world.emit(
				WorldEvent.scripted(
					WorldEvent.Kind.THING_FRAME,
					tile,
					index,
					1 if _active(world, _records(world.level, tile)) else 0,
				)
			)


## A hub portal is active only for a level left by its portal.
static func _active(world: GridWorld, records: Array[int]) -> bool:
	if records.is_empty():
		return false
	if OeLevels.number_for(world.level.id) == HUB:
		return world.player.portals_used & (1 << (records[0] & 0xFF)) != 0
	return true


static func _has_portal(world: GridWorld, tile: Vector2i) -> bool:
	for index in world.level.things.size():
		var thing := world.level.things[index]
		if thing.category == ThingCategory.Kind.PORTAL and not world.is_thing_hidden(index) \
				and Vector2i(thing.position.floor()) == tile:
			return true
	return false


static func _records(level: LevelData, tile: Vector2i) -> Array[int]:
	var found: Array[int] = []
	for script in level.scripts:
		if script.tile == tile:
			for command in script.commands:
				if command.op == RECORD:
					found.append(command.arg)
	return found
