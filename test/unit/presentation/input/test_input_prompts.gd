extends GutTest
## Control prompts follow the device last used and the InputMap's bindings.

const GameActions := preload("res://presentation/input/game_actions.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")

var _device: InputPrompts.Device


func before_each() -> void:
	GameActions.register_defaults()
	_device = InputPrompts.device
	InputPrompts.device = InputPrompts.Device.KEYBOARD


func after_each() -> void:
	InputPrompts.device = _device


func _button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return event


func test_templates_name_the_current_devices_first_binding() -> void:
	assert_eq(InputPrompts.format("{interact}  ·  Skip with {cancel}, {turn_left}"), "Space  ·  Skip with Esc, ←")
	assert_true(InputPrompts.observe(_button(JOY_BUTTON_A)))
	assert_eq(
		InputPrompts.format("{interact}  ·  Skip with {cancel}, {turn_left}, {potions}"),
		"A  ·  Skip with B, ←, RT",
	)


func test_small_stick_movement_does_not_switch_device() -> void:
	var drift := InputEventJoypadMotion.new()
	drift.axis = JOY_AXIS_LEFT_X
	drift.axis_value = 0.2
	assert_false(InputPrompts.observe(drift))
	drift.axis_value = 0.9
	assert_true(InputPrompts.observe(drift))
	assert_eq(InputPrompts.device, InputPrompts.Device.GAMEPAD)


func test_a_remapped_action_shows_its_new_key() -> void:
	var original := InputMap.action_get_events(GameActions.PASS_TURN)
	InputMap.action_erase_events(GameActions.PASS_TURN)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F
	InputMap.action_add_event(GameActions.PASS_TURN, key)
	assert_eq(InputPrompts.label(GameActions.PASS_TURN), "F")
	InputMap.action_erase_events(GameActions.PASS_TURN)
	for event in original:
		InputMap.action_add_event(GameActions.PASS_TURN, event)


func test_shown_prompts_refresh_when_the_device_changes() -> void:
	var label: Label = autofree(Label.new())
	add_child(label)
	InputPrompts.show(label, "{interact} to talk")
	assert_eq(label.text, "Space to talk")
	InputPrompts.observe(_button(JOY_BUTTON_B))
	InputPrompts.refresh(get_tree())
	assert_eq(label.text, "A to talk")


func test_menus_confirm_with_a_and_back_out_with_b() -> void:
	assert_true(InputMap.action_has_event(&"ui_accept", _button(JOY_BUTTON_A)))
	assert_true(InputMap.action_has_event(&"ui_cancel", _button(JOY_BUTTON_B)))
