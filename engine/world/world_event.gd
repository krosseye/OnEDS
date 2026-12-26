class_name WorldEvent
extends RefCounted
## Something that happened in the world, returned by GridWorld.apply() for the
## presentation layer to show.

## MESSAGE detail flag: the script used its forced-message command.
const FORCED_MESSAGE := 0x100
## DIALOG detail flag: the line right after a gallery unlock (it names the original's controls).
const GALLERY_UNLOCK := 0x100

enum Kind {
	MOVED,
	TURNED,
	BUMPED,
	DOOR_OPENED, ## value = door id
	DOOR_CLOSED, ## value = door id
	MESSAGE, ## value = string number, detail = style (0: a name or a short notice) | FORCED_MESSAGE
	DIALOG, ## value = string number, detail = dialogue style | GALLERY_UNLOCK
	THING_SHOWN, ## value = thing index
	THING_HIDDEN, ## value = thing index
	UNSUPPORTED_SCRIPT, ## value = event number, detail = argument
	CINEMATIC_STARTED,
	CINEMATIC_ENDED,
	THING_MOVING, ## value = thing index; target, duration_ms
	## value = thing index; target = where it now is; duration_ms = how long to show the move (0: at once)
	THING_ARRIVED,
	MAP_CHANGED, ## explored tiles or markers changed
	SOUND, ## value = sound number; from_tile = where; detail = 1 to avoid overlap
	CHAT_BUBBLE, ## value = thing index, detail = kind (0 hide, 1 show)
	THING_FRAME, ## value = thing index, detail = frame 0–15, or -1 = default
	WAND_CHAT, ## value = string number (0 = nothing)
	BLOCK_MOVING, ## value = block index; from_tile, to_tile, duration_ms
	BLOCK_ARRIVED, ## value = block index; to_tile = where it now is
	MONSTER_WOKE, ## value = thing index
	THING_NAMED, ## value = thing index, detail = string number
	LEVEL_CHANGE, ## value = level number, to_tile = arrival, facing = arrival facing, detail = LevelChange flags
	## value = target thing index (-1 = player), detail = damage; facing = AttackResult; from_tile = attacker tile;
	## frames = [attack class] when known
	ATTACKED,
	THING_DIED, ## value = thing index
	PLAYER_DEFEATED, ## value = a roll 0-255 (picks the wand's remark)
	EXPERIENCE, ## value = experience gained, detail = experience now
	LEVEL_UP, ## value = new level
	ITEM_GIVEN, ## value = Inventory.key, detail = count
	ITEM_TAKEN, ## value = Inventory.key, detail = count
	WEAPON_CHANGED, ## value = weapon parameter now in hand
	ATTACK_REFUSED, ## value = ammunition kind that ran short
	THING_BROKEN, ## value = thing index of the breakable smashed
	CORPSE_GIBBED, ## value = thing index of the corpse destroyed, detail = 1 when the player's blow did it
	THING_SPAWNED, ## value = thing index of a thing added during play (a drop)
	ITEM_PICKED, ## value = thing index picked up, detail = coins (0 for other items)
	HEALED, ## value = health gained, detail = thing index eaten (-1: a potion drunk)
	HEALTH_FULL, ## value = thing index left where it is (health at maximum)
	CAMERA_SEGMENT, ## value = camera path, detail = key the segment starts at; duration_ms
	PLAYER_PLACED, ## the player was put on to_tile facing `facing` without a step (a script's goto)
	MOOD_CHANGED, ## value = the dragon's mood now, 0–255
	CODE_PROMPT, ## value = code length (0: closed), detail = symbols entered so far
	CODE_RESULT, ## detail = 1 right, 0 wrong
	NOTE_ADDED, ## value = string number of the note
	SECRET_FOUND,
	SHAKE, ## duration_ms; value = a second number, meaning unknown
	TURN_PASSED,
	NO_POTIONS, ## a drink was asked for with none to drink
	NO_EFFECT, ## value = potion index that would do nothing (not drunk)
	EFFECT_ADDED, ## value = effect kind, detail = amount asked for
	EFFECT_FADING, ## an effect is in its last turns
	POTION_SELECTED, ## value = potion index the list points at
	DOOR_LOCK_CHANGED, ## value = door id, detail = 1 for locked, 0 for unlocked
	CODE_MESSAGE, ## value = CodeStrings row, detail = numeric substitution for %1
	THING_MESSAGE, ## value = CodeStrings row, detail = thing index whose name fills %1
	WATER_CHANGED, ## value = water height now (1/64 tile); duration_ms = how long the change takes to show
	WATER_BOBBING, ## value = 1 on, 0 off
	THING_SWITCHED, ## value = thing index (a lever), detail = 1 on, 0 off
	AMBIENT_SWITCHED, ## value = entry of the level's sound list, detail = 1 on, 0 off
	THING_ANIMATED, ## value = thing index; frames = frame, ms pairs played once, then its resting frame
	## value = weapon parameter used by the player; target = where it lands (x, y in tiles), detail = 1 on a miss
	WEAPON_USED,
	SHOP_OPENED,
	SHOP_PURCHASED, ## value = Inventory.key, detail = quantity
	SHOP_REFUSED, ## Gaya refused an offer; value = the offer
	ARMOUR_REPAIRED, ## value = durability restored
	RING_WORN, ## value = ring number now worn
	SECRETS_CLEARED, ## value = bonus experience for the level's last secret
	MONSTERS_CLEARED, ## value = bonus experience for the level's last monster
	PARTICLES, ## value = emitter, detail = colour number; target = where (x, y in tiles, height in 1/64 tile)
	BLACKOUT, ## duration_ms; value = 1 in from black, 0 out to black; detail = 1 when black stays after
	THING_SIZE, ## value = thing index, detail = size byte (64 = normal); duration_ms = how long the change takes
	CODE_DIALOG, ## as DIALOG, value = a CodeStrings row
	GOLD_STOLEN, ## value = string number (%1: the coins), detail = coins
	LIGHTNING, ## lightning before the player's eyes; duration_ms
	EFFECT_SPRITE, ## value = sprite number; target = where (x, y in tiles, height in 1/64 tile); duration_ms
	## carried at the limit; value = thing index left where it is, or -1 for a container's entry (detail = item key)
	ITEM_REFUSED,
}

## How an attack went (stored in `facing` of ATTACKED events).
enum AttackResult {
	MISS,
	HIT,
	CRITICAL,
}
enum LevelChange {
	FADE = 1,
	PORTAL = 2,
	COMPLETE = 4,
}

var kind: Kind
var from_tile: Vector2i
var to_tile: Vector2i
var facing: int
var value: int
var detail: int
## Thing moves: destination (x, y in tiles, z = height, 64 per tile); weapon use: where it lands.
var target: Vector3
var duration_ms: int
## THING_ANIMATED: sprite frame, milliseconds, frame, milliseconds, ...
var frames: PackedInt32Array


## One-line description used to compare event sequences (replays, tests).
func describe() -> String:
	return "%s %s>%s f%d v%d d%d %s %d" % [
		Kind.keys()[kind],
		from_tile,
		to_tile,
		facing,
		value,
		detail,
		target,
		duration_ms,
	]


static func moved(from: Vector2i, to: Vector2i, now_facing: int) -> WorldEvent:
	return _make(Kind.MOVED, from, to, now_facing)


static func placed(from: Vector2i, to: Vector2i, now_facing: int) -> WorldEvent:
	return _make(Kind.PLAYER_PLACED, from, to, now_facing)


static func turned(at: Vector2i, now_facing: int) -> WorldEvent:
	return _make(Kind.TURNED, at, at, now_facing)


static func bumped(at: Vector2i, toward: Vector2i, now_facing: int) -> WorldEvent:
	return _make(Kind.BUMPED, at, toward, now_facing)


## An event raised by a script at `at`, carrying a number (and a detail).
static func scripted(event_kind: Kind, at: Vector2i, event_value: int, event_detail: int = 0) -> WorldEvent:
	var event := _make(event_kind, at, at, -1)
	event.value = event_value
	event.detail = event_detail
	return event


static func _make(event_kind: Kind, from: Vector2i, to: Vector2i, now_facing: int) -> WorldEvent:
	var event := WorldEvent.new()
	event.kind = event_kind
	event.from_tile = from
	event.to_tile = to
	event.facing = now_facing
	return event
