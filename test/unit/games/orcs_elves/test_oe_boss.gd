extends GutTest
## Bosses: kept alive, fleeing and their death scripts, on a small made-up level: the player at
## (2, 2) facing east, a boss at (3, 2).

const Op := OeScriptHandler.Op
const FLEE_FAMILY := 18
const FLEE_NOTICE := 139
const W := preload("res://test/fixtures/worlds.gd")


func _world(flags := 0, health := 200, family := FLEE_FAMILY) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	level.start_facing = GridDir.EAST
	var boss := W.monster(Vector2(3.5, 2.5), CombatStats.make(health, 0, 30, 30))
	boss.stats.family = family
	boss.stats.attacks = PackedInt32Array([1])
	level.things.append(boss)
	# The flee script, for state 1 only: set the boss's health to 200 (op 68, stat 0).
	var commands: Array[ScriptCommand] = [
		ScriptCommand.make(Op.MONSTER_STAT, (0 << 21) | 200, ScriptTrigger.USE_ANY, 2)
	]
	level.scripts.append(TileScript.make(Vector2i(0, 1), commands, 0, false))
	# The death script, state 0: show hidden thing 1.
	var hidden := LevelThing.make(Vector2(5.5, 5.5), 21, 0)
	hidden.starts_hidden = true
	level.things.append(hidden)
	var shows: Array[ScriptCommand] = [ScriptCommand.make(Op.SHOW, 1, ScriptTrigger.USE_ANY)]
	level.scripts.append(TileScript.make(Vector2i(0, 2), shows, 0, false))
	var world := GridWorld.new(level, OeScriptHandler.new(), 1)
	var sword := AttackRecord.new()
	sword.number = 1
	sword.min_damage = 60
	sword.max_damage = 60
	sword.hit_value = 1000
	sword.min_range = 0
	sword.max_range = 1
	var rules := OeCombatRules.new({ 1: sword })
	rules.items = ItemRuleData.new()
	rules.items.flee_family = FLEE_FAMILY
	rules.items.flee_notice = FLEE_NOTICE
	rules.items.flee_tile_y = 1
	rules.items.boss_death_families = 0x3F0000
	rules.items.boss_death_tile_y = 2
	world.turn_rules = rules
	world.player = OeCombatRules.new_player()
	world.player.max_health = 10000
	world.player.health = 10000
	world.player.weapon = 1
	world.inventory = Inventory.new()
	world.inventory.add(OeCombatRules.WEAPON_ITEM, 1, 1)
	world.set_monster_flags(0, flags)
	return world


func _hit(world: GridWorld) -> Array[WorldEvent]:
	return world.apply(WorldCommand.Kind.USE)


func test_an_unkillable_monster_keeps_one_health() -> void:
	var world := _world(OeCombatRules.UNKILLABLE, 30, 3)
	_hit(world)
	assert_eq(world.fighter(0).health, 1)
	assert_true(world.is_living_monster(0))


func test_below_half_the_boss_flees_once() -> void:
	# At 110 any blow (60, or 120 on a critical, kept at 1 by flag 0x800) leaves her below half.
	var world := _world(OeCombatRules.UNKILLABLE, 110)
	var messages := W.of_kind(_hit(world), WorldEvent.Kind.THING_MESSAGE)
	assert_eq(messages.size(), 1, "one notice")
	assert_eq(messages[0].value, FLEE_NOTICE)
	assert_eq(messages[0].detail, 0, "names the boss")
	assert_eq(world.fighter(0).health, 200, "the state-1 script ran")
	var later: Array = []
	for i in 3:
		later += W.of_kind(_hit(world), WorldEvent.Kind.THING_MESSAGE)
	assert_eq(later.size(), 0, "only the first time")


func test_the_tile_runs_in_the_state_given() -> void:
	var world := _world()
	world.fighter(0).health = 50
	world.run_tile_in_state(Vector2i(0, 1), 0)
	assert_eq(world.fighter(0).health, 50, "state 0: the state-1 command does not run")
	world.run_tile_in_state(Vector2i(0, 1), 1)
	assert_eq(world.fighter(0).health, 200)


func test_sleep_and_sleep_all() -> void:
	var world := _world()
	world.wake_monster(0, Vector2i(3, 2))
	OeScriptHandler.new().execute(ScriptCommand.make(Op.SLEEP_MONSTER, 0, ScriptTrigger.USE_ANY), Vector2i(0, 0), world)
	assert_false(world.is_awake(0))
	world.wake_monster(0, Vector2i(3, 2))
	OeScriptHandler.new().execute(ScriptCommand.make(Op.SLEEP_ALL, 0, ScriptTrigger.USE_ANY), Vector2i(0, 0), world)
	assert_eq(world.awake_monsters().size(), 0)


func test_a_boss_family_death_runs_tile_0_2() -> void:
	var world := _world(0, 30)
	(world.turn_rules as OeCombatRules).items.flee_family = -1 # phase 2: the flee is spent
	assert_true(world.is_thing_hidden(1))
	_hit(world)
	assert_false(world.is_living_monster(0))
	assert_false(world.is_thing_hidden(1), "the state-0 script ran")


func test_other_families_do_not() -> void:
	var world := _world(0, 30, 3)
	_hit(world)
	assert_false(world.is_living_monster(0))
	assert_true(world.is_thing_hidden(1))
