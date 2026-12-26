extends GutTest
## Monsters' frames while they act (synthetic records).


func _record(number: int, strike_time: int, strikes := 1) -> AttackRecord:
	var record := AttackRecord.new()
	record.number = number
	record.unknown_1e = strike_time
	record.strikes = strikes
	return record


func test_second_attack_winds_up_with_4_then_strikes_with_5() -> void:
	assert_eq(OeMonsterPoses.attack(_record(13, 20), PackedInt32Array([14, 13]), 1), PackedInt32Array([4, 150, 5, 250]))


func test_pounce_after_a_run_leaps_then_strikes_with_3() -> void:
	assert_eq(
		OeMonsterPoses.attack(_record(14, 15), PackedInt32Array([14, 13]), 1, true),
		PackedInt32Array([2, 250, 3, 300]),
	)


func test_first_attack_with_two_strikes_repeats() -> void:
	assert_eq(
		OeMonsterPoses.attack(_record(11, 20, 2), PackedInt32Array([11]), 0),
		PackedInt32Array([2, 150, 3, 250, 2, 150, 3, 250]),
	)


func test_family_3_winds_up_longer() -> void:
	assert_eq(OeMonsterPoses.attack(_record(11, 25), PackedInt32Array([11]), 3), PackedInt32Array([2, 350, 3, 150]))


func test_attack_42_uses_the_first_pair() -> void:
	assert_eq(OeMonsterPoses.attack(_record(42, 20), PackedInt32Array([41, 42]), 0), PackedInt32Array([2, 150, 3, 250]))


func test_hurt_and_dying() -> void:
	assert_eq(OeMonsterPoses.hurt(), PackedInt32Array([6, 250]))
	assert_eq(OeMonsterPoses.dying(1), PackedInt32Array([7, 250]))
	assert_eq(OeMonsterPoses.dying(19), PackedInt32Array([7, 10000]))
