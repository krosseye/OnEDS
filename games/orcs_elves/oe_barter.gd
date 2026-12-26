class_name OeBarter
extends RefCounted
## Orcs & Elves offers to Gaya: whether an offer is accepted, how her mood
## changes, and which reply she gives.

const REFUSED := 0
const ACCEPTED_UNDER := 1
const ACCEPTED := 2
## Her replies: hub tile (result, band); the punishment tile; the tile queued on a mood change.
const PUNISHMENT_TILE := Vector2i(1, 6)
const MOOD_CHANGE_TILE := Vector2i(0, 6)
## A mood at or below this can't be raised past it by offers.
const MOOD_OFFER_CAP := 224
const ANGRY_BELOW := 32


## Result (0 refused, 1 accepted under asking, 2–5 accepted at or over) and the
## mood change, for `offer` against `asking` at `mood`.
static func judge(asking: int, offer: int, mood: int) -> Vector2i:
	if offer == 0:
		return Vector2i(REFUSED, -64)
	var d := offer - asking
	if d > 1000:
		return Vector2i(5, 64)
	if d > 100:
		return Vector2i(4, 32)
	if d > 10:
		return Vector2i(3, 16)
	if d > 0:
		return Vector2i(ACCEPTED, 8)
	if d == 0:
		return Vector2i(ACCEPTED, 0)
	# Percent below asking, truncated toward zero, against tolerance thresholds; ×4 keeps quarters whole.
	var p := (100 * d / asking) * 4
	var t := _tolerance_quarters(mood)
	var steps: Array # [threshold percent, result, mood change], first match wins
	if asking <= 10:
		steps = [[-40, REFUSED, -8]]
	elif asking <= 100:
		steps = [[-25, REFUSED, -16], [-15, REFUSED, -8]]
	elif asking <= 1000:
		steps = [[-25, REFUSED, -32], [-15, REFUSED, -16], [-5, ACCEPTED_UNDER, -8]]
	else:
		steps = [[-50, REFUSED, -64], [-15, REFUSED, -32], [-5, ACCEPTED_UNDER, -8]]
	for step: Array in steps:
		if p <= step[0] * t:
			return Vector2i(step[1], step[2])
	# p == 0 (asking > 100, offer just under) refuses with no change: the original's quirk.
	return Vector2i(ACCEPTED_UNDER if p < 0 else REFUSED, 0)


## The mood after a change.
static func new_mood(mood: int, change: int) -> int:
	var result := clampi(mood + change, 0, 255)
	return mini(result, MOOD_OFFER_CAP) if mood <= MOOD_OFFER_CAP else result


## The reply row for a mood, 1–5.
static func band(mood: int) -> int:
	if mood < 32:
		return 1
	if mood < 96:
		return 2
	if mood < 160:
		return 3
	return 4 if mood <= MOOD_OFFER_CAP else 5


## Tolerance in quarters by the mood before the offer.
static func _tolerance_quarters(mood: int) -> int:
	if mood == 0:
		return 0
	if mood <= 32:
		return 1
	if mood <= 96:
		return 3
	if mood <= 160:
		return 4
	return 6 if mood <= MOOD_OFFER_CAP else 8
