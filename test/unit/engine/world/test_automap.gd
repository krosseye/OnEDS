extends GutTest
## The automap: exploring, seen walls, and the O&E marker and map events.

const Op := OeScriptHandler.Op


func _world(commands: Array[ScriptCommand] = [], walls: Array[Vector4] = []) -> GridWorld:
	var level := LevelData.new()
	for w in walls:
		level.add_wall(Vector2(w.x, w.y), Vector2(w.z, w.w))
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.scripts = [TileScript.make(Vector2i(5, 4), commands)]
	return GridWorld.new(level, OeScriptHandler.new())


func test_start_explores_the_tile_and_its_neighbours() -> void:
	var world := _world()
	assert_false(world.is_explored(Vector2i(5, 5)), "nothing before the level starts")
	var events := world.apply(WorldCommand.Kind.START)
	for t: Vector2i in [Vector2i(5, 5), Vector2i(5, 4), Vector2i(6, 5), Vector2i(5, 6), Vector2i(4, 5)]:
		assert_true(world.is_explored(t), str(t))
	assert_false(world.is_explored(Vector2i(5, 3)))
	assert_eq(events[-1].kind, WorldEvent.Kind.MAP_CHANGED)


func test_walls_hide_neighbours() -> void:
	var world := _world()
	world.level.add_wall(Vector2(5, 5), Vector2(6, 5))
	world.walls = WallGrid.new(world.level.walls)
	world.apply(WorldCommand.Kind.START)
	assert_false(world.is_explored(Vector2i(5, 4)))


func test_steps_explore_further() -> void:
	var world := _world()
	world.apply(WorldCommand.Kind.START)
	world.apply(WorldCommand.Kind.TURN_RIGHT)
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	for t: Vector2i in [Vector2i(6, 4), Vector2i(7, 5), Vector2i(6, 6)]:
		assert_true(world.is_explored(t), str(t))


func test_mark_and_unmark() -> void:
	var world := _world([ScriptCommand.make(Op.MARK_TILE, (4 * 32 + 3) | (2 << 16), ScriptTrigger.USE_ANY)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(world.map_markers(), { Vector2i(3, 4): 1 << 2 } as Dictionary[Vector2i, int])
	assert_eq(events[-1].kind, WorldEvent.Kind.MAP_CHANGED)
	world.clear_map_marker(Vector2i(3, 4), 2, Vector2i.ZERO)
	assert_true(world.map_markers().is_empty())


func test_kinds_stack_and_unmark_clears_only_its_kind() -> void:
	var world := _world([ScriptCommand.make(Op.UNMARK_TILE, (4 * 32 + 3) | (1 << 16), ScriptTrigger.USE_ANY)])
	world.set_map_marker(Vector2i(3, 4), 0, Vector2i.ZERO)
	world.set_map_marker(Vector2i(3, 4), 1, Vector2i.ZERO)
	assert_eq(world.map_markers()[Vector2i(3, 4)], 0b11)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.map_markers(), { Vector2i(3, 4): 0b01 } as Dictionary[Vector2i, int])


func test_kind_3_is_no_map_marker() -> void:
	var world := _world([ScriptCommand.make(Op.MARK_TILE, (4 * 32 + 3) | (3 << 16), ScriptTrigger.USE_ANY)])
	world.apply(WorldCommand.Kind.USE)
	assert_true(world.map_markers().is_empty())


func test_give_map_reveals_walls_and_the_way_on_in_its_rectangle() -> void:
	# Rectangle x 8, y 0, 8 wide, 6 tall.
	var world := _world(
		[ScriptCommand.make(Op.GIVE_MAP, (8 << 24) | (0 << 16) | (8 << 8) | 6, ScriptTrigger.USE_ANY)],
		[Vector4(10, 2, 11, 2), Vector4(20, 2, 21, 2)],
	)
	world.level.set_solid(Vector2i(12, 3))
	world.set_map_marker(Vector2i(9, 1), 1, Vector2i.ZERO)
	world.set_map_marker(Vector2i(20, 1), 1, Vector2i.ZERO)
	world.apply(WorldCommand.Kind.USE)
	assert_true(world.seen_walls().has(Vector4(10, 2, 11, 2)), "a wall inside")
	assert_false(world.seen_walls().has(Vector4(20, 2, 21, 2)), "a wall outside")
	assert_eq(world.seen_solid_edges().size(), 4, "the solid tile's faces")
	assert_true(world.is_explored(Vector2i(9, 1)), "the way on inside")
	assert_false(world.is_explored(Vector2i(20, 1)), "the way on outside")
	assert_false(world.is_explored(Vector2i(10, 1)), "no other floor")


func test_diagonals_are_explored_unless_both_corners_are_closed() -> void:
	var world := _world([], [Vector4(6, 5, 6, 6), Vector4(5, 5, 6, 5)]) # east and north of (5,5)
	world.apply(WorldCommand.Kind.START)
	assert_true(world.is_explored(Vector2i(4, 4)), "north-west: round the open west side")
	assert_true(world.is_explored(Vector2i(6, 6)), "south-east: round the open south side")
	assert_false(world.is_explored(Vector2i(6, 4)), "north-east: both ways closed")


func test_walls_in_view_are_seen_beyond_the_explored_floor() -> void:
	# Far ahead (north), behind that one, and behind the player.
	var world := _world([], [Vector4(4, 1, 7, 1), Vector4(4, 0, 7, 0), Vector4(4, 9, 7, 9)])
	world.apply(WorldCommand.Kind.START)
	assert_false(world.is_explored(Vector2i(5, 1)), "its floor is not explored")
	assert_eq(world.seen_walls(), PackedVector4Array([Vector4(4, 1, 7, 1)]), "only the near wall ahead")
	world.apply(WorldCommand.Kind.TURN_LEFT)
	world.apply(WorldCommand.Kind.TURN_LEFT)
	assert_true(Array(world.seen_walls()).has(Vector4(4, 9, 7, 9)), "turning shows the one behind")


func test_solid_faces_in_view_are_seen() -> void:
	var world := _world()
	world.level.set_solid(Vector2i(5, 2))
	world.apply(WorldCommand.Kind.START)
	var edges := Array(world.seen_solid_edges())
	assert_true(edges.has(Vector4(6, 3, 5, 3)) or edges.has(Vector4(5, 3, 6, 3)), "the south face of (5,2)")
