extends GutTest

const D := OeCombatRules.Difficulty
const W := preload("res://test/fixtures/worlds.gd")


func _stats(family: int, health: int) -> CombatStats:
	var stats := CombatStats.make(health, 1, 2, 3)
	stats.family = family
	stats.tier = 0
	return stats


func test_standard_leaves_health() -> void:
	assert_eq(OeCombatRules.starting_stats(_stats(0, 30), D.STANDARD).health, 30)


func test_harder_raises_ordinary_families_only() -> void:
	assert_eq(OeCombatRules.starting_stats(_stats(0, 30), D.HARDER).health, 37)
	assert_eq(OeCombatRules.starting_stats(_stats(17, 400), D.HARDER).health, 400)


func test_hardest_raises_bosses_too() -> void:
	assert_eq(OeCombatRules.starting_stats(_stats(17, 400), D.HARDEST).health, 500)


func test_hardest_lowers_player_weapons_only() -> void:
	var record := AttackRecord.new()
	record.min_damage = 13
	for case: Array in [
		[1, D.HARDEST, 10],
		[11, D.HARDEST, 13],
		[OeCombatRules.WAND_FIRST_RECORD, D.HARDEST, 10],
		[1, D.HARDER, 13],
	]:
		record.number = case[0]
		var setting: D = case[1]
		assert_eq(OeCombatRules.least_damage(record, setting), case[2], str(case))


func test_a_family_resists_or_suffers_an_attack() -> void:
	var hero := OeCombatRules.new_player()
	var sword := AttackRecord.new()
	sword.number = 1
	assert_eq(OeCombatRules.family_percent(7, 1, 2), 50, "a troll against the sword")
	assert_eq(OeCombatRules.damage_for(14, hero, sword, D.STANDARD, 50), 7)
	assert_eq(OeCombatRules.damage_for(14, hero, sword, D.STANDARD, 75), 10, "75% is 192/256")
	assert_eq(OeCombatRules.damage_for(1, hero, sword, D.STANDARD, 5), 1, "at least 1")
	assert_eq(OeCombatRules.damage_for(50, hero, sword, D.STANDARD, 0), 0, "but nothing on the immune")
	assert_eq(OeCombatRules.damage_for(10, hero, sword, D.HARDEST, 150), 10, "no advantage on the hardest setting")
	assert_eq(OeCombatRules.family_percent(5, 0, 30), 150, "lightning by its class")
	assert_eq(OeCombatRules.family_percent(2, 0, 30), 100)
	assert_eq(OeCombatRules.family_percent(17, 1, 2), 100)
	assert_eq(OeCombatRules.family_percent(17, 1, 2, OeCombatRules.SEES_WITH_FLAG), 30)
	assert_eq(OeCombatRules.family_percent(-1, 1, 2), 100, "an unknown family")


func test_an_accurate_critical_adds_to_the_percentage() -> void:
	var hero := OeCombatRules.new_player()
	hero.accuracy = 35
	var sword := AttackRecord.new()
	sword.number = 1
	assert_eq(OeCombatRules.damage_for(100, hero, sword, D.STANDARD, 100, true), 109, "(256 + 24) / 256")
	assert_eq(OeCombatRules.damage_for(100, hero, sword, D.STANDARD, 100, false), 100)


func test_base_record_is_not_changed() -> void:
	var base := _stats(0, 30)
	OeCombatRules.starting_stats(base, D.HARDEST)
	assert_eq(base.health, 30)


func test_apply_difficulty_sets_world_health() -> void:
	var level := LevelData.new()
	var monster := W.monster(Vector2(3.5, 3.5), _stats(0, 40), 17)
	level.things.append(monster)
	var world := GridWorld.new(level)
	OeCombatRules.apply_difficulty(world, D.HARDEST)
	assert_eq(world.monster_stat(0, CombatStats.Stat.HEALTH), 50)


## Health bands in 256ths of the maximum, announced once on the way down.
func test_near_death_and_low_health_notices() -> void:
	var world := GridWorld.new(LevelData.new())
	world.player.max_health = 100
	world.player.health = 100
	var notices := func(damage: int) -> Array:
		world.take_events()
		OeCombatRules.hurt_player(world, damage, true)
		return W.values(world.take_events(), WorldEvent.Kind.CODE_MESSAGE)
	assert_eq(notices.call(69), [], "31/100 is 79/256: above the low band")
	assert_eq(notices.call(1), [OeCombatRules.LOW_HEALTH_NOTICE], "30/100 is 76/256")
	assert_eq(notices.call(5), [], "already low")
	assert_eq(notices.call(15), [OeCombatRules.NEAR_DEATH_NOTICE], "10/100 is 25/256")
	assert_eq(notices.call(10), [], "a defeat says nothing")
	world.player.health = 100
	assert_eq(notices.call(95), [OeCombatRules.NEAR_DEATH_NOTICE], "both bands at once: near death only")
