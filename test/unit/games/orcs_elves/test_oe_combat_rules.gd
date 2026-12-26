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
	assert_eq(OeCombatRules.attack_damage(13, 1, D.HARDEST), 10)
	assert_eq(OeCombatRules.attack_damage(13, 11, D.HARDEST), 13)
	assert_eq(OeCombatRules.attack_damage(13, 1, D.HARDER), 13)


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
