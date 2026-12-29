extends GutTest

const Op := OeScriptHandler.Op


func test_map_numbers() -> void:
	assert_eq(OeLevels.id_for(7), "forge")
	assert_eq(OeLevels.id_for(0), "m01")
	assert_eq(OeLevels.id_for(14), "")
	assert_eq(OeLevels.number_for("hub"), 11)


func _world(commands: Array[ScriptCommand]) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.scripts = [TileScript.make(Vector2i(5, 4), commands)]
	return GridWorld.new(level, OeScriptHandler.new())


func test_change_map_asks_for_the_level_and_stops() -> void:
	var arg := 1 | ((6 * 32 + 28) << 8) | (1 << 18) | (1 << 29)
	var world := _world(
		[
			ScriptCommand.make(Op.CHANGE_MAP, arg, ScriptTrigger.USE_ANY),
			ScriptCommand.make(Op.MESSAGE, 3, ScriptTrigger.USE_ANY),
		]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(events.size(), 1, "later commands do not run")
	assert_eq(events[0].kind, WorldEvent.Kind.LEVEL_CHANGE)
	assert_eq(events[0].value, 1)
	assert_eq(events[0].to_tile, Vector2i(28, 6))
	assert_eq(events[0].facing, GridDir.EAST)
	assert_eq(events[0].detail, 1, "fade")


func test_unknown_level_does_not_run() -> void:
	var world := _world(
		[
			ScriptCommand.make(Op.CHANGE_MAP, 99, ScriptTrigger.USE_ANY),
			ScriptCommand.make(Op.MESSAGE, 3, ScriptTrigger.USE_ANY),
		]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(events.size(), 1)
	assert_eq(events[0].kind, WorldEvent.Kind.MESSAGE)


func test_completion_flag_and_checkpoint_compatibility() -> void:
	var arg := 2 | (1 << 29) | (1 << 31)
	var world := _world([ScriptCommand.make(Op.CHANGE_MAP, arg, ScriptTrigger.USE_ANY)])
	var event := world.apply(WorldCommand.Kind.USE)[0]
	assert_eq(event.detail, WorldEvent.LevelChange.FADE | WorldEvent.LevelChange.COMPLETE)
	world.player.levels_completed = 1 << 1
	var saved := world.player.save_state()
	assert_eq(Fighter.from_save(saved).levels_completed, 1 << 1)
	saved.erase("levels_completed")
	assert_eq(Fighter.from_save(saved).levels_completed, 0)


func test_returning_runs_setup_without_replaying_once_commands() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_script_tile = Vector2i.ZERO
	var door := LevelDoor.make(Vector2(5, 4.5), Vector2(6, 4.5), 1)
	level.doors = [door]
	level.things = [LevelThing.make(Vector2(5.5, 6.5), 0, 0)]
	level.scripts = [
		TileScript.make(
			Vector2i.ZERO,
			[
				ScriptCommand.make(Op.MESSAGE, 3, ScriptTrigger.USE_ANY),
				ScriptCommand.make(Op.START_CINEMATIC, 0, ScriptTrigger.USE_ANY, 1, true),
				ScriptCommand.make(Op.END_CINEMATIC, 0, ScriptTrigger.USE_ANY, 1, true),
			],
		)
	]
	var world := GridWorld.new(level, OeScriptHandler.new(), 12)
	var first := world.apply(WorldCommand.Kind.START)
	assert_true(
		first.any(
			func(event: WorldEvent) -> bool:
				return event.kind == WorldEvent.Kind.CINEMATIC_STARTED,
		)
	)
	world.open_door(door.id, door.tile())
	world.set_thing_hidden(0, true, world.player_tile)
	world.set_map_marker(Vector2i(7, 7), 2, world.player_tile)
	world.place_player(Vector2i(8, 8), GridDir.EAST)

	var revisited := world.copy_level_state()
	revisited.place_player(Vector2i(5, 5), GridDir.NORTH)
	var events := revisited.apply(WorldCommand.Kind.START)
	assert_eq(events.size(), 1)
	assert_eq(events[0].kind, WorldEvent.Kind.MESSAGE)
	assert_eq(revisited.player_tile, Vector2i(5, 5))
	assert_true(revisited.is_explored(Vector2i(8, 8)))
	assert_eq(revisited.map_markers().get(Vector2i(7, 7)), 1 << 2)
	assert_true(revisited.is_door_open(door.id))
	assert_true(revisited.is_thing_hidden(0))
	revisited.close_door(door.id, door.tile())
	revisited.set_thing_hidden(0, false, revisited.player_tile)
	assert_true(world.is_door_open(door.id), "the entry state remains independent for Restart Level")
	assert_true(world.is_thing_hidden(0))


func test_a_revisit_keeps_every_runtime_only_image() -> void:
	var world := _world([])
	var level := world.level
	var image := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	level.held_weapon_images[0] = image
	level.cast_orb_image = image
	level.hit_images[231] = image
	level.lightning_image = image
	level.particle_atlas = image
	level.particle_cells.append(Rect2i(0, 0, 1, 1))
	level.particle_emitters[1] = ParticleEmitter.new()
	var copy := world.copy_level_state().level
	for field: StringName in [
		&"held_weapon_images",
		&"cast_orb_image",
		&"hit_images",
		&"lightning_image",
		&"particle_atlas",
		&"particle_cells",
		&"particle_emitters",
	]:
		assert_eq(copy.get(field), level.get(field), field)


func test_revisit_resumes_waiting_scripts_and_moves_from_the_departure_time() -> void:
	var world := _world(
		[
			ScriptCommand.make(Op.WAIT, 32, ScriptTrigger.USE_ANY),
			ScriptCommand.make(Op.MESSAGE, 3, ScriptTrigger.USE_ANY),
		]
	)
	world.level.things.append(LevelThing.make(Vector2(6.5, 5.5), 0, 0))
	var destination := Vector3(7.5, 5.5, GridWorld.DEFAULT_THING_HEIGHT)
	world.move_thing(0, destination, 32, world.player_tile)
	world.apply(WorldCommand.Kind.USE)
	WorldClock.new(world).run_ticks(1)
	var revisited := world.copy_level_state()
	assert_eq(revisited.thing_position(0), world.thing_position(0))
	assert_eq(revisited.continuing_moves()[0].duration_ms, 16)
	var events := WorldClock.new(revisited).run_ticks(1)
	assert_eq(revisited.thing_position(0), destination)
	assert_true(
		events.any(
			func(event: WorldEvent) -> bool:
				return event.kind == WorldEvent.Kind.MESSAGE,
		)
	)
	assert_eq(world.scripts.paused_count(), 1)
