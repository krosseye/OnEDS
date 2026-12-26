extends CanvasLayer
## Places the shared travel panel above the current scene.

const TravelPanel := preload("res://presentation/panels/travel_panel.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")

var panel := TravelPanel.new()
var _root := Control.new()


func _init(theme: Theme) -> void:
	layer = 2
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = _root.get_theme_color(&"scrim", &"OverlayBackdrop")
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(panel)
	_root.resized.connect(_place_panel)
	_place_panel()


func _place_panel() -> void:
	var half := clampf((_root.size.x - 48) / 2.0, 0.0, 260.0)
	panel.offset_left = -half
	panel.offset_right = half


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(GameActions.CANCEL):
		get_viewport().set_input_as_handled()
		panel.cancel()
	elif event.is_action_pressed(GameActions.PAUSE_MENU) and panel.is_pause():
		get_viewport().set_input_as_handled()
		panel.back_requested.emit() # Start closes the pause menu it opened
