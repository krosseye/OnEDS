extends GutTest
## A recorded replay reproduces the events.


class Rolls:
	extends ScriptHandler
	## op 1: emit a message whose number is a random roll; op 6: wait `arg` ms.
	func execute(command: ScriptCommand, at: Vector2i, world: GridWorld) -> Result:
		if command.op == 6:
			world.scripts.pause_for(world, command.arg)
			return Result.PAUSE
		world.emit(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, at, world.rng.randi_range(0, 1000)))
		return Result.DONE


func _world(seed_value: int) -> GridWorld:
	var level := LevelData.new()
	level.id = "test"
	level.start_tile = Vector2i(5, 5)
	level.start_script_tile = Vector2i(0, 0)
	var use := ScriptTrigger.USE_ANY
	var roll_and_wait: Array[ScriptCommand] = [
		ScriptCommand.make(1, 0, use),
		ScriptCommand.make(6, 300, use),
		ScriptCommand.make(1, 0, use),
	]
	level.scripts = [
		TileScript.make(Vector2i(0, 0), roll_and_wait.duplicate(), 0, false),
		TileScript.make(Vector2i(5, 4), roll_and_wait.duplicate()),
	]
	return GridWorld.new(level, Rolls.new(), seed_value)


static func _describe(events: Array[WorldEvent]) -> PackedStringArray:
	var lines := PackedStringArray()
	for event in events:
		lines.append(event.describe())
	return lines


func test_replay_reproduces_every_event() -> void:
	var world := _world(77)
	var replay := Replay.for_world(world)
	var clock := WorldClock.new(world)
	var live: Array[WorldEvent] = []
	live.append_array(world.apply(WorldCommand.Kind.START))
	for step: float in [0.05, 0.2, 0.013, 0.1]:
		live.append_array(clock.feed(step))
	live.append_array(world.apply(WorldCommand.Kind.USE))
	live.append_array(world.apply(WorldCommand.Kind.TURN_LEFT))
	for step: float in [0.4, 0.007]:
		live.append_array(clock.feed(step))

	assert_eq(replay.seed_value, 77)
	assert_eq(replay.level_id, "test")
	var again := replay.play(_world(replay.seed_value))
	assert_eq(_describe(again), _describe(live))
	assert_gt(live.size(), 3)


func test_a_different_seed_gives_different_rolls() -> void:
	var a := _world(1).apply(WorldCommand.Kind.START)
	var b := _world(2).apply(WorldCommand.Kind.START)
	assert_ne(_describe(a), _describe(b))


func test_the_default_seed_is_fixed() -> void:
	var level := LevelData.new()
	assert_eq(GridWorld.new(level).rng.randi(), GridWorld.new(level).rng.randi())


func test_reseed_plays_like_a_world_made_with_that_seed() -> void:
	var world := _world(1)
	world.rng.randi() # part-way through seed 1's sequence
	world.reseed(2)
	assert_eq(world.seed_value, 2)
	assert_eq(_describe(world.apply(WorldCommand.Kind.START)), _describe(_world(2).apply(WorldCommand.Kind.START)))
