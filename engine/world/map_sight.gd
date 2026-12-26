class_name MapSight
extends RefCounted
## What the player can see, for the automap:
## rays fanned across the view from the eye; each marks the first wall line,
## closed door or solid tile face it meets. Pure: reads the world, returns what
## was hit.

## The eye stands this far behind the tile centre, as the 3D view's camera does.
const EYE_BACK := 0.49
## One ray per this many degrees of the view.
const RAY_STEP_DEG := 0.5
## The DS screen's width over height.
const ASPECT := 256.0 / 192.0
const DEFAULT_FOV_Y := 72.0


## Wall segments by the tiles their bounds touch.
static func bucket(walls: PackedVector4Array) -> Dictionary:
	var by_tile := { }
	for i in walls.size():
		var w := walls[i]
		if Vector2(w.x, w.y).is_equal_approx(Vector2(w.z, w.w)):
			continue
		for y in range(floori(minf(w.y, w.w) - 0.001), floori(maxf(w.y, w.w) + 0.001) + 1):
			for x in range(floori(minf(w.x, w.z) - 0.001), floori(maxf(w.x, w.z) + 0.001) + 1):
				var key := Vector2i(x, y)
				var found: PackedInt32Array = by_tile.get(key, PackedInt32Array())
				found.append(i)
				by_tile[key] = found
	return by_tile


## What the view from `tile` facing `facing` reaches: {"walls": indices into
## `walls`, "faces": [solid tile, direction its face looks]}. `blockers` are
## extra segments that stop sight without being marked (closed doors).
static func look(
	level: LevelData,
	walls: PackedVector4Array,
	by_tile: Dictionary,
	blockers: PackedVector4Array,
	tile: Vector2i,
	facing: int,
) -> Dictionary:
	var forward := Vector2(GridDir.offset(facing))
	var eye := Vector2(tile) + Vector2(0.5, 0.5) - forward * EYE_BACK
	var fov_y := level.view_fov_y if level.view_fov_y > 0.0 else DEFAULT_FOV_Y
	var half := atan(tan(deg_to_rad(fov_y) / 2.0) * ASPECT)
	var rays := ceili(rad_to_deg(half * 2.0) / RAY_STEP_DEG)
	var seen_walls := { }
	var seen_faces := { }
	for r in rays + 1:
		var dir := forward.rotated(-half + 2.0 * half * r / rays)
		var hit := _cast(level, walls, by_tile, blockers, eye, dir)
		if hit.has("wall"):
			seen_walls[hit.wall] = true
		elif hit.has("face"):
			seen_faces[hit.face] = true
	return { "walls": seen_walls.keys(), "faces": seen_faces.keys() }


## Walks the grid from `eye` along `dir` (DDA) to the first thing that stops sight.
static func _cast(
	level: LevelData,
	walls: PackedVector4Array,
	by_tile: Dictionary,
	blockers: PackedVector4Array,
	eye: Vector2,
	dir: Vector2,
) -> Dictionary:
	var cell := Vector2i(eye.floor())
	var step := Vector2i(int(signf(dir.x)), int(signf(dir.y)))
	var t_delta := Vector2(absf(1.0 / dir.x) if dir.x != 0.0 else INF, absf(1.0 / dir.y) if dir.y != 0.0 else INF)
	var next_x := (cell.x + (1 if step.x > 0 else 0) - eye.x) / dir.x if dir.x != 0.0 else INF
	var next_y := (cell.y + (1 if step.y > 0 else 0) - eye.y) / dir.y if dir.y != 0.0 else INF
	for i in LevelData.SIZE * 3:
		var t_exit := minf(next_x, next_y)
		var best := t_exit + 0.0001
		var found := -1
		for index: int in by_tile.get(cell, PackedInt32Array()):
			var t := _hit(eye, dir, walls[index])
			if t >= 0.0 and t < best:
				best = t
				found = index
		for blocker in blockers:
			var t := _hit(eye, dir, blocker)
			if t >= 0.0 and t <= t_exit + 0.0001 and t < best:
				return { }
		if found >= 0:
			return { "wall": found }
		var moved_x := next_x < next_y
		var from := cell
		if moved_x:
			cell.x += step.x
			next_x += t_delta.x
		else:
			cell.y += step.y
			next_y += t_delta.y
		if not LevelData.in_bounds(cell):
			return { }
		if level.is_solid(cell):
			# The face of `cell` that looks back toward where the ray came from.
			return { "face": [cell, _dir_of(from - cell)] }
	return { }


## Distance along the ray to segment `w`, or -1 when it misses.
static func _hit(eye: Vector2, dir: Vector2, w: Vector4) -> float:
	var a := Vector2(w.x, w.y)
	var edge := Vector2(w.z, w.w) - a
	var denominator := dir.cross(edge)
	if absf(denominator) < 1e-9:
		return -1.0
	var to_a := a - eye
	var t := to_a.cross(edge) / denominator
	var u := to_a.cross(dir) / denominator
	return t if t > 0.0 and u >= -0.001 and u <= 1.001 else -1.0


static func _dir_of(offset: Vector2i) -> int:
	for dir in 4:
		if GridDir.offset(dir) == offset:
			return dir
	return 0
