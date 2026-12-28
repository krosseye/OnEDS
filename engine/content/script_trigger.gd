class_name ScriptTrigger
extends RefCounted
## What starts a tile script, as bits. A command runs when its trigger bits
## share a bit with the bits of the run.
## Bit n of each group is GridDir n (north, east, south, west).

const ENTER_SHIFT := 0
const LEAVE_SHIFT := 4
const USE_SHIFT := 8
const FACING_SHIFT := 12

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


## The player on the tile now faces `dir`: they arrived so, whichever way they moved, or turned there.
static func facing(dir: int) -> int:
	return 1 << (FACING_SHIFT + dir)
