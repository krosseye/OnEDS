extends GutTest
## Pickups, drops and loot.

const W := preload("res://test/fixtures/worlds.gd")


func _rules() -> ItemRuleData:
	var rules := ItemRuleData.new()
	rules.food_heal = { 1: 20, 0: 40 }
	var coins := ItemRuleData.Drop.new()
	coins.kind = ItemRuleData.Drop.Kind.COINS
	coins.none_below = 51
	coins.coin_base = PackedInt32Array([2, 4, 8])
	coins.coin_sprite = 114
	rules.drops[1] = coins
	return rules


func _item(at: Vector2, kind: int, parameter: int) -> LevelThing:
	var thing := LevelThing.make(at, 100 + kind, 0)
	thing.category = ThingCategory.Kind.ITEM
	thing.item_key = LevelData.item_key(kind, parameter)
	return thing


## Player at (2, 2) facing east; `things` on the level.
func _world(things: Array[LevelThing], scripts: Array[TileScript] = []) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.EAST
	level.things = things
	level.scripts = scripts
	var world := GridWorld.new(level, null, 1)
	var combat := OeCombatRules.new({ })
	combat.items = _rules()
	world.turn_rules = combat
	world.player = OeCombatRules.new_player()
	return world


func test_coins_from_the_tile_loot_entry() -> void:
	var loot := ScriptCommand.new()
	loot.op = OeItemRules.LOOT_ENTRY
	loot.arg = 4 | (9 << 8)
	var world := _world([_item(Vector2(3.5, 2.5), 4, 1)], [TileScript.make(Vector2i(3, 2), [loot])])
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player.gold, 9)
	assert_true(world.is_thing_hidden(0))
	assert_has(W.kinds(events), WorldEvent.Kind.ITEM_PICKED)


func test_food_heals_up_to_the_maximum() -> void:
	var world := _world([_item(Vector2(3.5, 2.5), 5, 1)])
	world.player.health = 85
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player.health, 100, "20 capped at the maximum")
	assert_true(world.is_thing_hidden(0))


func test_food_stays_at_full_health() -> void:
	var world := _world([_item(Vector2(3.5, 2.5), 5, 1)])
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_has(W.kinds(events), WorldEvent.Kind.HEALTH_FULL)
	assert_false(world.is_thing_hidden(0))


func test_other_items_go_to_the_inventory() -> void:
	var world := _world([_item(Vector2(3.5, 2.5), 0, 0)])
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.inventory.count(0, 0), 1)
	assert_true(world.is_thing_hidden(0))


func test_a_potion_stays_when_its_slot_is_full() -> void:
	var world := _world([_item(Vector2(3.5, 2.5), 0, 0)])
	world.inventory.add(0, 0, OeItemRules.CARRY_LIMIT)
	var events := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.inventory.count(0, 0), OeItemRules.CARRY_LIMIT)
	assert_false(world.is_thing_hidden(0), "left on the floor")
	assert_eq(W.values(events, WorldEvent.Kind.ITEM_REFUSED), [0])
	assert_does_not_have(W.kinds(events), WorldEvent.Kind.ITEM_PICKED)


func test_a_chests_potion_to_a_full_slot_is_listed_and_refused() -> void:
	var chest := LevelThing.make(Vector2(3.5, 2.5), 50, 0)
	chest.category = ThingCategory.Kind.BREAKABLE
	var loot: Array[ScriptCommand] = [
		ScriptCommand.make(OeItemRules.LOOT_ENTRY, 0x010000, 0),
		ScriptCommand.make(OeItemRules.LOOT_ENTRY, 0x020200, 0),
	]
	var world := _world([chest], [TileScript.make(Vector2i(3, 2), loot)])
	world.inventory.add(0, 0, OeItemRules.CARRY_LIMIT)
	world.inventory.add(0, 2, OeItemRules.CARRY_LIMIT)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(
		W.values(events, WorldEvent.Kind.ITEM_GIVEN),
		[LevelData.item_key(0, 0), LevelData.item_key(0, 2)],
		"both listed",
	)
	var refused := events.filter(
		func(e: WorldEvent) -> bool:
			return e.kind == WorldEvent.Kind.ITEM_REFUSED,
	)
	assert_eq(
		refused.map(
			func(e: WorldEvent) -> int:
				return e.detail,
		),
		[LevelData.item_key(0, 0)],
		"only the single one",
	)
	assert_eq(refused[0].value, -1, "no thing is left behind")
	assert_eq(world.inventory.count(0, 0), OeItemRules.CARRY_LIMIT)


func test_pickup_cues_follow_successful_pickups_and_meals() -> void:
	var world := _world([_item(Vector2(3.5, 2.5), 5, 1), _item(Vector2(4.5, 2.5), 0, 0)])
	var cues := SoundCueData.new()
	cues.pickups_by_kind = { 5: 84 }
	cues.pickups_by_key = { LevelData.item_key(0, 0): 85 }
	(world.turn_rules as OeCombatRules).sounds = cues
	assert_does_not_have(W.kinds(world.apply(WorldCommand.Kind.MOVE_FORWARD)), WorldEvent.Kind.SOUND)
	world.player.health = 80
	world.apply(WorldCommand.Kind.MOVE_BACK)
	var meal := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	var pickup := world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(W.values(meal, WorldEvent.Kind.SOUND), [84])
	assert_eq(W.values(pickup, WorldEvent.Kind.SOUND), [85])


func test_a_drop_carries_its_coins() -> void:
	var monster := W.monster(Vector2(3.5, 2.5), CombatStats.make(20, 17, 5, 25), 20)
	monster.stats.family = 1
	monster.stats.tier = 0
	var world := _world([monster])
	var pile := _item(Vector2.ZERO, 4, 0)
	pile.sprite = 114
	world.level.drop_templates[114] = pile
	var dropped := 0
	for seed_value in 20:
		world.rng.seed = seed_value
		var before := world.level.things.size()
		OeItemRules.drop(world, (world.turn_rules as OeCombatRules).items, 0)
		if world.level.things.size() > before:
			var coins := world.level.things[-1]
			assert_between(coins.amount, 2, 5, "tier 0: 2-5 coins")
			assert_eq(Vector2(coins.position), Vector2(3.5, 2.5))
			dropped += 1
	assert_between(dropped, 10, 20, "about 80% drop")
	world.stolen_gold = 70
	world.set_monster_flags(0, OeItemRules.THIEF_FLAG)
	OeItemRules.drop(world, (world.turn_rules as OeCombatRules).items, 0)
	assert_eq(world.level.things[-1].amount, 70, "a thief drops what was stolen")
	assert_eq(world.stolen_gold, 0)


func test_immediate_decoding() -> void:
	assert_eq(DsItemRules.immediate(0xE3A01014, DsItemRules.MOV), 0x14, "mov r1, #0x14")
	assert_eq(DsItemRules.immediate(0xE3500033, DsItemRules.CMP), 0x33, "cmp r0, #0x33")
	assert_eq(DsItemRules.immediate(0xE2803008, DsItemRules.ADD), 8, "add r3, r0, #8")
	assert_eq(DsItemRules.immediate(0xE3A01014, DsItemRules.CMP), -1, "wrong opcode")


func test_breaking_a_chest_gives_its_loot() -> void:
	var chest := LevelThing.make(Vector2(3.5, 2.5), 50, 0)
	chest.category = ThingCategory.Kind.BREAKABLE
	var loot: Array[ScriptCommand] = [
		ScriptCommand.make(OeItemRules.LOOT_ENTRY, 0x010200, 0),
		ScriptCommand.make(OeItemRules.LOOT_ENTRY, 0x010000, 0),
		ScriptCommand.make(OeItemRules.LOOT_ENTRY, 0x0A04, 0),
	]
	var world := _world([chest], [TileScript.make(Vector2i(3, 2), loot)])
	var cues := SoundCueData.new()
	cues.weapon_attacks[OeCombatRules.SWORD] = 83
	cues.weapon_breaks[OeCombatRules.SWORD] = 86
	(world.turn_rules as OeCombatRules).sounds = cues
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.SOUND), [86])
	assert_eq(world.inventory.count(0, 2), 1)
	assert_eq(world.inventory.count(0, 0), 1)
	assert_eq(world.player.gold, 10)
	assert_true(world.is_thing_hidden(0), "the chest is gone")
	assert_eq(world.items_at(Vector2i(3, 2)), [] as Array[int], "nothing on the floor")
