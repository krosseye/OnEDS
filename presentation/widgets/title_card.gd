extends VBoxContainer
## A name in the display face over an ornamental rule, centred near the top
## of the screen; fades in, holds, fades out. The level's name on arrival and
## a boss's name in its introduction.

const HOLD_SECONDS := 2.4
const FADE_SECONDS := 0.7

var _label := Label.new()
var _tween: Tween


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_CENTER_TOP)
	grow_horizontal = GROW_DIRECTION_BOTH
	offset_top = 104
	modulate.a = 0.0
	_label.theme_type_variation = &"LevelTitle"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_label)
	var rule := HSeparator.new()
	rule.custom_minimum_size.x = 360
	rule.size_flags_horizontal = SIZE_SHRINK_CENTER
	add_child(rule)


func show_title(text: String) -> void:
	_label.text = text
	if _tween:
		_tween.kill()
	modulate.a = 0.0
	if text.is_empty() or not is_inside_tree():
		return
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.4)
	_tween.tween_interval(HOLD_SECONDS)
	_tween.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)


func title() -> String:
	return _label.text
