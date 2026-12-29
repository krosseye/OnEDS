extends RefCounted
## Our own input actions and their default bindings (docs/goals.md: every
## action has a keyboard and a gamepad binding). Separate from Godot's ui_*
## actions, which drive menu focus. The app registers them at startup.

const MOVE_FORWARD := &"move_forward"
const MOVE_BACK := &"move_back"
const TURN_LEFT := &"turn_left"
const TURN_RIGHT := &"turn_right"
## Use the tile in front, or continue past a dialogue or tutorial.
const INTERACT := &"interact"
## Switch between the corner map and the whole-level map.
const TOGGLE_MAP := &"toggle_map"
## Switch to the next carried weapon.
const NEXT_WEAPON := &"next_weapon"
## Step sideways, keeping the facing (the original's L and R).
const STRAFE_LEFT := &"strafe_left"
const STRAFE_RIGHT := &"strafe_right"
## Let a turn pass (the original's Y).
const PASS_TURN := &"pass_turn"
## Drink a health potion, the large one when much is missing.
const DRINK := &"drink"
## Open the wand's spell circle.
const CAST_SPELL := &"cast_spell"
## Open or close the inventory.
const POTIONS := &"potions"
## Close a code prompt without finishing it.
const CANCEL := &"cancel"
## Show or hide the quest log.
const QUEST_LOG := &"quest_log"
## Open the pause menu (the original's Start): save or load.
const PAUSE_MENU := &"pause_menu"

## Actions that map straight to a world command.
const COMMANDS: Dictionary[StringName, WorldCommand.Kind] = {
	MOVE_FORWARD: WorldCommand.Kind.MOVE_FORWARD,
	MOVE_BACK: WorldCommand.Kind.MOVE_BACK,
	TURN_LEFT: WorldCommand.Kind.TURN_LEFT,
	TURN_RIGHT: WorldCommand.Kind.TURN_RIGHT,
	NEXT_WEAPON: WorldCommand.Kind.NEXT_WEAPON,
	CANCEL: WorldCommand.Kind.CANCEL,
	STRAFE_LEFT: WorldCommand.Kind.STRAFE_LEFT,
	STRAFE_RIGHT: WorldCommand.Kind.STRAFE_RIGHT,
	PASS_TURN: WorldCommand.Kind.PASS_TURN,
	DRINK: WorldCommand.Kind.DRINK,
}

## How fast held up or down scrolls a page of text, in pixels a second.
const SCROLL_SPEED := 700.0

## Default bindings: keys, gamepad buttons, and gamepad stick directions
## as [axis, direction].
const DEFAULTS := {
	MOVE_FORWARD: { "keys": [KEY_UP, KEY_W], "buttons": [JOY_BUTTON_DPAD_UP], "axes": [[JOY_AXIS_LEFT_Y, -1.0]] },
	MOVE_BACK: { "keys": [KEY_DOWN, KEY_S], "buttons": [JOY_BUTTON_DPAD_DOWN], "axes": [[JOY_AXIS_LEFT_Y, 1.0]] },
	TURN_LEFT: { "keys": [KEY_LEFT, KEY_A], "buttons": [JOY_BUTTON_DPAD_LEFT], "axes": [[JOY_AXIS_LEFT_X, -1.0]] },
	TURN_RIGHT: { "keys": [KEY_RIGHT, KEY_D], "buttons": [JOY_BUTTON_DPAD_RIGHT], "axes": [[JOY_AXIS_LEFT_X, 1.0]] },
	INTERACT: { "keys": [KEY_SPACE, KEY_ENTER], "buttons": [JOY_BUTTON_A], "axes": [] },
	TOGGLE_MAP: { "keys": [KEY_M], "buttons": [JOY_BUTTON_BACK], "axes": [] },
	NEXT_WEAPON: { "keys": [KEY_TAB], "buttons": [JOY_BUTTON_Y], "axes": [] },
	STRAFE_LEFT: { "keys": [KEY_Q], "buttons": [JOY_BUTTON_LEFT_SHOULDER], "axes": [] },
	STRAFE_RIGHT: { "keys": [KEY_E], "buttons": [JOY_BUTTON_RIGHT_SHOULDER], "axes": [] },
	PASS_TURN: { "keys": [KEY_Z], "buttons": [JOY_BUTTON_X], "axes": [] },
	DRINK: { "keys": [KEY_H], "buttons": [], "axes": [[JOY_AXIS_TRIGGER_LEFT, 1.0]] },
	# Esc also closes whatever is open first (game_screen.gd); B only ever backs out.
	CANCEL: { "keys": [KEY_ESCAPE, KEY_BACKSPACE], "buttons": [JOY_BUTTON_B], "axes": [] },
	QUEST_LOG: { "keys": [KEY_J], "buttons": [JOY_BUTTON_RIGHT_STICK], "axes": [] },
	PAUSE_MENU: { "keys": [KEY_ESCAPE, KEY_P], "buttons": [JOY_BUTTON_START], "axes": [] },
	CAST_SPELL: { "keys": [KEY_F], "buttons": [JOY_BUTTON_LEFT_STICK], "axes": [] },
	POTIONS: { "keys": [KEY_I], "buttons": [], "axes": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]] },
}


## Gamepad buttons added to Godot's menu actions, which bind none for confirm and back.
const MENU_BUTTONS := { &"ui_accept": JOY_BUTTON_A, &"ui_cancel": JOY_BUTTON_B }


## Adds any missing action with its default bindings to the InputMap.
static func register_defaults() -> void:
	for action: StringName in MENU_BUTTONS:
		var button := InputEventJoypadButton.new()
		button.button_index = MENU_BUTTONS[action]
		if not InputMap.action_has_event(action, button):
			InputMap.action_add_event(action, button)
	for action: StringName in DEFAULTS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.5)
		var binding: Dictionary = DEFAULTS[action]
		for key: Key in binding["keys"]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
		for button: JoyButton in binding["buttons"]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			InputMap.action_add_event(action, event)
		for axis: Array in binding["axes"]:
			var event := InputEventJoypadMotion.new()
			event.axis = axis[0]
			event.axis_value = axis[1]
			InputMap.action_add_event(action, event)
