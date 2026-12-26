extends GutTest

const GameScreen := preload("res://presentation/session/game_screen.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
const MessagePanel := preload("res://presentation/panels/message_panel.gd")
const Screens := preload("res://test/fixtures/screens.gd")
const TUTORIAL_ID := &"journal_shortcut"


func _start(player: Fighter = null) -> GameScreen:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	var world := GridWorld.new(level)
	if player != null:
		world.player = player
	return _play(world)


func _play(world: GridWorld) -> GameScreen:
	var screen := GameScreen.new()
	add_child_autofree(screen)
	screen.start(world)
	return screen


## Plays `moves` and lets the screen take its next frame.
func _moves(screen: GameScreen, moves: String) -> void:
	screen.apply_moves(moves)
	screen._process(0.0)


func _show(screen: GameScreen) -> bool:
	return screen.show_tutorial(TUTORIAL_ID, "Field journal", "Keep route notes in your journal.")


func test_tutorial_pauses_play_until_the_player_continues() -> void:
	GameActions.register_defaults()
	var screen := _start()
	assert_true(_show(screen))
	assert_false(screen.layout.status.visible)
	assert_false(screen.layout.map.visible)

	screen._unhandled_input(Screens.action(GameActions.MOVE_FORWARD))
	screen.apply_moves("FW")
	screen._process(1.0)
	assert_eq(screen.world.player_tile, Vector2i(5, 5))
	assert_eq(screen.world.time_ms, 0)

	var interact := Screens.action(GameActions.INTERACT)
	screen._unhandled_input(interact)
	assert_false(screen.layout.tutorial.visible)
	assert_true(screen.layout.status.visible)
	assert_true(screen.layout.map.visible)
	assert_false(_show(screen))
	screen.apply_moves("F")
	screen._process(1.0)
	assert_eq(screen.world.player_tile, Vector2i(5, 4))
	assert_gt(screen.world.time_ms, 0)


func test_dismissal_carries_to_the_next_level_and_player_copies() -> void:
	var screen := _start()
	assert_true(_show(screen))
	var entry_player := screen.world.player.copy()
	assert_false(_show(screen), "Only one tutorial can be open")
	screen.layout.tutorial.dismiss()

	assert_false(_show(_start(screen.world.player)))
	assert_false(_show(_start(screen.world.player.copy())))
	assert_true(_show(_start(entry_player)), "A snapshot from before dismissal has not seen it")
	assert_true(_show(_start()), "A new player has not seen it")


func _item_world(
	things: Array[LevelThing],
	scripts: Array[TileScript] = [],
	walls: PackedVector4Array = [],
) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.strings = PackedStringArray(["", "The path is clear."])
	level.things = things
	level.scripts = scripts
	for wall in walls:
		level.add_wall(Vector2(wall.x, wall.y), Vector2(wall.z, wall.w))
	var world := GridWorld.new(level, OeScriptHandler.new())
	var combat := OeCombatRules.new()
	combat.items = ItemRuleData.new()
	combat.items.potion_heal = { 0: 10, 1: 20 }
	world.turn_rules = combat
	world.player = OeCombatRules.new_player()
	return world


func _floor_potion(y: int, parameter: int) -> LevelThing:
	var thing := LevelThing.make(Vector2(5.5, y + 0.5), 1, 0)
	thing.category = ThingCategory.Kind.ITEM
	thing.item_key = LevelData.item_key(OeCombatRules.POTION_ITEM, parameter)
	thing.name = "Practice tonic"
	return thing


func test_stone_pickup_offers_help_then_wand_dialogue_once() -> void:
	var stone := LevelThing.make(Vector2(5.5, 4.5), 1, 0)
	stone.category = ThingCategory.Kind.ITEM
	stone.item_key = GameScreen.STONE_KEY
	var world := _item_world([stone])
	world.level.id = "m02"
	world.level.item_names[stone.item_key] = "Practice gem"
	world.level.code_strings.resize(GameScreen.GEM_HELP_PAGE + 1)
	world.level.code_strings[GameScreen.GEM_HELP_PAGE] = "%1|Inspect %2.|"
	world.level.strings.resize(GameScreen.STONE_HINT + 1)
	world.level.strings[GameScreen.STONE_HINT] = "The next room is open."
	var screen := _play(world)
	_moves(screen, "F")
	assert_true(screen.layout.tutorial.visible)
	assert_eq(screen.layout.tutorial._title.text, "Practice gem")
	assert_eq(screen.layout.tutorial._body.text, "Inspect Practice gem.")
	assert_false(screen.layout.dialogue.is_open())
	screen.layout.tutorial.dismiss()
	assert_true(screen.layout.dialogue.is_open())
	assert_true(screen.layout.dialogue.wand_spoke)
	assert_true(GameScreen.STONE_HELP in world.player.seen_tutorials)


func test_first_pickup_of_each_item_waits_for_dialogue_and_opens_its_page_once() -> void:
	var talk := ScriptCommand.make(OeScriptHandler.Op.DIALOG, 1 << 16, ScriptTrigger.enter(GridDir.NORTH))
	var script := TileScript.make(Vector2i(5, 3), [talk])
	var world := _item_world(
		[_floor_potion(4, 90), _floor_potion(3, 0), _floor_potion(2, 1), _floor_potion(1, 0)],
		[script],
	)
	_describe(world, 0, "Small tonic", "Re-stores health.")
	_describe(world, 1, "Large tonic", "Re-stores more.")
	var screen := _play(world)

	_moves(screen, "F")
	assert_false(screen.layout.tutorial.visible, "An item without a description has no page")
	_moves(screen, "F")
	assert_true(screen.layout.dialogue.is_open())
	assert_false(screen.layout.tutorial.visible)
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, 0), 1)

	_moves(screen, "N")
	assert_false(screen.layout.dialogue.is_open())
	assert_true(screen.layout.tutorial.visible)
	assert_eq(screen.layout.tutorial._title.text, "Small tonic")
	assert_string_starts_with(screen.layout.tutorial._body.text, "Restores health.")
	screen.layout.tutorial.dismiss()
	_moves(screen, "F")
	assert_true(screen.layout.tutorial.visible, "Each potion has its own page")
	assert_eq(screen.layout.tutorial._title.text, "Large tonic")
	screen.layout.tutorial.dismiss()
	_moves(screen, "F")
	assert_false(screen.layout.tutorial.visible, "A second Small tonic has no page")


func test_item_pages_skip_the_wand_and_most_ammunition() -> void:
	var screen := _start()
	for key: int in [
		LevelData.item_key(OeCombatRules.WEAPON_ITEM, 0),
		LevelData.item_key(OeCombatRules.AMMO_ITEM, 2),
		LevelData.item_key(OeItemRules.FOOD, 1),
		GameScreen.STONE_KEY,
	]:
		screen._queue_item_help(key)
	assert_eq(screen.world.player.pending_tutorials.size(), 0)
	screen._queue_item_help(LevelData.item_key(OeCombatRules.AMMO_ITEM, GameScreen.PAGE_AMMO))
	screen._queue_item_help(LevelData.item_key(OeItemRules.ARMOUR, 1))
	assert_eq(
		screen.world.player.pending_tutorials,
		[
			StringName(
				GameScreen.ITEM_HELP + str(LevelData.item_key(OeCombatRules.WEAPON_ITEM, GameScreen.PAGE_AMMO_WEAPON))
			),
			StringName(GameScreen.ITEM_HELP + str(LevelData.item_key(OeItemRules.ARMOUR, 1))),
		],
	)


func test_chest_loot_opens_a_page_per_new_item_in_entry_order() -> void:
	var chest := LevelThing.make(Vector2(5.5, 4.5), 1, 0)
	chest.category = ThingCategory.Kind.BREAKABLE
	var loot: Array[ScriptCommand] = [
		ScriptCommand.make(OeItemRules.LOOT_ENTRY, OeCombatRules.POTION_ITEM | (1 << 16), 0),
		ScriptCommand.make(OeItemRules.LOOT_ENTRY, OeCombatRules.POTION_ITEM | (1 << 8) | (1 << 16), 0),
	]
	var world := _item_world([chest], [TileScript.make(Vector2i(5, 4), loot)])
	_describe(world, 0, "Small tonic", "Re-stores health.")
	_describe(world, 1, "Large tonic", "Re-stores more.")
	var screen := _play(world)

	_moves(screen, "U")
	assert_true(world.is_thing_hidden(0))
	assert_true(screen.layout.tutorial.visible)
	assert_eq(screen.layout.tutorial._title.text, "Small tonic")
	await wait_seconds(MessagePanel.BLOW_DELAY_S + 0.1)
	assert_string_contains(
		screen.layout.message.text,
		"-1x Small tonic
-1x Large tonic",
	)
	screen.layout.tutorial.dismiss()
	screen._process(0.0)
	assert_eq(screen.layout.tutorial._title.text, "Large tonic")
	screen.layout.tutorial.dismiss()
	screen._process(0.0)
	assert_false(screen.layout.tutorial.visible)


func _describe(world: GridWorld, index: int, thing_name: String, description: String) -> void:
	var key := LevelData.item_key(OeCombatRules.POTION_ITEM, index)
	world.level.item_names[key] = thing_name
	world.level.item_long_names[key] = thing_name
	world.level.item_descriptions[key] = description


func test_food_help_opens_after_eating_and_a_full_health_visit_leaves_food() -> void:
	var food := _floor_potion(4, 1)
	food.item_key = LevelData.item_key(OeItemRules.FOOD, 1)
	food.name = "Trail ration"
	var world := _item_world([food])
	world.level.code_strings.resize(GameScreen.FOOD_PAGE + 1)
	world.level.code_strings[GameScreen.FOOD_PAGE] = "Trail ra-tions|A meal restores health."
	var rules := world.turn_rules as OeCombatRules
	rules.items.food_heal[1] = 20
	world.inventory.add(OeCombatRules.POTION_ITEM, 0, 1)
	world.player.health = 90
	var screen := _play(world)
	_moves(screen, "H")
	assert_eq(world.player.health, 100)
	assert_false(screen.layout.tutorial.visible, "Healing with a potion is not eating")

	_moves(screen, "F")
	assert_false(world.is_thing_hidden(0))
	assert_false(screen.layout.tutorial.visible)
	assert_string_contains(screen.layout.message.text, "Come back for the food")

	world.player.health = 90
	_moves(screen, "BF")
	assert_eq(world.player.health, 100)
	assert_true(world.is_thing_hidden(0))
	assert_true(screen.layout.tutorial.visible)
	assert_eq(screen.layout.tutorial._title.text, "Trail rations")
	assert_eq(screen.layout.tutorial._body.text, "A meal restores health.")


func test_gold_and_note_guides_wait_for_dialogue_and_keep_separate_flags() -> void:
	var coins := LevelThing.make(Vector2(5.5, 4.5), 1, 0)
	coins.category = ThingCategory.Kind.ITEM
	coins.item_key = LevelData.item_key(OeItemRules.COINS, 0)
	coins.amount = 4
	var enter := ScriptTrigger.enter(GridDir.NORTH)
	var talk := ScriptCommand.make(OeScriptHandler.Op.DIALOG, 1 << 16, enter)
	var note := ScriptCommand.make(OeScriptHandler.Op.NOTE, 1, enter)
	var world := _item_world([coins], [TileScript.make(Vector2i(5, 4), [talk, note])])
	world.level.code_strings.resize(GameScreen.NOTE_PAGE + 1)
	world.level.code_strings[GameScreen.GOLD_PAGE] = "Coins|Save them for supplies. Some enemies carry them."
	world.level.code_strings[GameScreen.NOTE_PAGE] = "Journal|You made a note. Open it from the belt."
	var screen := _play(world)
	_moves(screen, "F")
	assert_true(screen.layout.dialogue.is_open())
	assert_false(screen.layout.tutorial.visible)
	_moves(screen, "N")
	assert_eq(screen.layout.tutorial._title.text, "Coins")
	assert_eq(screen.layout.tutorial._body.text, "Save them for supplies. Some enemies carry them.")
	screen.layout.tutorial.dismiss()
	screen._process(0.0)
	assert_eq(screen.layout.tutorial._title.text, "Journal")
	assert_string_contains(screen.layout.tutorial._body.text, "Press J")
	screen.layout.tutorial.dismiss()
	assert_eq(world.player.copy().seen_tutorials, [GameScreen.GOLD_HELP, GameScreen.NOTE_HELP])


func test_rune_help_has_a_separate_follow_up_on_refacing_the_lock() -> void:
	var code := ScriptCommand.make(OeScriptHandler.Op.CODE, 1, ScriptTrigger.USE_ANY)
	var tile := Vector2i(5, 4)
	var world := _item_world([], [TileScript.make(tile, [code])])
	world.level.strings[1] = "1234"
	world.level.code_strings = [
		"",
		"",
		"Rune gate|Pick the symbols. Use the original controls. Search the archives.",
		"Rune clues|Check the village.",
	]
	var screen := _play(world)
	screen._process(0.0)
	assert_eq(screen.layout.tutorial._title.text, "Rune gate")
	assert_string_contains(screen.layout.tutorial._body.text, "Search the archives.")
	assert_true(world.code_prompt.is_empty())
	screen.layout.tutorial.dismiss()
	screen._process(0.0)
	assert_false(screen.layout.tutorial.visible)
	_moves(screen, "UC")
	assert_false(screen.layout.tutorial.visible, "Cancelling the prompt keeps the same target")
	world.scripts.set_state(tile, 1)
	_moves(screen, "L")
	_moves(screen, "R")
	assert_eq(screen.layout.tutorial._title.text, "Rune clues")
	screen.layout.tutorial.dismiss()
	screen._process(0.0)
	assert_false(screen.layout.tutorial.visible)


func test_talk_and_door_guides_follow_the_adjacent_target() -> void:
	var speaker := LevelThing.make(Vector2(5.5, 4.5), 1, 0)
	speaker.category = ThingCategory.Kind.CHARACTER
	var talk := ScriptCommand.make(OeScriptHandler.Op.DIALOG, 1 << 16, ScriptTrigger.USE_ANY)
	var world := _item_world([speaker], [TileScript.make(Vector2i(5, 4), [talk])])
	world.level.doors.append(LevelDoor.make(Vector2(6.5, 5), Vector2(6.5, 6), 7))
	world = GridWorld.new(world.level, OeScriptHandler.new())
	world.level.code_strings.resize(GameScreen.DOOR_PAGE + 1)
	world.level.code_strings[GameScreen.TALK_PAGE] = "Speak-ing|Use the original controls."
	world.level.code_strings[GameScreen.DOOR_PAGE] = "Gates|Use the original controls. Find the key for a locked gate."
	var screen := _play(world)
	screen._process(0.0)
	assert_eq(screen.layout.tutorial._title.text, "Speaking")
	screen.layout.tutorial.dismiss()
	_moves(screen, "R")
	assert_eq(screen.layout.tutorial._title.text, "Gates")
	assert_string_contains(screen.layout.tutorial._body.text, "Find the key for a locked gate.")


func _breakable_world(subtype: int, walls: PackedVector4Array = []) -> GridWorld:
	var obstacle := LevelThing.make(Vector2(5.5, 4.5), 1, 0)
	obstacle.category = ThingCategory.Kind.BREAKABLE
	obstacle.entity_subtype = subtype
	var world := _item_world([obstacle], [], walls)
	world.level.code_strings.resize(GameScreen.RUBBLE_HELP_PAGE + 1)
	world.level.code_strings[GameScreen.DIRT_HELP_PAGE] = "Soft earth|Dig through it. Use the original controls."
	world.level.code_strings[GameScreen.BARRICADE_HELP_PAGE] = (
		"Wood-en fence|Cut through the fence. Use the original controls."
	)
	world.level.code_strings[GameScreen.RUBBLE_HELP_PAGE] = (
		"Loose de-bris|Clear the debris with a short-range weapon. Use the original controls."
	)
	return world


func test_barricade_help_opens_on_approach_and_only_shows_once() -> void:
	var world := _breakable_world(GameScreen.BARRICADE_SUBTYPE)
	world.player_tile = Vector2i(5, 6)
	var screen := _play(world)
	screen._process(0.0)
	assert_false(screen.layout.tutorial.visible)

	_moves(screen, "F")
	assert_eq(screen.world.player_tile, Vector2i(5, 5))
	assert_true(screen.layout.tutorial.visible)
	assert_eq(screen.layout.tutorial._title.text, "Wooden fence")
	assert_eq(
		screen.layout.tutorial._body.text,
		"Cut through the fence.\n\nPress Space to attack. Press Tab to switch weapons.",
	)

	screen.layout.tutorial.dismiss()
	_moves(screen, "F")
	assert_false(screen.layout.tutorial.visible)

	var wall := PackedVector4Array([Vector4(5, 5, 6, 5)])
	var behind_wall := _play(_breakable_world(GameScreen.BARRICADE_SUBTYPE, wall))
	behind_wall._process(0.0)
	assert_false(behind_wall.layout.tutorial.visible)


func test_facing_a_boulder_opens_its_help_once() -> void:
	var boulder := LevelThing.make(Vector2(5.5, 4.5), 1, 0)
	boulder.category = ThingCategory.Kind.FURNITURE
	boulder.entity_subtype = GameScreen.BOULDER_SUBTYPE
	var world := _item_world([boulder])
	world.level.code_strings.resize(GameScreen.BOULDER_HELP_PAGE + 1)
	world.level.code_strings[GameScreen.BOULDER_HELP_PAGE] = (
		"Big rocks|Rocks that are free can be rolled by pressing the A Button."
	)
	var screen := _play(world)
	screen._process(0.0)
	assert_true(screen.layout.tutorial.visible)
	assert_eq(screen.layout.tutorial._title.text, "Big rocks")
	assert_eq(screen.layout.tutorial._body.text, "Rocks that are free can be rolled.\n\nPress Space to push it.")
	screen.layout.tutorial.dismiss()
	_moves(screen, "LR")
	assert_false(screen.layout.tutorial.visible)


func test_turning_to_rubble_opens_its_own_guide_and_a_chest_leaves_help_closed() -> void:
	var world := _breakable_world(GameScreen.RUBBLE_SUBTYPE)
	world.player_facing = GridDir.WEST
	world.player.seen_tutorials.append(GameScreen.BARRICADE_HELP)
	var screen := _play(world)
	screen._process(0.0)
	assert_false(screen.layout.tutorial.visible)
	_moves(screen, "R")
	assert_true(screen.layout.tutorial.visible)
	assert_eq(screen.layout.tutorial._title.text, "Loose debris")
	screen.layout.tutorial.dismiss()
	assert_has(world.player.seen_tutorials, GameScreen.RUBBLE_HELP)

	var chest := _play(_breakable_world(0))
	chest._process(0.0)
	assert_false(chest.layout.tutorial.visible)
	chest.apply_moves("F")
	chest._process(0.0)
	assert_false(chest.layout.tutorial.visible)


func test_a_broken_table_opens_the_shared_destructible_page_and_dirt_its_own() -> void:
	var world := _breakable_world(GameScreen.TABLE_SUBTYPE)
	world.player_tile = Vector2i(5, 5)
	var screen := _play(world)
	screen._process(0.0)
	assert_eq(screen.layout.tutorial._title.text, "Loose debris")
	screen.layout.tutorial.dismiss()
	assert_has(world.player.seen_tutorials, GameScreen.RUBBLE_HELP, "seen once for tables and rubble alike")

	var dirt := _breakable_world(GameScreen.DIRT_SUBTYPE)
	dirt.player_tile = Vector2i(5, 5)
	var dug := _play(dirt)
	dug._process(0.0)
	assert_eq(dug.layout.tutorial._title.text, "Soft earth")


func _crystal_world(walls: PackedVector4Array = []) -> GridWorld:
	var station := LevelThing.make(Vector2(5.5, 4.5), 1, 0)
	station.category = ThingCategory.Kind.FURNITURE
	station.name = "Recovery station"
	var use := ScriptCommand.make(OeScriptHandler.Op.CRYSTAL_HEAL, 0, ScriptTrigger.USE_ANY)
	var talk := ScriptCommand.make(OeScriptHandler.Op.DIALOG, 1 << 16, ScriptTrigger.enter(GridDir.NORTH))
	var world := _item_world(
		[station],
		[TileScript.make(Vector2i(5, 4), [use]), TileScript.make(Vector2i(5, 5), [talk])],
		walls,
	)
	world.player_tile = Vector2i(5, 6)
	world.player.health = 50
	var crystal := ItemRuleData.Crystal.new()
	crystal.health = 7
	(world.scripts.handler as OeScriptHandler).crystal_rules = crystal
	world.level.code_strings.resize(GameScreen.CRYSTAL_HELP_PAGE + 1)
	world.level.code_strings[GameScreen.CRYSTAL_HELP_PAGE] = (
		"Re-cov-ery station|This station restores vi-tal-i-ty. Use the original controls."
	)
	return world


func test_crystal_help_uses_the_faced_target_and_is_dismissed_once_per_player() -> void:
	GameActions.register_defaults()
	var world := _crystal_world()
	var screen := _play(world)
	screen._process(0.0)
	assert_false(screen.layout.tutorial.visible, "crystal two tiles away")
	_moves(screen, "F")
	assert_true(screen.layout.dialogue.is_open())
	assert_false(screen.layout.tutorial.visible)
	_moves(screen, "NM")
	assert_false(screen.layout.tutorial.visible, "map takes priority")
	_moves(screen, "M")
	assert_true(screen.layout.tutorial.visible)
	assert_eq(screen.layout.tutorial._title.text, "Recovery station")
	assert_eq(screen.layout.tutorial._body.text, "This station restores vitality.\n\nPress Space to use the crystal.")
	assert_false(screen.layout.context_prompt.visible)

	var interact := Screens.action(GameActions.INTERACT)
	screen._unhandled_input(interact)
	assert_false(screen.layout.tutorial.visible)
	assert_eq(world.player.health, 50, "dismissal does not use the crystal")
	screen._unhandled_input(interact)
	assert_eq(world.player.health, 57)

	var revisit := _crystal_world()
	revisit.player = world.player
	var revisited_screen := _play(revisit)
	revisited_screen.apply_moves("FN")
	revisited_screen._process(0.0)
	assert_true(revisited_screen.layout.context_prompt.shows_crystal())
	assert_false(revisited_screen.layout.tutorial.visible)


func test_crystal_help_stays_closed_when_obscured_or_missing_text() -> void:
	var blocked := _play(_crystal_world(PackedVector4Array([Vector4(5, 5, 6, 5)])))
	blocked.apply_moves("FN")
	blocked._process(0.0)
	assert_false(blocked.layout.tutorial.visible)

	var world := _crystal_world()
	world.level.code_strings.clear()
	var missing := _play(world)
	missing.apply_moves("FN")
	missing._process(0.0)
	assert_true(missing.layout.context_prompt.shows_crystal())
	assert_false(missing.layout.tutorial.visible)
