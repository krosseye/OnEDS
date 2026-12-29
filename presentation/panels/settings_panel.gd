extends VBoxContainer
## The settings screen: one heading per category, a row per setting, changes reported at once.
## Built from the app's list of categories and current values; it stores nothing itself.

signal setting_changed(section: String, key: String, value: Variant)
signal closed

const PERCENT_STEP := 5

var _first: Control
var _back: Button
## Every item shown, for Restore defaults.
var _items: Array[Dictionary] = []


## `categories`: [{title, items: [{section, key, label, kind ("toggle", "percent"
## or "choice" with options [[value, shown], ...])}]}]; `values`: "section/key" -> value.
func _init(categories: Array = [], values: Dictionary = { }) -> void:
	theme_type_variation = &"CardStack"
	var title := Label.new()
	title.theme_type_variation = &"PanelHeading"
	title.text = tr("Settings")
	add_child(title)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	add_child(scroll)
	# Room for the headings' tall letters at the top and the scroll bar on the right.
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override(&"margin_top", 4)
	inset.add_theme_constant_override(&"margin_right", 18)
	scroll.add_child(inset)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override(&"separation", 4)
	inset.add_child(rows)
	for category: Dictionary in categories:
		if rows.get_child_count() > 0:
			rows.add_child(HSeparator.new())
		var heading := Label.new()
		heading.theme_type_variation = &"HudHeading"
		heading.text = tr(category.title)
		rows.add_child(heading)
		for item: Dictionary in category.items:
			rows.add_child(_row(item, values.get("%s/%s" % [item.section, item.key], item.get("default"))))

	if _first != null:
		_first.focus_entered.connect(scroll.set_v_scroll.bind(0)) # shows the heading above it too

	var buttons := HBoxContainer.new()
	add_child(buttons)
	_back = Button.new()
	_back.text = tr("Back")
	_back.theme_type_variation = &"PrimaryButton"
	_back.custom_minimum_size.x = 160
	_back.pressed.connect(closed.emit)
	buttons.add_child(_back)
	var defaults := Button.new()
	defaults.text = tr("Restore defaults")
	defaults.pressed.connect(restore_defaults)
	buttons.add_child(defaults)


func _ready() -> void:
	(_first if _first != null else _back).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


## Puts every slider and toggle back to its default; each change is reported as
## usual. A choice (the language) stays: it is not a preference to undo.
func restore_defaults() -> void:
	for item in _items:
		var control := control_for(str(item.section), str(item.key))
		if control is HSlider:
			(control as HSlider).value = item.default
		elif control is CheckButton:
			(control as CheckButton).button_pressed = item.default


## The control for `key`, for tests and focus.
func control_for(section: String, key: String) -> Control:
	return find_child("%s_%s" % [section, key], true, false) as Control


func _row(item: Dictionary, value: Variant) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.theme_type_variation = &"HudText"
	label.text = tr(item.label)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var control: Control
	if item.kind == "percent":
		var slider := HSlider.new()
		slider.theme_type_variation = &"SettingSlider"
		slider.min_value = 0
		slider.max_value = 100
		slider.step = PERCENT_STEP
		slider.value = value
		slider.custom_minimum_size.x = 160
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var shown := Label.new()
		shown.theme_type_variation = &"HintText"
		shown.custom_minimum_size.x = 52
		shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		shown.text = "%d%%" % value
		slider.value_changed.connect(
			func(v: float) -> void:
				shown.text = "%d%%" % int(v)
				setting_changed.emit(item.section, item.key, int(v)),
		)
		row.add_child(slider)
		row.add_child(shown)
		control = slider
	elif item.kind == "choice":
		var choice := OptionButton.new()
		choice.custom_minimum_size.x = 160
		for option: Array in item.options:
			choice.add_item(option[1])
			if option[0] == value:
				choice.select(choice.item_count - 1)
		choice.item_selected.connect(
			func(index: int) -> void:
				setting_changed.emit(item.section, item.key, item.options[index][0]),
		)
		row.add_child(choice)
		control = choice
	else:
		var toggle := CheckButton.new()
		toggle.theme_type_variation = &"SettingToggle"
		toggle.button_pressed = true if value else false
		toggle.toggled.connect(
			func(on: bool) -> void:
				setting_changed.emit(item.section, item.key, on),
		)
		row.add_child(toggle)
		control = toggle
	control.name = "%s_%s" % [item.section, item.key]
	_items.append(item)
	if _first == null:
		_first = control
	return row
