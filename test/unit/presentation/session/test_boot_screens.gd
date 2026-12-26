extends GutTest
## The boot screens: their order, skipping and the timeout.

const BootScreens := preload("res://presentation/session/boot_screens.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
const TitleLayout := preload("res://presentation/layouts/title_layout.gd")
const GameScreen := preload("res://presentation/session/game_screen.gd")


func _card() -> Texture2D:
	return ImageTexture.create_from_image(Image.create_empty(4, 3, false, Image.FORMAT_RGBA8))


func test_plays_banner_and_cards_in_order_then_finishes_after_black() -> void:
	var boot := BootScreens.new()
	add_child_autofree(boot)
	watch_signals(boot)
	var banner := _card()
	var first := _card()
	var second := _card()
	boot.play([[first, 1.0], [second, 2.0]], banner)
	assert_eq(boot._picture.texture, banner)
	boot._process(BootScreens.BANNER_SECONDS)
	assert_eq(boot._picture.texture, first)
	boot._process(0.5)
	assert_eq(boot._picture.texture, first)
	boot._process(0.5)
	assert_eq(boot._picture.texture, second)
	boot._process(1.0)
	assert_eq(boot._picture.texture, second)
	boot._process(1.0)
	assert_null(boot._picture.texture)
	assert_signal_not_emitted(boot.finished)
	boot._process(BootScreens.BLACK_SECONDS)
	assert_signal_emitted_with_parameters(boot.finished, [false])


func test_confirm_skips_the_whole_sequence_without_selecting_new_game() -> void:
	GameActions.register_defaults()
	var boot := BootScreens.new()
	add_child_autofree(boot)
	watch_signals(boot)
	var title: TitleLayout = autofree(TitleLayout.new())
	watch_signals(title)
	boot.finished.connect(
		func(_skipped: bool) -> void:
			add_child(title),
	)
	boot.play([[_card(), 1.0]], _card())

	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	get_viewport().push_input(enter)
	assert_signal_emitted_with_parameters(boot.finished, [true])
	assert_true(title.is_inside_tree())
	boot._process(BootScreens.BANNER_SECONDS + BootScreens.BLACK_SECONDS)
	assert_eq(get_signal_emit_count(boot.finished), 1)

	enter.echo = true
	get_viewport().push_input(enter)
	enter.echo = false
	enter.pressed = false
	get_viewport().push_input(enter)
	assert_signal_not_emitted(title.new_game_chosen)

	enter.pressed = true
	get_viewport().push_input(enter)
	enter.pressed = false
	get_viewport().push_input(enter)
	assert_signal_emitted(title.new_game_chosen)


func test_gamepad_can_skip_during_the_final_black_screen() -> void:
	GameActions.register_defaults()
	var boot := BootScreens.new()
	add_child_autofree(boot)
	watch_signals(boot)
	boot.play([])

	var confirm := InputEventJoypadButton.new()
	confirm.button_index = JOY_BUTTON_A
	confirm.pressed = true
	get_viewport().push_input(confirm)
	assert_signal_emitted_with_parameters(boot.finished, [true])


func test_timeout_completes_without_the_skip_flag() -> void:
	var boot := BootScreens.new()
	add_child_autofree(boot)
	watch_signals(boot)
	boot.play([])
	boot._process(BootScreens.BLACK_SECONDS + 0.01)
	assert_signal_emitted_with_parameters(boot.finished, [false])


func test_title_music_loops_independently_of_scripted_effects() -> void:
	var game := GameScreen.new()
	add_child_autofree(game)
	var clip := SoundClip.new()
	clip.rate = 8000
	clip.samples.resize(8000)
	var longer_clip := SoundClip.new()
	longer_clip.rate = clip.rate
	longer_clip.samples.resize(32000)
	var source := func(number: int) -> SoundClip:
		return longer_clip if number == 8 else clip
	game.start(GridWorld.new(LevelData.new()), source)
	game.show_title(7)
	assert_true(game.sounds._music.playing)
	var music := game.sounds._music.stream as AudioStreamWAV
	assert_eq(music.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	game.sounds.play(8)
	for i in game.sounds.VOICES + 1:
		game.sounds.play(7)
	assert_eq(game.sounds.stream_for(7).loop_mode, AudioStreamWAV.LOOP_DISABLED)
	assert_eq(
		game.sounds._players[0].stream,
		game.sounds.stream_for(8),
		"short effects leave the long scripted cue playing",
	)
	assert_true(game.sounds._music.playing)
