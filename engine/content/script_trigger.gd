class_name ScriptTrigger
extends RefCounted
## What starts a tile script, as bits. A command runs when its trigger bits
## share a bit with the bits of the run.
## Bit n of each group is GridDir n (north, east, south, west).

const ENTER_SHIFT := 0
const LEAVE_SHIFT := 4
const USE_SHIFT := 8
const ENTERED_FACING_SHIFT := 12

## Every use condition; also what a system trigger carries.
const USE_ANY := 0xF << USE_SHIFT


## The player arrived at the tile moving in `dir`.
static func enter(dir: int) -> int:
	return 1 << (ENTER_SHIFT + dir)


## The player is leaving the tile moving in `dir`.
static func leave(dir: int) -> int:
	return 1 << (LEAVE_SHIFT + dir)


## The tile was used by something facing `dir`.
static func use(dir: int) -> int:
	return 1 << (USE_SHIFT + dir)


## The player arrived at the tile facing `dir`, whichever way it moved.
static func entered_facing(dir: int) -> int:
	return 1 << (ENTERED_FACING_SHIFT + dir)
