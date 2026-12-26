extends GutTest
## WorldClock: whole ticks, results independent of frames, capped catch-up.


class Recorder:
	extends ScriptHandler
	var recorded: Array[String] = []


	func execute(command: ScriptCommand, _at: Vector2i, world: GridWorld) -> Result:
		if command.op == 6:
			world.scripts.pause_for(world, command.arg)
			return Result.PAUSE
		recorded.append("%d@%d" % [command.arg, world.time_ms])
		return Result.DONE


func _world(recorder: Recorder) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_script_tile = Vector2i(0, 0)
	var use := ScriptTrigger.USE_ANY
	level.scripts = [
		TileScript.make(
			Vector2i(0, 0),
			[
				ScriptCommand.make(1, 1, use),
				ScriptCommand.make(6, 700, use),
				ScriptCommand.make(1, 2, use),
				ScriptCommand.make(6, 100, use),
				ScriptCommand.make(1, 3, use),
			],
			0,
			false,
		)
	]
	return GridWorld.new(level, recorder)


func test_ticks_need_whole_steps() -> void:
	var clock := WorldClock.new(_world(Recorder.new()))
	clock.feed(0.015)
	assert_eq(clock.world.time_ms, 0)
	clock.feed(0.001)
	assert_eq(clock.world.time_ms, WorldClock.TICK_MS)


func test_frame_pattern_does_not_change_results() -> void:
	var patterns := {
		"60fps": _repeat(1.0 / 60.0, 60),
		"30fps": _repeat(1.0 / 30.0, 30),
		"uneven": [0.005, 0.040, 0.001, 0.090, 0.013, 0.120, 0.030, 0.0007, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.0996],
	}
	var results := { }
	for pattern: String in patterns:
		var recorder := Recorder.new()
		var clock := WorldClock.new(_world(recorder))
		clock.world.apply(WorldCommand.Kind.START)
		for step: float in patterns[pattern]:
			clock.feed(step)
		results[pattern] = [recorder.recorded, clock.world.time_ms]
	assert_eq(results["30fps"], results["60fps"])
	assert_eq(results["uneven"], results["60fps"])
	assert_eq(results["60fps"][0], ["1@0", "2@704", "3@816"] as Array[String])


func test_catch_up_is_capped() -> void:
	var clock := WorldClock.new(_world(Recorder.new()))
	clock.feed(10.0)
	assert_eq(clock.world.time_ms, WorldClock.MAX_CATCH_UP * WorldClock.TICK_MS)
	clock.feed(0.0)
	assert_eq(clock.world.time_ms, WorldClock.MAX_CATCH_UP * WorldClock.TICK_MS, "the excess was dropped")


func _repeat(step: float, count: int) -> Array:
	var steps := []
	for i in count:
		steps.append(step)
	return steps
