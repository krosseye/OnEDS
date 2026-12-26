class_name GridDir
extends RefCounted
## The four facings on the tile grid. x grows east, y grows south.

enum {
	NORTH,
	EAST,
	SOUTH,
	WEST,
}

const _OFFSETS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const _NAMES: PackedStringArray = ["north", "east", "south", "west"]


static func offset(dir: int) -> Vector2i:
	return _OFFSETS[dir]


static func turned_left(dir: int) -> int:
	return (dir + 3) % 4


static func turned_right(dir: int) -> int:
	return (dir + 1) % 4


static func opposite(dir: int) -> int:
	return (dir + 2) % 4


static func name_of(dir: int) -> String:
	return _NAMES[dir]
