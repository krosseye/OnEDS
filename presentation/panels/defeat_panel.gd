extends Control
## After defeat: a short pause while the view sinks, a fade to black, then the
## original's three choices.

const GameText := preload("res://presentation/text/game_text.gd")

signal restart_requested
signal load_requested
signal main_menu_requested

## The fade starts about 2 s after the blow and is black about 1 s later.
const HOLD_SECONDS := 1.8
const FADE_SECONDS := 1.0
## MenuStrings numbers of the choices, in the original's order.
const LOAD_SAVED := 96
const RESTART_LEVEL := 46
const MAIN_MENU := 97

var _cover: ColorRect
var _choices: VBoxContainer
var _primary: Button
var has_save := false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_cover = ColorRect.new()
	_cover.color = Color.BLACK
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_cover)
	_choices = VBoxContainer.new()
	_choices.set_anchors_preset(Control.PRESET_CENTER)
	_choices.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_choices.grow_vertical = Control.GROW_DIRECTION_BOTH
	_choices.theme_type_variation = &"CardStack"
	_choices.visible = false
	add_child(_choices)


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	if event.kind != WorldEvent.Kind.PLAYER_DEFEATED or visible:
		return
	var labels := world.level.menu_strings
	var load_button := _button(GameText.menu(labels, LOAD_SAVED, "Load Saved Game"), load_requested.emit)
	load_button.disabled = not has_save
	if not has_save:
		load_button.tooltip_text = tr("No saved games")
	var restart := _button(GameText.menu(labels, RESTART_LEVEL, "Restart Level"), restart_requested.emit)
	_button(GameText.menu(labels, MAIN_MENU, "Main Menu"), main_menu_requested.emit)
	_primary = load_button if has_save else restart
	_primary.theme_type_variation = &"PrimaryButton"
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_cover.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_interval(HOLD_SECONDS)
	tween.tween_property(_cover, "modulate:a", 1.0, FADE_SECONDS)
	tween.tween_callback(_show_choices)


func _show_choices() -> void:
	set_choices_visible(true)


func set_choices_visible(on: bool) -> void:
	_choices.visible = on
	if on and _primary != null:
		_primary.grab_focus()


func _button(label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(action)
	_choices.add_child(button)
	return button
