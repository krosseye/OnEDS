extends GutTest
## GridWorld: steps, turns, walls and blocking things.

const W := preload("res://test/fixtures/worlds.gd")


func _level(start: Vector2i = Vector2i(5, 5), facing: int = GridDir.NORTH) -> LevelData:
	var level := LevelData.new()
	level.start_tile = start
	level.start_facing = facing
	return level


func _world_with_wall(from: Vector2, to: Vector2, start: Vector2i, facing: int) -> GridWorld:
	var level := _level(start, facing)
	level.add_wall(from, to)
	return GridWorld.new(level)


func test_move_forward_on_empty_level() -> void:
	var world := GridWorld.new(_level())
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 4))
	assert_eq(events[0].kind, WorldEvent.Kind.MOVED)
	assert_eq(W.of_kind(events, WorldEvent.Kind.MOVED).size(), 1)


func test_turn_left_cycles_west_south_east_north() -> void:
	var world := GridWorld.new(_level())
	var seen: Array[int] = []
	for i in 4:
		world.apply(WorldCommand.Kind.TURN_LEFT)
		seen.append(world.player_facing)
	assert_eq(seen, [GridDir.WEST, GridDir.SOUTH, GridDir.EAST, GridDir.NORTH] as Array[int])
	assert_eq(world.player_tile, Vector2i(5, 5), "turning never moves")


func test_turn_right_from_north_faces_east() -> void:
	var world := GridWorld.new(_level())
	world.apply(WorldCommand.Kind.TURN_RIGHT)
	assert_eq(world.player_facing, GridDir.EAST)


func test_wall_on_shared_edge_blocks() -> void:
	var world := _world_with_wall(Vector2(5, 5), Vector2(6, 5), Vector2i(5, 5), GridDir.NORTH)
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 5))
	assert_eq(events[0].kind, WorldEvent.Kind.BUMPED)


func test_blocking_is_symmetric() -> void:
	var world := _world_with_wall(Vector2(5, 5), Vector2(6, 5), Vector2i(5, 4), GridDir.SOUTH)
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 4))


func test_wall_end_point_on_path_blocks() -> void:
	var world := _world_with_wall(Vector2(5.5, 5), Vector2(6.5, 5), Vector2i(5, 4), GridDir.SOUTH)
	assert_false(world.can_step(Vector2i(5, 4), Vector2i(5, 5)))


func test_wall_through_destination_centre_does_not_block() -> void:
	var world := _world_with_wall(Vector2(5, 5.5), Vector2(6, 5.5), Vector2i(5, 4), GridDir.SOUTH)
	assert_true(world.can_step(Vector2i(5, 4), Vector2i(5, 5)))


func test_grid_edge_blocks() -> void:
	var world := GridWorld.new(_level(Vector2i(0, 0), GridDir.WEST))
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(0, 0))
	assert_eq(events[0].kind, WorldEvent.Kind.BUMPED)


func test_move_back_steps_opposite_facing() -> void:
	var world := GridWorld.new(_level(Vector2i(5, 5), GridDir.EAST))
	world.apply(WorldCommand.Kind.MOVE_BACK)
	assert_eq(world.player_tile, Vector2i(4, 5))
	assert_eq(world.player_facing, GridDir.EAST, "moving back keeps facing")


func test_wall_parallel_to_path_does_not_block() -> void:
	var world := _world_with_wall(Vector2(5, 4), Vector2(5, 6), Vector2i(5, 4), GridDir.SOUTH)
	assert_true(world.can_step(Vector2i(5, 4), Vector2i(5, 5)))


func test_reachable_stops_at_a_closed_box() -> void:
	var level := _level(Vector2i(1, 1))
	level.add_wall(Vector2(1, 1), Vector2(3, 1))
	level.add_wall(Vector2(3, 1), Vector2(3, 3))
	level.add_wall(Vector2(3, 3), Vector2(1, 3))
	level.add_wall(Vector2(1, 3), Vector2(1, 1))
	var world := GridWorld.new(level)
	assert_eq(world.reachable_from(Vector2i(1, 1)).size(), 4)


func test_solid_tile_blocks_entry() -> void:
	var level := _level()
	level.set_solid(Vector2i(5, 4))
	var world := GridWorld.new(level)
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 5))
	assert_eq(events[0].kind, WorldEvent.Kind.BUMPED)


func _world_with_thing(at: Vector2, category: ThingCategory.Kind) -> GridWorld:
	var level := _level()
	var thing := LevelThing.make(at, 1, 0)
	thing.category = category
	level.things.append(thing)
	return GridWorld.new(level)


func test_water_survives_a_revisit() -> void:
	var level := _level()
	level.water_height = 18
	var world := GridWorld.new(level)
	assert_eq(world.water_height, 18, "starts at the header's height")
	world.set_water(10, 0, world.player_tile)
	world.set_water_bobbing(true, world.player_tile)
	var state := world.save_level_progress()
	var again := GridWorld.new(level)
	assert_true(again.load_level_progress(state))
	assert_eq([again.water_height, again.water_bobbing], [10, true])


func test_thing_that_starts_hidden_is_hidden_and_does_not_block() -> void:
	var level := _level()
	var thing := W.monster(Vector2(5.5, 4.5), null, 1)
	thing.starts_hidden = true
	level.things.append(thing)
	var world := GridWorld.new(level)
	assert_true(world.is_thing_hidden(0))
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 4))


## m03 (14, 13): a monster crossing a hidden one's tile must not leave it unregistered once shown.
func test_shown_monster_blocks_after_another_crossed_its_tile() -> void:
	var level := _level()
	var hidden := W.monster(Vector2(5.5, 4.5), CombatStats.make(10, 0, 0, 0), 1)
	hidden.starts_hidden = true
	level.things.append(hidden)
	level.things.append(W.monster(Vector2(6.5, 4.5), CombatStats.make(10, 0, 0, 0), 1))
	var world := GridWorld.new(level)
	world.move_thing(1, Vector3(5.5, 4.5, 0), 0, Vector2i.ZERO)
	world.move_thing(1, Vector3(4.5, 4.5, 0), 0, Vector2i.ZERO)
	world.set_thing_hidden(0, false, Vector2i.ZERO)
	assert_eq(world.blocker_at(Vector2i(5, 4)), hidden)


func test_monster_blocks_its_tile() -> void:
	var world := _world_with_thing(Vector2(5.5, 4.5), ThingCategory.Kind.MONSTER)
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 5))
	assert_eq(events[0].kind, WorldEvent.Kind.BUMPED)
	assert_not_null(world.blocker_at(Vector2i(5, 4)))


func test_item_does_not_block() -> void:
	var world := _world_with_thing(Vector2(5.5, 4.5), ThingCategory.Kind.ITEM)
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 4))


func test_thing_on_an_edge_without_facing_does_not_block() -> void:
	var world := _world_with_thing(Vector2(5.5, 5.0), ThingCategory.Kind.FURNITURE)
	assert_true(world.can_step(Vector2i(5, 5), Vector2i(5, 4)))


func test_blocking_categories_match_spec() -> void:
	var blocking: Array[ThingCategory.Kind] = []
	for kind: ThingCategory.Kind in ThingCategory.Kind.values():
		if ThingCategory.blocks_movement(kind):
			blocking.append(kind)
	assert_eq(
		blocking,
		[
			ThingCategory.Kind.MONSTER,
			ThingCategory.Kind.FURNITURE,
			ThingCategory.Kind.BREAKABLE,
			ThingCategory.Kind.DOOR,
		]
		as Array[ThingCategory.Kind],
	)


func _world_with_door(open: bool, locked: bool = false) -> GridWorld:
	var level := _level()
	level.doors.append(LevelDoor.make(Vector2(5, 4.5), Vector2(6, 4.5), 7, 0, locked, open))
	return GridWorld.new(level)


func test_closed_door_blocks_its_tile() -> void:
	var world := _world_with_door(false)
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 5))
	assert_eq(events[0].kind, WorldEvent.Kind.BUMPED)


func test_open_door_does_not_block() -> void:
	var world := _world_with_door(true)
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 4))


func test_door_api_respects_locks() -> void:
	var world := _world_with_door(false, true)
	assert_false(world.open_door(7, Vector2i(5, 4)), "locked doors refuse to open")
	world.set_door_locked(7, false)
	assert_true(world.open_door(7, Vector2i(5, 4)))
	assert_false(world.open_door(7, Vector2i(5, 4)), "already open")
	assert_true(world.close_door(7, Vector2i(5, 4)))
	assert_false(world.close_door(7, Vector2i(5, 4)), "already closed")
	assert_false(world.open_door(99, Vector2i(5, 4)), "unknown door")


func test_hidden_thing_does_not_block() -> void:
	var world := _world_with_thing(Vector2(5.5, 4.5), ThingCategory.Kind.MONSTER)
	world.set_thing_hidden(0, true, Vector2i(5, 4))
	assert_true(world.can_step(Vector2i(5, 5), Vector2i(5, 4)))


## A solid undefined thing on the edge between (5, 5) and (5, 4), as a grate.
func _grate(facing: int, solid := true) -> GridWorld:
	var level := _level()
	var thing := LevelThing.make(Vector2(5.5, 5.0), 168, 0)
	thing.facing = facing
	thing.solid = solid
	level.things.append(thing)
	return GridWorld.new(level)


func test_grate_on_an_edge_blocks_steps_across_it() -> void:
	var world := _grate(GridDir.SOUTH)
	assert_false(world.can_step(Vector2i(5, 5), Vector2i(5, 4)))
	assert_false(world.can_step(Vector2i(5, 4), Vector2i(5, 5)), "both ways")
	assert_true(world.can_step(Vector2i(5, 5), Vector2i(4, 5)), "not along it")


func test_undefined_thing_not_solid_does_not_block() -> void:
	assert_true(_grate(GridDir.SOUTH, false).can_step(Vector2i(5, 5), Vector2i(5, 4)))


func test_hidden_grate_does_not_block() -> void:
	var world := _grate(GridDir.SOUTH)
	world.set_thing_hidden(0, true, Vector2i(5, 5))
	assert_true(world.can_step(Vector2i(5, 5), Vector2i(5, 4)))
