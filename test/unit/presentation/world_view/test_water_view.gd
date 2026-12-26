extends GutTest
## WaterView: the shown height and the drawn window.

const WaterView := preload("res://presentation/world_view/water_view.gd")


func _water(height: int) -> WaterView:
	var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
	var water := WaterView.new(image, height)
	add_child_autofree(water)
	return water


func test_a_change_moves_linearly_over_its_duration() -> void:
	var water := _water(18)
	water.set_height(14, 1500)
	water._process(0.75)
	assert_almost_eq(water.shown_height(), 16.0, 0.001)
	water._process(0.01)
	assert_eq(water.shown_height(), 15.0, "a whole number, rounded down")
	water._process(1.0)
	assert_eq(water.shown_height(), 14.0)


func test_no_water_is_drawn_at_height_0() -> void:
	var water := _water(10)
	assert_true(water.visible)
	water.set_height(0, 2000)
	water._process(1.0)
	assert_true(water.visible, "still draining")
	water._process(1.0)
	assert_false(water.visible)


func test_a_change_during_another_starts_from_what_is_shown() -> void:
	var water := _water(18)
	water.set_height(10, 1000)
	water._process(0.5)
	water.set_height(0, 1000)
	assert_almost_eq(water.shown_height(), 14.0, 0.001)
