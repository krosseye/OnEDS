extends GutTest
## The pause menu's save and load pages, and when play can pause. Menu rows fall
## back to our text (no ROM strings).

const TravelPanel := preload("res://presentation/panels/travel_panel.gd")
const Screens := preload("res://test/fixtures/screens.gd")


func _panel() -> TravelPanel:
	var panel := TravelPanel.new()
	# autoqfree: the panel queue_frees the rows it replaces; GUT must wait a frame before counting orphans
	add_child_autoqfree(panel)
	panel.offer_pause(PackedStringArray(["Prison", ""]), PackedStringArray())
	return panel


## Buttons in order, including those in a row (the gallery's arrows).
func _live(panel: TravelPanel) -> Array:
	return panel._choices.find_children("*", "Button", true, false).filter(
		func(b: Node) -> bool:
			return not b.is_queued_for_deletion(),
	)


func _labels(panel: TravelPanel) -> Array:
	return _live(panel).map(
		func(b: Button) -> String:
			return b.text,
	)


func _press(panel: TravelPanel, index: int) -> void:
	var live := _live(panel)
	var button: Button = live[index]
	button.pressed.emit()


const ROWS := ["Save Game", "Load Game", "Status", "Help", "Gallery", "Restart Level", "Main Menu", "Back"]


func test_the_menu_pairs_its_groups_and_focuses_save() -> void:
	var panel := _panel()
	var sizes := panel._choices.get_children().filter(
		func(c: Node) -> bool:
			return c is HBoxContainer,
	).map(
		func(c: Node) -> int:
			return c.get_child_count(),
	)
	assert_eq(sizes, [2, 3, 2])
	var save: Button = _live(panel)[0]
	assert_true(save.has_focus(), "Save Game keeps the focus")


func _gallery_row(panel: TravelPanel) -> Button:
	return _live(panel).filter(
		func(b: Button) -> bool:
			return b.text == "Gallery",
	)[0]


func test_gallery_is_greyed_until_an_image_is_unlocked() -> void:
	assert_true(_gallery_row(_panel()).disabled)


func test_gallery_opens_on_the_given_image_and_pages_round() -> void:
	var panel := TravelPanel.new()
	add_child_autoqfree(panel)
	var art := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	panel.offer_pause(PackedStringArray(), PackedStringArray(), [], [[art, "Entrance", 3], [art, "Sentry", 14]], 14)
	watch_signals(panel)
	assert_false(_gallery_row(panel).disabled)
	_gallery_row(panel).pressed.emit()
	assert_eq(panel._detail.text, "Sentry")
	assert_eq(panel._picture.texture, art)
	assert_true(panel._choices.get_child(0) is HBoxContainer, "the arrows share a row")
	_press(panel, 1)
	assert_eq(panel._detail.text, "Entrance", "wraps past the last")
	assert_signal_emitted_with_parameters(panel, "gallery_paged", [3])
	_press(panel, 0)
	assert_eq(panel._detail.text, "Sentry", "and back past the first")
	panel.cancel()
	assert_eq(_labels(panel), ROWS)


func test_back_from_the_slots_returns_to_the_menu_and_back_closes_it() -> void:
	var panel := _panel()
	watch_signals(panel)
	_press(panel, 0)
	assert_eq(_labels(panel).size(), 3, "two slots and Back")
	panel.cancel()
	assert_eq(_labels(panel), ROWS)
	panel.cancel()
	assert_signal_emitted(panel, "back_requested")


func test_saving_into_an_empty_slot_asks_nothing() -> void:
	var panel := _panel()
	watch_signals(panel)
	_press(panel, 0)
	_press(panel, 1)
	assert_signal_emitted_with_parameters(panel, "save_requested", [1])


func test_loading_in_play_warns_first() -> void:
	var panel := _panel()
	watch_signals(panel)
	_press(panel, 1)
	_press(panel, 0)
	assert_signal_not_emitted(panel, "load_requested")
	assert_eq(panel._detail.text, "Your current progress will be lost.")
	_press(panel, 0)
	assert_signal_emitted_with_parameters(panel, "load_requested", [0])


func test_play_pauses_only_when_settled() -> void:
	var screen := Screens.faked(self)
	var fake: Screens.FakeView = screen.view
	screen.world.player.health = 10
	assert_true(screen.can_pause())
	fake.moving = true
	assert_false(screen.can_pause(), "not mid-step")
	fake.moving = false
	screen.world.code_prompt = "12"
	assert_false(screen.can_pause(), "not at a code prompt")
	screen.world.code_prompt = ""
	screen.world.player.health = 0
	assert_false(screen.can_pause(), "not once defeated")


func test_restart_and_main_menu_ask_first() -> void:
	var panel := _panel()
	watch_signals(panel)
	_press(panel, 5) # Restart Level
	assert_eq(_labels(panel), ["Yes", "No"])
	_press(panel, 1)
	assert_eq(_labels(panel), ROWS, "No goes back")
	_press(panel, 5)
	_press(panel, 0)
	assert_signal_emitted(panel, "restart_requested")
	panel.cancel()
	_press(panel, 6) # Main Menu
	assert_eq(_labels(panel), ["Save Game", "Don't Save", "Back"])
	_press(panel, 0)
	assert_true(panel.quit_after_save, "saving first, then the title")
	panel.cancel()
	assert_eq(_labels(panel), ["Save Game", "Don't Save", "Back"], "back from the slots to the question")
	_press(panel, 1)
	assert_signal_emitted(panel, "title_requested")


func test_help_lists_its_pages_and_each_scrolls_on_its_own() -> void:
	var panel := _panel()
	_press(panel, 3)
	assert_eq(_labels(panel), ["How to Play", "Armor Help", "Effects Help", "Items Help", "Legals", "Credits", "Back"])
	_press(panel, 0)
	assert_true(panel._sheet.visible)
	assert_eq(_labels(panel), ["Back"])
	panel.cancel()
	assert_false(panel._sheet.visible)
	assert_eq(_labels(panel).size(), 7, "back to Help's list")


func test_effects_help_draws_each_icon_from_the_strip() -> void:
	var strings := PackedStringArray()
	strings.resize(308)
	strings[307] = "%1         º Accuracy"
	var strip := ImageTexture.create_from_image(Image.create_empty(12, 144, false, Image.FORMAT_RGBA8))
	var panel := TravelPanel.new()
	add_child_autoqfree(panel)
	panel.offer_pause(PackedStringArray(), strings, [], [], -1, strip)
	_press(panel, 3)
	_press(panel, 2)
	var line := panel._sheet_rows.get_child(panel._sheet_rows.get_child_count() - 1)
	var icon := (line.get_child(0) as TextureRect).texture as AtlasTexture
	assert_eq(icon.region, Rect2(0, 84, 12, 12), "byte 0xBA is row 7")
	assert_eq((line.get_child(1) as Label).text, "Accuracy")


func test_status_shows_the_rows_it_is_given() -> void:
	var panel := TravelPanel.new()
	add_child_autoqfree(panel)
	panel.offer_pause(PackedStringArray(["", ""]), PackedStringArray(), [["PLAYER"], ["Gold:", "16"]])
	_press(panel, 2)
	var texts := []
	for row in panel._sheet_rows.get_children():
		if row is Label:
			texts.append((row as Label).text)
		else:
			texts.append((row.get_child(0) as Label).text + " " + (row.get_child(1) as Label).text)
	assert_eq(texts, ["PLAYER", "Gold: 16"])


## A push of the stick sends many events, each past the threshold.
func test_one_push_of_the_stick_turns_one_gallery_page() -> void:
	var panel := TravelPanel.new()
	add_child_autoqfree(panel)
	var pages := []
	for number in 5:
		pages.append([null, "", number])
	panel.offer_pause(PackedStringArray(["", ""]), PackedStringArray(), [], pages)
	panel._show_gallery()
	for tilt: float in [0.3, 0.6, 0.8, 1.0, 0.7, 0.2]:
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXIS_LEFT_X
		event.axis_value = tilt
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await wait_process_frames(1)
	assert_eq(panel._gallery_at, 1)


func test_held_down_scrolls_the_status_sheet() -> void:
	var panel := TravelPanel.new()
	add_child_autoqfree(panel)
	var rows := []
	for i in 60:
		rows.append(["Row", str(i)])
	panel.offer_pause(PackedStringArray(["", ""]), PackedStringArray(), rows)
	panel._show_status()
	await wait_process_frames(3)
	Input.action_press(&"ui_down")
	await wait_seconds(0.3)
	Input.action_release(&"ui_down")
	assert_gt(panel._sheet.scroll_vertical, 50)
