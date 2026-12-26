extends GutTest
## BodyMotion against docs/formats/ds-textures.md "Animated values".


func test_curves_over_one_cycle() -> void:
	var shape := func(curve: int, ms: float, phase := 0) -> float:
		return BodyMotion.value(curve, phase, 100.0, 200.0, 1000.0, ms)
	assert_eq(
		[
			shape.call(BodyMotion.Shape.CONSTANT, 500.0),
			shape.call(BodyMotion.Shape.RAMP, 250.0),
			shape.call(BodyMotion.Shape.RAMP, 1250.0),
		],
		[100.0, 125.0, 125.0],
		"a ramp wraps each cycle",
	)
	assert_almost_eq(shape.call(BodyMotion.Shape.SINE, 250.0), 200.0, 0.001, "a sine peaks a quarter in")
	assert_almost_eq(shape.call(BodyMotion.Shape.SINE, 0.0, 4), 200.0, 0.001, "phase 4 = a quarter cycle on")
	assert_eq([shape.call(BodyMotion.Shape.STEP, 400.0), shape.call(BodyMotion.Shape.STEP, 600.0)], [100.0, 200.0])
	assert_almost_eq(
		shape.call(BodyMotion.Shape.PULSE, 1000.0 / 16.0),
		200.0,
		0.001,
		"the pulse is full by a sixteenth",
	)
	assert_almost_eq(shape.call(BodyMotion.Shape.PULSE, 500.0), 150.0, 0.001, "and half way down at the half")
	assert_eq(BodyMotion.value(BodyMotion.Shape.RAMP, 0, 1.0, 2.0, 0.0, 300.0), 1.0, "no cycle holds the start")


func test_steps_apply_in_order_like_the_body() -> void:
	# Up 0.5 tile, then a turn about z by the ramp (one turn a second), then out 1 tile along x.
	var motion := BodyMotion.new()
	motion.add_step(BodyMotion.Kind.MOVE, 2, BodyMotion.Shape.CONSTANT, 0, 160.0, 160.0, 0.0, -128.0, 1.0 / 64.0)
	motion.add_step(BodyMotion.Kind.TURN, 2, BodyMotion.Shape.RAMP, 0, 0.0, 128.0, 1000.0, 0.0, TAU / 128.0)
	motion.add_step(BodyMotion.Kind.MOVE, 0, BodyMotion.Shape.CONSTANT, 0, 192.0, 192.0, 0.0, -128.0, 1.0 / 64.0)
	assert_true(motion.is_animated())
	var at_quarter := motion.transform_at(250.0) * Vector3.ZERO
	assert_almost_eq(at_quarter.x, 0.0, 0.0001)
	assert_almost_eq(at_quarter.y, 1.0, 0.0001, "a quarter turn swings the arm round")
	assert_almost_eq(at_quarter.z, 0.5, 0.0001)
