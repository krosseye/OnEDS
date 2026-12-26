extends GutTest
## BodyTint against docs/formats/ds-textures.md "Colours".


func test_unlit_parts_start_white_and_lit_ones_without_glow() -> void:
	assert_true(BodyTint.make(false, 31).is_plain())
	assert_eq(BodyTint.make(false, 31).colour_at(0.0), Color.WHITE)
	assert_eq(BodyTint.make(true, 16).colour_at(0.0), Color(0, 0, 0, 16.0 / 31.0))
	assert_true(BodyTint.make(true, 16).is_plain(), "a still alpha is the surface's opacity")


func test_a_pulsing_grey_and_a_blinking_alpha() -> void:
	# The coin pile: all three channels, sine 128–255 over 1280 ms.
	var coins := BodyTint.make(false, 31)
	for channel in 3:
		coins.set_channel(channel, BodyMotion.Shape.SINE, 0, 128.0, 255.0, 1280.0)
	assert_false(coins.is_plain())
	assert_almost_eq(coins.colour_at(320.0).g, 1.0, 0.001, "brightest a quarter in")
	assert_almost_eq(coins.colour_at(960.0).g, 128.0 / 255.0, 0.001, "dimmest three quarters in")
	var blink := BodyTint.make(false, 0)
	blink.set_channel(3, BodyMotion.Shape.STEP, 0, 0.0, 31.0, 3840.0)
	assert_true(blink.alpha_animates())
	assert_eq([blink.colour_at(1000.0).a, blink.colour_at(3000.0).a], [0.0, 1.0])
