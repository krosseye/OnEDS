extends VBoxContainer
## Menu actions over the title level.

signal new_game_chosen
signal continue_chosen
signal settings_chosen

const GameText := preload("res://presentation/text/game_text.gd")
## The logo's drawn size per texel (it is 256 wide, the DS screen's width).
const LOGO_SCALE := 2.0
## Extra space under the logo, on top of the stack's separation.
const LOGO_GAP := 20

var _new_game: Button
var _continue: Button
var _settings: Button


## `logo`: the original's title logo; without one, the name in the display font.
func _init(strings: PackedStringArray = [], has_save := false, logo: Texture2D = null) -> void:
	theme_type_variation = &"CardStack"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if logo != null:
		var picture := TextureRect.new()
		picture.texture = logo
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		picture.custom_minimum_size = logo.get_size() * LOGO_SCALE
		picture.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add_child(picture)
		var gap := Control.new()
		gap.custom_minimum_size.y = LOGO_GAP
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(gap)
	else:
		var title := Label.new()
		title.theme_type_variation = &"DisplayTitle"
		title.text = "Orcs & Elves" # NO_TRANSLATE: the game's name
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(title)
		var rule := HSeparator.new()
		rule.theme_type_variation = &"TitleRule"
		rule.custom_minimum_size.x = 340 # about the title's width, not the panel's
		rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add_child(rule)

	# Labels joined into one line: the DS broke some ("Nouvelle|partie") for its narrow buttons.
	var buttons := VBoxContainer.new()
	buttons.custom_minimum_size.x = 280
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(buttons)
	_continue = _button(buttons, GameText.menu(strings, 15, "Continue", true))
	_continue.disabled = not has_save
	_continue.pressed.connect(continue_chosen.emit)
	_new_game = _button(buttons, GameText.menu(strings, 16, "New Game", true))
	_new_game.pressed.connect(new_game_chosen.emit)
	_settings = _button(buttons, tr("Settings")) # the port's own screen
	_settings.pressed.connect(settings_chosen.emit)
	_button(buttons, GameText.menu(strings, 19, "Help", true)).disabled = true


func _ready() -> void:
	if _continue.disabled:
		_new_game.grab_focus()
	else:
		_continue.grab_focus()


func focus_continue() -> void:
	_continue.grab_focus()


func focus_settings() -> void:
	_settings.grab_focus()


func _button(buttons: VBoxContainer, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	buttons.add_child(button)
	return button
