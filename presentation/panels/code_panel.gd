extends PanelContainer
## The code prompt of a rune lock: the symbols put in so far, then a dash for
## each still to come, and which direction puts in which symbol. Our own drawing
## of the original's small box.

const GameText := preload("res://presentation/text/game_text.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")

var _entered: RichTextLabel
var _keys: RichTextLabel


func _init() -> void:
	theme_type_variation = &"ModalCard"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rows := VBoxContainer.new()
	rows.theme_type_variation = &"CardStack"
	add_child(rows)
	var heading := Label.new()
	heading.theme_type_variation = &"PanelHeading"
	heading.text = tr("Enter code")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(heading)
	_entered = _rich(rows, &"DialogueBody")
	_keys = _rich(rows, &"HintBody")
	InputPrompts.show(
		_keys,
		tr("%s {move_forward}   %s {move_back}   %s {turn_left}   %s {turn_right}   ·   {cancel} cancel")
		% [
			GameText.display(char(0x81)),
			GameText.display(char(0x82)),
			GameText.display(char(0x83)),
			GameText.display(char(0x84)),
		],
	)


static func _rich(rows: VBoxContainer, role: StringName) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.theme_type_variation = role
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(label)
	return label


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	if event.kind != WorldEvent.Kind.CODE_PROMPT:
		return
	visible = event.value > 0
	if not visible:
		return
	var shown := PackedStringArray()
	for i in event.value:
		shown.append(GameText.display(char(0x80 + int(world.code_entered[i]))) if i < event.detail else "–")
	_entered.clear()
	GameText.add_text(_entered, "  ".join(shown))
