extends Control
## First run, or the remembered ROM failed: asks for the player's own copy of
## the game, by file picker or by dropping the file on the window.

signal file_chosen(path: String)

const InputPrompts := preload("res://presentation/input/input_prompts.gd")
const EXTENSION := "nds"

var _problem: Label
var _hint: Label
var _choose: Button
var _quit: Button
var _dialog: FileDialog


func _init() -> void:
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
	stack.custom_minimum_size.x = 500
	card.add_child(stack)

	var title := Label.new()
	title.theme_type_variation = &"DisplayTitle"
	title.text = "OnEDS" # NO_TRANSLATE: the port's name
	stack.add_child(title)
	var rule := HSeparator.new()
	rule.theme_type_variation = &"TitleRule"
	rule.custom_minimum_size.x = 220
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stack.add_child(rule)

	var body := Label.new()
	body.theme_type_variation = &"StatusText"
	body.text = tr("To play, choose your own copy of the DS game (.nds), or drop the file on this window.")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(body)
	_problem = Label.new()
	_problem.theme_type_variation = &"ProblemText"
	_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problem.visible = false
	stack.add_child(_problem)

	var buttons := HBoxContainer.new()
	stack.add_child(buttons)
	_choose = Button.new()
	_choose.text = tr("Choose ROM…")
	_choose.theme_type_variation = &"PrimaryButton"
	_choose.pressed.connect(_open_dialog)
	buttons.add_child(_choose)
	_quit = Button.new()
	_quit.text = tr("Quit")
	_quit.pressed.connect(
		func() -> void:
			get_tree().quit(),
	)
	buttons.add_child(_quit)

	_hint = Label.new()
	_hint.theme_type_variation = &"HintText"
	_hint.text = tr("Remembered for next time. Also: --rom=<file> or the OE_ROM variable.")
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_hint)

	_dialog = FileDialog.new()
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.filters = PackedStringArray(["*.%s ; Nintendo DS ROM" % EXTENSION])
	_dialog.file_selected.connect(_choose_path)
	add_child(_dialog)


func _ready() -> void:
	get_window().files_dropped.connect(_on_files_dropped)
	_choose.grab_focus()


## Why the last file could not be used; empty hides the line.
func show_problem(text: String) -> void:
	_problem.text = text
	_problem.visible = not text.is_empty()
	set_busy(false)


## While the chosen file opens (a long, blocking read), the buttons rest.
func set_busy(busy: bool) -> void:
	_choose.disabled = busy
	_quit.disabled = busy
	if busy:
		_problem.visible = false
	else:
		_choose.grab_focus()


func _open_dialog() -> void:
	# A gamepad can't drive the system's file dialog, but can drive Godot's.
	_dialog.use_native_dialog = InputPrompts.device == InputPrompts.Device.KEYBOARD
	_dialog.popup_centered_ratio()


func _on_files_dropped(files: PackedStringArray) -> void:
	if _choose.disabled:
		return
	for path in files:
		if path.get_extension().to_lower() == EXTENSION:
			_choose_path(path)
			return
	show_problem(tr("That isn't a .nds file."))


func _choose_path(path: String) -> void:
	set_busy(true)
	file_chosen.emit(path)
