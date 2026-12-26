class_name LevelDoor
extends Resource
## A door: a line through a tile centre that scripts open, close, lock and
## unlock. A closed door blocks its tile.

## Segment (x1, y1, x2, y2) in tile units; it runs through the door tile's centre.
@export var segment: Vector4
## Identifier scripts use to name this door.
@export var id: int
## Texture number of the door's face (0 = none).
@export var texture: int
## Display name from the player's own game files; empty when unknown.
@export var name: String
@export var locked: bool
@export var open: bool
## 3D model of the door in tile units, centred on the door tile, if known.
@export var model: LevelSurface
## An alternate skin for the same model while the door is locked.
@export var locked_image: Image


static func make(
	from: Vector2,
	to: Vector2,
	door_id: int,
	door_texture: int = 0,
	is_locked: bool = false,
	is_open: bool = false,
) -> LevelDoor:
	var door := LevelDoor.new()
	door.segment = Vector4(from.x, from.y, to.x, to.y)
	door.id = door_id
	door.texture = door_texture
	door.locked = is_locked
	door.open = is_open
	return door


## The tile the door line runs through.
func tile() -> Vector2i:
	return Vector2i(((Vector2(segment.x, segment.y) + Vector2(segment.z, segment.w)) / 2.0).floor())


## True when the line runs north-south (constant x).
func runs_north_south() -> bool:
	return is_equal_approx(segment.x, segment.z)
