extends Control
## First run, when the ROM holds more than one language: the player picks the
## language of the game's text. Each is named as its speakers write it.

signal language_chosen(language: String)

## In every language the DS holds, as none is chosen yet; never translated.
const HEADING := "Language · Langue · Sprache · Lingua · Idioma · Taal"

var _buttons: Array[Button] = []
var _focused := 0


## `languages`: [[value, shown], ...]; `preferred`: the value focused first.
func _init(languages: Array, preferred: String) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var cover := ColorRect.new()
	cover.color = Color("0c0e0d")
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cover)

	var card := PanelContainer.new()
	card.theme_type_variation = &"ModalCard"
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(card)
	var stack := VBoxContainer.new()
	stack.theme_type_variation = &"CardStack"
	stack.custom_minimum_size.x = 420
	card.add_child(stack)

	var heading := Label.new()
	heading.theme_type_variation = &"PanelHeading"
	heading.text = HEADING
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(heading)
	var rule := HSeparator.new()
	rule.theme_type_variation = &"TitleRule"
	rule.custom_minimum_size.x = 220
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stack.add_child(rule)

	for language: Array in languages:
		var button := Button.new()
		button.text = language[1]
		button.pressed.connect(language_chosen.emit.bind(language[0]))
		stack.add_child(button)
		if language[0] == preferred:
			_focused = _buttons.size()
		_buttons.append(button)

	var hint := Label.new()
	hint.theme_type_variation = &"HintText"
	hint.text = tr("You can change this later in Settings.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(hint)


func _ready() -> void:
	if not _buttons.is_empty():
		_buttons[_focused].grab_focus()
