class_name WallGrid
extends RefCounted
## Which steps between neighbouring tiles are blocked by walls.

const SIZE := LevelData.SIZE

## blocked_east[i]: step from tile i to its east neighbour is blocked.
var _blocked_east := PackedByteArray()
## blocked_south[i]: step from tile i to its south neighbour is blocked.
var _blocked_south := PackedByteArray()


func _init(walls: PackedVector4Array) -> void:
	_blocked_east.resize(SIZE * SIZE)
	_blocked_south.resize(SIZE * SIZE)
	for wall in walls:
		_add_wall(wall)


func is_step_blocked(from: Vector2i, to: Vector2i) -> bool:
	if not LevelData.in_bounds(from) or not LevelData.in_bounds(to):
		return true
	var delta := to - from
	if absi(delta.x) + absi(delta.y) != 1:
		push_error("WallGrid: tiles %s and %s are not neighbours" % [from, to])
		return true
	if delta.x == 1:
		return _blocked_east[_index(from)] == 1
	if delta.x == -1:
		return _blocked_east[_index(to)] == 1
	if delta.y == 1:
		return _blocked_south[_index(from)] == 1
	return _blocked_south[_index(to)] == 1


func _add_wall(wall: Vector4) -> void:
	var w1 := Vector2(wall.x, wall.y)
	var w2 := Vector2(wall.z, wall.w)
	# Only paths whose bounding box can meet the wall need testing.
	var x0 := maxi(floori(minf(w1.x, w2.x) - 1.0), 0)
	var x1 := mini(ceili(maxf(w1.x, w2.x)), SIZE - 1)
	var y0 := maxi(floori(minf(w1.y, w2.y) - 1.0), 0)
	var y1 := mini(ceili(maxf(w1.y, w2.y)), SIZE - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var centre := Vector2(x + 0.5, y + 0.5)
			if x + 1 < SIZE and path_crosses_wall(centre, centre + Vector2(1, 0), w1, w2):
				_blocked_east[_index(Vector2i(x, y))] = 1
			if y + 1 < SIZE and path_crosses_wall(centre, centre + Vector2(0, 1), w1, w2):
				_blocked_south[_index(Vector2i(x, y))] = 1


## P and Q strictly on opposite sides of the wall's line, and the wall's end
## points on opposite sides of (or on) the line through P and Q.
static func path_crosses_wall(p: Vector2, q: Vector2, w1: Vector2, w2: Vector2) -> bool:
	var side_p := _orient(w1, w2, p)
	var side_q := _orient(w1, w2, q)
	if side_p == 0.0 or side_q == 0.0 or (side_p > 0.0) == (side_q > 0.0):
		return false
	var side_w1 := _orient(p, q, w1)
	var side_w2 := _orient(p, q, w2)
	return side_w1 == 0.0 or side_w2 == 0.0 or (side_w1 > 0.0) != (side_w2 > 0.0)


static func _orient(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)


static func _index(tile: Vector2i) -> int:
	return tile.y * SIZE + tile.x
