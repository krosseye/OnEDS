extends GutTest
## Step, turn and monster-move pacing.

const Screens := preload("res://test/fixtures/screens.gd")


func test_the_original_numbers() -> void:
	assert_eq(OePacing.step_units_per_frame(), 6)
	assert_eq(OePacing.turn_units_per_frame(), 22)
	assert_almost_eq(OePacing.step_ms(), 178.3, 0.1)
	assert_almost_eq(OePacing.turn_ms(), 194.5, 0.1)
	assert_eq(OePacing.slide_ms(), 178)
	assert_eq(OePacing.slide_ms(true), 89)


func test_a_press_during_the_players_step_is_taken_when_it_ends() -> void:
	var screen := Screens.faked(self)
	var fake: Screens.FakeView = screen.view
	fake.moving = true
	screen._act(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(screen.world.player_tile, Vector2i(5, 5), "waits")
	fake.moving = false
	screen._process(0.0)
	assert_eq(screen.world.player_tile, Vector2i(5, 4))


func test_while_monsters_move_a_step_is_dropped_but_a_turn_is_taken() -> void:
	var screen := Screens.faked(self)
	var fake: Screens.FakeView = screen.view
	fake.sliding = true
	screen._act(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(screen.world.player_tile, Vector2i(5, 5))
	screen._act(WorldCommand.Kind.TURN_LEFT)
	assert_eq(screen.world.player_facing, GridDir.WEST)
	fake.sliding = false
	screen._process(0.0)
	assert_eq(screen.world.player_tile, Vector2i(5, 5), "dropped, not queued")
