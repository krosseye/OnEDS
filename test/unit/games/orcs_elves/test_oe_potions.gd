extends GutTest
## Drinking, strafing and passing a turn, on a small made-up level.

const W := preload("res://test/fixtures/worlds.gd")


func _world() -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	var world := GridWorld.new(level, OeScriptHandler.new(), 1)
	var rules := OeCombatRules.new({ })
	rules.items = ItemRuleData.new()
	rules.items.potion_heal = { 0: 40, 1: 80 }
	rules.items.quick_large_above = 40
	rules.items.potion_effects = {
		2: PackedInt32Array([8, 10, 30]),
		7: PackedInt32Array([6, 5, 30]),
		8: PackedInt32Array([7, 15, 30, 8, 15, 30, 9, 15, 30]),
		9: PackedInt32Array([2, 4, 30]),
		11: PackedInt32Array([11, 0, 30]),
		16: PackedInt32Array([12, 5, 15]),
	}
	rules.items.effect_heal = { 8: 30, 16: 20 }
	world.turn_rules = rules
	world.player = OeCombatRules.new_player()
	world.inventory = Inventory.new()
	return world


func test_drinks_the_small_potion_when_little_is_missing() -> void:
	var world := _world()
	world.inventory.add(OeCombatRules.POTION_ITEM, 0, 1)
	world.inventory.add(OeCombatRules.POTION_ITEM, 1, 1)
	world.player.health = world.player.max_health - 30
	var events := world.apply(WorldCommand.Kind.DRINK)
	assert_eq(world.player.health, world.player.max_health, "capped")
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, 0), 0)
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, 1), 1)
	assert_true(WorldEvent.Kind.HEALED in W.kinds(events))


func test_drinks_the_large_potion_when_much_is_missing() -> void:
	var world := _world()
	world.inventory.add(OeCombatRules.POTION_ITEM, 0, 1)
	world.inventory.add(OeCombatRules.POTION_ITEM, 1, 1)
	world.player.health = 10
	world.apply(WorldCommand.Kind.DRINK)
	assert_eq(world.player.health, 90)
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, 1), 0)


func test_a_large_potion_alone_is_not_drunk_when_little_is_missing() -> void:
	var world := _world()
	world.inventory.add(OeCombatRules.POTION_ITEM, 1, 1)
	world.player.health = world.player.max_health - 10
	var events := world.apply(WorldCommand.Kind.DRINK)
	assert_true(WorldEvent.Kind.NO_POTIONS in W.kinds(events), "as the original's quick drink")
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, 1), 1)


func test_full_health_refuses_and_keeps_the_potion() -> void:
	var world := _world()
	world.inventory.add(OeCombatRules.POTION_ITEM, 0, 1)
	var events := world.apply(WorldCommand.Kind.DRINK)
	assert_true(WorldEvent.Kind.HEALTH_FULL in W.kinds(events))
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, 0), 1)


func test_strafing_steps_sideways_and_keeps_the_facing() -> void:
	var world := _world()
	world.apply(WorldCommand.Kind.STRAFE_RIGHT)
	assert_eq(world.player_tile, Vector2i(6, 5))
	assert_eq(world.player_facing, GridDir.NORTH)
	world.apply(WorldCommand.Kind.STRAFE_LEFT)
	world.apply(WorldCommand.Kind.STRAFE_LEFT)
	assert_eq(world.player_tile, Vector2i(4, 5))


func test_passing_the_turn_says_so() -> void:
	var world := _world()
	assert_true(WorldEvent.Kind.TURN_PASSED in W.kinds(world.apply(WorldCommand.Kind.PASS_TURN)))
	assert_eq(world.player_tile, Vector2i(5, 5))


func test_strength_lasts_30_turns_after_drinking() -> void:
	var world := _world()
	world.inventory.add(OeCombatRules.POTION_ITEM, 2, 1)
	world.apply(WorldCommand.Kind.DRINK_SELECTED)
	assert_eq(world.player.strength_now(), world.player.strength + 10)
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, 2), 0)
	for i in 29:
		world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.player.strength_bonus, 10, "29 turns on")
	world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.player.strength_bonus, 0, "worn off")


func test_a_second_dose_adds_less_and_four_is_the_limit() -> void:
	var fighter := Fighter.new()
	assert_true(OePotions.add_effect(fighter, 8, 10, 30))
	assert_true(OePotions.add_effect(fighter, 8, 10, 30))
	assert_eq(fighter.strength_bonus, 16, "10, then 10 - round(10 * 2 / 5)")
	assert_true(OePotions.add_effect(fighter, 8, 10, 30))
	assert_true(OePotions.add_effect(fighter, 8, 10, 30))
	assert_eq(fighter.strength_bonus, 22, "+4, +2")
	assert_false(OePotions.add_effect(fighter, 8, 10, 30), "a fifth dose")


func test_elven_ale_heals_and_trades_accuracy_for_strength_and_defense() -> void:
	var world := _world()
	world.inventory.add(OeCombatRules.POTION_ITEM, 16, 1)
	world.player.health = 50
	world.apply(WorldCommand.Kind.DRINK_SELECTED)
	assert_eq(world.player.health, 70)
	assert_eq(world.player.strength_bonus, 5)
	assert_eq(world.player.defense_bonus, 5)
	assert_eq(world.player.accuracy_bonus, -7)


func test_the_list_cycles_through_carried_potions() -> void:
	var world := _world()
	world.inventory.add(OeCombatRules.POTION_ITEM, 0, 1)
	world.inventory.add(OeCombatRules.POTION_ITEM, 2, 1)
	var rules := world.turn_rules as OeCombatRules
	assert_eq(rules.selected_potion(world), 0)
	world.apply(WorldCommand.Kind.NEXT_POTION)
	assert_eq(rules.selected_potion(world), 2)
	world.apply(WorldCommand.Kind.PREVIOUS_POTION)
	world.apply(WorldCommand.Kind.PREVIOUS_POTION)
	assert_eq(rules.selected_potion(world), rules.list_entries(world)[-1], "wraps (to the pouch)")


func _with_haste_and_remedy(world: GridWorld) -> void:
	var items := (world.turn_rules as OeCombatRules).items
	items.haste = PackedInt32Array([4, 20])
	items.remedy = PackedInt32Array([3, 5, 10])


func test_haste_lasts_20_turns_costs_no_turn_and_is_refused_while_running() -> void:
	var world := _world()
	_with_haste_and_remedy(world)
	world.inventory.add(OeCombatRules.POTION_ITEM, OePotions.HASTE_POTION, 2)
	world.apply(WorldCommand.Kind.DRINK_SELECTED)
	assert_eq(world.player.effects[OePotions.HASTE * 3], 20, "no turn passed, so not counted down")
	assert_true(OePotions.is_hasted(world.player))
	var events := world.apply(WorldCommand.Kind.DRINK_SELECTED)
	assert_true(WorldEvent.Kind.NO_EFFECT in W.kinds(events))
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, OePotions.HASTE_POTION), 1)


func test_remedy_cures_ale_poison_and_weakness_then_protects() -> void:
	var world := _world()
	_with_haste_and_remedy(world)
	world.inventory.add(OeCombatRules.POTION_ITEM, OePotions.REMEDY_POTION, 2)
	OePotions.add_effect(world.player, OePotions.ALE, 5, 15)
	OePotions.add_effect(world.player, OePotions.POISON, -6, 5)
	OePotions.add_effect(world.player, OePotions.WEAKNESS, -5, 5)
	world.apply(WorldCommand.Kind.DRINK_SELECTED)
	for kind: int in [OePotions.ALE, OePotions.POISON, OePotions.WEAKNESS]:
		assert_eq(world.player.effects[kind * 3], 0, "kind %d cleared" % kind)
	assert_eq(world.player.strength_bonus, 0)
	assert_eq(world.player.effects[3 * 3], 5, "protected: 5 + 1 turns, one already passed")
	world.player.effects[3 * 3] = 11
	var events := world.apply(WorldCommand.Kind.DRINK_SELECTED)
	assert_true(WorldEvent.Kind.NO_EFFECT in W.kinds(events), "refused with more than 10 turns of protection")
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, OePotions.REMEDY_POTION), 1)


func test_ales_raise_the_drink_level_until_they_wear_off() -> void:
	var world := _world()
	world.inventory.add(OeCombatRules.POTION_ITEM, 16, 2)
	assert_true(OePotions.drink(world, (world.turn_rules as OeCombatRules).items, 16))
	assert_true(OePotions.drink(world, (world.turn_rules as OeCombatRules).items, 16))
	assert_eq(world.player.drink_level, 20)
	for i in 15:
		OePotions.tick(world.player)
	assert_eq(world.player.drink_level, 20, "the ale's last turn")
	OePotions.tick(world.player)
	assert_eq(world.player.drink_level, 0)


func test_a_second_poisoning_resets_the_turns_only() -> void:
	var player := OeCombatRules.new_player()
	var poison := ItemRuleData.AttackEffect.new()
	poison.kind = 1
	poison.amount = -6
	poison.turns = 5
	poison.refresh_turns = 5
	poison.notice = 108
	poison.resisted = 107
	assert_eq(OePotions.afflict(player, poison, 3), 108)
	player.effects[1 * 3] = 2
	assert_eq(OePotions.afflict(player, poison, 3), 108)
	assert_eq(Array(player.effects.slice(3, 6)), [5, -6, 1])
	assert_eq(OePotions.poison_damage(player), 6)


func _drink(world: GridWorld, index: int) -> Array[WorldEvent]:
	world.inventory.add(OeCombatRules.POTION_ITEM, index, 1)
	var rules := world.turn_rules as OeCombatRules
	while rules.selected_potion(world) != index:
		world.apply(WorldCommand.Kind.NEXT_POTION)
	return world.apply(WorldCommand.Kind.DRINK_SELECTED)


func test_trolls_blood_heals_its_amount_each_turn() -> void:
	var world := _world()
	world.player.health = 50
	_drink(world, OePotions.TROLLS_BLOOD)
	assert_eq(world.player.health, 55, "the drinking turn ends with a heal")
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.player.health, 60)
	assert_true(WorldEvent.Kind.HEALED in W.kinds(events))


func test_champions_brew_at_full_health_still_adds_its_three_bonuses() -> void:
	var world := _world()
	_drink(world, 8)
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, 8), 0, "drunk")
	assert_eq([world.player.accuracy_bonus, world.player.strength_bonus, world.player.defense_bonus], [15, 15, 15])


func test_avoidance_turns_four_attacks_into_misses() -> void:
	var player := OeCombatRules.new_player()
	var items := (_world().turn_rules as OeCombatRules).items
	OePotions.add_effect(player, 2, 4, 30)
	for i in 4:
		assert_true(OePotions.avoid(player, items), "attack %d" % i)
	assert_false(OePotions.avoid(player, items), "the fifth lands")
	assert_false(OePotions.running(player, 2), "ended with the last charge")


func test_parasitic_brew_heals_half_the_damage_rounded_up() -> void:
	var world := _world()
	_drink(world, OePotions.PARASITIC)
	world.player.health = 50
	var items := (world.turn_rules as OeCombatRules).items
	assert_eq(OePotions.parasitic_heal(world, items, 13), 7)
	assert_eq(world.player.health, 57)


func test_parasitic_brew_is_refused_while_it_runs() -> void:
	var world := _world()
	_drink(world, OePotions.PARASITIC)
	var events := _drink(world, OePotions.PARASITIC)
	assert_true(WorldEvent.Kind.NO_EFFECT in W.kinds(events))
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, OePotions.PARASITIC), 1, "kept")
