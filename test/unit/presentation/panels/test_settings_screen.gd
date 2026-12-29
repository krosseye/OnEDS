extends GutTest
## The settings screen and its place on the title menu.

const TitleLayout := preload("res://presentation/layouts/title_layout.gd")
const SettingsPanel := preload("res://presentation/panels/settings_panel.gd")
const CATEGORIES := [
	{
		"title": "Audio",
		"items": [{ "section": "audio", "key": "music", "label": "Music", "kind": "percent", "default": 100 }],
	},
	{
		"title": "Display",
		"items": [
			{ "section": "display", "key": "fullscreen", "label": "Full screen", "kind": "toggle", "default": false }
		],
	},
]


func test_a_heading_per_category_and_a_control_per_setting() -> void:
	var panel := SettingsPanel.new(CATEGORIES, { "audio/music": 60 })
	add_child_autofree(panel)
	var headings := panel.find_children("*", "Label", true, false).filter(
		func(l: Label) -> bool:
			return l.theme_type_variation == &"HudHeading",
	)
	assert_eq(
		headings.map(
			func(l: Label) -> String:
				return l.text,
		),
		["Audio", "Display"],
	)
	assert_eq((panel.control_for("audio", "music") as HSlider).value, 60.0)
	assert_false(
		(panel.control_for("display", "fullscreen") as CheckButton).button_pressed,
		"missing values take the default",
	)


func test_changes_are_reported_at_once() -> void:
	var panel := SettingsPanel.new(CATEGORIES, { })
	add_child_autofree(panel)
	watch_signals(panel)
	(panel.control_for("audio", "music") as HSlider).value = 35
	(panel.control_for("display", "fullscreen") as CheckButton).button_pressed = true
	assert_signal_emitted_with_parameters(panel, "setting_changed", ["audio", "music", 35], 0)
	assert_signal_emitted_with_parameters(panel, "setting_changed", ["display", "fullscreen", true], 1)


func test_the_title_opens_settings_in_place_and_back_returns() -> void:
	var layout := TitleLayout.new(null, PackedStringArray(), false, CATEGORIES, { "audio/music": 80 })
	add_child_autofree(layout)
	watch_signals(layout)
	layout._title.settings_chosen.emit()
	assert_true(layout.is_settings_open())
	assert_false(layout._title.visible, "the menu gives way to the settings")
	assert_false(layout._version.visible, "the version stays off the settings screen")
	(layout._settings.control_for("audio", "music") as HSlider).value = 20
	assert_signal_emitted_with_parameters(layout, "setting_changed", ["audio", "music", 20])
	layout._settings._back.pressed.emit()
	assert_false(layout.is_settings_open())
	assert_true(layout._title.visible)
	assert_eq(layout._version.text, "v" + str(ProjectSettings.get_setting("application/config/version")))
	assert_true(layout._version.visible)
	layout.open_settings()
	assert_eq(
		(layout._settings.control_for("audio", "music") as HSlider).value,
		20.0,
		"reopened with the changed value",
	)


func test_restore_defaults_resets_every_control_and_reports_each_change() -> void:
	var panel := SettingsPanel.new(CATEGORIES, { "audio/music": 30, "display/fullscreen": true })
	add_child_autofree(panel)
	watch_signals(panel)
	panel.restore_defaults()
	assert_eq((panel.control_for("audio", "music") as HSlider).value, 100.0)
	assert_false((panel.control_for("display", "fullscreen") as CheckButton).button_pressed)
	assert_signal_emitted_with_parameters(panel, "setting_changed", ["audio", "music", 100], 0)
	assert_signal_emitted_with_parameters(panel, "setting_changed", ["display", "fullscreen", false], 1)


func test_a_choice_reports_its_value_and_restore_defaults_leaves_it() -> void:
	var language := {
		"section": "text",
		"key": "language",
		"label": "Language",
		"kind": "choice",
		"default": "English",
		"options": [["English", "English"], ["French", "Français"]],
	}
	var panel := SettingsPanel.new(
		[{ "title": "Language", "items": [language] }] + CATEGORIES,
		{ "text/language": "French" },
	)
	add_child_autofree(panel)
	watch_signals(panel)
	var choice := panel.control_for("text", "language") as OptionButton
	assert_eq(choice.get_item_text(choice.selected), "Français", "shows the stored value")
	assert_true(choice.has_focus(), "the first row takes focus")
	choice.select(0)
	choice.item_selected.emit(0)
	assert_signal_emitted_with_parameters(panel, "setting_changed", ["text", "language", "English"])
	choice.select(1)
	panel.restore_defaults()
	assert_eq(choice.selected, 1, "not reset")


func test_the_list_scrolls_to_the_focused_setting() -> void:
	var items := []
	for i in 30:
		items.append({ "section": "s", "key": "k%d" % i, "label": "L", "kind": "toggle", "default": false })
	var panel := SettingsPanel.new([{ "title": "T", "items": items }], { })
	panel.size = Vector2(500, 300)
	add_child_autofree(panel)
	await wait_process_frames(2)
	var scroll: ScrollContainer = panel.find_children("*", "ScrollContainer", true, false)[0]
	assert_eq(scroll.scroll_vertical, 0, "opens at the first heading")
	var last := panel.control_for("s", "k29")
	last.grab_focus()
	await wait_process_frames(2)
	assert_true(panel.get_global_rect().encloses(last.get_global_rect()))
	panel.control_for("s", "k0").grab_focus()
	await wait_process_frames(2)
	assert_eq(scroll.scroll_vertical, 0, "back up to the first heading")
