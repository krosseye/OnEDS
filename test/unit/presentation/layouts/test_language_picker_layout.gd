extends GutTest
## The first-run language picker.

const LanguagePickerLayout := preload("res://presentation/layouts/language_picker_layout.gd")
const LANGUAGES := [["English", "English"], ["French", "Français"], ["German", "Deutsch"]]


func test_each_language_by_its_own_name_with_the_preferred_one_focused() -> void:
	var picker := LanguagePickerLayout.new(LANGUAGES, "French")
	add_child_autofree(picker)
	assert_eq(
		picker._buttons.map(
			func(b: Button) -> String:
				return b.text,
		),
		["English", "Français", "Deutsch"],
	)
	assert_true(picker._buttons[1].has_focus())


func test_a_press_reports_the_language() -> void:
	var picker := LanguagePickerLayout.new(LANGUAGES, "English")
	add_child_autofree(picker)
	watch_signals(picker)
	picker._buttons[2].pressed.emit()
	assert_signal_emitted_with_parameters(picker, "language_chosen", ["German"])
