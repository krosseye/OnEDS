extends GutTest
## The dialogue box's printing and the "Print text gradually" setting.

const DialoguePanel := preload("res://presentation/panels/dialogue_panel.gd")


func _show(instant: bool) -> DialoguePanel:
	var level := LevelData.new()
	level.strings = PackedStringArray(["A line long enough to print."])
	var panel := DialoguePanel.new()
	panel.instant_text = instant
	add_child_autofree(panel)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.DIALOG, Vector2i.ZERO, 0, 6), GridWorld.new(level))
	return panel


func test_the_unlock_line_names_the_ports_controls() -> void:
	var level := LevelData.new()
	level.strings = PackedStringArray(["A new picture! To see it, press START, then open the menu."])
	var panel := DialoguePanel.new()
	panel.instant_text = true
	add_child_autofree(panel)
	panel.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.DIALOG, Vector2i.ZERO, 0, 3 | WorldEvent.GALLERY_UNLOCK),
		GridWorld.new(level),
	)
	assert_string_starts_with(panel._label.get_parsed_text(), "A new picture! Press ")
	assert_false(panel._label.get_parsed_text().contains("START"), "the original's controls are gone")
	assert_eq(panel.style, 3, "the flag is not part of the style")


func test_lines_print_gradually_by_default() -> void:
	var panel := _show(false)
	assert_eq(panel._label.visible_characters, 0, "starts empty")
	panel._process(0.1)
	assert_eq(panel._label.visible_characters, 4, "40 characters a second")


func test_with_printing_off_a_line_appears_whole() -> void:
	var panel := _show(true)
	assert_eq(panel._label.visible_characters, -1)
	assert_string_contains(panel._hint.text, "Continue", "the next press goes on")


func test_the_wand_is_held_only_once_it_speaks_until_the_talk_ends() -> void:
	var level := LevelData.new()
	level.strings = PackedStringArray(["Line."])
	var world := GridWorld.new(level)
	var panel := DialoguePanel.new()
	panel.instant_text = true
	add_child_autofree(panel)
	var line := func(style: int) -> void:
		panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.DIALOG, Vector2i.ZERO, 0, style), world)
	line.call(0)
	assert_false(panel.wand_spoke, "a prompt or another speaker alone: no wand")
	line.call(DialoguePanel.WAND_STYLE)
	line.call(0)
	panel.close()
	assert_true(panel.wand_spoke, "the wand's line")
	panel.close()
	assert_true(panel.wand_spoke, "still held while the other speaker answers")
	panel.close()
	assert_false(panel.wand_spoke, "put away when the last line closes")


func test_long_text_breaks_into_pages_at_paragraphs_then_sentences() -> void:
	var fits := func(text: String) -> bool:
		return text.length() <= 20
	assert_eq(
		DialoguePanel.paginate("Day one.\n\nDay two.\n\nDay three.", fits),
		PackedStringArray(["Day one.\n\nDay two.", "Day three."]),
		"whole paragraphs while they fit",
	)
	assert_eq(
		DialoguePanel.paginate("First sentence. Second sentence here.", fits),
		PackedStringArray(["First sentence.", "Second sentence", "here."]),
		"sentences, then words",
	)
	assert_eq(DialoguePanel.paginate("Short.", fits), PackedStringArray(["Short."]))


func test_continue_turns_pages_before_closing_the_line() -> void:
	var panel := _show(true)
	panel._pages = PackedStringArray(["One.", "Two."])
	panel._page = 0
	panel._show_page()
	assert_string_contains(panel._hint.text, "1/2")
	watch_signals(panel)
	panel.continue_line()
	assert_signal_not_emitted(panel, "closed", "the next page first")
	assert_eq(panel._body_text, "Two.")
	assert_string_contains(panel._hint.text, "2/2")
	panel.continue_line()
	assert_signal_emitted(panel, "closed")
