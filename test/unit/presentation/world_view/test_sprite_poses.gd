extends GutTest
## The view's frame clock for monsters.

const SpritePoses := preload("res://presentation/world_view/sprite_poses.gd")


func test_a_sequence_plays_then_returns_to_rest() -> void:
	var poses := SpritePoses.new()
	assert_eq(poses.play(3, PackedInt32Array([4, 150, 5, 250])), 4)
	assert_eq(poses.tick(100), { } as Dictionary[int, int])
	assert_eq(poses.tick(100), { 3: 5 } as Dictionary[int, int])
	assert_eq(poses.tick(250), { 3: -1 } as Dictionary[int, int], "back to the default frame")


func test_a_long_tick_skips_to_the_right_frame() -> void:
	var poses := SpritePoses.new()
	poses.play(0, PackedInt32Array([2, 100, 3, 100, 2, 100, 3, 100]))
	assert_eq(poses.tick(250), { 0: 2 } as Dictionary[int, int], "third frame")


func test_a_corpse_frame_waits_for_the_dying_frame_then_stays() -> void:
	var poses := SpritePoses.new()
	poses.add_idler(0, 1)
	assert_eq(poses.rest(0, 8), 8)
	poses.play(0, PackedInt32Array([7, 250]))
	assert_eq(poses.rest(0, 8), null, "a sequence is playing")
	assert_eq(poses.tick(250), { 0: 8 } as Dictionary[int, int])
	assert_eq(poses.tick(10000), { } as Dictionary[int, int], "a corpse does not idle")
	assert_eq(poses.stepped(0), null)


func test_at_rest_frames_0_and_1_take_turns() -> void:
	var poses := SpritePoses.new()
	poses.add_idler(0, 1)
	assert_eq(poses.tick(3999), { } as Dictionary[int, int])
	assert_eq(poses.tick(1), { 0: 1 } as Dictionary[int, int])
	assert_eq(poses.tick(4000), { 0: 0 } as Dictionary[int, int])


func test_a_step_swaps_the_rest_frame_and_restarts_the_wait() -> void:
	var poses := SpritePoses.new()
	poses.add_idler(0, 1)
	poses.tick(3000)
	assert_eq(poses.stepped(0), 1)
	assert_eq(poses.tick(3000), { } as Dictionary[int, int], "the wait started again")
	assert_eq(poses.tick(1000), { 0: 0 } as Dictionary[int, int])


func test_family_2_rests_three_times_as_long_and_others_are_spread() -> void:
	var poses := SpritePoses.new()
	poses.add_idler(0, 2)
	assert_eq(poses.tick(11999), { } as Dictionary[int, int])
	assert_eq(poses.tick(1), { 0: 1 } as Dictionary[int, int])
	var other := SpritePoses.new()
	other.add_idler(1, 1)
	assert_eq(other.tick(4000), { } as Dictionary[int, int], "thing 1 waits longer than 4 s")


func test_things_that_do_not_idle_keep_their_frame() -> void:
	var poses := SpritePoses.new()
	assert_eq(poses.rest(5, 2), 2)
	assert_eq(poses.stepped(5), null)
	assert_eq(poses.tick(10000), { } as Dictionary[int, int])
