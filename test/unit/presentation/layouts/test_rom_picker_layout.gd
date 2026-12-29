extends GutTest
## The ROM picker layout: dropped files, problems and the busy state.

const RomPickerLayout := preload("res://presentation/layouts/rom_picker_layout.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")


func _panel() -> RomPickerLayout:
	var panel := RomPickerLayout.new()
	add_child_autofree(panel)
	watch_signals(panel)
	return panel


func test_dropping_picks_the_first_nds_file() -> void:
	var panel := _panel()
	panel._on_files_dropped(PackedStringArray(["C:/a/readme.txt", "C:/a/Game.NDS", "C:/a/b.nds"]))
	assert_signal_emitted_with_parameters(panel, "file_chosen", ["C:/a/Game.NDS"])
	assert_true(panel._choose.disabled, "busy while the file opens")


func test_dropping_other_files_explains_and_picks_nothing() -> void:
	var panel := _panel()
	panel._on_files_dropped(PackedStringArray(["C:/a/game.zip"]))
	assert_signal_not_emitted(panel, "file_chosen")
	assert_true(panel._problem.visible)


func test_drops_while_busy_are_ignored() -> void:
	var panel := _panel()
	panel.set_busy(true)
	panel._on_files_dropped(PackedStringArray(["C:/a/game.nds"]))
	assert_signal_not_emitted(panel, "file_chosen")


func test_a_problem_shows_and_wakes_the_buttons() -> void:
	var panel := _panel()
	assert_false(panel._problem.visible)
	panel.set_busy(true)
	panel.show_problem("Couldn't open x.nds.")
	assert_true(panel._problem.visible)
	assert_false(panel._choose.disabled)
	panel.show_problem("")
	assert_false(panel._problem.visible)


func test_a_gamepad_gets_the_file_dialog_it_can_drive() -> void:
	var panel := _panel()
	var before := InputPrompts.device
	for device: InputPrompts.Device in [InputPrompts.Device.KEYBOARD, InputPrompts.Device.GAMEPAD]:
		InputPrompts.device = device
		panel._open_dialog()
		assert_eq(panel._dialog.use_native_dialog, device == InputPrompts.Device.KEYBOARD)
		panel._dialog.hide()
	InputPrompts.device = before
