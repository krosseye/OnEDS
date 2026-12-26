extends GutTest
## Help pages from ROM-like text, with made-up strings.

const HelpPages := preload("res://presentation/text/help_pages.gd")


func _strings() -> PackedStringArray:
	var strings := PackedStringArray()
	strings.resize(320)
	strings[101] = "ITEMS"
	strings[300] = "DESCRIPTIONS"
	strings[301] = "EFFECTS"
	strings[302] = "STATUS EFFECTS"
	strings[306] = (
		"%1Potions help you. They are kept in the menus on the Touch Screen.\n\n"
		+ "%2Press the Y Button to read one.\n\n%3Effects last some turns."
	)
	strings[307] = "%1         \u00ba Accuracy\n\n         \u00b5 Avoidance"
	return strings


func test_sections_take_their_headings_and_lose_hardware_sentences() -> void:
	var sections := HelpPages.sections(_strings(), HelpPages.Page.ITEMS)
	assert_eq(
		sections,
		[["ITEMS", "Potions help you."], ["EFFECTS", "Effects last some turns."]],
		"DESCRIPTIONS was only about the Y Button, so it goes",
	)


func test_effects_list_their_names_and_icon_rows() -> void:
	assert_eq(
		HelpPages.sections(_strings(), HelpPages.Page.EFFECTS),
		[["STATUS EFFECTS", "Accuracy\nAvoidance", [[7, "Accuracy"], [2, "Avoidance"]]]],
	)


func test_how_to_play_is_the_ports_own_controls() -> void:
	var sections := HelpPages.sections(_strings(), HelpPages.Page.HOW_TO_PLAY)
	assert_eq(sections.size(), 3)
	var controls: String = sections[2][1]
	assert_true(controls.contains("{pause_menu}: this menu"), "filled in for the device when shown")
