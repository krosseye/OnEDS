extends GutTest
## Smoke tests for the untextured level meshes (synthetic level only).

const LevelMeshBuilder := preload("res://presentation/world_view/level_mesh_builder.gd")


func _level() -> LevelData:
	var level := LevelData.new()
	level.floor_color = Color(0.5, 0.4, 0.3)
	level.ceiling_color = Color(0.2, 0.2, 0.2)
	level.add_wall(Vector2(1, 1), Vector2(2, 1), 53)
	level.doors.append(LevelDoor.make(Vector2(1.5, 1), Vector2(1.5, 2), 0))
	level.tile_light.resize(LevelData.SIZE * LevelData.SIZE)
	level.tile_light.fill(Color.BLACK)
	level.tile_light[1 * LevelData.SIZE + 1] = Color(0.2, 0.2, 0.2)
	level.tile_light[1 * LevelData.SIZE + 2] = Color(0.4, 0.0, 0.0)
	return level


func _vertex_count(mesh: ArrayMesh) -> int:
	if mesh.get_surface_count() == 0:
		return 0
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	return vertices.size()


func test_one_quad_per_wall_and_door() -> void:
	var builder := LevelMeshBuilder.new(_level())
	assert_eq(_vertex_count(builder.build_walls()), 6)
	assert_eq(_vertex_count(builder.build_door(builder.level.doors[0])), 6)


func test_floor_and_ceiling_only_on_lit_tiles() -> void:
	var builder := LevelMeshBuilder.new(_level())
	assert_eq(_vertex_count(builder.build_floor_and_ceiling()), 2 * 2 * 6, "two lit tiles, floor + ceiling each")


func test_light_colour_keeps_its_tint() -> void:
	var builder := LevelMeshBuilder.new(_level())
	var red := builder.light_color_at(Vector2i(2, 1))
	assert_gt(red.r, red.g)
	assert_eq(builder.light_color_at(Vector2i(5, 5)), Color.BLACK, "unlit tile")
	assert_eq(builder.light_color_at(Vector2i(-1, 0)), Color.BLACK, "outside the grid")


## docs/formats/ds-light.md: each tile's value sits at its corner; 5 bits a channel, no gain.
func test_model_light_samples_the_grid_at_tile_corners() -> void:
	var builder := LevelMeshBuilder.new(_level())
	assert_eq(
		builder.model_light(Vector2(1, 1)),
		Color(floorf(0.2 * 255 / 8) / 31, floorf(0.2 * 255 / 8) / 31, floorf(0.2 * 255 / 8) / 31),
		"a corner: that tile alone",
	)
	var between := builder.model_light(Vector2(1.5, 1))
	assert_almost_eq(between.r, floorf(0.3 * 255 / 8) / 31, 0.001, "half way to (2, 1)")
	assert_almost_eq(between.g, floorf(0.1 * 255 / 8) / 31, 0.001)
	assert_lt(builder.model_light(Vector2(1.5, 1.5)).r, between.r, "the centre also averages the dark tiles south")
