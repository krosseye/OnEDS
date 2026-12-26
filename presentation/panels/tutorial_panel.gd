extends PanelContainer
## Presents a short tutorial. The session handles input and progress.

const InputPrompts := preload("res://presentation/input/input_prompts.gd")

signal dismissed

var _title: Label
var _body: Label


func _init() -> void:
	theme_type_variation = &"ModalCard"
	visible = false
	var rows := VBoxContainer.new()
	rows.theme_type_variation = &"CardStack"
	add_child(rows)

	_title = Label.new()
	_title.theme_type_variation = &"PanelHeading"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_title)
	rows.add_child(HSeparator.new())

	_body = Label.new()
	_body.theme_type_variation = &"DialogueText"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_body)

	var button := Button.new()
	button.theme_type_variation = &"PrimaryButton"
	button.text = tr("Continue")
	button.focus_mode = Control.FOCUS_NONE # Keyboard and gamepad use Interact.
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.pressed.connect(dismiss)
	rows.add_child(button)


func show_page(title: String, body: String) -> void:
	_title.text = title
	InputPrompts.show(_body, body)
	show()


func dismiss() -> void:
	if visible:
		hide()
		dismissed.emit()
