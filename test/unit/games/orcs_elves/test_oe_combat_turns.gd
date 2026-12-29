extends GutTest
## Combat turns on a small open level.

const D := OeCombatRules.Difficulty
const W := preload("res://test/fixtures/worlds.gd")


func _record(number: int, damage: int, hit: int, min_range: int, max_range: int) -> AttackRecord:
	var record := AttackRecord.new()
	record.number = number
	record.min_damage = damage
	record.max_damage = damage
	record.hit_value = hit
	record.min_range = min_range
	record.max_range = max_range
	return record


func _rules() -> OeCombatRules:
	var records: Dictionary[int, AttackRecord] = { 1: _record(1, 13, 217, 0, 1), 13: _record(13, 5, 256, 1, 1) }
	return OeCombatRules.new(records)


## A world on `level` with the combat rules and a new player.
func _play(level: LevelData) -> GridWorld:
	var world := GridWorld.new(level, null, 1)
	world.turn_rules = _rules()
	world.player = OeCombatRules.new_player()
	return world


## Player at (2, 2) facing east; a monster at `at` with `health`, awake.
func _world(at: Vector2i, health: int) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.EAST
	var monster := W.monster(Vector2(at) + Vector2(0.5, 0.5), CombatStats.make(health, 17, 5, 25))
	monster.stats.attacks = PackedInt32Array([13])
	level.things.append(monster)
	var world := _play(level)
	world.wake_monster(0, at)
	return world


func test_new_player() -> void:
	var p := OeCombatRules.new_player()
	assert_eq([p.strength, p.accuracy, p.defense, p.health, p.armour], [20, 25, 20, 100, 100])


func test_hit_value() -> void:
	var target := Fighter.new()
	target.defense = 17
	assert_eq(OeCombatRules.hit_value(_record(1, 13, 217, 0, 1), OeCombatRules.new_player(), target, 1), 287)
	assert_eq(OeCombatRules.hit_value(_record(1, 13, 217, 0, 1), OeCombatRules.new_player(), target, 3), 287 - 128)


func test_critical_value() -> void:
	var target := Fighter.new()
	target.defense = 17
	assert_eq(OeCombatRules.critical_value(OeCombatRules.new_player(), target, true, D.STANDARD), 9)
	target.defense = 40
	assert_eq(OeCombatRules.critical_value(OeCombatRules.new_player(), target, true, D.STANDARD), 1)
	assert_eq(OeCombatRules.critical_value(OeCombatRules.new_player(), target, false, D.STANDARD), 0)


func test_damage() -> void:
	var strong := OeCombatRules.new_player()
	strong.strength = 24
	assert_eq(OeCombatRules.damage_for(13, strong, _record(1, 13, 217, 0, 1), D.STANDARD), 15)
	assert_eq(OeCombatRules.damage_for(26, strong, _record(1, 13, 217, 0, 1), D.STANDARD), 28)


func test_armour_takes_one() -> void:
	var world := _world(Vector2i(3, 2), 20)
	world.player.health = 93
	world.hurt_player(5)
	assert_eq([world.player.armour, world.player.health], [99, 89])


func test_a_fully_absorbed_hit_still_wears_armour() -> void:
	var world := _world(Vector2i(3, 2), 500)
	var rules := world.turn_rules as OeCombatRules
	rules.items = ItemRuleData.new()
	var tier := ItemRuleData.ArmourTier.new()
	tier.protection = 10
	tier.capacity = 100
	rules.items.armour_tiers.append(tier)
	rules.records[13].protection_scale = 128
	world.player.armour = 1
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.player.health, 100)
	assert_eq(world.player.armour, 0)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED)[0].detail, 0)
	world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.player.health, 95, "depleted armour no longer protects")


func test_monster_dies_and_stops_blocking() -> void:
	var world := _world(Vector2i(3, 2), 7)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED)[0].value, 0, "the player attacks the monster")
	assert_eq(W.of_kind(events, WorldEvent.Kind.THING_DIED).size(), 1)
	assert_false(world.is_living_monster(0))
	assert_true(world.can_step(Vector2i(2, 2), Vector2i(3, 2)))


func test_killed_monster_leaves_its_corpse() -> void:
	var world := _world(Vector2i(3, 2), 7)
	world.corpse_frame = OeScriptHandler.CORPSE_FRAME
	var events := world.apply(WorldCommand.Kind.USE)
	var frames := W.of_kind(events, WorldEvent.Kind.THING_FRAME)
	assert_eq(frames.size(), 1)
	assert_eq(frames[0].detail, 8)
	assert_false(world.is_thing_hidden(0), "shown as remains, not hidden")
	assert_true(world.can_step(Vector2i(2, 2), Vector2i(3, 2)))


func test_turning_and_waiting_are_free() -> void:
	var world := _world(Vector2i(3, 2), 500)
	world.apply(WorldCommand.Kind.TURN_LEFT)
	world.apply(WorldCommand.Kind.TURN_RIGHT)
	world.advance(5000)
	assert_eq(world.player.health, 100)
	var events := world.apply(WorldCommand.Kind.USE)
	var attacks := W.of_kind(events, WorldEvent.Kind.ATTACKED)
	assert_eq(attacks.size(), 2, "the player's attack, then the monster's")
	assert_eq(attacks[1].value, -1, "the monster attacks the player")
	assert_eq(attacks[1].frames, PackedInt32Array([_rules().records[13].attack_class]), "with its attack's class")
	assert_eq(world.player.health, 100 - 4)


func test_each_step_plays_the_step_sound_or_the_water_step() -> void:
	var world := _world(Vector2i(20, 20), 30)
	var cues := SoundCueData.new()
	cues.step = 90
	cues.step_in_water = 98
	(world.turn_rules as OeCombatRules).sounds = cues
	var sounds := W.of_kind(world.apply(WorldCommand.Kind.MOVE_BACK), WorldEvent.Kind.SOUND)
	assert_eq(
		sounds.map(
			func(event: WorldEvent) -> int:
				return event.value,
		),
		[90],
	)
	world.water_bobbing = true
	sounds = W.of_kind(world.apply(WorldCommand.Kind.MOVE_FORWARD), WorldEvent.Kind.SOUND)
	assert_eq(
		sounds.map(
			func(event: WorldEvent) -> int:
				return event.value,
		),
		[98],
	)
	var turn := world.apply(WorldCommand.Kind.TURN_LEFT)
	assert_true(W.of_kind(turn, WorldEvent.Kind.SOUND).is_empty(), "turning is not a step")


func test_combat_cues_cover_both_attacks_and_damage_reactions() -> void:
	var world := _world(Vector2i(3, 2), 500)
	world.level.things[0].stats.family = 2
	var cues := SoundCueData.new()
	cues.weapon_attacks = { OeCombatRules.SWORD: 81 }
	cues.monster_hit = { 2: 82 }
	cues.monster_attacks = { 2: 83 }
	cues.player_hurt = 84
	cues.monster_defeated = 85
	(world.turn_rules as OeCombatRules).sounds = cues
	var first := W.of_kind(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.SOUND)
	assert_eq(
		first.map(
			func(event: WorldEvent) -> int:
				return event.value,
		),
		[81, 82, 83, 84],
	)
	world.fighter(0).health = 1
	var finish := W.of_kind(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.SOUND)
	assert_eq(
		finish.map(
			func(event: WorldEvent) -> int:
				return event.value,
		),
		[81, 85],
	)


func test_monster_steps_toward_player() -> void:
	var world := _world(Vector2i(5, 2), 500)
	world.apply(WorldCommand.Kind.MOVE_BACK)
	var moved := world.thing_tile(0) - Vector2i(5, 2)
	assert_eq(
		absi(moved.x) + absi(moved.y),
		1,
		"one step (toward a tile beside the player) after the player's step back",
	)
	assert_eq(world.player.health, 100)


func test_both_attacks_in_range_value_picks() -> void:
	var world := _world(Vector2i(3, 2), 500)
	var rules := world.turn_rules as OeCombatRules
	rules.records[40] = _record(40, 9, 256, 1, 1)
	world.fighter(0).attacks = PackedInt32Array([13, 40])
	world.fighter(0).attack_value = 255
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.player.health, 100 - 4, "a roll is never above 255: always the first (5 damage)")
	world.fighter(0).attack_value = -1
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.player.health, 100 - 4 - 8, "always above -1: the second (9 damage)")


func test_a_monster_stepping_into_the_line_stops_a_ranged_attack() -> void:
	var world := _world(Vector2i(5, 2), 500)
	(world.turn_rules as OeCombatRules).records[41] = _record(41, 5, 512, 1, 3)
	world.fighter(0).attacks = PackedInt32Array([41])
	var walker := W.monster(Vector2(3.5, 3.5), CombatStats.make(500, 17, 5, 25))
	walker.stats.attacks = PackedInt32Array([13])
	walker.stats.family = 7 # front first: steps onto (3, 2), the line
	world.level.things.append(walker)
	world = GridWorld.new(world.level, null, 1)
	world.turn_rules = _rules()
	(world.turn_rules as OeCombatRules).records[41] = _record(41, 5, 512, 1, 3)
	world.player = OeCombatRules.new_player()
	world.wake_monster(0, Vector2i(5, 2))
	world.wake_monster(1, Vector2i(3, 3))
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(world.thing_tile(1), Vector2i(3, 2), "the second monster stepped into the line")
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 0, "the first, chosen first, did not strike")
	assert_ne(world.thing_tile(0), Vector2i(5, 2), "it chased instead (a step, toward a tile by the chase roll)")
	assert_eq(world.player.health, 100)


func test_ratling_pounces_from_three_tiles() -> void:
	var world := _world(Vector2i(5, 2), 500)
	(world.turn_rules as OeCombatRules).records[14] = _record(14, 8, 512, 2, 3)
	world.level.things[0].stats.family = 1
	world.fighter(0).attacks = PackedInt32Array([14, 13])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(world.thing_tile(0), Vector2i(3, 2), "ran to the tile beside the player")
	var attacks := W.of_kind(events, WorldEvent.Kind.ATTACKED)
	assert_eq(attacks.size(), 1, "and struck in the same turn")
	assert_eq(attacks[0].from_tile, Vector2i(3, 2))


## A Worg Pup's family (6) at `at`, with only attack 13 (range 1); solid
## things on `held` tiles.
func _pup(at: Vector2i, held: Array[Vector2i] = []) -> GridWorld:
	var world := _world(at, 500)
	world.level.things[0].stats.family = 6
	for tile in held:
		var post := LevelThing.new()
		post.position = Vector2(tile) + Vector2(0.5, 0.5)
		post.solid = true
		world.level.things.append(post)
	world = GridWorld.new(world.level, null, 1)
	world.turn_rules = _rules()
	world.player = OeCombatRules.new_player()
	world.wake_monster(0, at)
	return world


func test_family_6_steps_twice_a_turn() -> void:
	var world := _pup(Vector2i(6, 2))
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	# Each step rolls its own target beside the player, so where it ends varies.
	assert_eq(W.of_kind(events, WorldEvent.Kind.THING_ARRIVED).size(), 2, "two chase steps in one turn")
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 0, "out of reach after both")


func test_family_6_strikes_on_arriving() -> void:
	# Three tiles round the player held: the chase goes for (2, 3), below.
	var world := _pup(Vector2i(2, 5), [Vector2i(3, 2), Vector2i(1, 2), Vector2i(2, 1)])
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.thing_tile(0), Vector2i(2, 3), "two steps to the tile beside the player")
	var attacks := W.of_kind(events, WorldEvent.Kind.ATTACKED)
	assert_eq(attacks.size(), 1, "and struck in the same turn")
	assert_eq(attacks[0].from_tile, Vector2i(2, 3))


## Player at (2, 2) facing east with three tiles round it held, so the pup at
## (4, 4) chases for (2, 3); `archer` adds a ranged monster at (2, 6) woken first.
func _pup_and_archer(archer: bool) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.EAST
	var shooter := _monster(Vector2(2.5, 6.5))
	shooter.stats.attacks = PackedInt32Array([20])
	var pup := _monster(Vector2(4.5, 4.5))
	pup.stats.family = 6
	pup.stats.attacks = PackedInt32Array([13])
	level.things = [shooter, pup]
	for tile: Vector2i in [Vector2i(3, 2), Vector2i(1, 2), Vector2i(2, 1)]:
		var post := LevelThing.new()
		post.position = Vector2(tile) + Vector2(0.5, 0.5)
		post.solid = true
		level.things.append(post)
	var world := _play(level)
	(world.turn_rules as OeCombatRules).records[20] = _record(20, 3, 256, 1, 6)
	if archer:
		world.wake_monster(0, Vector2i(2, 6))
	world.wake_monster(1, Vector2i(4, 4))
	return world


func test_a_diagonal_arrival_queues_then_chases_and_a_queued_line_stops_the_second_step() -> void:
	var world := _pup_and_archer(false)
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	var tiles := W.of_kind(events, WorldEvent.Kind.THING_ARRIVED).filter(
		func(e: WorldEvent) -> bool:
			return e.value == 1,
	).map(
		func(e: WorldEvent) -> Vector2i:
			return e.to_tile,
	)
	# (3, 3) is diagonal: in range by band, so it queues; it finds no line when due and chases on.
	assert_eq(tiles, [Vector2i(4, 3), Vector2i(3, 3), Vector2i(2, 3)])
	world = _pup_and_archer(true)
	events = world.apply(WorldCommand.Kind.PASS_TURN)
	tiles = W.of_kind(events, WorldEvent.Kind.THING_ARRIVED).filter(
		func(e: WorldEvent) -> bool:
			return e.value == 1,
	).map(
		func(e: WorldEvent) -> Vector2i:
			return e.to_tile,
	)
	assert_eq(tiles, [Vector2i(4, 3)], "(2, 3) lies between the queued archer and the player: no second step")


func test_each_strike_rolls_and_takes_armour_one_line_shows_the_sum() -> void:
	var world := _world(Vector2i(3, 2), 500)
	(world.turn_rules as OeCombatRules).records[13].strikes = 2
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	var attacks := W.of_kind(events, WorldEvent.Kind.ATTACKED)
	assert_eq(attacks.size(), 1, "one line")
	assert_eq(attacks[0].detail, 8, "two strikes of 5, each less 1 for armour")
	assert_eq([world.player.health, world.player.armour], [92, 98], "a durability point a strike")


func test_other_families_step_once_and_wait() -> void:
	var world := _pup(Vector2i(2, 4), [Vector2i(3, 2), Vector2i(1, 2), Vector2i(2, 1)])
	world.level.things[0].stats.family = 0
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.thing_tile(0), Vector2i(2, 3))
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 0, "no strike on the turn it arrives")


func test_family_8_steps_off_the_line_after_striking() -> void:
	var world := _pup(Vector2i(3, 2))
	world.level.things[0].stats.family = 8
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 1, "it struck first")
	assert_true(world.thing_tile(0) in [Vector2i(3, 1), Vector2i(3, 3)], "then took a sidestep")


func test_monster_flag_8_or_another_family_holds_the_line() -> void:
	for family in [8, 0]:
		var world := _pup(Vector2i(3, 2))
		world.level.things[0].stats.family = family
		if family == 8:
			world.set_monster_flags(0, OeCombatRules.STAYS_ON_LINE_FLAG)
		world.apply(WorldCommand.Kind.PASS_TURN)
		assert_eq(world.thing_tile(0), Vector2i(3, 2), "family %d stays" % family)


func test_sidesteps_blocked_it_backs_along_the_row() -> void:
	var world := _pup(Vector2i(3, 2), [Vector2i(3, 1), Vector2i(3, 3)])
	world.level.things[0].stats.family = 8
	world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.thing_tile(0), Vector2i(4, 2), "the step into the player is never taken")


## A troll (family 7) at `at` (default two tiles east of the player) with only Slam (25, range 1–2).
func _troll(at := Vector2i(4, 2)) -> GridWorld:
	var world := _world(at, 500)
	(world.turn_rules as OeCombatRules).records[25] = _record(25, 20, 512, 1, 2)
	world.level.things[0].stats.family = 7
	world.fighter(0).attacks = PackedInt32Array([25])
	return world


func test_troll_readies_slam_then_strikes() -> void:
	var world := _troll()
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 0, "the first turn only winds up")
	var notices := W.of_kind(events, WorldEvent.Kind.THING_MESSAGE)
	assert_eq([notices.size(), notices[0].value, notices[0].detail], [1, 148, 0], "\"%1 readies Slam\"")
	assert_eq(W.of_kind(events, WorldEvent.Kind.THING_ANIMATED)[0].frames, OeMonsterPoses.readied())
	var health := world.player.health
	events = world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 1, "the next turn strikes")
	assert_lt(world.player.health, health)
	assert_eq(W.of_kind(events, WorldEvent.Kind.THING_MESSAGE).size(), 0)
	var shakes := W.of_kind(events, WorldEvent.Kind.SHAKE)
	assert_eq([shakes.size(), shakes[0].duration_ms, shakes[0].value], [1, 1000, 3], "the strike shakes")
	var effects := W.of_kind(events, WorldEvent.Kind.EFFECT_SPRITE)
	assert_eq(
		[effects.size(), effects[0].value, effects[0].duration_ms, effects[0].target],
		[1, 223, 450, Vector3(4.5, 2.5, 0)],
		"its effect on the floor at the troll",
	)
	assert_eq(world.player_tile, Vector2i(1, 2), "from two tiles away the hit pushes 1 tile")


func test_a_readied_slam_survives_a_save() -> void:
	var world := _troll()
	world.apply(WorldCommand.Kind.PASS_TURN)
	var loaded := _troll()
	assert_true(loaded.load_level_progress(world.save_level_progress()))
	var events := loaded.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 1, "the loaded troll strikes")
	assert_eq(W.of_kind(events, WorldEvent.Kind.THING_MESSAGE).size(), 0, "without winding up again")


func test_slam_from_the_next_tile_pushes_two() -> void:
	var world := _troll(Vector2i(3, 2))
	world.apply(WorldCommand.Kind.PASS_TURN)
	world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.player_tile, Vector2i(0, 2))


func test_slam_stands_down_when_the_player_leaves_the_line() -> void:
	var world := _troll()
	world.apply(WorldCommand.Kind.PASS_TURN)
	var events := world.apply(WorldCommand.Kind.STRAFE_LEFT)
	assert_eq(world.player_tile, Vector2i(2, 1))
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 0)
	assert_eq(W.of_kind(events, WorldEvent.Kind.THING_ANIMATED)[0].frames, OeMonsterPoses.at_rest())
	assert_eq(world.player.health, 100)


func test_step_goes_round_a_wall() -> void:
	var world := _world(Vector2i(8, 8), 500)
	world.level.add_wall(Vector2(6, 4), Vector2(6, 6))
	world = GridWorld.new(world.level, null, 1)
	assert_eq(
		OeMonsterMoves.path_step(world, Vector2i(5, 5), Vector2i(7, 5)),
		Vector2i(0, 1),
		"south, round the wall's end",
	)
	assert_eq(OeMonsterMoves.path_step(world, Vector2i(5, 5), Vector2i(5, 5)), Vector2i.ZERO)
	assert_eq(
		OeMonsterMoves.path_step(world, Vector2i(3, 8), Vector2i(3, 0)),
		Vector2i(0, -1),
		"clamped to 3 tiles, straight north",
	)


func test_unreachable_target_gets_the_nearest_tile() -> void:
	var world := _world(Vector2i(8, 8), 500)
	assert_eq(
		OeMonsterMoves.path_step(world, Vector2i(2, 5), Vector2i(2, 2)),
		Vector2i(0, -1),
		"the player's tile is never entered: toward the nearest tile to it",
	)


func test_empty_sword_use_swings_and_takes_one_turn() -> void:
	var world := _world(Vector2i(5, 2), 500)
	world.apply(WorldCommand.Kind.TURN_LEFT)
	var events := world.apply(WorldCommand.Kind.USE)
	var actions := W.of_kind(events, WorldEvent.Kind.WEAPON_USED)
	assert_eq(actions.size(), 1)
	if actions.size() == 1:
		assert_eq(actions[0].value, OeCombatRules.SWORD)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 0)
	assert_eq(world.thing_tile(0), Vector2i(4, 2))


func test_no_turn_rules_means_use_runs_scripts() -> void:
	var world := _world(Vector2i(3, 2), 20)
	world.turn_rules = preload("res://engine/world/no_turn_rules.gd").new()
	assert_eq(W.of_kind(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.ATTACKED).size(), 0)


func _rat() -> Fighter:
	var rat := Fighter.new()
	rat.defense = 17
	rat.strength = 5
	rat.accuracy = 25
	rat.max_health = 20
	return rat


func test_kill_experience() -> void:
	assert_eq(OeCombatRules.experience_for(_rat()), 8)


func test_thresholds() -> void:
	assert_eq([OeCombatRules.threshold(1), OeCombatRules.threshold(2), OeCombatRules.threshold(3)], [160, 360, 680])


func test_level_up() -> void:
	var world := _world(Vector2i(3, 2), 20)
	world.fighter(0).health = 7
	world.player.experience = 155
	world.player.health = 93
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.LEVEL_UP).size(), 1)
	var p := world.player
	assert_eq([p.level, p.experience, p.health, p.max_health], [2, 163, 110, 110])
	assert_eq([p.strength, p.accuracy, p.defense], [22, 27, 21])


func _crossbow_world(bolts: int) -> GridWorld:
	var world := _world(Vector2i(5, 2), 500)
	var crossbow := _record(4, 11, 256, 0, 3)
	crossbow.ammo_kind = 2
	crossbow.ammo_per_attack = 1
	(world.turn_rules as OeCombatRules).records[4] = crossbow
	world.inventory.add(OeCombatRules.WEAPON_ITEM, 4, 1)
	world.inventory.add(OeCombatRules.AMMO_ITEM, 2, bolts)
	world.player.weapon = 4
	return world


func test_crossbow_spends_bolts_and_refuses_when_empty() -> void:
	var world := _crossbow_world(2)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED)[0].value, 0, "hits the monster three tiles ahead")
	assert_eq(world.inventory.count(OeCombatRules.AMMO_ITEM, 2), 1)
	var empty := _crossbow_world(0)
	events = empty.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACK_REFUSED).size(), 1)
	assert_eq(empty.thing_tile(0), Vector2i(5, 2), "no turn: the monster did not move")


func test_crossbow_fires_and_spends_a_bolt_without_a_target() -> void:
	var world := _crossbow_world(2)
	world.player_facing = GridDir.NORTH
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED).size(), 1)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 0)
	assert_eq(world.inventory.count(OeCombatRules.AMMO_ITEM, 2), 1)
	assert_eq(world.thing_tile(0), Vector2i(4, 2))


func test_next_weapon_is_free() -> void:
	var world := _world(Vector2i(5, 2), 500)
	world.inventory = OeCombatRules.new_inventory()
	var events := world.apply(WorldCommand.Kind.NEXT_WEAPON)
	assert_eq(world.player.weapon, OeCombatRules.WAND)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_CHANGED).size(), 1)
	assert_eq(world.thing_tile(0), Vector2i(5, 2))


func test_sword_does_not_reach_two_tiles() -> void:
	var world := _world(Vector2i(4, 2), 500)
	assert_eq((world.turn_rules as OeCombatRules).player_target(world), -1)


func test_use_script_takes_priority_over_empty_swing() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.EAST
	var message := ScriptCommand.make(OeScriptHandler.Op.MESSAGE, 0, ScriptTrigger.USE_ANY, 1, true)
	level.scripts.append(TileScript.make(Vector2i(3, 2), [message]))
	var world := GridWorld.new(level, OeScriptHandler.new(), 1)
	world.turn_rules = _rules()
	world.player = OeCombatRules.new_player()

	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.MESSAGE).size(), 1)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED).size(), 0)
	events = world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED).size(), 1, "the spent command leaves room for a swing")


func _equip_charged_wand(world: GridWorld) -> void:
	var cast := _record(OeCombatRules.WAND_FIRST_RECORD, 10, 0, 0, 3)
	cast.ammo_kind = OeCombatRules.WAND_CHARGE
	cast.ammo_per_attack = 1
	(world.turn_rules as OeCombatRules).records[cast.number] = cast
	(world.turn_rules as OeCombatRules).records[OeCombatRules.WAND_HUB_RECORD] = cast
	world.player.weapon = OeCombatRules.WAND
	world.inventory.add(OeCombatRules.AMMO_ITEM, cast.ammo_kind, 1)


func test_wand_cast_spends_charge_against_a_target() -> void:
	var world := _world(Vector2i(3, 2), 500)
	_equip_charged_wand(world)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED).size(), 1)
	assert_eq(world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE), 0)
	events = world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACK_REFUSED).size(), 1)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED).size(), 0)


func test_empty_wand_cast_spends_charge_and_takes_one_turn() -> void:
	var world := _world(Vector2i(5, 2), 500)
	_equip_charged_wand(world)
	world.player_facing = GridDir.NORTH
	var events := world.apply(WorldCommand.Kind.USE)
	var actions := W.of_kind(events, WorldEvent.Kind.WEAPON_USED)
	assert_eq(actions.size(), 1)
	if actions.size() == 1:
		assert_eq(actions[0].value, OeCombatRules.WAND)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACKED).size(), 0)
	assert_eq(world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE), 0)
	assert_eq(world.thing_tile(0), Vector2i(4, 2))
	events = world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.ATTACK_REFUSED).size(), 1)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED).size(), 0)
	assert_eq(world.thing_tile(0), Vector2i(4, 2), "a dry cast leaves the monster in place")


func test_wand_refuses_toward_gaya_without_charge_or_turn() -> void:
	for case: Array in [
		[Vector2i(11, 13), true],
		[Vector2i(12, 15), true],
		[Vector2i(12, 14), false],
		[Vector2i(13, 20), false],
	]:
		var world := _world(Vector2i(1, 1), 500)
		world.level.id = "hub"
		_equip_charged_wand(world)
		world.player_tile = case[0]
		world.player_facing = GridDir.SOUTH
		var events := world.apply(WorldCommand.Kind.USE)
		var lines := W.of_kind(events, WorldEvent.Kind.CODE_DIALOG)
		assert_eq(lines.size(), 1 if case[1] else 0, str(case[0]))
		assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED).size(), 0 if case[1] else 1, str(case[0]))
		if case[1]:
			assert_eq([lines[0].value, lines[0].detail], [OeCombatRules.GAYA_REFUSAL, OeCombatRules.WAND_STYLE])
			assert_eq(world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE), 1, "no charge spent")


func test_the_wand_grows_with_the_furthest_map() -> void:
	var world := _world(Vector2i(5, 2), 500)
	var rules := world.turn_rules as OeCombatRules
	for number: int in [45, 47, OeCombatRules.WAND_HUB_RECORD]:
		rules.records[number] = _record(number, number, 256, 0, 2)
	world.player.weapon = OeCombatRules.WAND
	assert_eq(rules.player_record(world).number, 45)
	world.level.id = "m03"
	rules.level_started(world)
	assert_eq(rules.player_record(world).number, 47)
	world.level.id = "m01"
	rules.level_started(world)
	assert_eq(rules.player_record(world).number, 47, "going back keeps it")
	world.level.id = "hub"
	rules.level_started(world)
	assert_eq(rules.player_record(world).number, OeCombatRules.WAND_HUB_RECORD, "its best in the hub")
	assert_eq(world.player.furthest_map, 2, "which is no step of the story")


## A world on m03 whose wand holds up to 36, with `charge` in it and lightning known.
func _spell_world(at: Vector2i, charge: int) -> GridWorld:
	var world := _world(at, 500)
	world.level.id = "m03"
	world.player.furthest_map = 2
	world.player.weapon = OeCombatRules.WAND
	var rules := world.turn_rules as OeCombatRules
	rules.items = ItemRuleData.new()
	rules.items.crystal = ItemRuleData.Crystal.new()
	rules.items.crystal.charge_capacity = 10
	rules.items.crystal.charge_capacity_step = 13
	rules.items.crystal.refill_map = OePortals.HUB
	var lightning := _record(OeCombatRules.FIRST_SPELL_RECORD + 2, 80, 0, 0, 2) # a hit value that would always miss
	lightning.ammo_kind = OeCombatRules.WAND_CHARGE
	lightning.ammo_per_attack = 35
	lightning.attack_class = 30
	lightning.runes = PackedByteArray([3, 1, 0, 2])
	rules.records[lightning.number] = lightning
	world.inventory.add(OeItemRules.WAND_SPELL, 2, 1)
	world.inventory.add(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, charge)
	return world


func _charge(world: GridWorld) -> int:
	return world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE)


func test_a_spell_always_hits_for_its_own_damage_and_cost() -> void:
	var world := _spell_world(Vector2i(4, 2), 36)
	world.player.strength = 60
	world.player.accuracy = 0 # no critical but the 1 in 256
	var events := world.apply(WorldCommand.Kind.CAST_SPELL, 2)
	var hit := W.of_kind(events, WorldEvent.Kind.ATTACKED)[0]
	assert_eq([hit.facing, hit.detail], [WorldEvent.AttackResult.HIT, 80], "strength adds nothing")
	assert_eq(_charge(world), 1)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED)[0].frames, PackedInt32Array([30]))
	assert_eq(W.values(events, WorldEvent.Kind.CODE_MESSAGE), [], "no count of shots left at a monster")
	assert_eq(world.player.turns, 1)
	world.apply(WorldCommand.Kind.CAST_SPELL, 2)
	assert_eq([_charge(world), world.player.turns], [1, 1], "too little charge: no cast, no turn")


func test_a_spell_strikes_a_mimic_without_revealing_it_first() -> void:
	var world := _spell_world(Vector2i(3, 2), 36)
	world.sleep_monster(0)
	world.level.things[0].stats.family = OeCombatRules.MIMIC_FAMILY
	var events := world.apply(WorldCommand.Kind.CAST_SPELL, 2)
	assert_eq(W.values(events, WorldEvent.Kind.ATTACKED)[0], 0)
	assert_true(world.is_awake(0))


func test_a_spell_needs_the_wand_in_hand_and_to_be_known() -> void:
	var world := _spell_world(Vector2i(4, 2), 36)
	world.apply(WorldCommand.Kind.CAST_SPELL, 0)
	world.player.weapon = OeCombatRules.SWORD
	world.apply(WorldCommand.Kind.CAST_SPELL, 2)
	assert_eq([_charge(world), world.player.turns], [36, 0])


func test_a_spell_cast_into_empty_space_spends_its_cost() -> void:
	var world := _spell_world(Vector2i(20, 20), 36)
	var events := world.apply(WorldCommand.Kind.CAST_SPELL, 2)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED).size(), 1)
	assert_eq(W.values(events, WorldEvent.Kind.CODE_MESSAGE), [OeCombatRules.LAST_SHOT_NOTICE])
	assert_eq([_charge(world), world.player.turns], [1, 1])


func test_the_wand_recharges_faster_when_it_is_not_in_hand() -> void:
	var world := _spell_world(Vector2i(20, 20), 0)
	world.player.weapon = OeCombatRules.SWORD
	var charges := func(turns: int) -> Array:
		var seen := []
		for i in turns:
			world.apply(WorldCommand.Kind.PASS_TURN)
			seen.append(_charge(world))
		return seen
	assert_eq(charges.call(4), [0, 2, 2, 4], "m03: 2 every second turn")
	world.player.weapon = OeCombatRules.WAND
	assert_eq(charges.call(7), [4, 4, 4, 4, 4, 4, 7], "in hand: 3 every seventh")
	world.player.fought_turn = world.player.turns
	assert_eq(charges.call(10).back(), 7, "a fight holds it back until 4 turns after the last blow")
	assert_eq(charges.call(1), [10])
	world.inventory.add(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, 25)
	world.player.weapon = OeCombatRules.SWORD
	assert_eq(charges.call(2).back(), 36, "no more than the wand holds")


func test_attacking_a_monster_marks_the_fight() -> void:
	var world := _spell_world(Vector2i(4, 2), 36) # too far for it to strike back
	assert_eq(world.player.fought_turn, -1)
	world.apply(WorldCommand.Kind.CAST_SPELL, 2)
	assert_eq(world.player.fought_turn, 0)


func test_a_monsters_attacks_hold_back_the_recharge() -> void:
	var world := _spell_world(Vector2i(3, 2), 0)
	world.player.max_health = 9999
	world.player.health = 9999
	for i in 14:
		assert_eq(W.of_kind(world.apply(WorldCommand.Kind.PASS_TURN), WorldEvent.Kind.ATTACKED).size(), 1)
	assert_eq(_charge(world), 0, "the player never struck back")


func test_the_most_damage_is_never_rolled() -> void:
	var world := _world(Vector2i(3, 2), 500)
	var rules := world.turn_rules as OeCombatRules
	var record := _record(1, 10, 256, 0, 1)
	record.max_damage = 12
	var seen := { }
	for i in 200:
		var rolled := rules.resolve(world, record, world.player, world.fighter(0), 1, true)
		if rolled[0] == WorldEvent.AttackResult.HIT:
			seen[rolled[1]] = true
	var values := seen.keys()
	values.sort()
	assert_eq(values, [10, 11])


func test_the_first_use_on_a_mimic_only_reveals_it() -> void:
	var world := _world(Vector2i(3, 2), 500)
	world.sleep_monster(0)
	world.level.things[0].stats.family = OeCombatRules.MIMIC_FAMILY
	world.set_monster_flags(0, OeCombatRules.WAKE_SCRIPT_FLAG)
	var message := ScriptCommand.make(OeScriptHandler.Op.MESSAGE, 7, ScriptTrigger.USE_ANY, 1, true)
	world.level.scripts.append(TileScript.make(Vector2i(3, 2), [message]))
	world.scripts = ScriptRunner.new(world.level.scripts, OeScriptHandler.new())
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.values(events, WorldEvent.Kind.CODE_MESSAGE), [OeCombatRules.MIMIC_NOTICE])
	assert_eq(world.monster_stat(0, CombatStats.Stat.HEALTH), 500, "not struck")
	assert_eq(W.values(events, WorldEvent.Kind.MESSAGE), [7], "its tile's script runs as it wakes")
	assert_eq(world.monster_flags(0), 0, "only once")
	assert_eq(W.values(events, WorldEvent.Kind.ATTACKED), [-1], "it bites back at once")
	events = world.apply(WorldCommand.Kind.USE)
	assert_eq(W.values(events, WorldEvent.Kind.ATTACKED), [0, -1], "the next use strikes it")


func test_new_kit() -> void:
	var kit := OeCombatRules.new_inventory()
	assert_eq([kit.count(1, 0), kit.count(1, 1), kit.count(3, 1)], [1, 1, 10])


## A barricade on (3, 2): centre piece plus panels on its north and south edges.
func _world_with_barricade() -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.EAST
	for at: Vector2 in [Vector2(3.5, 2.5), Vector2(3.5, 2.0), Vector2(3.5, 3.0)]:
		var piece := LevelThing.make(at, 178, 0)
		piece.category = ThingCategory.Kind.BREAKABLE
		level.things.append(piece)
	var world := _play(level)
	return world


func test_short_range_weapon_breaks_a_barricade() -> void:
	var world := _world_with_barricade()
	assert_false(world.can_step(Vector2i(2, 2), Vector2i(3, 2)), "blocks before")
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.THING_BROKEN).size(), 1)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED).size(), 1)
	for i in 3:
		assert_true(world.is_thing_hidden(i), "piece %d gone" % i)
	assert_true(world.can_step(Vector2i(2, 2), Vector2i(3, 2)))


func test_breaking_runs_the_tiles_script_as_the_system() -> void:
	var world := _world_with_barricade()
	world.level.scripts.append(
		TileScript.make(Vector2i(3, 2), [ScriptCommand.make(4, 7, ScriptTrigger.USE_ANY)], 0, false)
	)
	var rules := world.turn_rules
	world = GridWorld.new(world.level, OeScriptHandler.new(), 1)
	world.turn_rules = rules
	world.player = OeCombatRules.new_player()
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.THING_BROKEN).size(), 1)
	assert_eq(W.of_kind(events, WorldEvent.Kind.MESSAGE).size(), 1, "the script's message")


func test_long_range_weapon_does_not_break() -> void:
	var world := _world_with_barricade()
	(world.turn_rules as OeCombatRules).records[1].max_range = 3
	world.apply(WorldCommand.Kind.USE)
	assert_false(world.is_thing_hidden(0))


func test_the_scroll_does_not_break() -> void:
	var world := _world_with_barricade()
	var rules := world.turn_rules as OeCombatRules
	rules.records[OeCombatRules.SCROLL] = rules.records[OeCombatRules.SWORD]
	world.player.weapon = OeCombatRules.SCROLL
	assert_eq(rules.player_target(world), -1)
	world.apply(WorldCommand.Kind.USE)
	assert_false(world.is_thing_hidden(0))


func test_attack_reaches_a_monster_standing_on_a_corpse() -> void:
	var world := _world(Vector2i(3, 2), 500)
	var corpse := W.monster(Vector2(3.5, 2.5))
	world.level.things.insert(0, corpse)
	world = _play(world.level)
	world.fighter(0).health = 0
	world.wake_monster(1, Vector2i(3, 2))
	assert_eq(world.thing_at(Vector2i(3, 2)), 0, "the corpse comes first by index")
	assert_eq((world.turn_rules as OeCombatRules).player_target(world), 1)


func _monster(at: Vector2) -> LevelThing:
	return W.monster(at, CombatStats.make(500, 17, 5, 25))


func test_sleeping_monster_wakes_when_on_screen() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.NORTH
	level.things = [_monster(Vector2(5.5, 2.5)), _monster(Vector2(0.5, 2.5)), _monster(Vector2(4.5, 3.5))]
	var world := _play(level)
	world.set_monster_flags(2, OeCombatRules.NO_SIGHT_WAKE)
	world.apply(WorldCommand.Kind.NEXT_WEAPON)
	assert_false(world.is_awake(0), "facing north: the one to the east is not on screen")
	world.apply(WorldCommand.Kind.TURN_RIGHT)
	assert_true(world.is_awake(0), "facing east: on screen, wakes (turning is enough)")
	assert_false(world.is_awake(1), "behind the player")
	assert_false(world.is_awake(2), "flag 0x1: does not wake on sight")


func test_the_box_around_a_monster_wakes_it() -> void:
	# Facing south toward a monster at (5, 5): player tiles and whether it wakes.
	var cases := {
		Vector2i(5, 3): true, # straight ahead
		Vector2i(4, 4): true, # 45° off, beside it
		Vector2i(7, 3): true, # 45° off, off screen: its box is in view
		Vector2i(2, 3): false, # 56° off
		Vector2i(3, 4): false, # 63° off
		Vector2i(3, 5): false, # beside it
		Vector2i(5, 7): false, # behind
	}
	for tile: Vector2i in cases:
		var level := LevelData.new()
		level.start_tile = tile
		level.start_facing = GridDir.SOUTH
		level.view_fov_y = 53.13 # tan(half) = 0.5: ±33.7° across a 4:3 screen
		level.things = [_monster(Vector2(5.5, 5.5))]
		var world := _play(level)
		world.apply(WorldCommand.Kind.NEXT_WEAPON)
		assert_eq(world.is_awake(0), cases[tile], "from %s" % tile)
	var level := LevelData.new()
	level.view_fov_y = 53.13
	assert_almost_eq(OeCombatRules.view_half_angle(level), deg_to_rad(33.69), 0.001)


func test_a_turn_wakes_what_its_sweep_shows() -> void:
	# 4 tiles off on both axes: in view only part-way through a turn from south to west.
	for facing: int in [GridDir.SOUTH, GridDir.WEST]:
		var level := LevelData.new()
		level.start_tile = Vector2i(5, 1)
		level.start_facing = facing
		level.view_fov_y = 53.13
		level.things = [_monster(Vector2(1.5, 5.5))]
		var world := _play(level)
		world.apply(WorldCommand.Kind.NEXT_WEAPON)
		assert_false(world.is_awake(0), "facing %d: not in view" % facing)
		if facing == GridDir.SOUTH:
			world.apply(WorldCommand.Kind.TURN_RIGHT)
			assert_true(world.is_awake(0), "the turn to the west swept past it")


func test_sight_reaches_six_tiles_and_never_wakes_a_mimic() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.NORTH
	var mimic := _monster(Vector2(3.5, 2.5))
	mimic.stats.family = OeCombatRules.MIMIC_FAMILY
	level.things = [_monster(Vector2(8.5, 2.5)), _monster(Vector2(9.5, 2.5)), mimic]
	var world := _play(level)
	world.apply(WorldCommand.Kind.TURN_RIGHT)
	assert_true(world.is_awake(0), "6 tiles away: wakes")
	assert_false(world.is_awake(1), "7 tiles away: too far")
	assert_false(world.is_awake(2), "a mimic in plain sight sleeps on")
	world.apply(WorldCommand.Kind.USE)
	assert_true(world.is_awake(2), "struck from the next tile, it wakes")


func test_walls_hide_monsters() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.EAST
	level.add_wall(Vector2(4, 0), Vector2(4, 5))
	level.things = [_monster(Vector2(5.5, 2.5))]
	var world := _play(level)
	world.apply(WorldCommand.Kind.TURN_LEFT)
	world.apply(WorldCommand.Kind.TURN_RIGHT)
	assert_false(world.is_awake(0))


func test_defeat_stops_the_player() -> void:
	var world := _world(Vector2i(3, 2), 500)
	world.player.health = 1
	world.player.armour = 0
	var events := world.apply(WorldCommand.Kind.TURN_LEFT)
	events = world.apply(WorldCommand.Kind.TURN_RIGHT)
	events = world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.PLAYER_DEFEATED).size(), 1)
	assert_true(world.defeated)
	assert_eq(world.apply(WorldCommand.Kind.MOVE_BACK).size(), 0, "no more commands")
	assert_eq(world.player_tile, Vector2i(2, 2))


func test_player_copy_is_independent() -> void:
	var player := OeCombatRules.new_player()
	player.experience = 40
	var kit := OeCombatRules.new_inventory()
	var saved_player := player.copy()
	var saved_kit := kit.copy()
	player.health = 0
	kit.take(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, 10)
	assert_eq([saved_player.health, saved_player.experience, saved_player.weapon], [100, 40, OeCombatRules.SWORD])
	assert_eq(saved_kit.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE), 10)


func test_hasted_player_moves_twice_per_monster_turn() -> void:
	var world := _world(Vector2i(6, 2), 500)
	OePotions.add_effect(world.player, OePotions.HASTE, 0, 20)
	world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.thing_tile(0), Vector2i(6, 2), "the first hasted turn: it waits")
	world.apply(WorldCommand.Kind.PASS_TURN)
	assert_ne(world.thing_tile(0), Vector2i(6, 2), "the second: it moves")


func test_family_19_acts_on_hasted_turns_too() -> void:
	var world := _world(Vector2i(6, 2), 500)
	world.level.things[0].stats.family = 19
	OePotions.add_effect(world.player, OePotions.HASTE, 0, 20)
	world.apply(WorldCommand.Kind.PASS_TURN)
	assert_ne(world.thing_tile(0), Vector2i(6, 2))


func test_hasted_steps_play_the_hasted_step() -> void:
	var world := _world(Vector2i(20, 20), 30)
	var cues := SoundCueData.new()
	cues.step = 90
	cues.step_hasted = 94
	(world.turn_rules as OeCombatRules).sounds = cues
	OePotions.add_effect(world.player, OePotions.HASTE, 0, 20)
	var sounds := W.of_kind(world.apply(WorldCommand.Kind.MOVE_BACK), WorldEvent.Kind.SOUND)
	assert_eq(
		sounds.map(
			func(event: WorldEvent) -> int:
				return event.value,
		),
		[94],
	)


## Numbers as the ROM gives them.
func _with_attack_effects(world: GridWorld) -> ItemRuleData:
	var items := ItemRuleData.new()
	items.remedy = PackedInt32Array([3, 5, 10])
	items.poison = ItemRuleData.AttackEffect.new()
	items.poison.attack_class = 21
	items.poison.kind = 1
	items.poison.amount = -6
	items.poison.turns = 5
	items.poison.refresh_turns = 5
	items.poison.notice = 108
	items.poison.resisted = 107
	items.poison.damage_notice = 183
	items.drain = ItemRuleData.AttackEffect.new()
	items.drain.attack_class = 23
	items.drain.kind = 13
	items.drain.amount = -5
	items.drain.turns = 5
	items.drain.notice = 110
	items.drain.resisted = 109
	items.drain.grow_below = 30
	items.drain.grow = 3
	(world.turn_rules as OeCombatRules).items = items
	return items


func _notices(events: Array[WorldEvent]) -> Array:
	return W.of_kind(events, WorldEvent.Kind.CODE_MESSAGE).map(
		func(e: WorldEvent) -> Array:
			return [e.value, e.detail],
	)


func test_a_draining_hit_weakens_the_player_and_feeds_the_monster() -> void:
	var world := _world(Vector2i(3, 2), 30)
	_with_attack_effects(world)
	(world.turn_rules as OeCombatRules).records[13].attack_class = 23
	world.fighter(0).health = 10
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(_notices(events), [[110, 0]])
	assert_eq(Array(world.player.effects.slice(13 * 3, 13 * 3 + 3)), [5, -5, 1])
	assert_eq(world.player.strength_bonus, -5)
	var monster := world.fighter(0)
	assert_eq(
		[monster.health, monster.defense, monster.strength, monster.accuracy],
		[14, 20, 8, 28],
		"drain restores the health damage after armour",
	)


func test_protection_resists_the_drain() -> void:
	var world := _world(Vector2i(3, 2), 30)
	_with_attack_effects(world)
	(world.turn_rules as OeCombatRules).records[13].attack_class = 23
	OePotions.add_effect(world.player, 3, 0, 9)
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(_notices(events), [[109, 0]])
	assert_eq(world.player.effects[13 * 3], 0)
	assert_eq(world.fighter(0).accuracy, 25, "a resisted drain does not feed")


func test_a_poisoning_hit_poisons_about_half_the_time() -> void:
	var world := _world(Vector2i(3, 2), 30)
	_with_attack_effects(world)
	(world.turn_rules as OeCombatRules).records[13].attack_class = 21
	var poisoned := 0
	for i in 40:
		world.player.health = world.player.max_health
		OePotions.clear(world.player, 1)
		if [108, 0] in _notices(world.apply(WorldCommand.Kind.PASS_TURN)):
			poisoned += 1
	assert_between(poisoned, 8, 32)


func test_poison_takes_health_past_armour_for_four_turns() -> void:
	var world := _world(Vector2i(20, 20), 30)
	_with_attack_effects(world)
	OePotions.add_effect(world.player, 1, -6, 5)
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(_notices(events), [[183, 6]])
	assert_eq([world.player.health, world.player.armour], [94, 100])
	for i in 4:
		world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.player.health, 76, "the countdown ends it before a fifth")
	assert_false(W.of_kind(world.apply(WorldCommand.Kind.PASS_TURN), WorldEvent.Kind.EFFECT_FADING).size() > 0)


func test_drinking_plays_the_potions_sound() -> void:
	var world := _world(Vector2i(20, 20), 30)
	var rules := world.turn_rules as OeCombatRules
	rules.items = ItemRuleData.new()
	rules.items.potion_effects = { 2: PackedInt32Array([8, 10, 30]), 16: PackedInt32Array([12, 5, 15]) }
	rules.sounds = SoundCueData.new()
	rules.sounds.drink = 244
	rules.sounds.drink_kit = 12
	rules.sounds.drink_ale = 243
	world.inventory = Inventory.new()
	world.inventory.add(OeCombatRules.POTION_ITEM, 16, 1)
	var sounds := W.of_kind(world.apply(WorldCommand.Kind.DRINK_SELECTED), WorldEvent.Kind.SOUND)
	assert_eq(
		sounds.map(
			func(event: WorldEvent) -> int:
				return event.value,
		),
		[243],
	)
	assert_eq([OeCombatRules.drink_sound(rules.sounds, 2), OeCombatRules.drink_sound(rules.sounds, 12)], [244, 12])


func test_monsters_show_pain_attacks_and_dying() -> void:
	var world := _world(Vector2i(3, 2), 500)
	var animated := W.of_kind(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.THING_ANIMATED)
	assert_eq(animated.size(), 2, "hurt, then its own attack")
	assert_eq(animated[0].frames, PackedInt32Array([6, 250]))
	assert_eq(animated[1].frames[0], 2, "its first attack winds up with frame 2")
	world.fighter(0).health = 1
	world.corpse_frame = OeScriptHandler.CORPSE_FRAME
	animated = W.of_kind(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.THING_ANIMATED)
	assert_eq(animated.size(), 1)
	assert_eq(animated[0].frames, PackedInt32Array([7, 250]))


func test_pounce_leaps_before_its_strike() -> void:
	var world := _world(Vector2i(5, 2), 500)
	(world.turn_rules as OeCombatRules).records[14] = _record(14, 8, 512, 2, 3)
	world.level.things[0].stats.family = 1
	world.fighter(0).attacks = PackedInt32Array([14, 13])
	var animated := W.of_kind(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.THING_ANIMATED)
	assert_eq(animated.size(), 1)
	assert_eq(animated[0].frames.slice(0, 3), PackedInt32Array([2, 250, 3]))


func test_a_use_puts_out_the_sconce_ahead_once() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.EAST
	var sconce := LevelThing.make(Vector2(3.0, 2.5), 181, 0) # on the east wall's edge
	sconce.category = ThingCategory.Kind.FURNITURE
	sconce.entity_subtype = 8
	level.things = [sconce]
	var world := GridWorld.new(level, null, 1)
	var rules := _rules()
	rules.items = ItemRuleData.new()
	rules.items.sconce_subtype = 8
	rules.items.sconce_out_frame = 4
	rules.sounds = SoundCueData.new()
	rules.sounds.sconce_out = 9 # synthetic numbers
	world.turn_rules = rules
	world.player = OeCombatRules.new_player()
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(world.thing_frame(0), 4, "shows its unlit frame")
	assert_eq(W.values(events, WorldEvent.Kind.SOUND), [9])
	events = world.apply(WorldCommand.Kind.USE)
	assert_true(
		W.of_kind(events, WorldEvent.Kind.SOUND).filter(
			func(e: WorldEvent) -> bool:
				return e.value == 9,
		).is_empty(),
		"already out",
	)


func test_a_cast_lands_on_its_target_or_the_face_that_stops_it() -> void:
	var world := _world(Vector2i(3, 2), 500)
	_equip_charged_wand(world)
	for i in 6: # several casts, so both a hit and a miss are likely seen
		world.inventory.add(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, 1)
		var cast := world.apply(WorldCommand.Kind.USE)
		var used := W.of_kind(cast, WorldEvent.Kind.WEAPON_USED)[0]
		if W.of_kind(cast, WorldEvent.Kind.ATTACKED)[0].facing == WorldEvent.AttackResult.MISS:
			assert_eq([used.detail, used.target], [1, Vector3(32.0, 2.5, 0)], "a miss flies past to the map's edge")
		else:
			assert_eq([used.detail, used.target], [0, Vector3(3.5, 2.5, 0)], "a hit lands on the monster")
	var level := LevelData.new()
	var events: Array[WorldEvent]
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.NORTH
	level.add_wall(Vector2(2, 1), Vector2(3, 1)) # the north edge of (2, 1)
	world = _play(level)
	_equip_charged_wand(world)
	events = world.apply(WorldCommand.Kind.USE)
	assert_eq(W.of_kind(events, WorldEvent.Kind.WEAPON_USED)[0].target, Vector3(2.5, 1.0, 0), "on the wall a tile on")

	level = LevelData.new()
	level.start_tile = Vector2i(2, 4)
	level.start_facing = GridDir.NORTH
	level.doors.append(LevelDoor.make(Vector2(2, 2.5), Vector2(3, 2.5), 1)) # closed, across (2, 2)
	world = _play(level)
	_equip_charged_wand(world)
	events = world.apply(WorldCommand.Kind.USE)
	assert_eq(
		W.of_kind(events, WorldEvent.Kind.WEAPON_USED)[0].target,
		Vector3(2.5, 2.5, 0),
		"on the door line, mid-tile",
	)


func test_the_wand_reaches_a_monster_past_its_range() -> void:
	var world := _world(Vector2i(11, 2), 500) # 9 tiles east of the player at (2, 2)
	_equip_charged_wand(world)
	assert_eq((world.turn_rules as OeCombatRules).player_target(world), 0)
	world.player.weapon = OeCombatRules.SWORD
	assert_eq((world.turn_rules as OeCombatRules).player_target(world), -1, "a sword does not")


func test_last_monster_gives_the_maps_bonus_once() -> void:
	var world := _world(Vector2i(3, 2), 7)
	world.level.id = "m01"
	var kill_xp := OeCombatRules.experience_for(world.fighter(0))
	var events := world.apply(WorldCommand.Kind.USE)
	var bonus := (OeCombatRules.threshold(1) - OeCombatRules.threshold(0)) >> 4
	var cleared := W.of_kind(events, WorldEvent.Kind.MONSTERS_CLEARED)
	assert_eq(cleared.size(), 1)
	assert_eq(cleared[0].value, bonus)
	var p := world.player
	assert_eq([p.kills, p.kills_cleared, p.experience], [1, 1 << OeLevels.number_for("m01"), kill_xp + bonus])
	assert_gt(p.total_damage, 0)
	assert_eq([p.heaviest_blow, p.weapon_uses[p.weapon]], [p.total_damage, 1])


func test_no_bonus_while_a_monster_lives_or_outside_story_maps() -> void:
	var world := _world(Vector2i(3, 2), 7)
	var events := world.apply(WorldCommand.Kind.USE) # level id "" has no map number
	assert_eq(W.of_kind(events, WorldEvent.Kind.MONSTERS_CLEARED).size(), 0)
	assert_eq([world.player.kills, world.player.kills_cleared], [1, 0])


func test_a_family_19_boss_leaves_its_next_three_things_out_of_the_total() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	for x in 6:
		level.things.append(_monster(Vector2(x + 0.5, 5.5)))
	level.things[1].stats.family = OeCombatRules.MULTIPART_BOSS_FAMILY
	var world := _play(level)
	assert_eq(OeScriptHandler.monster_counts(world), Vector2i(0, 3), "things 0, 1 and 5")


func test_a_blow_on_a_corpse_destroys_it() -> void:
	var world := _world(Vector2i(3, 2), 7)
	world.corpse_frame = OeScriptHandler.CORPSE_FRAME
	world.apply(WorldCommand.Kind.USE)
	assert_false(world.is_living_monster(0))
	var turns := world.player.turns
	var events := world.apply(WorldCommand.Kind.USE)
	var gibbed := W.of_kind(events, WorldEvent.Kind.CORPSE_GIBBED)
	assert_eq(gibbed.size(), 1)
	assert_eq(gibbed[0].detail, 1, "the player's blow")
	assert_true(world.is_thing_hidden(0))
	assert_eq(world.player.corpses_gibbed, 1)
	assert_gt(world.player.turns, turns, "a turn")
	assert_eq(OeParticles.for_event(world, gibbed[0]).size(), 1, "a burst")
	assert_eq((world.turn_rules as OeCombatRules).player_target(world), -1, "nothing left to hit")


func test_a_slimes_corpse_stays() -> void:
	var world := _world(Vector2i(3, 2), 7)
	world.corpse_frame = OeScriptHandler.CORPSE_FRAME
	world.level.things[0].stats.family = OeCombatRules.SLIME_FAMILY
	world.apply(WorldCommand.Kind.USE)
	assert_eq((world.turn_rules as OeCombatRules).player_target(world), -1)


func test_a_hurt_slime_eats_a_corpse_in_reach() -> void:
	var world := _world(Vector2i(9, 9), 100)
	world.corpse_frame = OeScriptHandler.CORPSE_FRAME
	world.level.things[0].stats.family = OeCombatRules.SLIME_FAMILY
	var corpse := _monster(Vector2(10.5, 9.5))
	world.level.things.append(corpse)
	world.fighter(1).health = 0
	world.lay_corpse(1, Vector2i(10, 9))
	var slime := world.fighter(0)
	slime.health = 10
	var defense := slime.defense
	var rules := world.turn_rules as OeCombatRules
	var eaten := false
	for i in 20:
		world._take_events()
		rules.monsters_act(world)
		if world.is_thing_hidden(1):
			eaten = true
			break
	assert_true(eaten, "it reaches the corpse and eats it")
	assert_eq(world.thing_tile(0), Vector2i(10, 9))
	assert_eq(slime.max_health, 110)
	assert_eq(slime.health, 110)
	assert_eq(slime.defense, defense + 5)
	assert_eq(world.player.corpses_gibbed, 1)
	var notices := W.of_kind(world._take_events(), WorldEvent.Kind.THING_MESSAGE)
	assert_eq(notices[0].value, OeCombatRules.DEVOUR_NOTICE)


func test_the_levels_turn_tiles_run_once_a_turn_but_not_on_a_hasted_extra_one() -> void:
	const Op := OeScriptHandler.Op
	var level := LevelData.new()
	level.start_tile = Vector2i(6, 6)
	level.start_facing = GridDir.EAST
	for tile: Vector2i in OeCombatRules.TURN_TILES:
		var script := TileScript.make(tile, [ScriptCommand.make(Op.MESSAGE, tile.x, ScriptTrigger.USE_ANY)])
		script.player_can_start = false
		level.scripts.append(script)
	var world := GridWorld.new(level, OeScriptHandler.new(), 1)
	world.turn_rules = _rules()
	world.player = OeCombatRules.new_player()
	var messages := func(command: WorldCommand.Kind) -> Array:
		return W.of_kind(world.apply(command), WorldEvent.Kind.MESSAGE).map(
			func(event: WorldEvent) -> int:
				return event.value,
		)
	assert_eq(messages.call(WorldCommand.Kind.PASS_TURN), [2, 4])
	assert_eq(messages.call(WorldCommand.Kind.TURN_LEFT), [], "turning takes no turn")
	OePotions.add_effect(world.player, OePotions.HASTE, 0, 20)
	assert_eq(messages.call(WorldCommand.Kind.PASS_TURN), [])
	assert_eq(messages.call(WorldCommand.Kind.PASS_TURN), [2, 4])


## The player at (2, 2) facing `facing`, with walls on `closed` sides of their tile.
func _crushed(facing: int, closed: Array[Vector2i], direction := Vector2i.RIGHT) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = facing
	for side in closed:
		var centre := Vector2(2.5, 2.5) + Vector2(side) * 0.5
		var along := Vector2(side.y, side.x) * 0.5
		level.add_wall(centre - along, centre + along)
	var world := _play(level)
	world.turn_rules.block_entering(world, Vector2i(2, 2), direction)
	return world


func test_a_block_pushes_the_player_along_its_way_or_aside_past_armour() -> void:
	var along := _crushed(GridDir.EAST, [])
	assert_eq([along.player_tile, along.player.health, along.player.armour], [Vector2i(3, 2), 75, 100])
	var behind := _crushed(GridDir.SOUTH, [Vector2i.RIGHT])
	assert_eq([behind.player_tile, behind.player.health], [Vector2i(2, 1), 50])
	# Behind is where the block comes from: the first free side instead.
	var aside := _crushed(GridDir.EAST, [Vector2i.RIGHT, Vector2i.UP])
	assert_eq([aside.player_tile, aside.player.health], [Vector2i(2, 3), 50])


func test_a_sliding_block_pushes_the_player_back_where_they_came_from() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(6, 6)
	level.start_facing = GridDir.WEST
	level.add_wall(Vector2(4, 5), Vector2(4, 6))
	level.add_wall(Vector2(4, 6), Vector2(5, 6))
	level.add_wall(Vector2(5, 6), Vector2(5, 5))
	level.add_wall(Vector2(5, 5), Vector2(4, 5))
	level.blocks.append(LevelBlock.make(Vector2i(4, 5), PackedInt32Array([0, 1, 2, 3])))
	level.add_wall(Vector2(6, 5), Vector2(6, 6)) # no way along
	var world := _play(level)
	world.player.health = 60
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	world.apply(WorldCommand.Kind.STRAFE_RIGHT)
	world.place_player(world.player_tile, GridDir.SOUTH) # turned by a script: behind is now north
	world.move_block(Vector2i(4, 5), Vector2i(5, 5), 1000, Vector2i.ZERO)
	var notices := W.of_kind(world.advance(500), WorldEvent.Kind.CODE_MESSAGE).map(
		func(event: WorldEvent) -> int:
			return event.value,
	)
	assert_eq([world.player_tile, world.player.health], [Vector2i(5, 6), 10])
	assert_eq(notices, [OeCombatRules.CRUSHED_NOTICE, OeScriptHandler.DAMAGE_NOTICE, OeCombatRules.NEAR_DEATH_NOTICE])


func test_a_block_kills_a_player_with_no_way_out() -> void:
	assert_true(_crushed(GridDir.EAST, [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]).defeated)


func test_a_block_kills_the_monster_in_its_way_and_leaves_no_corpse() -> void:
	var world := _world(Vector2i(6, 6), 500)
	world.turn_rules.block_entering(world, Vector2i(6, 6), Vector2i.RIGHT)
	assert_false(world.is_living_monster(0))
	assert_true(world.is_thing_hidden(0))
	assert_eq(world.player.health, 100, "the player elsewhere is untouched")
