extends RefCounted
## The automap: explored tiles, wall lines and solid tile faces seen, and
## markers. GridWorld owns one and passes itself to what needs the level, doors
## or the player; each change returns how many map parts are new, and GridWorld
## announces them.

## Saved with the level's progress under these names (GridWorld's save fields).
const SAVED_FIELDS: Array[StringName] = [&"_explored", &"_markers", &"_seen_walls", &"_seen_faces"]

## 1 per explored tile, index y * 32 + x.
var _explored := PackedByteArray()
## Marker kinds by tile, as bits.
var _markers: Dictionary[Vector2i, int] = { }
## 1 per wall segment seen (wall_segments order); per solid tile, bit
## `dir` set when its face toward `dir` has been seen.
var _seen_walls := PackedByteArray()
var _seen_faces := PackedByteArray()
## Wall segments by tile for MapSight; dropped when the walls change.
var _sight_buckets := { }


func is_explored(tile: Vector2i) -> bool:
	return LevelData.in_bounds(tile) and _explored.size() > 0 and _explored[tile.y * LevelData.SIZE + tile.x] == 1


## Markers by tile, as bits: bit k set = a kind k marker (kinds stack).
func markers() -> Dictionary[Vector2i, int]:
	return _markers.duplicate()


## Adds a kind to the tile; false outside the level.
func set_marker(tile: Vector2i, kind: int) -> bool:
	if not LevelData.in_bounds(tile):
		return false
	_markers[tile] = _markers.get(tile, 0) | (1 << kind)
	return true


## Clears one kind from the tile; false when it had none.
func clear_marker(tile: Vector2i, kind: int) -> bool:
	var bits: int = _markers.get(tile, 0)
	if not bits & (1 << kind):
		return false
	bits &= ~(1 << kind)
	if bits == 0:
		_markers.erase(tile)
	else:
		_markers[tile] = bits
	return true


## The walls moved (a block arrived) or were loaded: sight is bucketed again.
func forget_sight() -> void:
	_sight_buckets = { }


## The tile and each neighbour the player could step to now, then what the view
## from it reaches.
func explore_around(world: GridWorld, tile: Vector2i) -> int:
	var changed := _explore(tile)
	for dir in 4:
		var next := tile + GridDir.offset(dir)
		if LevelData.in_bounds(next) and _passable(world, tile, next):
			changed += _explore(next)
	# Diagonals too, when reachable around either corner.
	for corner: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
		var diagonal := tile + corner
		var side_x := tile + Vector2i(corner.x, 0)
		var side_y := tile + Vector2i(0, corner.y)
		if (
			LevelData.in_bounds(diagonal)
			and (
				(LevelData.in_bounds(side_x) and _passable(world, tile, side_x) and _passable(world, side_x, diagonal))
				or (
					LevelData.in_bounds(side_y) and _passable(world, tile, side_y)
					and _passable(world, side_y, diagonal)
				)
			)
		):
			changed += _explore(diagonal)
	return changed + _look(world, tile)


## Gives the map inside `rect`: wall lines whose midpoints lie inside
## and the faces of solid tiles inside are seen; tiles inside holding a marker
## of `revealed_kind` are explored. No other floor is explored.
func give_map(world: GridWorld, rect: Rect2i, revealed_kind: int) -> int:
	var changed := 0
	var segments := world.wall_segments()
	for i in segments.size():
		var w := segments[i]
		if rect.has_point(Vector2i(((Vector2(w.x, w.y) + Vector2(w.z, w.w)) / 2.0).floor())):
			changed += _see_wall(i, segments.size())
	for tile: Vector2i in _markers:
		if rect.has_point(tile) and _markers[tile] & (1 << revealed_kind):
			changed += _explore(tile)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var tile := Vector2i(x, y)
			if not LevelData.in_bounds(tile) or not world.level.is_solid(tile):
				continue
			for dir in 4:
				var next := tile + GridDir.offset(dir)
				if LevelData.in_bounds(next) and not world.level.is_solid(next):
					changed += _see_face(tile, dir)
	return changed


## Explores every tile inside the level (the console's whole-map cheat).
func explore_all(world: GridWorld) -> int:
	var changed := 0
	for y in LevelData.SIZE:
		for x in LevelData.SIZE:
			if not world.level.is_solid(Vector2i(x, y)):
				changed += _explore(Vector2i(x, y))
	return changed + _see_beside_explored(world)


## Wall segments seen so far, as `segments` (the walls now) has them.
func seen_walls(segments: PackedVector4Array) -> PackedVector4Array:
	var shown := PackedVector4Array()
	for i in mini(_seen_walls.size(), segments.size()):
		if _seen_walls[i] == 1:
			shown.append(segments[i])
	return shown


## Solid tile faces seen so far, as segments in tiles.
func seen_solid_edges() -> PackedVector4Array:
	var edges := PackedVector4Array()
	for index in _seen_faces.size():
		var bits := _seen_faces[index]
		if bits == 0:
			continue
		var c := Vector2(index % LevelData.SIZE, index / LevelData.SIZE) + Vector2(0.5, 0.5)
		for dir in 4:
			if bits & (1 << dir):
				var d := Vector2(GridDir.offset(dir)) * 0.5
				var a := c + d - d.orthogonal()
				var b := c + d + d.orthogonal()
				edges.append(Vector4(a.x, a.y, b.x, b.y))
	return edges


## Marks what the view from `tile` reaches; returns how many are new.
func _look(world: GridWorld, tile: Vector2i) -> int:
	var segments := world.wall_segments()
	if _sight_buckets.is_empty():
		_sight_buckets = MapSight.bucket(segments)
	var blockers := PackedVector4Array()
	for door in world.level.doors:
		if not world.is_door_open(door.id):
			blockers.append(door.segment)
	var seen := MapSight.look(world.level, segments, _sight_buckets, blockers, tile, world.player_facing)
	var changed := 0
	for index: int in seen.walls:
		changed += _see_wall(index, segments.size())
	for face: Array in seen.faces:
		var face_tile: Vector2i = face[0]
		var side: int = face[1]
		changed += _see_face(face_tile, side)
	return changed


## Marks the walls and solid faces next to explored tiles (the whole-map cheat).
func _see_beside_explored(world: GridWorld) -> int:
	var changed := 0
	var segments := world.wall_segments()
	for i in segments.size():
		var w := segments[i]
		var a := Vector2(w.x, w.y)
		var b := Vector2(w.z, w.w)
		if a.is_equal_approx(b):
			continue
		var normal := (b - a).normalized().orthogonal() * 0.25
		var middle := (a + b) / 2.0
		if is_explored(Vector2i((middle + normal).floor())) or is_explored(Vector2i((middle - normal).floor())):
			changed += _see_wall(i, segments.size())
	for y in LevelData.SIZE:
		for x in LevelData.SIZE:
			var tile := Vector2i(x, y)
			if not is_explored(tile):
				continue
			for dir in 4:
				var next := tile + GridDir.offset(dir)
				if LevelData.in_bounds(next) and world.level.is_solid(next):
					changed += _see_face(next, GridDir.opposite(dir))
	return changed


## A step ignoring things: walls, solid tiles and closed doors only.
static func _passable(world: GridWorld, from: Vector2i, to: Vector2i) -> bool:
	if world.walls.is_step_blocked(from, to) or world.level.is_solid(to):
		return false
	var door := world.door_at(to)
	return door == null or world.is_door_open(door.id)


func _explore(tile: Vector2i) -> int:
	if _explored.is_empty():
		_explored.resize(LevelData.SIZE * LevelData.SIZE)
	var index := tile.y * LevelData.SIZE + tile.x
	if _explored[index] == 1:
		return 0
	_explored[index] = 1
	return 1


func _see_wall(index: int, wall_count: int) -> int:
	if _seen_walls.size() != wall_count:
		_seen_walls.resize(wall_count)
	if _seen_walls[index] == 1:
		return 0
	_seen_walls[index] = 1
	return 1


func _see_face(solid: Vector2i, dir: int) -> int:
	if _seen_faces.is_empty():
		_seen_faces.resize(LevelData.SIZE * LevelData.SIZE)
	var index := solid.y * LevelData.SIZE + solid.x
	if _seen_faces[index] & (1 << dir):
		return 0
	_seen_faces[index] |= 1 << dir
	return 1
