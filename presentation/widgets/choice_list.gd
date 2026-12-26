extends ScrollContainer
## A fixed-height list of rows (name on the left, detail on the right) for the
## tabbed menus: always `visible_rows` tall, so switching tabs never resizes
## the card; longer lists scroll, keeping the selected row in view. The
## wheel and the scrollbar scroll freely until the selection or list changes.

## A row was clicked (index among the shown rows); `activate` on a double click.
signal row_clicked(index: int, activate: bool)

var visible_rows := 7
var _list := VBoxContainer.new()
## The selection and titles last shown: the view follows the selection only when these change.
var _shown_key := []
## Rows that are real choices (0 while only the empty line shows).
var _choices := 0
## A hidden plain-text row the height is measured from, so a row whose text
## uses a taller fallback glyph (the ✓) doesn't change the list's height.
var _sample := _make_row()


func _init(rows := 7) -> void:
	visible_rows = rows
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 2)
	add_child(_list)
	_sample.visible = false
	(_sample.get_child(0).get_child(0) as Label).text = "Ag" # NO_TRANSLATE: a sample for the font's height
	_list.add_child(_sample)


## `rows`: [title, detail, dimmed] per row; `selected`: its index, -1 for none;
## `empty`: shown when there are no rows.
func show_rows(rows: Array, selected: int, empty: String) -> void:
	_choices = rows.size()
	if rows.is_empty():
		rows = [[empty, "", false]]
		selected = -1
	while _list.get_child_count() - 1 < rows.size():
		var row := _make_row()
		row.gui_input.connect(_on_row_input.bind(row))
		_list.add_child(row)
	for i in _list.get_child_count() - 1:
		var row := _list.get_child(i + 1) as PanelContainer
		row.visible = i < rows.size()
		if not row.visible:
			continue
		var line := row.get_child(0) as Control
		(line.get_child(0) as Label).text = rows[i][0]
		(line.get_child(1) as Label).text = rows[i][1]
		line.modulate.a = 0.55 if rows[i][2] else 1.0
		row.theme_type_variation = &"InventoryRowSelected" if i == selected else &"InventoryRow"
	_fit()
	# Panels refresh after every world update; only a new selection or list
	# moves the view, so a scroll by hand stays put.
	var key := [
		selected,
		rows.map(
			func(r: Array) -> String:
				return r[0],
		),
	]
	if key == _shown_key:
		return
	_shown_key = key
	# New rows are measured only after layout, so fit and scroll again then.
	_fit.call_deferred(_list.get_child(selected + 1) if selected >= 0 else null)


func _on_row_input(event: InputEvent, row: PanelContainer) -> void:
	var click := event as InputEventMouseButton
	var index := row.get_index() - 1 # the hidden sample row is child 0
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and index < _choices:
		accept_event()
		row_clicked.emit(index, click.double_click)


## The rows currently listed (for tests).
func shown() -> Array[PanelContainer]:
	var rows: Array[PanelContainer] = []
	for row: PanelContainer in _list.get_children():
		if row != _sample and row.visible:
			rows.append(row)
	return rows


## Sizes the list to `visible_rows` rows and brings `row` into view.
func _fit(row: Control = null) -> void:
	var height := _sample.get_combined_minimum_size().y
	custom_minimum_size.y = visible_rows * height + (visible_rows - 1) * _list.get_theme_constant(&"separation")
	if row == null or not is_inside_tree():
		return
	await get_tree().process_frame # the scroll range follows the new size a frame later
	if is_instance_valid(row) and is_inside_tree():
		ensure_control_visible(row)


static func _make_row() -> PanelContainer:
	var row := PanelContainer.new()
	var line := HBoxContainer.new()
	row.add_child(line)
	var title := Label.new()
	title.theme_type_variation = &"DialogueText"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(title)
	var detail := Label.new()
	detail.theme_type_variation = &"DialogueText"
	line.add_child(detail)
	return row
