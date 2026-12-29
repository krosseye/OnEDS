extends GutTest
## The wand's spell circle, from opening it to the cast.

const Screens := preload("res://test/fixtures/screens.gd")
const GameScreen := preload("res://presentation/session/game_screen.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
const LIGHTNING := 2


func _screen(charge: int) -> GameScreen:
	var screen := Screens.faked(self)
	var world := screen.world
	world.level.code_strings.resize(220)
	world.level.code_strings[27] = "Too little"
	world.level.code_strings[209] = "ZAP!"
	world.level.code_strings[214 + LIGHTNING] = "ZAP SPELL|It zaps."
	var record := AttackRecord.new()
	record.number = OeCombatRules.FIRST_SPELL_RECORD + LIGHTNING
	record.ammo_kind = OeCombatRules.WAND_CHARGE
	record.ammo_per_attack = 35
	record.max_range = 2
	record.runes = PackedByteArray([3, 1, 0, 2])
	world.turn_rules = OeCombatRules.new({ record.number: record } as Dictionary[int, AttackRecord])
	world.player = OeCombatRules.new_player()
	world.player.weapon = OeCombatRules.WAND
	world.inventory.add(OeItemRules.WAND_SPELL, LIGHTNING, 1)
	world.inventory.add(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, charge)
	return screen


func _press(screen: GameScreen, actions: Array[StringName]) -> void:
	for action in actions:
		screen._unhandled_input(Screens.action(action))


func _charge(screen: GameScreen) -> int:
	return screen.world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE)


func test_the_right_runes_cast_the_spell_after_its_name() -> void:
	var screen := _screen(36)
	var panel := screen.layout.spells
	_press(screen, [GameActions.CAST_SPELL])
	assert_true(panel.visible)
	assert_string_contains(panel._body.get_parsed_text(), "ZAP SPELL")
	_press(screen, [GameActions.TURN_LEFT, GameActions.TURN_RIGHT, GameActions.MOVE_BACK])
	_press(screen, [GameActions.MOVE_FORWARD, GameActions.TURN_LEFT])
	assert_eq(panel._body.get_parsed_text(), "ZAP!")
	assert_eq(_charge(screen), 36, "not cast yet")
	_press(screen, [GameActions.CANCEL, GameActions.MOVE_FORWARD]) # too late for either
	await wait_seconds(GameScreen.SPELL_NAME_SECONDS + 0.2)
	assert_false(panel.visible)
	assert_eq(_charge(screen), 1)
	assert_eq(screen.world.player.turns, 1)
	assert_eq(screen.world.player_tile, Vector2i(5, 5), "the directions moved nobody")


## A push of the stick sends many events, each past the threshold.
func test_one_push_of_the_stick_is_one_rune() -> void:
	var screen := _screen(36)
	_press(screen, [GameActions.CAST_SPELL])
	var left := [JOY_AXIS_LEFT_X, -1.0]
	for push: Array in [left, [JOY_AXIS_LEFT_X, 1.0], [JOY_AXIS_LEFT_Y, 1.0], [JOY_AXIS_LEFT_Y, -1.0], left]:
		for tilt: float in [0.3, 0.6, 0.9, 1.0, 0.7, 0.2]:
			var event := InputEventJoypadMotion.new()
			event.axis = push[0]
			event.axis_value = tilt * push[1]
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			await wait_process_frames(1)
	assert_eq(screen.layout.spells._body.get_parsed_text(), "ZAP!")


func test_a_wrong_rune_starts_the_sequence_again() -> void:
	var screen := _screen(36)
	var panel := screen.layout.spells
	_press(screen, [GameActions.CAST_SPELL, GameActions.TURN_LEFT, GameActions.TURN_RIGHT])
	assert_eq(panel._entered, 1)
	_press(screen, [GameActions.TURN_LEFT])
	assert_eq(panel._entered, 0)
	_press(screen, [GameActions.CANCEL])
	assert_true(panel.visible, "back to the spells")
	_press(screen, [GameActions.MOVE_FORWARD])
	assert_eq(panel._spell, -1, "a spell not known cannot be chosen")
	_press(screen, [GameActions.CANCEL])
	assert_false(panel.visible)


func test_the_circle_stays_shut_without_charge_or_wand() -> void:
	var screen := _screen(34)
	_press(screen, [GameActions.CAST_SPELL])
	assert_false(screen.layout.spells.visible)
	assert_eq(screen.layout.message.text, "Too little")
	screen = _screen(36)
	screen.world.player.weapon = OeCombatRules.SWORD
	_press(screen, [GameActions.CAST_SPELL])
	assert_false(screen.layout.spells.visible)
