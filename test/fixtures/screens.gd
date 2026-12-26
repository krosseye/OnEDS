extends RefCounted
## Stand-ins and input shared by the game screen tests.

const GameScreen := preload("res://presentation/session/game_screen.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
const WorldView3D := preload("res://presentation/world_view/world_view_3d.gd")


## A view that only reports what is being shown; never added to the tree.
class FakeView:
	extends WorldView3D
	var moving := false
	var sliding := false


	func player_moving() -> bool:
		return moving


	func monsters_sliding() -> bool:
		return sliding


	func show_event(_event: WorldEvent) -> void:
		pass


	func follow_player(_tile: Vector2i, _facing: int, _animate: bool, _speed := 1.0) -> void:
		pass


	func show_bursts(_bursts: Array[Dictionary]) -> void:
		pass


	func show_splat(_tile: int, _at: Vector2, _alpha: float, _ms: int) -> void:
		pass


	func flash_thing(_index: int, _colour: Color, _ms: int) -> void:
		pass


## A screen playing an empty level from (5, 5) facing north, silent, its view
## a FakeView; `test` frees both.
static func faked(test: GutTest) -> GameScreen:
	GameActions.register_defaults()
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	var screen := GameScreen.new()
	test.add_child_autofree(screen)
	screen.start(
		GridWorld.new(level),
		func(_n: int) -> SoundClip:
			return null,
	)
	screen.view = test.autofree(FakeView.new())
	return screen


## A pressed `action`, as the screen's input handler receives it.
static func action(name: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = name
	event.pressed = true
	return event
