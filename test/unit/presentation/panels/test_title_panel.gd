extends GutTest
## The title menu's heading: the ROM's logo when given, else the name as text.

const TitlePanel := preload("res://presentation/panels/title_panel.gd")


func _logo() -> Texture2D:
	return ImageTexture.create_from_image(Image.create_empty(256, 64, false, Image.FORMAT_RGBA8))


func test_logo_replaces_the_text_heading() -> void:
	var panel: TitlePanel = autofree(TitlePanel.new(PackedStringArray(), false, _logo()))
	var heading := panel.get_child(0) as TextureRect
	assert_not_null(heading)
	assert_eq(heading.custom_minimum_size, Vector2(256, 64) * TitlePanel.LOGO_SCALE)
	assert_false(
		panel.get_children().any(
			func(c: Node) -> bool:
				return c is Label,
		)
	)


func test_without_a_logo_the_name_is_text() -> void:
	var panel: TitlePanel = autofree(TitlePanel.new())
	var heading := panel.get_child(0) as Label
	assert_not_null(heading)
	assert_eq(heading.text, "Orcs & Elves")


func test_the_titles_rom_labels_are_one_line() -> void:
	var strings := PackedStringArray()
	strings.resize(20)
	strings[16] = "Nouvelle|partie"
	var panel: Node = add_child_autofree(TitlePanel.new(strings))
	assert_eq(panel._new_game.text, "Nouvelle partie")
