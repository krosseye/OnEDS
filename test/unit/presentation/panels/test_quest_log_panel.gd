extends GutTest
## The quest log: its order, and scrolling it from the keyboard or a gamepad.

const Screens := preload("res://test/fixtures/screens.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")


func after_each() -> void:
	Input.action_release(GameActions.MOVE_BACK)
	Input.action_release(GameActions.MOVE_FORWARD)


func test_open_notes_come_first_and_the_newest_leads() -> void:
	var screen := Screens.faked(self)
	screen.world.player.notes = PackedStringArray(["first", "second", "third", "fourth"])
	screen.world.player.notes_done = 0b1001
	screen.layout.toggle_quest_log(screen.world)
	assert_eq(
		screen.layout.quest_log._entries.get_parsed_text().split("\n\n"),
		PackedStringArray(["•  third", "•  second", "✓  fourth", "✓  first"]),
	)


func test_held_down_scrolls_the_log_and_moves_nobody() -> void:
	var screen := Screens.faked(self)
	for i in 8:
		screen.world.player.notes.append("A long note that takes up several lines of the log. ".repeat(5))
	screen.layout.toggle_quest_log(screen.world)
	await wait_process_frames(3)
	var bar := screen.layout.quest_log._entries.get_v_scroll_bar()
	assert_eq(bar.value, 0.0, "opens at the newest note")
	screen._unhandled_input(Screens.action(GameActions.MOVE_BACK))
	Input.action_press(GameActions.MOVE_BACK)
	await wait_seconds(0.3)
	Input.action_release(GameActions.MOVE_BACK)
	assert_gt(bar.value, 50.0)
	screen._unhandled_input(Screens.action(GameActions.TURN_LEFT))
	assert_eq(screen.world.player_tile, Vector2i(5, 5), "the player stays put behind the log")
	assert_eq(screen.world.player_facing, screen.world.level.start_facing)
	screen.layout.toggle_quest_log(screen.world)
	screen.layout.toggle_quest_log(screen.world)
	assert_eq(bar.value, 0.0, "back at the newest note when reopened")
