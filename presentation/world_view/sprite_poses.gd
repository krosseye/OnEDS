extends RefCounted
## Which sprite frame each monster shows over time: sequences the world asks
## for play once, then back to the resting frame; at rest, frames 0 and 1 take
## turns every 4 s or more (staggered per monster) and at each step.

const IDLE_MS := 4000
## The DS adds 0–2040 ms per monster (its entity's address); we take it from the index.
const IDLE_SPREAD := 256
const IDLE_SPREAD_MS := 8
## Family 2 (the mimic) waits three times as long.
const SLOW_IDLE_FAMILY := 2

## Per thing: resting frame (-1 = default).
var _resting: Dictionary[int, int] = { }
## Per thing: [frames, position in it, ms left of that frame].
var _playing: Dictionary[int, Array] = { }
## Per idling thing: [ms between turns, ms until the next turn, frame now (0 or 1)].
var _idle: Dictionary[int, Array] = { }


## A monster that takes turns between frames 0 and 1 while at rest.
func add_idler(index: int, family: int) -> void:
	var wait := IDLE_MS + (index * 40 % IDLE_SPREAD) * IDLE_SPREAD_MS
	if family == SLOW_IDLE_FAMILY:
		wait *= 3
	_idle[index] = [wait, wait, 0]


## The frame `index` shows when nothing plays (a corpse's, a script's); returns
## the frame to show now, or null while a sequence plays.
func rest(index: int, frame: int) -> Variant:
	_resting[index] = frame
	if _playing.has(index):
		return null
	return shown(index)


func play(index: int, frames: PackedInt32Array) -> int:
	if frames.size() < 2:
		return shown(index)
	_playing[index] = [frames, 0, float(frames[1])]
	return frames[0]


## A step's end: an idler turns to its other frame and waits afresh (the DS's
## end-of-step handler). Returns the frame to show, or null for no change.
func stepped(index: int) -> Variant:
	if not _idle.has(index) or _playing.has(index) or _resting.get(index, -1) > 0:
		return null
	var idle: Array = _idle[index]
	idle[2] = 1 - idle[2]
	idle[1] = idle[0]
	return idle[2]


## The frame `index` shows at rest.
func shown(index: int) -> int:
	var frame: int = _resting.get(index, -1)
	if frame <= 0 and _idle.has(index):
		return _idle[index][2]
	return frame


## Moves every clock on by `ms`; returns {thing index: frame} for those that change.
func tick(ms: float) -> Dictionary[int, int]:
	var changed: Dictionary[int, int] = { }
	for index: int in _playing.keys():
		var state: Array = _playing[index]
		var frames: PackedInt32Array = state[0]
		state[2] -= ms
		while state[2] <= 0.0:
			state[1] += 2
			if state[1] >= frames.size():
				_playing.erase(index)
				changed[index] = shown(index)
				break
			state[2] += frames[state[1] + 1]
			changed[index] = frames[state[1]]
	for index: int in _idle:
		if _playing.has(index) or _resting.get(index, -1) > 0:
			continue
		var idle: Array = _idle[index]
		idle[1] -= ms
		if idle[1] <= 0.0:
			idle[1] += idle[0]
			idle[2] = 1 - idle[2]
			changed[index] = idle[2]
	return changed
