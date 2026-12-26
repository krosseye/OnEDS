extends GutTest
## A fading level change waits for the step, fades to black, then leaves.

const GameScreen := preload("res://presentation/session/game_screen.gd")
const Screens := preload("res://test/fixtures/screens.gd")


func test_a_portal_waits_for_the_step_and_the_fade() -> void:
	var screen := Screens.faked(self)
	var fake: Screens.FakeView = screen.view
	fake.moving = true
	watch_signals(screen)
	var change := WorldEvent.scripted(
		WorldEvent.Kind.LEVEL_CHANGE,
		Vector2i(5, 5),
		2,
		WorldEvent.LevelChange.FADE | WorldEvent.LevelChange.PORTAL,
	)
	screen._present([change] as Array[WorldEvent], true)
	await wait_seconds(0.3)
	assert_signal_not_emitted(screen, "level_change_requested", "not while the step is still showing")
	fake.moving = false
	await wait_seconds(GameScreen.LEAVE_FADE_SECONDS * 0.5)
	assert_signal_not_emitted(screen, "level_change_requested", "not mid-fade")
	await wait_seconds(GameScreen.LEAVE_FADE_SECONDS)
	assert_signal_emitted(screen, "level_change_requested")
