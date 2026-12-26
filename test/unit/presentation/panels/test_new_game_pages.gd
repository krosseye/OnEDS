extends GutTest
## New Game's setting screen, lore pages and Entry page.
## Menu rows fall back to our text (no ROM strings).

const TravelPanel := preload("res://presentation/panels/travel_panel.gd")


func _panel(pages := 4) -> TravelPanel:
	var panel := TravelPanel.new()
	# autoqfree: the panel queue_frees the rows it replaces; GUT must wait a frame before counting orphans
	add_child_autoqfree(panel)
	var art := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	var lore: Array[Texture2D] = []
	for i in pages:
		lore.append(art)
	panel.offer_new_game(lore, "Entrance Hall", art, PackedStringArray())
	watch_signals(panel)
	return panel


## Buttons in order, rows included; an empty slot shows as "".
func _labels(panel: TravelPanel) -> Array:
	var out := []
	for row: Node in panel._choices.get_children():
		if row.is_queued_for_deletion():
			continue
		for cell: Node in ([row] if row is Button else row.get_children()):
			out.append(cell.text if cell is Button else "")
	return out


func _buttons(panel: TravelPanel) -> Array:
	return panel._choices.find_children("*", "Button", true, false).filter(
		func(b: Node) -> bool:
			return not b.is_queued_for_deletion(),
	)


func _press(panel: TravelPanel, text: String) -> void:
	for b: Button in _buttons(panel):
		if b.text == text and not b.is_queued_for_deletion():
			b.pressed.emit()
			return
	fail_test("no %s button" % text)


func test_setting_screen_offers_the_three_settings_and_back() -> void:
	var panel := _panel()
	assert_eq(panel._heading.text, "Choose Setting:")
	assert_eq(_labels(panel), ["Normal", "Difficult", "Nightmare", "Back"])
	panel.cancel()
	assert_signal_emitted(panel, "back_requested")


func test_left_and_right_stay_in_the_settings_row() -> void:
	var panel := _panel()
	var b := _buttons(panel)
	var right := func(i: int) -> Node:
		return b[i].get_node(b[i].focus_neighbor_right)
	var left := func(i: int) -> Node:
		return b[i].get_node(b[i].focus_neighbor_left)
	assert_eq(right.call(0), b[1], "not the wide Back below")
	assert_eq(right.call(1), b[2])
	assert_eq(right.call(2), b[2], "the row's end holds")
	assert_eq(left.call(2), b[1])
	assert_eq(left.call(0), b[0])


func test_pages_run_in_order_to_the_entry_page() -> void:
	var panel := _panel()
	_press(panel, "Nightmare")
	assert_signal_emitted_with_parameters(panel, "setting_chosen", [2])
	assert_eq(_labels(panel), ["Skip", "", "More"], "page 1 has no Back; More keeps its place")
	assert_true(_buttons(panel)[1].has_focus(), "More is selected")
	_press(panel, "More")
	assert_eq(_labels(panel), ["Skip", "Back", "More"])
	_press(panel, "More")
	_press(panel, "More")
	assert_eq(_labels(panel), ["", "Back", "Continue"], "the last page")
	panel.cancel()
	assert_eq(panel._lore_at, 2, "Cancel is Back")
	_press(panel, "More")
	_press(panel, "Continue")
	assert_eq(panel._heading.text, "Entrance Hall")
	_press(panel, "Enter")
	assert_signal_emitted(panel, "enter_requested")


func test_skip_goes_to_the_entry_page() -> void:
	var panel := _panel()
	_press(panel, "Normal")
	_press(panel, "Skip")
	assert_eq(_labels(panel), ["Enter"])


func test_no_lore_images_goes_straight_to_the_entry_page() -> void:
	var panel := _panel(0)
	_press(panel, "Normal")
	assert_eq(_labels(panel), ["Enter"])
