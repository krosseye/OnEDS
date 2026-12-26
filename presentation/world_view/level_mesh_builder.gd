extends RefCounted
## Untextured 3D meshes for a level (walls, doors, floor and ceiling) for when
## it has no DS geometry, and the per-tile light the view samples either way.
## Units: one tile = 1.0. x east, z south (tile y), y up.

const WALL_HEIGHT := 1.0
## Light values in the source are mostly dim greys; this brings them to a
## readable range on screen.
const LIGHT_GAIN := 2.6
const MIN_LIGHT := 0.18

var level: LevelData


func _init(level_data: LevelData) -> void:
	level = level_data


func build_walls() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in level.walls.size():
		var wall := level.walls[i]
		_add_wall_quad(st, Vector2(wall.x, wall.y), Vector2(wall.z, wall.w), _wall_color(level.wall_textures[i]))
	return st.commit()


func build_door(door: LevelDoor) -> ArrayMesh:
	var s := door.segment
	var a := Vector2(s.x, s.y)
	var b := Vector2(s.z, s.w)
	var centre := (a + b) * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_wall_quad(st, a, b, Color("8a5a3c"), centre)
	return st.commit()


func build_floor_and_ceiling() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in LevelData.SIZE:
		for x in LevelData.SIZE:
			var tile := Vector2i(x, y)
			var light := light_color_at(tile)
			if light == Color.BLACK:
				continue
			var floor_shade := _tint(level.floor_color.lightened(0.15), light)
			var ceiling_shade := _tint(level.ceiling_color, light * 0.8)
			_add_flat(st, tile, 0.0, floor_shade, true)
			_add_flat(st, tile, WALL_HEIGHT, ceiling_shade, false)
	return st.commit()


## Brightness of a tile from the level's light grid (0 = outside the level).
func light_at(tile: Vector2i) -> float:
	var c := light_color_at(tile)
	return clampf(c.get_luminance(), 0.0, 1.25) if c != Color.BLACK else 0.0


## The light colour the DS gives a lit model at `at` (tiles): the light grid
## sampled bilinearly with each tile's value at its corner, cut to 5 bits a
## channel, no gain (docs/formats/ds-light.md).
func model_light(at: Vector2) -> Color:
	var corner := Vector2i(at.floor())
	var f := at - Vector2(corner)
	var sum := Color(0, 0, 0)
	for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var weight: float = (f.x if d.x else 1.0 - f.x) * (f.y if d.y else 1.0 - f.y)
		var index := (corner.y + d.y) * LevelData.SIZE + corner.x + d.x
		if LevelData.in_bounds(corner + d) and index < level.tile_light.size():
			sum += level.tile_light[index] * weight
	return Color(
		floorf(sum.r * 255.0 / 8.0) / 31.0,
		floorf(sum.g * 255.0 / 8.0) / 31.0,
		floorf(sum.b * 255.0 / 8.0) / 31.0,
	)


## Light colour of a tile, scaled to a readable range; black outside the level.
func light_color_at(tile: Vector2i) -> Color:
	if not LevelData.in_bounds(tile):
		return Color.BLACK
	var index := tile.y * LevelData.SIZE + tile.x
	if index >= level.tile_light.size():
		return Color.WHITE
	var c := level.tile_light[index]
	if c == Color.BLACK:
		return Color.BLACK
	var scaled := c * LIGHT_GAIN
	var floor_level := MIN_LIGHT - minf(scaled.get_luminance(), MIN_LIGHT)
	return Color(
		minf(scaled.r + floor_level, 1.4),
		minf(scaled.g + floor_level, 1.4),
		minf(scaled.b + floor_level, 1.4),
	)


func _wall_color(texture: int) -> Color:
	# No textures here: the texture number nudges a stone grey so materials
	# stay distinguishable.
	var hue := fmod(0.08 + texture * 0.137, 1.0)
	return Color.from_hsv(hue, 0.12, 0.62)


func _add_wall_quad(st: SurfaceTool, a: Vector2, b: Vector2, base: Color, origin: Vector2 = Vector2.ZERO) -> void:
	var middle := (a + b) / 2.0
	var along := (b - a).normalized()
	var normal := Vector2(-along.y, along.x)
	var front := light_color_at(Vector2i((middle + normal * 0.25).floor()))
	var back := light_color_at(Vector2i((middle - normal * 0.25).floor()))
	var light := front if front.get_luminance() >= back.get_luminance() else back
	# Classic grid-shooter shading: walls running north-south are a touch darker
	# than walls running east-west, which makes corners readable.
	var facing_shade := 0.82 if absf(along.x) < absf(along.y) else 1.0
	if light == Color.BLACK:
		light = Color(MIN_LIGHT, MIN_LIGHT, MIN_LIGHT)
	var color := _tint(base, light * facing_shade)
	var p0 := Vector3(a.x - origin.x, 0.0, a.y - origin.y)
	var p1 := Vector3(b.x - origin.x, 0.0, b.y - origin.y)
	var p2 := p1 + Vector3.UP * WALL_HEIGHT
	var p3 := p0 + Vector3.UP * WALL_HEIGHT
	var bottom := color.darkened(0.25)
	for v: Array in [[p0, bottom], [p1, bottom], [p2, color], [p0, bottom], [p2, color], [p3, color]]:
		var vertex: Vector3 = v[0]
		var shade: Color = v[1]
		st.set_color(shade)
		st.add_vertex(vertex)


func _add_flat(st: SurfaceTool, tile: Vector2i, height: float, color: Color, facing_up: bool) -> void:
	var x0 := float(tile.x)
	var z0 := float(tile.y)
	var corners: Array[Vector3] = [
		Vector3(x0, height, z0),
		Vector3(x0 + 1, height, z0),
		Vector3(x0 + 1, height, z0 + 1),
		Vector3(x0, height, z0 + 1),
	]
	var order := [0, 1, 2, 0, 2, 3] if facing_up else [0, 2, 1, 0, 3, 2]
	st.set_color(color)
	for i: int in order:
		st.add_vertex(corners[i])


static func _tint(base: Color, light: Color) -> Color:
	return Color(base.r * light.r, base.g * light.g, base.b * light.b, 1.0)


static func _shade(base: Color, light: float) -> Color:
	return Color(base.r * light, base.g * light, base.b * light, 1.0)
