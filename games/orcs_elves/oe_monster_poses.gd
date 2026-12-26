class_name OeMonsterPoses
extends RefCounted
## Monsters' sprite frames while they act:
## frame, milliseconds pairs for WorldEvent.THING_ANIMATED.

const LEAP_FRAME := 2
const POUNCE_FRAME := 3
const HURT_FRAME := 6
const DYING_FRAME := 7
## A frame's windup before its strike frame (the next one).
const WINDUP_MS := 150
const LEAP_MS := 250
const HURT_MS := 250
const DYING_MS := 250
## Family 3 winds up longer; family 19 (a boss) lies dying 10 s.
const SLOW_WINDUP_FAMILY := 3
const SLOW_WINDUP_MS := 350
const SLOW_DYING_FAMILY := 19
const SLOW_DYING_MS := 10000
## Long enough for a held pose to last until the next turn replaces it.
const HOLD_MS := 10000
## Attack 42 uses the first pair whichever it is.
const FIRST_PAIR_ATTACK := 42


## One attack: per strike, the windup frame then the strike frame, until
## twice the record's strike time (+0x1E × 10 ms) has passed. The family's
## second attack uses frames 4 and 5, the pounce (14) strikes with frame 3
## at once (after `leaped`: frame 2 first), any other 2 then 3.
## shortcut: families 6 and 12 choose their frames by more rules, and
## family 19's own timing; port them when those monsters are compared.
static func attack(record: AttackRecord, attacks: PackedInt32Array, family: int, leaped := false) -> PackedInt32Array:
	var frames := PackedInt32Array()
	if leaped:
		frames.append_array([LEAP_FRAME, LEAP_MS])
	var length := 2 * record.unknown_1e * 10
	var windup := SLOW_WINDUP_MS if family == SLOW_WINDUP_FAMILY else WINDUP_MS
	for strike in maxi(record.strikes, 1):
		if record.number == OeCombatRules.POUNCE_ATTACK:
			frames.append_array([POUNCE_FRAME, length])
			continue
		var first := 4 if attacks.size() > 1 and record.number == attacks[1] else 2
		if record.number == FIRST_PAIR_ATTACK:
			first = 2
		frames.append_array([first, mini(windup, length), first + 1, maxi(length - windup, 0)])
	return frames


## The second attack's windup frame held until the next turn's strike.
static func readied() -> PackedInt32Array:
	return PackedInt32Array([4, HOLD_MS])


## A held pose given up: one tick of frame 0, then the resting frame.
static func at_rest() -> PackedInt32Array:
	return PackedInt32Array([0, 1])


static func hurt() -> PackedInt32Array:
	return PackedInt32Array([HURT_FRAME, HURT_MS])


## shortcut: family 12 subtype 1 lies dying 600 ms on the DS; we do not keep subtypes.
static func dying(family: int) -> PackedInt32Array:
	return PackedInt32Array([DYING_FRAME, SLOW_DYING_MS if family == SLOW_DYING_FAMILY else DYING_MS])


static func event(index: int, at: Vector2i, frames: PackedInt32Array) -> WorldEvent:
	var animated := WorldEvent.scripted(WorldEvent.Kind.THING_ANIMATED, at, index)
	animated.frames = frames
	return animated
