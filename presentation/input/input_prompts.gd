extends RefCounted
## Control prompts for the device last used. Templates name actions in braces
## ("Press {interact} to talk."); each is filled from the InputMap's current
## bindings, so a remapped action shows its new key.

const GameText := preload("res://presentation/text/game_text.gd")

enum Device {
	KEYBOARD,
	GAMEPAD,
}

## Labels showing a template, refreshed when the device changes.
const GROUP := &"input_prompts"
const TEMPLATE := &"input_prompt"
## How far a stick or trigger must move to count as using the gamepad.
const AXIS_THRESHOLD := 0.5

const KEY_NAMES := { KEY_ESCAPE: "Esc", KEY_UP: "↑", KEY_DOWN: "↓", KEY_LEFT: "←", KEY_RIGHT: "→" }
const BUTTON_NAMES := {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "↑",
	JOY_BUTTON_DPAD_DOWN: "↓",
	JOY_BUTTON_DPAD_LEFT: "←",
	JOY_BUTTON_DPAD_RIGHT: "→",
}
const AXIS_NAMES := {
	# msgid
	JOY_AXIS_TRIGGER_LEFT: "LT",
	JOY_AXIS_TRIGGER_RIGHT: "RT",
	JOY_AXIS_LEFT_X: "Left stick",
	JOY_AXIS_LEFT_Y: "Left stick",
	JOY_AXIS_RIGHT_X: "Right stick",
	JOY_AXIS_RIGHT_Y: "Right stick",
}

static var device := Device.GAMEPAD if not Input.get_connected_joypads().is_empty() else Device.KEYBOARD


## Notes the device an event came from. Returns true when it changed.
static func observe(event: InputEvent) -> bool:
	var used := device
	if (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
		used = Device.KEYBOARD
	elif event is InputEventJoypadButton and event.is_pressed():
		used = Device.GAMEPAD
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) >= AXIS_THRESHOLD:
		used = Device.GAMEPAD
	if used == device:
		return false
	device = used
	return true


## The name of the first binding of `action` on the current device; "?" when it has none.
static func label(action: StringName) -> String:
	for event in InputMap.action_get_events(action) if InputMap.has_action(action) else []:
		var name := event_name(event)
		if not name.is_empty():
			return name
	return "?"


## An event's name if it belongs to the current device, else "".
static func event_name(event: InputEvent) -> String:
	if device == Device.KEYBOARD and event is InputEventKey:
		var physical := (event as InputEventKey).physical_keycode
		if KEY_NAMES.has(physical):
			return KEY_NAMES[physical]
		# The key's name in the player's layout (a French AZERTY player's W is Z); headless has no layout.
		var shown := (
			physical
			if DisplayServer.get_name() == "headless"
			else DisplayServer.keyboard_get_keycode_from_physical(physical)
		)
		return OS.get_keycode_string(shown)
	if device == Device.GAMEPAD and event is InputEventJoypadButton:
		return BUTTON_NAMES.get((event as InputEventJoypadButton).button_index, "")
	if device == Device.GAMEPAD and event is InputEventJoypadMotion:
		return TranslationServer.translate(AXIS_NAMES.get((event as InputEventJoypadMotion).axis, ""))
	return ""


## `template` with every {action} replaced by its current label.
static func format(template: String) -> String:
	var labels := { }
	for action in InputMap.get_actions():
		if template.contains("{%s}" % action):
			labels[String(action)] = label(action)
	return template.format(labels)


## A centred line for `show`, as tall as its text, added to `rows`.
static func line(rows: VBoxContainer, role: StringName) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.theme_type_variation = role
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(label)
	return label


## Shows `template` on `target` (a Label or RichTextLabel) and keeps it up to date.
static func show(target: Control, template: String) -> void:
	target.set_meta(TEMPLATE, template)
	if not target.is_in_group(GROUP):
		target.add_to_group(GROUP, true)
	_fill(target)


## Refills every prompt in `tree` (after the device changed).
static func refresh(tree: SceneTree) -> void:
	for target: Control in tree.get_nodes_in_group(GROUP):
		_fill(target)


static func _fill(target: Control) -> void:
	var template: String = target.get_meta(TEMPLATE, "")
	var text := format(template)
	if target is RichTextLabel:
		var rich := target as RichTextLabel
		rich.clear()
		GameText.add_text(rich, text) # keeps rune colours
	else:
		target.set(&"text", text)
