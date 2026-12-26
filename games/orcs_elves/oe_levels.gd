class_name OeLevels
extends RefCounted
## Orcs & Elves level numbers and directions as change-map uses them.

## Level id by map number.
const IDS: PackedStringArray = [
	"m01",
	"m02",
	"m03",
	"lava",
	"bug",
	"m04",
	"m05",
	"forge",
	"m06",
	"m07",
	"m08",
	"hub",
	"menu",
	"test",
]

## GridDir by the original's direction number (0 west, 1 east, 2 north, 3 south).
const DIRECTIONS: Array[int] = [GridDir.WEST, GridDir.EAST, GridDir.NORTH, GridDir.SOUTH]

## The story chain, in order.
const STORY: PackedStringArray = ["m01", "m02", "m03", "m04", "m05", "forge", "m06", "m07", "m08"]


static func id_for(number: int) -> String:
	return IDS[number] if number >= 0 and number < IDS.size() else ""


static func number_for(id: String) -> int:
	return IDS.find(id)
