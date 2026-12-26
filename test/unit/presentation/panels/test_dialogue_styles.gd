extends GutTest
## Each dialogue style's box follows the original's frame for it.

const DialoguePanel := preload("res://presentation/panels/dialogue_panel.gd")
const ModernTheme := preload("res://presentation/themes/modern_theme.gd")


func _looks(style: int) -> Array:
	var level := LevelData.new()
	level.strings = PackedStringArray(["", "A line."])
	var world := GridWorld.new(level)
	var panel := DialoguePanel.new()
	add_child_autofree(panel)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.DIALOG, Vector2i.ZERO, 1, style), world)
	return [panel.theme_type_variation, panel._label.theme_type_variation]


func test_each_style_has_its_speakers_box() -> void:
	assert_eq(_looks(1), [&"DialogueBoxWand", &"DialogueBodyWand"], "the party: blue")
	assert_eq(_looks(8), [&"DialogueBoxStone", &"DialogueBodyStone"], "Gaya: stone")
	assert_eq(_looks(5), [&"DialogueBoxGreen", &"DialogueBodyGreen"], "green on black")
	assert_eq(_looks(6), [&"DialogueBoxGhost", &"DialogueBodyGhost"], "the ghosts: silver")
	assert_eq(_looks(7), _looks(6), "7 shares 6's box")
	assert_eq(_looks(3), [&"DialogueBoxScroll", &"DialogueBodyScroll"], "writing: the scroll")
	assert_eq(_looks(2), [&"DialogueBox", &"DialogueBody"], "titled pages: the plain box")


func test_every_box_the_panel_names_is_in_the_theme() -> void:
	var theme := ModernTheme.build()
	for look: Array in DialoguePanel.STYLE_LOOKS.values():
		var box: StringName = look[0]
		var text: StringName = look[1]
		assert_true(theme.has_stylebox(&"panel", box), box)
		assert_true(theme.has_color(&"default_color", text), text)
