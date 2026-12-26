extends GutTest
## The vitals bar: a loss leaves a trail; a jump (another fighter) does not.

const HudBar := preload("res://presentation/widgets/hud_bar.gd")


func _bar() -> HudBar:
	var bar := HudBar.new()
	add_child_autofree(bar)
	bar.set_value(20, 20)
	return bar


func test_a_loss_keeps_a_trail_of_what_was_lost() -> void:
	var bar := _bar()
	bar.set_value(10, 20)
	assert_eq([bar._shown, bar._trail], [10.0, 20.0])


func test_jumping_to_another_fighter_shows_its_value_at_once() -> void:
	var bar := _bar()
	bar.set_value(10, 20)
	bar.jump_to(5, 40)
	assert_eq([bar.value, bar.max_value, bar._shown, bar._trail], [5.0, 40.0, 5.0, 5.0])
