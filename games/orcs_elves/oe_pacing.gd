class_name OePacing
extends RefCounted
## How long the original shows a step, a turn and a monster's move. The rules
## never wait for these; presentation animates with them.

## The original's step setting: a step or turn advances by (setting + 63) /
## setting units of 64 per tile, and (setting + 255) / setting of 256 per
## quarter turn, each frame.
const STEP_SETTING := 12
## The DS's frame rate.
const FRAMES_PER_SECOND := 59.8261


static func step_units_per_frame() -> int:
	return (STEP_SETTING + 63) / STEP_SETTING


static func turn_units_per_frame() -> int:
	return (STEP_SETTING + 255) / STEP_SETTING


## The player's step: 64 units at 6 a frame, about 178 ms.
static func step_ms() -> float:
	return 64.0 / step_units_per_frame() * 1000.0 / FRAMES_PER_SECOND


## A quarter turn: 256 units at 22 a frame, about 194 ms.
static func turn_ms() -> float:
	return 256.0 / turn_units_per_frame() * 1000.0 / FRAMES_PER_SECOND


## A monster's slide over one tile; a ratling's pounce runs twice as fast.
static func slide_ms(pounce := false) -> int:
	return roundi(step_ms() / (2.0 if pounce else 1.0))
