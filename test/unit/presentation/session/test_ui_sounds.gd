extends GutTest
## The game screen's interface sounds, with made-up cue numbers.

const GameScreen := preload("res://presentation/session/game_screen.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
const Screens := preload("res://test/fixtures/screens.gd")

var _heard: Array[int] = []


func _clip(number: int) -> SoundClip:
	_heard.append(number)
	var clip := SoundClip.new()
	clip.rate = 8000
	clip.samples.resize(160)
	return clip


func _screen() -> GameScreen:
	GameActions.register_defaults()
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.strings = PackedStringArray(["a line", "another"])
	var cues := SoundCueData.new()
	cues.menu_select = 1
	cues.menu_cursor = 2
	cues.map_open = 3
	cues.notice_party = 4
	cues.notice = 5
	cues.help_page = 6
	var screen := GameScreen.new()
	screen.sound_cues = cues
	add_child_autofree(screen)
	screen.start(GridWorld.new(level), _clip)
	return screen


## What the screen asked to play since the last call (clips are cached, so clear them).
func _played(screen: GameScreen) -> Array[int]:
	var played := _heard.duplicate()
	_heard.clear()
	screen.sounds._clips.clear()
	screen.sounds._streams.clear()
	return played


func _press(screen: GameScreen, action: StringName) -> void:
	screen._unhandled_input(Screens.action(action))


func test_speaker_sounds_by_style() -> void:
	var cues := SoundCueData.new()
	cues.notice_party = 53
	cues.notice = 52
	assert_eq(
		[1, 2, 3, 4, 6, 8].map(
			func(style: int) -> int:
				return GameScreen.speaker_sound(cues, style),
		),
		[53, -1, 52, -1, 52, 52],
	)
	assert_eq(GameScreen.speaker_sound(null, 1), -1)


func test_views_sound_like_menu_choices_and_the_map_only_when_it_opens() -> void:
	var screen := _screen()
	_played(screen)
	_press(screen, GameActions.POTIONS)
	assert_eq(_played(screen), [1], "the potion list opens")
	_press(screen, GameActions.TURN_RIGHT)
	assert_eq(_played(screen)[0], 2, "a cursor move")
	_press(screen, GameActions.CANCEL)
	assert_eq(_played(screen), [1], "and closes")
	_press(screen, GameActions.TOGGLE_MAP)
	assert_eq(_played(screen), [3], "the map opens")
	_press(screen, GameActions.TOGGLE_MAP)
	assert_eq(_played(screen), [], "and closes silently")


func test_a_help_page_sounds_as_it_appears_and_closes_like_a_menu_choice() -> void:
	var screen := _screen()
	_played(screen)
	assert_true(screen.show_tutorial(&"door", "Doors", "Face a door and use it."))
	assert_eq(_played(screen), [6], "appears")
	_press(screen, GameActions.INTERACT)
	assert_eq(_played(screen), [1], "dismissed")


func test_each_new_dialogue_line_plays_its_speakers_sound_and_continuing_a_menu_choice() -> void:
	var screen := _screen()
	_played(screen)
	screen._present(
		[
			WorldEvent.scripted(WorldEvent.Kind.DIALOG, Vector2i.ZERO, 0, 1),
			WorldEvent.scripted(WorldEvent.Kind.DIALOG, Vector2i.ZERO, 1, 6),
		]
		as Array[WorldEvent],
		false,
	)
	assert_eq(_played(screen), [4], "the first line, the party's")
	_press(screen, GameActions.INTERACT) # finish printing
	assert_eq(_played(screen), [1], "a choice")
	_press(screen, GameActions.INTERACT) # next line
	assert_eq(_played(screen), [1, 5], "a choice, then the other speaker's line")


## Esc is both Cancel and Pause: an open view takes it first (docs/goals.md, input).
func test_escape_closes_an_open_view_before_it_pauses() -> void:
	var screen := _screen()
	watch_signals(screen)
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	for opener: StringName in [GameActions.POTIONS, GameActions.QUEST_LOG, GameActions.TOGGLE_MAP]:
		_press(screen, opener)
		assert_true(screen.layout.has_overlay(), "%s opens" % opener)
		screen._unhandled_input(escape)
		assert_false(screen.layout.has_overlay(), "Esc closes %s" % opener)
	assert_signal_not_emitted(screen, "pause_requested")
	screen.world.player.health = 10 # the bare test world starts its player at none
	screen._unhandled_input(escape)
	assert_signal_emitted(screen, "pause_requested", "with nothing open, Esc pauses")


## After a pause-menu save: the game's own "Game Saved" (CodeStrings row 38).
func test_a_save_shows_the_games_own_notice() -> void:
	var screen := _screen()
	screen.world.level.code_strings.resize(40)
	screen.world.level.code_strings[38] = "Game Saved"
	screen.show_saved_notice()
	assert_eq(screen.layout.message.text, "Game Saved")
	assert_eq(screen.layout.message.modulate.a, 1.0)
