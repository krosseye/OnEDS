extends GutTest
## ScriptRunner: triggers, once-commands, nested runs and threads. A recording
## handler stands in for a game.

const W := preload("res://test/fixtures/worlds.gd")


class Recorder:
	extends ScriptHandler
	## op 1 = record; op 2 = open door `arg`; op 3 = set state of the running tile to `arg`;
	## op 4 = trigger tile (arg, 0) then record; op 5 = stop; op 6 = wait `arg` ms;
	## op 7 = record, then wait for acknowledgement; op 8 = trigger tile (arg, 0) on a new thread.
	var recorded: Array[String] = []


	func execute(command: ScriptCommand, at: Vector2i, world: GridWorld) -> Result:
		match command.op:
			2:
				return Result.DONE if world.open_door(command.arg, at) else Result.NOT_RUN
			3:
				world.scripts.set_state(at, command.arg)
				return Result.DONE
			4:
				recorded.append("%s:%d" % [at, command.arg])
				world.trigger(Vector2i(command.arg, 0))
				return Result.DONE
			5:
				return Result.STOP
			6:
				world.scripts.pause_for(world, command.arg)
				return Result.PAUSE
			7:
				recorded.append("%s:%d" % [at, command.arg])
				world.scripts.pause_until_acknowledged()
				return Result.PAUSE
			8:
				world.trigger_detached(Vector2i(command.arg, 0))
				return Result.DONE
		recorded.append("%s:%d" % [at, command.arg])
		return Result.DONE


var recorder: Recorder


func before_each() -> void:
	recorder = Recorder.new()


func _world(scripts: Array[TileScript], doors: Array[LevelDoor] = []) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.scripts = scripts
	level.doors = doors
	return GridWorld.new(level, recorder)


func _record(arg: int, triggers: int, states: int = 1, once: bool = false) -> ScriptCommand:
	return ScriptCommand.make(1, arg, triggers, states, once)


func test_enter_moving_north_runs() -> void:
	var world := _world([TileScript.make(Vector2i(5, 4), [_record(1, ScriptTrigger.enter(GridDir.NORTH))])])
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(recorder.recorded, ["(5, 4):1"] as Array[String])


func test_enter_from_another_direction_does_not_run() -> void:
	var world := _world([TileScript.make(Vector2i(5, 4), [_record(1, ScriptTrigger.enter(GridDir.NORTH))])])
	world.player_tile = Vector2i(6, 4)
	world.player_facing = GridDir.WEST
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 4))
	assert_eq(recorder.recorded, [] as Array[String])


func test_entered_facing_follows_the_facing_not_the_move() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 4),
				[_record(1, ScriptTrigger.facing(GridDir.SOUTH)), _record(2, ScriptTrigger.facing(GridDir.NORTH))],
			)
		]
	)
	world.player_facing = GridDir.SOUTH
	world.apply(WorldCommand.Kind.MOVE_BACK)
	assert_eq(world.player_tile, Vector2i(5, 4))
	assert_eq(recorder.recorded, ["(5, 4):1"] as Array[String])


func test_turning_runs_the_facing_commands_of_the_players_tile() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 5),
				[
					_record(1, ScriptTrigger.facing(GridDir.WEST)),
					_record(2, ScriptTrigger.facing(GridDir.NORTH)),
					_record(3, ScriptTrigger.enter(GridDir.WEST)),
				],
			)
		]
	)
	world.apply(WorldCommand.Kind.TURN_LEFT)
	world.apply(WorldCommand.Kind.TURN_RIGHT)
	assert_eq(recorder.recorded, ["(5, 5):1", "(5, 5):2"] as Array[String])


func test_leave_runs_before_the_move() -> void:
	var world := _world([TileScript.make(Vector2i(5, 5), [_record(1, ScriptTrigger.leave(GridDir.NORTH))])])
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(recorder.recorded, ["(5, 5):1"] as Array[String])
	assert_eq(W.of_kind(events, WorldEvent.Kind.MOVED).size(), 1)


func test_blocked_step_runs_nothing() -> void:
	var world := _world(
		[
			TileScript.make(Vector2i(5, 4), [_record(1, ScriptTrigger.enter(GridDir.NORTH))]),
			TileScript.make(Vector2i(5, 5), [_record(2, ScriptTrigger.leave(GridDir.NORTH))]),
		]
	)
	world.level.add_wall(Vector2(5, 5), Vector2(6, 5))
	world.walls = WallGrid.new(world.level.walls)
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(recorder.recorded, [] as Array[String])


func test_use_runs_the_tile_in_front() -> void:
	var world := _world([TileScript.make(Vector2i(5, 4), [_record(1, ScriptTrigger.USE_ANY)])])
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, ["(5, 4):1"] as Array[String])
	assert_eq(world.player_tile, Vector2i(5, 5), "using does not move")


func test_use_answers_only_its_facing() -> void:
	# A command for "used facing north" ignores a use from the west.
	var world := _world([TileScript.make(Vector2i(5, 4), [_record(1, ScriptTrigger.use(GridDir.NORTH))])])
	world.player_tile = Vector2i(4, 4)
	world.player_facing = GridDir.EAST
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, [] as Array[String])
	world.player_tile = Vector2i(5, 5)
	world.player_facing = GridDir.NORTH
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, ["(5, 4):1"] as Array[String])


func test_once_command_runs_once() -> void:
	var world := _world([TileScript.make(Vector2i(5, 4), [_record(1, ScriptTrigger.USE_ANY, 1, true)])])
	world.apply(WorldCommand.Kind.USE)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded.size(), 1)


func test_refused_once_command_stays_available() -> void:
	var open := ScriptCommand.make(2, 9, ScriptTrigger.USE_ANY, 1, true)
	var door := LevelDoor.make(Vector2(7, 7.5), Vector2(8, 7.5), 9, 0, true)
	var world := _world([TileScript.make(Vector2i(5, 4), [open])], [door])
	world.apply(WorldCommand.Kind.USE)
	assert_false(world.is_door_open(9), "locked")
	world.set_door_locked(9, false)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_true(world.is_door_open(9))
	assert_eq(events[0].kind, WorldEvent.Kind.DOOR_OPENED)
	assert_eq(events[0].value, 9)


func test_only_commands_for_the_current_state_run() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 4),
				[_record(0, ScriptTrigger.USE_ANY, 1 << 0), _record(1, ScriptTrigger.USE_ANY, 1 << 1)],
			)
		]
	)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, ["(5, 4):0"] as Array[String])


func test_state_is_read_once_per_run() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 4),
				[ScriptCommand.make(3, 1, ScriptTrigger.USE_ANY, 1 << 0), _record(1, ScriptTrigger.USE_ANY, 1 << 1)],
			)
		]
	)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, [] as Array[String], "state 1 commands wait for the next run")
	assert_eq(world.scripts.state_of(Vector2i(5, 4)), 1)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, ["(5, 4):1"] as Array[String])


func test_player_cannot_start_a_system_only_script() -> void:
	var script := TileScript.make(Vector2i(0, 0), [_record(1, ScriptTrigger.USE_ANY)], 0, false)
	var world := _world([script])
	world.player_tile = Vector2i(0, 1)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, [] as Array[String])
	world.trigger(Vector2i(0, 0))
	assert_eq(recorder.recorded, ["(0, 0):1"] as Array[String])


func test_closed_door_blocks_until_opened() -> void:
	var door := LevelDoor.make(Vector2(5, 4.5), Vector2(6, 4.5), 3)
	var world := _world([], [door])
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 5))
	world.open_door(3, Vector2i(5, 4))
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 4))


func test_trigger_runs_another_tile_first() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 4),
				[ScriptCommand.make(4, 9, ScriptTrigger.USE_ANY), _record(2, ScriptTrigger.USE_ANY)],
			),
			TileScript.make(Vector2i(9, 0), [_record(7, ScriptTrigger.USE_ANY)], 0, false),
		]
	)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, ["(5, 4):9", "(9, 0):7", "(5, 4):2"] as Array[String])


func test_self_trigger_stops_at_the_depth_limit() -> void:
	var world := _world([TileScript.make(Vector2i(3, 0), [ScriptCommand.make(4, 3, ScriptTrigger.USE_ANY)])])
	world.trigger(Vector2i(3, 0))
	assert_eq(recorder.recorded.size(), ScriptRunner.MAX_DEPTH)


func test_state_is_clamped_to_0_and_9() -> void:
	var world := _world([TileScript.make(Vector2i(1, 1), [])])
	world.scripts.set_state(Vector2i(1, 1), 12)
	assert_eq(world.scripts.state_of(Vector2i(1, 1)), 9)
	world.scripts.set_state(Vector2i(1, 1), -1)
	assert_eq(world.scripts.state_of(Vector2i(1, 1)), 0)
	world.scripts.set_state(Vector2i(2, 2), 4)
	assert_eq(world.scripts.state_of(Vector2i(2, 2)), 0, "tiles without a script keep no state")


func test_stop_ends_the_run() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 4),
				[ScriptCommand.make(5, 0, ScriptTrigger.USE_ANY), _record(1, ScriptTrigger.USE_ANY)],
			)
		]
	)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, [] as Array[String])


func test_start_runs_the_start_script_for_the_system() -> void:
	var world := _world([TileScript.make(Vector2i(0, 0), [_record(5, ScriptTrigger.USE_ANY)], 0, false)])
	world.level.start_script_tile = Vector2i(0, 0)
	world.apply(WorldCommand.Kind.START)
	assert_eq(recorder.recorded, ["(0, 0):5"] as Array[String])


func test_wait_pauses_for_world_time() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 4),
				[
					_record(1, ScriptTrigger.USE_ANY),
					ScriptCommand.make(6, 500, ScriptTrigger.USE_ANY),
					_record(2, ScriptTrigger.USE_ANY),
				],
			)
		]
	)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, ["(5, 4):1"] as Array[String])
	world.advance(499)
	assert_eq(recorder.recorded.size(), 1)
	world.advance(1)
	assert_eq(recorder.recorded, ["(5, 4):1", "(5, 4):2"] as Array[String])
	assert_eq(world.scripts.paused_count(), 0)


func test_dialogue_waits_for_acknowledgement() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 4),
				[ScriptCommand.make(7, 1, ScriptTrigger.USE_ANY), _record(2, ScriptTrigger.USE_ANY)],
			)
		]
	)
	world.apply(WorldCommand.Kind.USE)
	world.advance(10000)
	assert_eq(recorder.recorded, ["(5, 4):1"] as Array[String], "time alone does not resume it")
	world.apply(WorldCommand.Kind.ACKNOWLEDGE)
	assert_eq(recorder.recorded, ["(5, 4):1", "(5, 4):2"] as Array[String])


func test_nested_pause_pauses_the_caller() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 4),
				[ScriptCommand.make(4, 9, ScriptTrigger.USE_ANY), _record(1, ScriptTrigger.USE_ANY)],
			),
			TileScript.make(
				Vector2i(9, 0),
				[ScriptCommand.make(6, 100, ScriptTrigger.USE_ANY), _record(2, ScriptTrigger.USE_ANY)],
				0,
				false,
			),
		]
	)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, ["(5, 4):9"] as Array[String])
	world.advance(100)
	assert_eq(recorder.recorded, ["(5, 4):9", "(9, 0):2", "(5, 4):1"] as Array[String])


func test_detached_trigger_does_not_wait() -> void:
	var world := _world(
		[
			TileScript.make(
				Vector2i(5, 4),
				[ScriptCommand.make(8, 9, ScriptTrigger.USE_ANY), _record(1, ScriptTrigger.USE_ANY)],
			),
			TileScript.make(
				Vector2i(9, 0),
				[ScriptCommand.make(6, 100, ScriptTrigger.USE_ANY), _record(2, ScriptTrigger.USE_ANY)],
				0,
				false,
			),
		]
	)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded, ["(5, 4):1"] as Array[String])
	world.advance(100)
	assert_eq(recorder.recorded, ["(5, 4):1", "(9, 0):2"] as Array[String])


func test_player_is_locked_while_awaiting_acknowledgement() -> void:
	var world := _world([TileScript.make(Vector2i(5, 6), [ScriptCommand.make(7, 1, ScriptTrigger.USE_ANY)])])
	world.player_facing = GridDir.SOUTH
	world.apply(WorldCommand.Kind.USE)
	assert_true(world.is_player_locked())
	var events := world.apply(WorldCommand.Kind.MOVE_BACK)
	assert_eq(events.size(), 0)
	assert_eq(world.player_tile, Vector2i(5, 5))
	world.apply(WorldCommand.Kind.ACKNOWLEDGE)
	world.apply(WorldCommand.Kind.MOVE_BACK)
	assert_eq(world.player_tile, Vector2i(5, 4))


func test_a_once_command_that_pauses_is_used_up() -> void:
	var world := _world([TileScript.make(Vector2i(5, 4), [ScriptCommand.make(7, 3, ScriptTrigger.USE_ANY, 1, true)])])
	world.apply(WorldCommand.Kind.USE)
	world.apply(WorldCommand.Kind.ACKNOWLEDGE)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(recorder.recorded.size(), 1)
