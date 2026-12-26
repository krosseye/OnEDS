extends GutTest
## Cancel skips a cinematic to its end.

const GameScreen := preload("res://presentation/session/game_screen.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
const Screens := preload("res://test/fixtures/screens.gd")
const Op := OeScriptHandler.Op


func test_cancel_runs_the_cinematic_to_its_end() -> void:
	GameActions.register_defaults()
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_script_tile = Vector2i.ZERO
	level.strings = PackedStringArray(["", "Long ago…", "Done."])
	level.scripts = [
		TileScript.make(
			Vector2i.ZERO,
			[
				ScriptCommand.make(Op.START_CINEMATIC, 0, ScriptTrigger.USE_ANY),
				ScriptCommand.make(Op.DIALOG, 1, ScriptTrigger.USE_ANY),
				ScriptCommand.make(Op.WAIT, 5000, ScriptTrigger.USE_ANY),
				ScriptCommand.make(Op.END_CINEMATIC, 0, ScriptTrigger.USE_ANY),
				ScriptCommand.make(Op.MESSAGE, 2, ScriptTrigger.USE_ANY),
			],
		)
	]
	var world := GridWorld.new(level, OeScriptHandler.new(), 1)
	var screen := GameScreen.new()
	add_child_autofree(screen)
	screen.start(world)
	assert_true(world.cinematic)
	assert_true(screen.layout.dialogue.is_open())

	screen._unhandled_input(Screens.action(GameActions.CANCEL))
	assert_false(world.cinematic, "ended")
	assert_false(screen.layout.dialogue.is_open(), "its dialogue closed unread")
	assert_eq(world.scripts.paused_count(), 0, "and the script ran on past it")
