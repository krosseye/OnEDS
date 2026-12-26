extends GutTest
## Wandering while the player is hidden, on a small open level.

const INVISIBLE := 5
const W := preload("res://test/fixtures/worlds.gd")


## Player at (2, 2) facing east; an awake monster of `family` at (3, 2), hidden player.
func _world(family: int, flags := 0) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.EAST
	var monster := W.monster(Vector2(3.5, 2.5), CombatStats.make(30, 17, 5, 25))
	monster.stats.family = family
	monster.stats.attacks = PackedInt32Array([13])
	level.things.append(monster)
	var world := GridWorld.new(level, null, 1)
	var record := AttackRecord.new()
	record.number = 13
	record.min_damage = 5
	record.max_damage = 5
	record.hit_value = 256
	record.min_range = 1
	record.max_range = 1
	var rules := OeCombatRules.new({ 13: record })
	rules.items = ItemRuleData.new()
	rules.items.invisibility = INVISIBLE
	world.turn_rules = rules
	world.player = OeCombatRules.new_player()
	world.wake_monster(0, Vector2i(3, 2))
	world.set_monster_flags(0, flags)
	OePotions.add_effect(world.player, INVISIBLE, 0, 10)
	return world


## The tile wandering picks for the next roll, without spending it.
func _expected(world: GridWorld, from: Vector2i) -> Vector2i:
	var state := world.rng.state
	var start := world.rng.randi_range(0, 255) % 4
	world.rng.state = state
	for i in 4:
		var to: Vector2i = from + OeMonsterMoves.WANDER_CYCLE[(start + i) % 4]
		if to != world.player_tile:
			return to
	return from


func test_a_hidden_player_is_not_attacked_and_the_monster_wanders() -> void:
	for seed_value in 8:
		var world := _world(1)
		world.rng.seed = seed_value
		var expected := _expected(world, Vector2i(3, 2))
		world.apply(WorldCommand.Kind.PASS_TURN)
		assert_eq(world.player.health, world.player.max_health, "seed %d: no attack" % seed_value)
		assert_eq(world.thing_tile(0), expected, "seed %d" % seed_value)


func test_bosses_still_see_the_player() -> void:
	var world := _world(OeCombatRules.FIRST_BOSS_FAMILY)
	world.apply(WorldCommand.Kind.PASS_TURN)
	assert_lt(world.player.health, world.player.max_health)


func test_family_17_sees_only_with_flag_8() -> void:
	assert_false(OeCombatRules.sees_unseen(17, 0))
	assert_true(OeCombatRules.sees_unseen(17, 0x8))
	assert_true(OeCombatRules.sees_unseen(18, 0))
	assert_false(OeCombatRules.sees_unseen(15, 0x8))


func test_once_visible_again_the_monster_attacks() -> void:
	var world := _world(1)
	OePotions.clear(world.player, INVISIBLE)
	world.apply(WorldCommand.Kind.PASS_TURN)
	assert_lt(world.player.health, world.player.max_health)


func test_a_wander_step_is_shown_as_the_originals_slide() -> void:
	var world := _world(1)
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	var arrived := W.of_kind(events, WorldEvent.Kind.THING_ARRIVED)
	assert_eq(arrived.size(), 1)
	assert_eq(arrived[0].duration_ms, OePacing.slide_ms())
