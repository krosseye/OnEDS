extends GutTest
## The pause menu's Status counters.

const MenuRows := preload("res://presentation/text/menu_rows.gd")
const W := preload("res://test/fixtures/worlds.gd")


func _world() -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	var world := GridWorld.new(level, null, 1)
	world.turn_rules = OeCombatRules.new({ })
	world.player = OeCombatRules.new_player()
	return world


func test_turns_and_time_are_counted() -> void:
	var world := _world()
	world.apply(WorldCommand.Kind.PASS_TURN)
	world.apply(WorldCommand.Kind.PASS_TURN)
	world.apply(WorldCommand.Kind.TURN_LEFT) # a turn on the spot takes no game turn
	assert_eq(world.player.turns, 2)
	var clock := WorldClock.new(world)
	for frame in 60:
		clock.feed(1.0 / 60.0) # frame by frame, as the game feeds it
	assert_almost_eq(world.player.play_ms, 1000, WorldClock.TICK_MS)


func test_a_restart_keeps_the_totals() -> void:
	var restarted := OeCombatRules.new_player()
	var now := OeCombatRules.new_player()
	now.turns = 40
	now.deaths = 1
	restarted.take_totals(now)
	assert_eq([restarted.turns, restarted.deaths], [40, 1])


func test_status_lists_this_level_against_its_entry_and_the_totals() -> void:
	var world := _world()
	var entered := world.player.copy()
	world.player.turns = 30
	world.player.play_ms = 3_725_000
	world.player.deaths = 2
	world.player.gold_found = 90
	entered.turns = 10
	entered.play_ms = 3_600_000
	var rows := MenuRows.status_rows(world, entered, 0, ItemRuleData.new())
	var by_label := { }
	var section := ""
	for row: Array in rows:
		if row.size() == 1:
			section = row[0]
		else:
			by_label[section + " " + row[0]] = row[1]
	assert_eq(by_label["THIS LEVEL Time:"], "0:02:05")
	assert_eq(by_label["THIS LEVEL Turns:"], "20")
	assert_eq(by_label["OVERALL Time:"], "1:02:05")
	assert_eq(by_label["OVERALL Turns:"], "30")
	assert_eq(by_label["OVERALL Deaths:"], "2")
	assert_eq(by_label["OVERALL Total Gold:"], "90")


func test_this_level_adds_earlier_visits_but_not_time_elsewhere() -> void:
	var world := _world()
	world.level_totals = Vector3i(363_000, 179, 178) # m02 before the m01 round trip (DS)
	var entered := world.player.copy()
	entered.play_ms = 529_000
	world.player.play_ms = 539_000
	world.player.turns = 2
	var rows := MenuRows.completion_rows(world, entered)
	assert_eq(rows[1], ["Time:", "0:06:13"])
	assert_eq(rows[4], ["Turns:", "181"])
	assert_eq(rows[5], ["XP Gained:", "178"])
	var restored := world.copy_level_state()
	assert_eq(restored.level_totals, world.level_totals)


func test_completion_counts_secrets_and_living_hidden_monsters() -> void:
	const Op := OeScriptHandler.Op
	var level := LevelData.new()
	level.scripts = [
		TileScript.make(
			Vector2i.ZERO,
			[
				ScriptCommand.make(Op.SHOW_CORPSE, 0, ScriptTrigger.USE_ANY, 1, true),
				ScriptCommand.make(Op.AWARD_SECRET, 0, ScriptTrigger.USE_ANY, 1, true),
			],
		)
	]
	for x in 3:
		var thing := W.monster(Vector2(x + 0.5, 0.5), CombatStats.new(), 1)
		thing.stats.health = 10
		thing.starts_hidden = x == 1
		level.things.append(thing)
	var world := GridWorld.new(level, OeScriptHandler.new())
	world.run_tile_in_state(Vector2i.ZERO, 0)
	world.hurt_monster(2, 10, Vector2i.ZERO)
	var rows := MenuRows.completion_rows(world, world.player.copy())
	assert_eq(rows[2], ["Secrets:", "1/1"])
	assert_eq(rows[3], ["Monsters:", "1/2"])


func test_a_slot_shows_its_date_and_play_time() -> void:
	var saved := { "saved_at": 1_796_400_000, "player": { "play_ms": 3_725_000 } } # 2026-12-04 16:00 UTC
	assert_eq(MenuRows.slot_label("Prison", saved, 60), "Prison  ·  2026-12-04 17:00  ·  1:02:05")


func test_score_matches_the_ds_at_the_prison_arrival() -> void:
	var p := OeCombatRules.new_player()
	p.kills = 3
	p.experience = 24
	assert_eq(OeCombatRules.score(p, 0), 1174) # observed on the DS (Normal)


func test_score_weights() -> void:
	var p := OeCombatRules.new_player()
	p.kills = 2
	p.deaths = 3
	p.kills_cleared = 1 | 1 << 3 # m01, and lava, which is not scored
	p.secrets_cleared = 1 << 1
	p.potion_uses = PackedInt32Array([2, 0, 1])
	# (100 + 2 * 50) * 2 + 100 - 150 - 15
	assert_eq(OeCombatRules.score(p, 1), 335)
	p.deaths = 100
	assert_eq(OeCombatRules.score(p, 0), 0, "never below zero")


func test_grouped_thousands() -> void:
	assert_eq([MenuRows.grouped(0), MenuRows.grouped(1174), MenuRows.grouped(1234567)], ["0", "1,174", "1,234,567"])


func test_status_favourites_and_cleared_lists() -> void:
	var world := _world()
	world.level.item_names = {
		LevelData.item_key(OeCombatRules.WEAPON_ITEM, 1): "Sword",
		LevelData.item_key(OeCombatRules.POTION_ITEM, 0): "Health Potion",
		LevelData.item_key(OeCombatRules.POTION_ITEM, 3): "Strength Potion",
	}
	world.player.weapon_uses = PackedInt32Array([1, 5])
	world.player.potion_uses = PackedInt32Array([9, 0, 0, 2]) # health potions do not count
	world.player.ring_turns = PackedInt32Array([40]) # no ring worn
	world.player.secrets_cleared = 1 << 1
	var rows := MenuRows.status_rows(world, world.player.copy(), 0, ItemRuleData.new())
	var flat := rows.map(
		func(row: Array) -> String:
			return " ".join(row),
	)
	assert_has(flat, "Weapon: Sword")
	assert_has(flat, "Potion: Strength Potion")
	assert_has(flat, "Ring: None")
	var kills := flat.find("100% KILLS")
	assert_eq(flat[kills + 1], "None ")
	var secrets := flat.find("100% SECRETS")
	assert_eq(flat[secrets + 1], "m02 ", "map 1's name (menu row 2) falls back to its id here")


func test_the_hub_has_no_this_level_section() -> void:
	var world := _world()
	world.level.id = "hub"
	var rows := MenuRows.status_rows(world, world.player.copy(), 0, ItemRuleData.new())
	assert_false(
		rows.any(
			func(row: Array) -> bool:
				return row[0] == "THIS LEVEL",
		)
	)
