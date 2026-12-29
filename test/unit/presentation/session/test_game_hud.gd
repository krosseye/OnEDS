extends GutTest

const GameScreen := preload("res://presentation/session/game_screen.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
const MessagePanel := preload("res://presentation/panels/message_panel.gd")
const Screens := preload("res://test/fixtures/screens.gd")
const W := preload("res://test/fixtures/worlds.gd")


func _start() -> GameScreen:
	var level := LevelData.new()
	level.id = "test_route"
	level.title = "Field Station"
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	return _start_world(GridWorld.new(level, null, 27))


func _start_world(world: GridWorld) -> GameScreen:
	var screen := GameScreen.new()
	add_child_autofree(screen)
	screen.start(world)
	return screen


func test_diagnostics_toggle_without_changing_the_world() -> void:
	GameActions.register_defaults()
	var screen := _start()
	var layout := screen.layout
	assert_true(layout.status.visible)
	assert_false(layout.diagnostics.visible)
	assert_eq(layout.status._title.title(), "Field Station")

	var toggle := InputEventKey.new()
	toggle.physical_keycode = KEY_F3
	toggle.pressed = true
	var steps := screen.replay.steps.size()
	screen._unhandled_input(toggle)
	assert_true(layout.diagnostics.visible)
	assert_eq(screen.replay.steps.size(), steps)
	toggle.echo = true
	screen._unhandled_input(toggle)
	assert_true(layout.diagnostics.visible)
	toggle.echo = false
	screen._unhandled_input(toggle)
	assert_false(layout.diagnostics.visible)
	assert_true(layout.status.visible)


func test_diagnostics_stay_on_into_the_next_level_and_show_performance() -> void:
	_start().toggle_diagnostics()
	var next := _start().layout.diagnostics
	var on := next.visible
	next.set_enabled(false) # the flag is shared: reset it before asserting
	assert_true(on, "a new level's panel starts on")
	assert_string_contains(next._perf.text, "FPS ")
	assert_string_contains(next._perf.text, "Draw calls ")


func test_player_hud_reflects_vitals_and_the_current_weapons_ammunition() -> void:
	var screen := _start()
	var world := screen.world
	var hud := screen.layout.status
	var player := world.player
	player.health = 42
	player.max_health = 80
	player.armour = 12
	player.strength_bonus = 4
	player.weapon = OeCombatRules.SWORD
	var key := LevelData.item_key(OeCombatRules.WEAPON_ITEM, player.weapon)
	world.level.item_names[key] = "Practice blade"
	world.inventory.add(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, 3)
	screen.layout.refresh(world)
	assert_eq(hud._health_value.text, "42")
	assert_eq(hud._armour_value.text, "12")
	assert_eq(hud._health_bar.value, 42.0)
	assert_eq(hud._health_bar.max_value, 80.0)
	assert_eq(hud._bonuses.text, "Str +4")
	assert_eq(hud._equipment.text, "Practice blade")
	assert_eq(hud._ammo.text, "Melee")

	player.weapon = OeCombatRules.WAND
	screen.layout.refresh(world)
	assert_eq(hud._ammo.text, "Charge 3")


func test_gold_experience_and_level_ups_show_as_notices_but_a_new_world_does_not() -> void:
	var screen := _start()
	var world := screen.world
	var hud := screen.layout.status
	assert_eq(hud._notices.get_child_count(), 0)
	world.player.gold += 12
	world.player.experience += 15
	world.player.level += 1
	world.player.health -= 30
	screen.layout.refresh(world)
	var texts := hud._notices.get_children().map(
		func(row: Node) -> String:
			return (row.get_child(-1) as Label).text,
	)
	assert_eq(texts, ["Level 2", "+12 Gold", "+15 XP"], "a loss is no notice")
	screen.layout.refresh(world)
	assert_eq(hud._notices.get_child_count(), 3, "no change, no new notice")
	world.player.health += 20
	screen.layout.refresh(world)
	assert_eq((hud._notices.get_child(-1).get_child(-1) as Label).text, "+20 Health")


func test_context_prompt_tracks_facing_item_name_and_modal_hud() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	var item := LevelThing.make(Vector2(5.5, 4.5), 0, 0)
	item.item_key = LevelData.item_key(1, 2)
	item.name = "Tonic"
	item.long_name = "Field tonic"
	level.things.append(item)
	var screen := _start_world(GridWorld.new(level))
	var prompt := screen.layout.context_prompt
	assert_true(prompt.visible)
	assert_eq(prompt._target.text, item.long_name)
	assert_eq(prompt._action.text, "Walk over it")

	screen.apply_moves("M")
	assert_false(prompt.visible)
	screen.apply_moves("M")
	assert_true(prompt.visible)
	screen.apply_moves("R")
	assert_false(prompt.visible)
	screen.apply_moves("L")
	assert_true(prompt.visible)
	screen.apply_outside(
		func(world: GridWorld) -> void:
			world.set_thing_hidden(0, true, Vector2i(5, 4)),
	)
	assert_false(prompt.visible)


func test_context_prompt_uses_script_name_and_once_command() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.strings = PackedStringArray(["", "Gate-keeper", "Welcome, traveller."])
	var npc := LevelThing.make(Vector2(5.5, 4.5), 0, 0)
	npc.category = ThingCategory.Kind.CHARACTER
	npc.name = "Guard"
	level.things.append(npc)
	var ahead := Vector2i(5, 4)
	level.scripts.append(
		TileScript.make(ahead, [ScriptCommand.make(OeScriptHandler.Op.TRIGGER, 7 | (9 << 8), ScriptTrigger.USE_ANY, 2)])
	)
	level.scripts.append(
		TileScript.make(
			Vector2i(7, 9),
			[ScriptCommand.make(OeScriptHandler.Op.DIALOG, 2 << 16, ScriptTrigger.USE_ANY, 1, true)],
			0,
			false,
		)
	)
	var world := GridWorld.new(level, OeScriptHandler.new())
	var screen := _start_world(world)
	var prompt := screen.layout.context_prompt
	assert_eq(prompt._target.text, "Guard", "named, as the original's label")
	assert_false(prompt._action.visible, "nothing to do yet")
	screen.apply_outside(
		func(current: GridWorld) -> void:
			current.scripts.set_state(ahead, 1)
			current.name_thing(0, 1, ahead),
	)
	assert_true(prompt.visible)
	assert_eq(prompt._target.text, "Gatekeeper")
	assert_string_contains(prompt._action.text, "Talk")
	screen.apply_moves("U")
	assert_true(screen.layout.dialogue.is_open())
	assert_false(prompt.visible)
	screen.apply_moves("N")
	screen.layout.refresh(world)
	assert_eq(prompt._target.text, "Gatekeeper")
	assert_false(prompt._action.visible, "the once-only talk is used up")


func test_interact_reveals_dialogue_before_acknowledging_it() -> void:
	GameActions.register_defaults()
	var level := LevelData.new()
	level.start_script_tile = Vector2i(2, 2)
	level.strings = PackedStringArray(["", "Meet me at the gate.", "Bring your lantern.", "I'll be there."])
	var portrait := Image.create_empty(2, 4, false, Image.FORMAT_RGBA8)
	portrait.fill(Color.GOLD)
	level.dialogue_images[1] = portrait
	level.scripts.append(
		TileScript.make(
			level.start_script_tile,
			[
				ScriptCommand.make(OeScriptHandler.Op.DIALOG, 1 << 16, ScriptTrigger.USE_ANY),
				ScriptCommand.make(OeScriptHandler.Op.DIALOG, (2 << 16) | 1, ScriptTrigger.USE_ANY),
				ScriptCommand.make(OeScriptHandler.Op.DIALOG, 3 << 16, ScriptTrigger.USE_ANY),
			],
		)
	)
	var world := GridWorld.new(level, OeScriptHandler.new())
	var screen := _start_world(world)
	var dialogue := screen.layout.dialogue
	watch_signals(dialogue)
	assert_true(world.scripts.is_awaiting_acknowledgement())
	assert_eq(dialogue._label.visible_characters, 0)
	assert_false(dialogue._portrait.visible)
	dialogue._process(0.024)
	assert_eq(dialogue._label.visible_characters, 0)
	dialogue._process(0.026)
	assert_eq(dialogue._label.visible_characters, 2)

	var confirm := InputEventJoypadButton.new()
	confirm.button_index = JOY_BUTTON_A
	confirm.pressed = true
	screen._unhandled_input(confirm)
	assert_eq(dialogue._label.visible_characters, -1)
	assert_string_contains(dialogue._hint.text, "Continue")
	assert_true(world.scripts.is_awaiting_acknowledgement())
	assert_signal_not_emitted(dialogue.closed)

	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	key.echo = true
	screen._unhandled_input(key)
	assert_signal_not_emitted(dialogue.closed)
	key.echo = false
	screen._unhandled_input(key)
	assert_eq(get_signal_emit_count(dialogue.closed), 1)
	assert_eq(dialogue.theme_type_variation, &"DialogueBoxWand")
	assert_eq(dialogue._label.visible_characters, 0)
	assert_true(dialogue._portrait.visible)
	assert_eq(dialogue._portrait.texture.get_size(), Vector2(2, 4))
	assert_string_contains(dialogue._hint.text, "Show text")
	dialogue._process(1.0)
	assert_eq(dialogue._label.visible_characters, -1)
	assert_eq(get_signal_emit_count(dialogue.closed), 1)
	screen._unhandled_input(key)
	assert_true(dialogue.is_open())
	assert_false(dialogue._portrait.visible)
	assert_null(dialogue._portrait.texture)
	screen._unhandled_input(key)
	screen._unhandled_input(key)
	assert_false(dialogue.is_open())
	assert_false(world.scripts.is_awaiting_acknowledgement())


func test_dialogue_wobble_follows_word_boundaries_and_resets_on_the_next_row() -> void:
	var level := LevelData.new()
	level.start_script_tile = Vector2i(2, 2)
	level.strings = PackedStringArray(["", "!! abc de|Z fg hi"])
	level.scripts.append(
		TileScript.make(
			level.start_script_tile,
			[
				ScriptCommand.make(OeScriptHandler.Op.DIALOG, (1 << 16) | 6, ScriptTrigger.USE_ANY),
				ScriptCommand.make(OeScriptHandler.Op.DIALOG, (1 << 16) | 7, ScriptTrigger.USE_ANY),
				ScriptCommand.make(OeScriptHandler.Op.DIALOG, (1 << 16) | 5, ScriptTrigger.USE_ANY),
			],
		)
	)
	var screen := _start_world(GridWorld.new(level, OeScriptHandler.new()))
	var dialogue := screen.layout.dialogue
	await get_tree().process_frame
	dialogue._process(0.0)
	var wobble := dialogue._wobble
	assert_not_null(wobble)
	assert_eq(dialogue._label.get_parsed_text(), "!! abc de\nZ fg hi")
	wobble.update_offsets(0)
	assert_eq(wobble._offsets[0], Vector2.ZERO, "leading word stays fixed")
	assert_eq(wobble._offsets[3], Vector2(-1, -1), "space enables the effect")
	assert_eq(wobble._offsets[7], Vector2(-1, -1), "effect continues through the row")
	assert_eq(wobble._offsets[12], Vector2.ZERO, "the second row starts fresh")
	wobble.update_offsets(2048)
	assert_eq(wobble._offsets[3], Vector2.ZERO, "the window has closed")
	wobble.update_offsets(20480)
	assert_eq(wobble._offsets[3], Vector2(-1, 0), "the window repeats and the axes use separate timing")
	dialogue._label.size.x = 62
	dialogue._process(0.0)
	assert_gt(wobble._rows.size(), 2, "the narrower label adds a soft wrap")
	wobble.update_offsets(0)
	assert_eq(wobble._offsets[wobble._rows[1].x], Vector2.ZERO, "the soft-wrapped row also starts fresh")

	dialogue._process(1.0)
	assert_eq(dialogue._label.visible_characters, -1)
	assert_true(dialogue.is_processing(), "the effect continues once the line is fully revealed")
	dialogue.close()
	assert_not_null(dialogue._wobble, "style 7 uses the effect")
	dialogue.close()
	assert_null(dialogue._wobble, "style 5 stays fixed")


func test_text_wobble_off_keeps_the_ghosts_lines_still() -> void:
	var level := LevelData.new()
	level.start_script_tile = Vector2i(2, 2)
	level.strings = PackedStringArray(["", "!! abc de"])
	level.scripts.append(
		TileScript.make(
			level.start_script_tile,
			[ScriptCommand.make(OeScriptHandler.Op.DIALOG, (1 << 16) | 6, ScriptTrigger.USE_ANY)],
		)
	)
	var screen := GameScreen.new()
	screen.text_wobble = false
	add_child_autofree(screen)
	screen.start(GridWorld.new(level, OeScriptHandler.new()))
	await get_tree().process_frame
	assert_true(screen.layout.dialogue.is_open())
	assert_null(screen.layout.dialogue._wobble)


func test_context_prompt_distinguishes_a_locked_door_and_its_code_tile() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.strings = PackedStringArray(["", "4422"])
	level.add_wall(Vector2(6, 5), Vector2(6, 6), 5)
	level.wall_names[0] = "Combination dial"
	var door := LevelDoor.make(Vector2(5, 4.5), Vector2(6, 4.5), 1, 0, true)
	door.name = "Workshop gate"
	level.doors.append(door)
	var open_door := ScriptCommand.make(OeScriptHandler.Op.OPEN_DOOR, door.id, ScriptTrigger.USE_ANY)
	level.scripts.append(TileScript.make(door.tile(), [open_door]))
	level.scripts.append(
		TileScript.make(
			Vector2i(6, 5),
			[ScriptCommand.make(OeScriptHandler.Op.CODE, 1, ScriptTrigger.USE_ANY), open_door],
		)
	)
	var screen := _start_world(GridWorld.new(level, OeScriptHandler.new()))
	var prompt := screen.layout.context_prompt
	assert_eq(prompt._target.text, door.name)
	assert_eq(prompt._action.text, "Locked")
	screen.apply_outside(
		func(world: GridWorld) -> void:
			world.set_door_locked(door.id, false),
	)
	assert_string_contains(prompt._action.text, "Open")
	screen.apply_moves("U")
	assert_false(prompt.visible)
	screen.apply_moves("R")
	assert_eq(prompt._target.text, level.wall_names[0])
	assert_string_contains(prompt._action.text, "Enter code")
	screen.apply_moves("U")
	assert_true(screen.layout.code.visible)
	assert_false(prompt.visible)
	screen.apply_moves("C")
	assert_true(prompt.visible)


func test_crystal_prompt_and_feedback_follow_actual_health_and_charge() -> void:
	var level := LevelData.new()
	level.id = "hub"
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.code_strings = PackedStringArray(["", "Recovery: %1", "Already topped up"])
	var crystal_thing := LevelThing.make(Vector2(5.5, 4.5), 0, 0)
	crystal_thing.name = "Recovery station"
	level.things.append(crystal_thing)
	level.scripts.append(
		TileScript.make(Vector2i(5, 4), [ScriptCommand.make(OeScriptHandler.Op.CRYSTAL_HEAL, 0, ScriptTrigger.USE_ANY)])
	)
	var crystal := ItemRuleData.Crystal.new()
	crystal.health = 7
	crystal.charge = 4
	crystal.charge_capacity = 12
	crystal.refill_map = OeLevels.number_for(level.id)
	crystal.heal_notice = 1
	crystal.full_notice = 2
	var world := GridWorld.new(level, OeScriptHandler.new(crystal))
	world.player.max_health = 50
	world.player.health = 47
	var screen := _start_world(world)
	assert_eq(screen.layout.context_prompt._target.text, crystal_thing.name)
	assert_string_contains(screen.layout.context_prompt._action.text, "Restore")
	screen.apply_moves("U")
	assert_eq(world.player.health, 50)
	assert_eq(world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE), 12)
	assert_eq(screen.layout.message.text, "Recovery: 3")
	assert_true(world.player.pending_tutorials.is_empty(), "the food tutorial does not apply")
	screen.apply_moves("U")
	assert_eq(screen.layout.message.text, level.code_strings[2])


func test_corner_map_off_hides_it_but_the_whole_map_still_opens() -> void:
	GameActions.register_defaults()
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	var screen := GameScreen.new()
	screen.minimap = false
	add_child_autofree(screen)
	screen.start(GridWorld.new(level))
	assert_true(screen.layout.status.visible, "the rest of the HUD stays")
	assert_false(screen.layout.map.visible)
	var toggle := Screens.action(GameActions.TOGGLE_MAP)
	screen._unhandled_input(toggle)
	assert_true(screen.layout.map.visible, "the whole map")
	screen._unhandled_input(toggle)
	assert_false(screen.layout.map.visible, "closed: no corner map")


## The original names the first thing in sight at any range, with a
## monster's health; a wall between hides it.
func test_context_prompt_names_the_first_thing_in_sight() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 8)
	level.start_facing = GridDir.NORTH
	var rat := W.monster(Vector2(5.5, 2.5), null, 0)
	rat.name = "Ratling"
	rat.stats = CombatStats.new()
	rat.stats.health = 20
	level.things.append(rat)
	var stand := LevelThing.make(Vector2(8.5, 8.5), 0, 0)
	stand.category = ThingCategory.Kind.FURNITURE
	stand.name = "Torchiere"
	level.things.append(stand)
	var barrel := LevelThing.make(Vector2(4.5, 8.5), 0, 0)
	barrel.category = ThingCategory.Kind.FURNITURE
	barrel.name = "Barrel"
	level.things.append(barrel)
	var screen := _start_world(GridWorld.new(level))
	var prompt := screen.layout.context_prompt
	assert_true(prompt.visible)
	assert_eq(prompt._target.text, "Ratling")
	assert_true(prompt._health.visible)
	assert_eq(prompt._health.value, 20.0)
	assert_false(prompt._action.visible, "nothing to do from here")
	screen.apply_moves("R")
	assert_false(prompt.visible, "objects far off are clutter by default")
	prompt.far_objects = true
	prompt.refresh(screen.world)
	assert_eq(prompt._target.text, "Torchiere", "named at range, as the original")
	assert_false(prompt._health.visible)
	prompt.far_objects = false
	screen.apply_moves("L")
	screen.apply_moves("L") # west: a barrel right in front
	assert_eq(prompt._target.text, "Barrel", "an object on the tile ahead is always named")

	level.add_wall(Vector2(5, 5), Vector2(6, 5))
	var walled := _start_world(GridWorld.new(level))
	assert_false(walled.layout.context_prompt.visible)


func test_a_sleeping_mimic_is_labelled_as_its_chest() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 7)
	level.start_facing = GridDir.NORTH
	var mimic := W.monster(Vector2(5.5, 5.5), null, 0)
	mimic.name = "Mimic"
	mimic.disguise_name = "Treasure Chest"
	mimic.stats = CombatStats.new()
	mimic.stats.health = 30
	level.things.append(mimic)
	var world := GridWorld.new(level)
	var screen := _start_world(world)
	var prompt := screen.layout.context_prompt
	assert_false(prompt.visible, "two tiles off: an object, not named from here")
	screen.apply_outside(
		func(w: GridWorld) -> void:
			w.place_player(Vector2i(5, 6), GridDir.NORTH),
	)
	assert_eq(prompt._target.text, "Treasure Chest")
	assert_false(prompt._health.visible, "no health bar to give it away")
	screen.apply_outside(
		func(w: GridWorld) -> void:
			w.wake_monster(0, w.player_tile),
	)
	assert_eq(prompt._target.text, "Mimic")
	assert_true(prompt._health.visible)


func test_a_sleeping_mimic_offers_break_only_when_a_chest_would() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 7)
	level.start_facing = GridDir.NORTH
	var mimic := W.monster(Vector2(5.5, 5.5), null, 0)
	mimic.disguise_name = "Treasure Chest"
	mimic.stats = CombatStats.make(30, 0, 0, 0)
	mimic.stats.family = OeCombatRules.MIMIC_FAMILY
	level.things.append(mimic)
	var world := GridWorld.new(level)
	world.turn_rules = OeCombatRules.new()
	world.player = OeCombatRules.new_player()
	world.player.weapon = OeCombatRules.WAND
	var screen := _start_world(world)
	var prompt := screen.layout.context_prompt
	assert_false(prompt.visible, "in the wand's reach, but a chest is not named from here")
	world.place_player(Vector2i(5, 6), GridDir.NORTH)
	for weapon: int in [OeCombatRules.SWORD, OeCombatRules.WAND, OeCombatRules.SCROLL]:
		world.player.weapon = weapon
		prompt.refresh(world)
		assert_eq(prompt._target.text, "Treasure Chest")
		assert_eq(prompt._action.visible, weapon == OeCombatRules.SWORD, "Break with weapon %d" % weapon)


func test_a_struck_monsters_bar_keeps_its_old_value_until_the_message() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 8)
	level.start_facing = GridDir.NORTH
	var rat := W.monster(Vector2(5.5, 2.5), null, 0)
	rat.name = "Ratling"
	rat.stats = CombatStats.new()
	rat.stats.health = 20
	level.things.append(rat)
	var screen := _start_world(GridWorld.new(level))
	var prompt := screen.layout.context_prompt
	screen.world.fighter(0).health = 12
	var blow := WorldEvent.scripted(WorldEvent.Kind.ATTACKED, Vector2i(5, 2), 0, 8)
	screen.layout.handle_world_event(blow, screen.world)
	prompt.refresh(screen.world)
	assert_eq(prompt._health.value, 20.0, "held")
	await wait_seconds(MessagePanel.BLOW_DELAY_S + 0.1)
	assert_eq(prompt._health.value, 12.0, "with the message")
