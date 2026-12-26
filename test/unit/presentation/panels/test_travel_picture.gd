extends GutTest
## The portal pictures lose the dark ground round them, not the dark inside.

const TravelPanel := preload("res://presentation/panels/travel_panel.gd")


func test_completion_continues_to_travel_choices() -> void:
	var panel := TravelPanel.new()
	# autoqfree: the panel queue_frees the rows it replaces; GUT must wait a frame before counting orphans
	add_child_autoqfree(panel)
	panel.offer_portal("Next level", null, null, PackedStringArray(), PackedStringArray())
	panel.show_completion("Test level", [["Time:", "0:02:05"]])
	assert_eq(panel._page, TravelPanel.Page.COMPLETION)
	assert_eq(panel._heading.text, "Test level Completed!")
	var button := panel._choices.get_child(0) as Button
	button.pressed.emit()
	assert_eq(panel._page, TravelPanel.Page.PORTAL)
	assert_eq(panel._heading.text, "Next level")


func test_only_dark_reached_from_the_border_turns_clear() -> void:
	var image := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	image.fill_rect(Rect2i(5, 5, 10, 10), Color(0.8, 0.7, 0.6))
	image.fill_rect(Rect2i(8, 8, 4, 4), Color.BLACK) # ink inside the scroll
	var cut := TravelPanel.cut_out(ImageTexture.create_from_image(image)).get_image()
	assert_eq(cut.get_pixel(0, 0).a, 0.0, "the ground")
	assert_eq(cut.get_pixel(10, 10), Color.BLACK, "the ink stays")
	assert_eq(cut.get_pixel(10, 7).a, 1.0, "the parchment")
	var edge := cut.get_pixel(5, 10).a
	assert_true(edge > 0.0 and edge < 1.0, "the edge fades")
