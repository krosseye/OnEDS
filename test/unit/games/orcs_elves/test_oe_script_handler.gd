extends GutTest
## OeScriptHandler against the argument layouts in docs/formats/oe-map-scripts.md.

const Op := OeScriptHandler.Op
const USE := ScriptTrigger.USE_ANY
const W := preload("res://test/fixtures/worlds.gd")


func _world(commands: Array[ScriptCommand], extra: Array[TileScript] = []) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.doors.append(LevelDoor.make(Vector2(5, 4.5), Vector2(6, 4.5), 40))
	level.doors.append(LevelDoor.make(Vector2(9, 9.5), Vector2(10, 9.5), 41, 0, true))
	var scripts: Array[TileScript] = [TileScript.make(Vector2i(5, 4), commands)]
	scripts.append_array(extra)
	level.scripts = scripts
	for i in 3:
		level.things.append(LevelThing.make(Vector2(2.5 + i, 2.5), 0, 0))
	return GridWorld.new(level, OeScriptHandler.new(), 1234)


func _cmd(op: int, arg: int) -> ScriptCommand:
	return ScriptCommand.make(op, arg, USE)


func test_open_door_then_walk_through() -> void:
	var world := _world([_cmd(Op.OPEN_DOOR, 40)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.DOOR_OPENED, WorldEvent.Kind.SOUND] as Array[WorldEvent.Kind])
	assert_eq(events[1].value, OeScriptHandler.SOUND_DOOR_OPEN)
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 4))


func test_shop_buys_one_bundle_and_replays_the_index() -> void:
	var commands := [_cmd(Op.OPEN_STORE, 0), _cmd(Op.MESSAGE, 42)] as Array[ScriptCommand]
	var rules := OeCombatRules.new()
	rules.items = ItemRuleData.new()
	rules.items.potion_heal[0] = 5
	rules.items.shop_offers = [_offer(2, 0, 1, 1), _offer(0, 0, 3, 2)]
	var world := _world(commands)
	world.turn_rules = rules
	world.player.gold = 5
	var replay := Replay.for_world(world)

	assert_true(world.apply(WorldCommand.Kind.SHOP_BUY, _buy(1, 3)).is_empty())
	assert_has(W.kinds(world.apply(WorldCommand.Kind.USE)), WorldEvent.Kind.SHOP_OPENED)
	assert_true(world.shop_open)
	assert_true(world.is_player_locked())
	assert_true(world.apply(WorldCommand.Kind.MOVE_FORWARD).is_empty())
	assert_true(world.apply(WorldCommand.Kind.SHOP_BUY, _buy(0, 1)).is_empty(), "unsupported ring")
	assert_true(world.apply(WorldCommand.Kind.SHOP_BUY, _buy(5, 1)).is_empty(), "invalid offer index")
	assert_eq(world.player.gold, 5)
	assert_has(W.kinds(world.apply(WorldCommand.Kind.SHOP_BUY, _buy(1, 3))), WorldEvent.Kind.SHOP_PURCHASED)
	assert_true(world.apply(WorldCommand.Kind.SHOP_BUY, _buy(1, 3)).is_empty(), "an offer above the purse")
	assert_eq(world.player.gold, 2)
	assert_eq(world.inventory.count(0, 0), 2)
	assert_has(W.kinds(world.apply(WorldCommand.Kind.CANCEL)), WorldEvent.Kind.MESSAGE)
	assert_false(world.shop_open)
	assert_false(world.is_player_locked())

	var played := _world(commands)
	played.turn_rules = rules
	played.player.gold = 5
	replay.play(played)
	assert_eq(played.player.gold, world.player.gold)
	assert_eq(played.inventory.save_state(), world.inventory.save_state())
	assert_false(played.shop_open)


func _buy(index: int, gold: int) -> int:
	return OeShop.detail(index, gold)


func _offer(kind: int, parameter: int, price: int, quantity: int) -> ItemRuleData.ShopOffer:
	var offer := ItemRuleData.ShopOffer.new()
	offer.kind = kind
	offer.parameter = parameter
	offer.price = price
	offer.quantity = quantity
	return offer


func test_crystal_outside_refill_map_adds_charge_only_up_to_capacity() -> void:
	var world := _world([_cmd(Op.CRYSTAL_HEAL, 0)])
	var crystal := ItemRuleData.Crystal.new()
	crystal.health = 8
	crystal.charge = 3
	crystal.charge_capacity = 7
	crystal.refill_map = OePortals.HUB
	crystal.sound = 56
	(world.scripts.handler as OeScriptHandler).crystal_rules = crystal
	world.player.health = 50
	world.player.max_health = 50
	world.inventory.add(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, 2)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE), 5)
	assert_eq(W.kinds(events), [WorldEvent.Kind.SOUND] as Array[WorldEvent.Kind])
	assert_eq(events[0].value, crystal.sound)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE), 7)


func test_open_refuses_a_locked_door_and_unlock_allows_it() -> void:
	var world := _world([_cmd(Op.OPEN_DOOR, 41), _cmd(Op.UNLOCK, 41), _cmd(Op.OPEN_DOOR, 41)])
	world.apply(WorldCommand.Kind.USE)
	assert_true(world.is_door_open(41), "unlocked by the second command, opened by the third")


func test_lock_and_toggle_lock() -> void:
	var world := _world([_cmd(Op.LOCK, 40), _cmd(Op.OPEN_DOOR, 40), _cmd(Op.TOGGLE_LOCK, 40), _cmd(Op.TOGGLE_LOCK, 41)])
	world.apply(WorldCommand.Kind.USE)
	assert_false(world.is_door_open(40))
	assert_false(world.is_door_locked(40))
	assert_false(world.is_door_locked(41))


func test_close_door() -> void:
	var world := _world([_cmd(Op.CLOSE_DOOR, 40)])
	world.open_door(40, Vector2i(5, 4))
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.DOOR_CLOSED, WorldEvent.Kind.SOUND] as Array[WorldEvent.Kind])
	assert_eq(events[1].value, OeScriptHandler.SOUND_DOOR_CLOSE)


func test_state_commands_name_a_tile() -> void:
	var other := TileScript.make(Vector2i(7, 3), [])
	var world := _world([_cmd(Op.SET_STATE, 0x00040307)], [other])
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.scripts.state_of(Vector2i(7, 3)), 4)


func test_next_and_previous_state_stay_in_range() -> void:
	var other := TileScript.make(Vector2i(7, 3), [], 9)
	var world := _world([_cmd(Op.NEXT_STATE, 0x0307)], [other])
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.scripts.state_of(Vector2i(7, 3)), 9)
	var low := TileScript.make(Vector2i(7, 3), [], 0)
	world = _world([_cmd(Op.PREVIOUS_STATE, 0x0307)], [low])
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.scripts.state_of(Vector2i(7, 3)), 0)


func test_random_state_is_in_range_and_seeded() -> void:
	var seen := { }
	for i in 20:
		var other := TileScript.make(Vector2i(7, 3), [])
		var world := _world([_cmd(Op.RANDOM_STATE, 0x05020307)], [other])
		world.rng.seed = i
		world.apply(WorldCommand.Kind.USE)
		var state := world.scripts.state_of(Vector2i(7, 3))
		assert_between(state, 2, 5)
		seen[state] = true
	assert_gt(seen.size(), 1)


func test_trigger_runs_the_named_tile() -> void:
	var other := TileScript.make(Vector2i(7, 3), [_cmd(Op.MESSAGE, 12)], 0, false)
	var world := _world([_cmd(Op.TRIGGER, 0x0307)], [other])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind])
	assert_eq(events[0].value, 12)
	assert_eq(events[0].to_tile, Vector2i(7, 3))


func test_message_and_dialog_carry_string_numbers() -> void:
	var world := _world([_cmd(Op.MESSAGE, 0x00020029), _cmd(Op.FORCED_MESSAGE, 5), _cmd(Op.DIALOG, 0x00140106)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(
		W.kinds(events),
		[WorldEvent.Kind.MESSAGE, WorldEvent.Kind.MESSAGE, WorldEvent.Kind.DIALOG] as Array[WorldEvent.Kind],
	)
	assert_eq(events[0].value, 0x29)
	assert_eq(events[1].value, 5)
	assert_eq(events[2].value, 0x14)
	assert_eq(events[2].detail, 6, "speaker byte")


func test_show_and_hide_things() -> void:
	var world := _world([_cmd(Op.HIDE, 2), _cmd(Op.SHOW, 0x20000001)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.THING_HIDDEN, WorldEvent.Kind.THING_SHOWN] as Array[WorldEvent.Kind])
	assert_true(world.is_thing_hidden(2))
	assert_eq(events[1].value, 1)


func test_unknown_events_are_reported_and_do_not_stop_the_run() -> void:
	var world := _world([_cmd(25, 0), _cmd(Op.MESSAGE, 3)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.UNSUPPORTED_SCRIPT, WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind])
	assert_eq(events[0].value, 25)


func test_wait_and_dialogue_pause_the_script() -> void:
	var world := _world([_cmd(Op.DIALOG, 0x00030001), _cmd(Op.WAIT, 250), _cmd(Op.MESSAGE, 4)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.DIALOG] as Array[WorldEvent.Kind])
	assert_eq(world.apply(WorldCommand.Kind.ACKNOWLEDGE).size(), 0, "now waiting 250 ms")
	assert_eq(world.advance(249).size(), 0)
	events = world.advance(1)
	assert_eq(W.kinds(events), [WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind])


func test_cinematic_locks_the_player() -> void:
	var world := _world([_cmd(Op.START_CINEMATIC, 0), _cmd(Op.WAIT, 100), _cmd(Op.END_CINEMATIC, 0)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.CINEMATIC_STARTED] as Array[WorldEvent.Kind])
	assert_true(world.is_player_locked())
	events = world.advance(100)
	assert_eq(W.kinds(events), [WorldEvent.Kind.CINEMATIC_ENDED] as Array[WorldEvent.Kind])
	assert_false(world.is_player_locked())


func test_camera_time_does_nothing_and_keys_without_a_path_too() -> void:
	var world := _world(
		[_cmd(Op.CAMERA_TIME, 0x6D6), _cmd(Op.CAMERA_KEY, 0x201800E3), _cmd(Op.CAMERA_KEY, 0x0001_01A1)]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(events.size(), 0)


func _camera_world(commands: Array[ScriptCommand]) -> GridWorld:
	var world := _world(commands)
	var path := CameraPath.new()
	path.add_key(500, Vector3(100, 100, 40), Vector3i.ZERO, 1 | 8)
	path.add_key(300, Vector3(200, 100, 40))
	path.add_key(300, Vector3(300, 100, 40))
	world.level.camera_paths.append(path)
	return world


## Key byte k plays segment k − 1 → k and pauses for key k − 1's time; byte 0 does nothing.
func test_camera_key_plays_the_segment_before_it() -> void:
	var world := _camera_world(
		[_cmd(Op.CAMERA_KEY, 0x0000), _cmd(Op.CAMERA_KEY, 0x0100), _cmd(Op.CAMERA_KEY, 0x0200), _cmd(Op.MESSAGE, 7)]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.CAMERA_SEGMENT] as Array[WorldEvent.Kind])
	assert_eq([events[0].value, events[0].detail, events[0].duration_ms], [0, 0, 500])
	assert_eq(W.kinds(world.advance(499)), [] as Array[WorldEvent.Kind])
	events = world.advance(1)
	assert_eq(W.kinds(events), [WorldEvent.Kind.CAMERA_SEGMENT] as Array[WorldEvent.Kind])
	assert_eq([events[0].detail, events[0].duration_ms], [1, 300])
	assert_eq(W.kinds(world.advance(300)), [WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind])


## On the first segment, flagged keys take the player's x (1) and yaw (8).
func test_first_segment_copies_the_player_into_flagged_keys() -> void:
	var world := _camera_world([_cmd(Op.CAMERA_KEY, 0x0100)])
	world.apply(WorldCommand.Kind.USE)
	var path := world.level.camera_paths[0]
	assert_eq(path.positions[0], Vector3(5 * 64 + 32, 100, 40), "x from the player at (5, 5), y kept")
	assert_eq(path.angles[0].y, 256, "facing north")


func test_reset_command_index_restarts_the_run() -> void:
	var world := _world([_cmd(Op.MESSAGE, 7), _cmd(Op.WAIT, 100), _cmd(Op.RESET_COMMAND_INDEX, 0)])
	assert_eq(W.kinds(world.apply(WorldCommand.Kind.USE)), [WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind])
	assert_eq(W.kinds(world.advance(100)), [WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind], "back at the start")


func test_restart_without_a_pause_ends_the_run() -> void:
	var world := _world([_cmd(Op.MESSAGE, 7), _cmd(Op.RESET_COMMAND_INDEX, 0)])
	assert_eq(
		W.kinds(world.apply(WorldCommand.Kind.USE)),
		[WorldEvent.Kind.MESSAGE, WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind],
	)


## Move argument per docs/formats/oe-map-scripts.md: duration (0.1 s) | thing << 7 | x << 17 | y << 22 | h << 27.
static func _move_arg(thing: int, tile: Vector2i, tenths: int, h: int = 8) -> int:
	return tenths | (thing << 7) | (tile.x << 17) | (tile.y << 22) | (h << 27)


func _world_with_monster(commands: Array[ScriptCommand]) -> GridWorld:
	var world := _world(commands)
	world.level.things[0].position = Vector2(5.5, 3.5)
	world.level.things[0].category = ThingCategory.Kind.MONSTER
	return GridWorld.new(world.level, OeScriptHandler.new(), 1)


func test_waiting_move_blocks_until_arrival() -> void:
	var world := _world_with_monster([_cmd(Op.MOVE_THING, _move_arg(0, Vector2i(8, 3), 10)), _cmd(Op.MESSAGE, 7)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.THING_MOVING] as Array[WorldEvent.Kind])
	assert_eq(events[0].target, Vector3(8.5, 3.5, 32))
	assert_eq(events[0].duration_ms, 1000)
	world.advance(500)
	assert_not_null(world.blocker_at(Vector2i(5, 3)), "still blocks where it was")
	assert_almost_eq(world.thing_position(0).x, 7.0, 0.001)
	events = world.advance(500)
	assert_eq(
		W.kinds(events),
		[WorldEvent.Kind.THING_ARRIVED, WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind],
		"arrives first, then the script carries on",
	)
	assert_null(world.blocker_at(Vector2i(5, 3)))
	assert_not_null(world.blocker_at(Vector2i(8, 3)))


func test_no_wait_move_lets_the_script_continue() -> void:
	var world := _world_with_monster(
		[_cmd(Op.MOVE_THING_NO_WAIT, _move_arg(0, Vector2i(8, 3), 10)), _cmd(Op.MESSAGE, 7)]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.THING_MOVING, WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind])


func test_zero_duration_places_at_once() -> void:
	var world := _world_with_monster([_cmd(Op.MOVE_THING, _move_arg(0, Vector2i(9, 9), 0, 16)), _cmd(Op.MESSAGE, 7)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.THING_ARRIVED, WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind])
	assert_eq(world.thing_position(0), Vector3(9.5, 9.5, 96), "height code 16 = 8*16-32")


func test_move_to_another_thing_and_keep_offset() -> void:
	var world := _world(
		[
			_cmd(Op.MOVE_THING_TO_THING, 0 | (1 << 7) | (2 << 17)),
			_cmd(Op.MOVE_THING_KEEP_OFFSET, 0 | (0 << 7) | (7 << 17) | (1 << 22) | (8 << 27)),
		]
	)
	world.level.things[0].position = Vector2(2.25, 2.5)
	world = GridWorld.new(world.level, OeScriptHandler.new(), 1)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.thing_position(1), world.thing_position(2), "thing 1 moved onto thing 2")
	assert_eq(world.thing_position(0), Vector3(7.25, 1.5, 32), "offset within the tile kept")


func test_a_new_move_starts_where_the_old_one_had_got_to() -> void:
	var world := _world_with_monster([_cmd(Op.MOVE_THING_NO_WAIT, _move_arg(0, Vector2i(9, 3), 10))])
	world.apply(WorldCommand.Kind.USE)
	world.advance(500)
	world.move_thing(0, Vector3(7.5, 7.5, 32), 1000, Vector2i.ZERO)
	assert_almost_eq(world.thing_position(0).x, 7.5, 0.001)
	assert_almost_eq(world.thing_position(0).y, 3.5, 0.001)
	world.advance(1000)
	assert_eq(world.thing_position(0), Vector3(7.5, 7.5, 32))


func test_play_sound_names_a_sound() -> void:
	var world := _world([_cmd(Op.PLAY_SOUND, 0x8D)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.SOUND] as Array[WorldEvent.Kind])
	assert_eq(events[0].value, 0x8D)


func test_chat_bubble_frame_and_wand_chat() -> void:
	var world := _world(
		[
			_cmd(Op.CHAT_BUBBLE, 0x10002),
			_cmd(Op.CHAT_BUBBLE, 0x20002),
			_cmd(Op.THING_FRAME, 0x01050001),
			_cmd(Op.THING_FRAME, 0x00FF0001),
			_cmd(Op.WAND_CHAT, 40),
		]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(
		W.kinds(events),
		[
			WorldEvent.Kind.CHAT_BUBBLE,
			WorldEvent.Kind.UNSUPPORTED_SCRIPT,
			WorldEvent.Kind.THING_FRAME,
			WorldEvent.Kind.THING_FRAME,
			WorldEvent.Kind.WAND_CHAT,
		]
		as Array[WorldEvent.Kind],
	)
	assert_eq([events[0].value, events[0].detail], [2, 1])
	assert_eq([events[2].value, events[2].detail], [1, 5])
	assert_eq(events[3].detail, -1, "0xFF = default frame")
	assert_eq(events[4].value, 40)


func test_wand_chat_is_skipped_during_cinematics() -> void:
	var world := _world([_cmd(Op.START_CINEMATIC, 0), _cmd(Op.WAND_CHAT, 40)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.CINEMATIC_STARTED] as Array[WorldEvent.Kind])


## Block move argument (docs/formats/oe-map-scripts.md): from x<<15 | y<<10, to x<<5 | y, tenths<<20.
static func _block_arg(from: Vector2i, to: Vector2i, tenths: int) -> int:
	return (from.x << 15) | (from.y << 10) | (to.x << 5) | to.y | (tenths << 20)


func _world_with_block(commands: Array[ScriptCommand], use_tile := Vector2i(5, 7)) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 6)
	level.start_facing = GridDir.NORTH
	# Block at (5,4): four walls with the tile on their left.
	var first := level.walls.size()
	level.add_wall(Vector2(5, 4), Vector2(5, 5))
	level.add_wall(Vector2(5, 5), Vector2(6, 5))
	level.add_wall(Vector2(6, 5), Vector2(6, 4))
	level.add_wall(Vector2(6, 4), Vector2(5, 4))
	level.blocks.append(LevelBlock.make(Vector2i(5, 4), PackedInt32Array([first, first + 1, first + 2, first + 3])))
	level.scripts = [TileScript.make(use_tile, commands)]
	return GridWorld.new(level, OeScriptHandler.new(), 1)


func test_a_sliding_block_changes_tile_half_way_and_holds_the_player() -> void:
	var world := _world_with_block(
		[ScriptCommand.make(Op.MOVE_BLOCK, _block_arg(Vector2i(5, 4), Vector2i(6, 4), 10), ScriptTrigger.USE_ANY)],
		Vector2i(5, 5),
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.BLOCK_MOVING] as Array[WorldEvent.Kind])
	assert_true(world.advance(499).is_empty())
	assert_false(world.can_step(Vector2i(5, 5), Vector2i(5, 4)), "still in its old tile")
	assert_true(world.advance(1).is_empty())
	assert_true(world.can_step(Vector2i(5, 5), Vector2i(5, 4)))
	assert_false(world.can_step(Vector2i(6, 5), Vector2i(6, 4)))
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 6), "held until it is there")
	assert_eq(W.kinds(world.advance(500)), [WorldEvent.Kind.BLOCK_ARRIVED] as Array[WorldEvent.Kind])
	assert_eq(world.block_at(Vector2i(6, 4)), 0)
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	assert_eq(world.player_tile, Vector2i(5, 5))


func test_an_unseen_slide_is_silent_and_done_by_the_end_of_the_turn() -> void:
	var world := _world_with_block([_cmd(Op.MOVE_BLOCK, _block_arg(Vector2i(5, 4), Vector2i(6, 4), 10))])
	var cues := SoundCueData.new()
	cues.block_slide = 79
	(world.scripts.handler as OeScriptHandler).sounds = cues
	world.player_facing = GridDir.SOUTH
	assert_eq(
		W.kinds(world.apply(WorldCommand.Kind.USE)),
		[WorldEvent.Kind.BLOCK_MOVING, WorldEvent.Kind.BLOCK_ARRIVED] as Array[WorldEvent.Kind],
	)


func test_a_secret_slide_never_holds_the_player_but_a_timed_wait_does() -> void:
	var slide := _cmd(Op.MOVE_BLOCK_97, _block_arg(Vector2i(5, 4), Vector2i(6, 4), 10))
	for wait: int in [0, 200]:
		var commands: Array[ScriptCommand] = [slide]
		if wait > 0:
			commands.append(_cmd(Op.WAIT, wait))
		var world := _world_with_block(commands, Vector2i(5, 5))
		world.apply(WorldCommand.Kind.USE)
		world.apply(WorldCommand.Kind.TURN_LEFT)
		assert_eq(world.player_facing, GridDir.NORTH if wait > 0 else GridDir.WEST)
		world.advance(wait)
		assert_false(world.is_input_held())


func test_goto_and_turn_player_run_the_facing_commands_they_settle_on() -> void:
	for direction: int in [0, 0xFF]: # west; keep the facing
		var there := TileScript.make(
			Vector2i(2, 3),
			[
				ScriptCommand.make(Op.MESSAGE, 7, ScriptTrigger.facing(GridDir.WEST)),
				ScriptCommand.make(Op.MESSAGE, 8, ScriptTrigger.facing(GridDir.NORTH)),
			],
		)
		var world := _world([_cmd(Op.GOTO, (direction << 16) | 0x0302)], [there])
		var messages := W.of_kind(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE)
		assert_eq(messages.size(), 1 if direction == 0 else 0)
	var here := TileScript.make(Vector2i(5, 5), [ScriptCommand.make(Op.MESSAGE, 9, ScriptTrigger.facing(GridDir.WEST))])
	var turned := _world([_cmd(Op.TURN_PLAYER, 0)], [here])
	assert_eq(W.of_kind(turned.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE).size(), 1)


func test_chained_and_missing_blocks() -> void:
	var world := _world_with_block(
		[
			ScriptCommand.make(Op.MOVE_BLOCK_97, _block_arg(Vector2i(5, 4), Vector2i(6, 4), 0), ScriptTrigger.USE_ANY),
			ScriptCommand.make(Op.MOVE_BLOCK_97, _block_arg(Vector2i(6, 4), Vector2i(6, 3), 0), ScriptTrigger.USE_ANY),
			ScriptCommand.make(Op.MOVE_BLOCK, _block_arg(Vector2i(9, 9), Vector2i(9, 8), 0), ScriptTrigger.USE_ANY),
		]
	)
	world.player_facing = GridDir.SOUTH
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.BLOCK_ARRIVED, WorldEvent.Kind.BLOCK_ARRIVED] as Array[WorldEvent.Kind])
	assert_eq(world.block_tile(0), Vector2i(6, 3))
	assert_true(world.can_step(Vector2i(6, 5), Vector2i(6, 4)))


func test_secret_sound_plays_once_on_discovery_and_at_each_visible_move() -> void:
	var first := Vector2i(5, 4)
	var second := Vector2i(6, 4)
	var world := _world_with_block(
		[
			_cmd(Op.AWARD_SECRET, 0),
			_cmd(Op.MOVE_BLOCK_97, _block_arg(first, second, 10)),
			_cmd(Op.WAIT, 1000),
			_cmd(Op.MOVE_BLOCK, _block_arg(second, Vector2i(6, 3), 10)),
			_cmd(Op.MOVE_BLOCK, _block_arg(Vector2i(4, 4), Vector2i(4, 3), 10)),
		],
		Vector2i(5, 5),
	)
	var cues := SoundCueData.new()
	cues.block_slide = 79
	cues.secret_discovery = PackedInt32Array([80, 81])
	(world.scripts.handler as OeScriptHandler).sounds = cues
	var first_events := world.apply(WorldCommand.Kind.USE)
	var followup := WorldClock.new(world).run_ticks(63)
	var sound := func(event: WorldEvent) -> bool:
		return event.kind == WorldEvent.Kind.SOUND
	var value := func(event: WorldEvent) -> int:
		return event.value
	assert_eq(first_events.filter(sound).map(value), [80, 81, 79])
	assert_eq(followup.filter(sound).map(value), [79])


## 5 experience per secret, and the map's bonus instead for its last one, once.
func test_last_secret_gives_the_map_bonus_once() -> void:
	var level := LevelData.new()
	level.id = "m01"
	var scripts: Array[TileScript] = []
	for x in 2:
		scripts.append(TileScript.make(Vector2i(x, 0), [ScriptCommand.make(Op.AWARD_SECRET, 0, USE, 1, true)]))
	level.scripts = scripts
	var world := GridWorld.new(level, OeScriptHandler.new(), 1)
	world.run_tile_in_state(Vector2i(0, 0), 0)
	assert_eq(world.player.experience, 5)
	assert_eq(OeScriptHandler.secret_counts(world), Vector2i(1, 2))
	world.run_tile_in_state(Vector2i(1, 0), 0)
	var cleared := W.of_kind(world.take_events(), WorldEvent.Kind.SECRETS_CLEARED)
	assert_eq(cleared.size(), 1)
	assert_eq(cleared[0].value, 12, "(160 - -40) / 16 at level 1")
	assert_eq(world.player.experience, 17)
	assert_eq(world.player.secrets_cleared, 1 << OeLevels.number_for("m01"))
	# A restarted map pays 5 again, never a second bonus.
	var again := GridWorld.new(level, OeScriptHandler.new(), 1)
	again.player.secrets_cleared = world.player.secrets_cleared
	again.run_tile_in_state(Vector2i(0, 0), 0)
	again.run_tile_in_state(Vector2i(1, 0), 0)
	assert_eq(again.player.experience, 10)


func _world_with_monsters(commands: Array[ScriptCommand]) -> GridWorld:
	var world := _world(commands)
	world.level.things[0].category = ThingCategory.Kind.MONSTER
	world.level.things[1].category = ThingCategory.Kind.FURNITURE
	return GridWorld.new(world.level, OeScriptHandler.new(), 1)


func test_wake_monster_only_wakes_monsters() -> void:
	var world := _world_with_monsters([_cmd(Op.WAKE_MONSTER, 0), _cmd(Op.WAKE_MONSTER, 1), _cmd(Op.WAKE_MONSTER, 0)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.MONSTER_WOKE] as Array[WorldEvent.Kind], "once, and only the monster")
	assert_true(world.is_awake(0))
	assert_false(world.is_awake(1))


func test_monster_flags_set_clear_replace() -> void:
	var world := _world_with_monsters(
		[
			_cmd(Op.MONSTER_FLAGS, 0 | (0x80 << 10) | (1 << 26)),
			_cmd(Op.MONSTER_FLAGS, 0 | (0x08 << 10) | (1 << 26)),
			_cmd(Op.MONSTER_FLAGS, 0 | (0x80 << 10) | (2 << 26)),
		]
	)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.monster_flags(0), 0x08)
	world = _world_with_monsters([_cmd(Op.MONSTER_FLAGS, 0 | (0x04 << 10))])
	world.set_monster_flags(0, 0xFF)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.monster_flags(0), 0x04, "mode 0 replaces")


func test_name_entity_by_number_and_by_tile() -> void:
	var world := _world(
		[_cmd(Op.NAME_ENTITY, (2 << 16) | 17), _cmd(Op.NAME_ENTITY, 0x80000000 | (3 << 16) | (2 << 21) | 9)]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.THING_NAMED, WorldEvent.Kind.THING_NAMED] as Array[WorldEvent.Kind])
	assert_eq(world.thing_name(2), 17)
	assert_eq(world.thing_name(1), 9, "thing 1 stands at (3, 2)")


func test_name_entity_by_tile_names_a_door() -> void:
	var world := _world([_cmd(Op.NAME_ENTITY, 0x80000000 | (5 << 16) | (4 << 21) | 3)])
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.door_name(world.door_by_id(40)), 3, "door 40 runs through (5, 4)")
	assert_eq(world.door_name(world.door_by_id(41)), -1)


func test_loot_entries_never_run() -> void:
	var world := _world([ScriptCommand.make(47, 0x10200, 0)])
	assert_eq(world.apply(WorldCommand.Kind.USE).size(), 0)


func test_monster_stat_layout() -> void:
	var world := _world_with_monsters(
		[
			_cmd(Op.MONSTER_STAT, (0 << 21) | (0 << 17) | 650),
			_cmd(Op.MONSTER_STAT, (0 << 21) | (2 << 17) | 300),
			_cmd(Op.MONSTER_STAT, (1 << 21) | (0 << 17) | 5),
		]
	)
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.monster_stat(0, 0), 650, "health")
	assert_eq(world.monster_stat(0, 2), 255, "byte stats clamp to 255")
	assert_eq(world.monster_stat(1, 0), -1, "not a monster")


func test_give_and_take_items() -> void:
	var world := _world([_cmd(Op.GIVE_ITEM, (20 << 16) | (2 << 8) | 3), _cmd(Op.TAKE_ITEM, (25 << 16) | (2 << 8) | 3)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.ITEM_GIVEN, WorldEvent.Kind.ITEM_TAKEN] as Array[WorldEvent.Kind])
	assert_eq([events[0].value, events[0].detail], [Inventory.key(3, 2), 20])
	assert_eq(events[1].detail, 20, "takes only what is there")
	assert_eq(world.inventory.count(3, 2), 0)


func test_a_spell_gift_teaches_the_spell_and_charges_the_wand() -> void:
	var spell := OeItemRules.WAND_SPELL
	var world := _world(
		[_cmd(Op.GIVE_ITEM, (1 << 16) | (2 << 8) | spell), _cmd(Op.GIVE_ITEM, (2 << 16) | (2 << 8) | spell)]
	)
	world.inventory.add(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, 10)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(
		W.kinds(events),
		[WorldEvent.Kind.ITEM_GIVEN, WorldEvent.Kind.SOUND, WorldEvent.Kind.ITEM_GIVEN] as Array[WorldEvent.Kind],
	)
	assert_eq(events[1].value, OeScriptHandler.SOUND_NEW_SPELL)
	assert_eq(world.inventory.count(spell, 2), 1, "known, not counted")
	assert_eq(
		world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE),
		OeItemRules.CARRY_LIMIT,
		"100 charges, kept to the limit",
	)


func test_a_charge_gift_fills_only_to_the_wands_capacity() -> void:
	var world := _world([_cmd(Op.GIVE_ITEM, (1 << 16) | (2 << 8) | OeItemRules.WAND_SPELL)])
	var rules := OeCombatRules.new()
	rules.items = ItemRuleData.new()
	rules.items.crystal = ItemRuleData.Crystal.new()
	rules.items.crystal.charge_capacity = 10
	rules.items.crystal.charge_capacity_step = 13
	world.turn_rules = rules
	world.player.furthest_map = 2
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE), 36)


func test_show_corpse_lays_a_dead_monster() -> void:
	var world := _world_with_monster([_cmd(Op.SHOW_CORPSE, 0)])
	world.corpse_frame = OeScriptHandler.CORPSE_FRAME
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.THING_FRAME] as Array[WorldEvent.Kind], "no death, no experience")
	assert_eq([events[0].value, events[0].detail], [0, 8])
	assert_false(world.is_living_monster(0))
	assert_null(world.blocker_at(Vector2i(5, 3)), "corpses do not block")
	assert_false(world.is_thing_hidden(0))


func test_show_corpse_shows_a_hidden_monster() -> void:
	var world := _world([_cmd(Op.SHOW_CORPSE, 0)])
	world.level.things[0].position = Vector2(5.5, 3.5)
	world.level.things[0].category = ThingCategory.Kind.MONSTER
	world.level.things[0].starts_hidden = true
	world = GridWorld.new(world.level, OeScriptHandler.new(), 1)
	world.corpse_frame = OeScriptHandler.CORPSE_FRAME
	assert_true(world.is_thing_hidden(0))
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.THING_SHOWN, WorldEvent.Kind.THING_FRAME] as Array[WorldEvent.Kind])
	assert_false(world.is_thing_hidden(0))


func test_flat_change_sets_the_water_height() -> void:
	var world := _world([_cmd(Op.FLAT_CHANGE, 0x05DC0E00), _cmd(Op.FLAT_CHANGE, 0x00000A01), _cmd(Op.GLOBAL_FLOOR, 1)])
	assert_eq(world.water_height, 0, "the level's start")
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(
		W.kinds(events),
		[WorldEvent.Kind.WATER_CHANGED] as Array[WorldEvent.Kind],
		"channel 1 and global floor change nothing",
	)
	assert_eq([events[0].value, events[0].duration_ms], [14, 1500])
	assert_eq(world.water_height, 14)


func test_ambient_switch_turns_an_entry_off_and_on() -> void:
	var world := _world([_cmd(Op.AMBIENT_SWITCH, 0x2), _cmd(Op.AMBIENT_SWITCH, 0x10005)])
	assert_true(world.is_ambient_on(2), "every entry starts on")
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq([events[0].value, events[0].detail, events[1].value, events[1].detail], [2, 0, 5, 1])
	assert_false(world.is_ambient_on(2))
	assert_true(world.is_ambient_on(5))


func test_bobbing_turns_on_and_off() -> void:
	var world := _world([_cmd(Op.BOBBING, 1), _cmd(Op.BOBBING, 0)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq([events[0].value, events[1].value], [1, 0])
	assert_false(world.water_bobbing)


func test_switch_on_shows_levers_of_subtype_2_on_the_tile_edges() -> void:
	var world := _world([_cmd(Op.SWITCH_ON, 0x0800), _cmd(Op.SWITCH_OFF, 0x0800)])
	for i in 3:
		world.level.things[i].category = ThingCategory.Kind.LEVER
	world.level.things[0].position = Vector2(1.0, 8.5) # on (0, 8)'s east edge
	world.level.things[0].entity_subtype = 2
	world.level.things[1].position = Vector2(0.5, 8.0) # on its north edge, but subtype 1
	world.level.things[1].entity_subtype = 1
	world.level.things[2].position = Vector2(2.0, 8.5) # another tile
	world.level.things[2].entity_subtype = 2
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(
		W.kinds(events),
		[WorldEvent.Kind.THING_SWITCHED, WorldEvent.Kind.SOUND, WorldEvent.Kind.THING_SWITCHED, WorldEvent.Kind.SOUND]
		as Array[WorldEvent.Kind],
	)
	assert_eq([events[0].value, events[0].detail, events[1].value], [0, 1, OeScriptHandler.SOUND_SWITCH])
	assert_eq([events[2].value, events[2].detail], [1, 0], "switch off takes subtype 1")
	assert_eq([world.lever_state(0), world.lever_state(1), world.lever_state(2)], [1, 0, -1])


func test_show_corpse_needs_a_monster() -> void:
	var world := _world([_cmd(Op.SHOW_CORPSE, 0), _cmd(Op.MESSAGE, 7)])
	assert_eq(W.kinds(world.apply(WorldCommand.Kind.USE)), [WorldEvent.Kind.MESSAGE] as Array[WorldEvent.Kind])


func test_goto_places_the_player_without_enter_scripts() -> void:
	var at_gaya := TileScript.make(
		Vector2i(11, 16),
		[ScriptCommand.make(Op.MESSAGE, 9, ScriptTrigger.enter(GridDir.SOUTH))],
	)
	var world := _world([ScriptCommand.make(Op.GOTO, 0x3100B, ScriptTrigger.USE_ANY)], [at_gaya])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(world.player_tile, Vector2i(11, 16))
	assert_eq(world.player_facing, GridDir.SOUTH)
	assert_true(
		events.any(
			func(e: WorldEvent) -> bool:
				return e.kind == WorldEvent.Kind.PLAYER_PLACED,
		)
	)
	assert_false(
		events.any(
			func(e: WorldEvent) -> bool:
				return e.kind == WorldEvent.Kind.MESSAGE,
		),
		"no enter script",
	)


func test_goto_with_direction_0xff_keeps_the_facing() -> void:
	var world := _world([ScriptCommand.make(Op.GOTO, 0xFF0302, ScriptTrigger.USE_ANY)])
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.player_tile, Vector2i(2, 3))
	assert_eq(world.player_facing, GridDir.NORTH)


func _world_with_dragon(commands: Array[ScriptCommand]) -> GridWorld:
	var world := _world(commands)
	var dragon := LevelThing.make(Vector2(11.5, 17.5), 185, 0)
	dragon.category = ThingCategory.Kind.FURNITURE
	world.level.things.append(dragon)
	world.player = OeCombatRules.new_player()
	return world


func test_head_frame_switches_the_furniture_on_that_tile() -> void:
	var world := _world_with_dragon([ScriptCommand.make(Op.HEAD_FRAME, 0x2110B, ScriptTrigger.USE_ANY)])
	var events := world.apply(WorldCommand.Kind.USE)
	var frames := W.of_kind(events, WorldEvent.Kind.THING_FRAME)
	assert_eq(frames.size(), 1)
	assert_eq(frames[0].value, world.level.things.size() - 1, "the dragon")
	assert_eq(frames[0].detail, 2)


func test_set_mood_then_require_it() -> void:
	var world := _world_with_dragon(
		[
			ScriptCommand.make(Op.SET_MOOD, 0x80, ScriptTrigger.USE_ANY),
			ScriptCommand.make(Op.REQUIRE_MOOD, 0x9F600000, ScriptTrigger.USE_ANY),
			ScriptCommand.make(Op.MESSAGE, 7, ScriptTrigger.USE_ANY),
		]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(world.player.dragon_mood, 0x80)
	assert_true(
		events.any(
			func(e: WorldEvent) -> bool:
				return e.kind == WorldEvent.Kind.MOOD_CHANGED and e.value == 0x80,
		)
	)
	assert_true(
		events.any(
			func(e: WorldEvent) -> bool:
				return e.kind == WorldEvent.Kind.MESSAGE and e.value == 7,
		),
		"0x80 is within 0x60–0x9F: runs on",
	)


func test_mood_outside_the_band_stops_the_run() -> void:
	var world := _world_with_dragon(
		[
			ScriptCommand.make(Op.REQUIRE_MOOD, 0xFFE10000, ScriptTrigger.USE_ANY),
			ScriptCommand.make(Op.MESSAGE, 7, ScriptTrigger.USE_ANY),
		]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_false(
		events.any(
			func(e: WorldEvent) -> bool:
				return e.kind == WorldEvent.Kind.MESSAGE,
		),
		"128 is not within 0xE1–0xFF; message 0 shows nothing",
	)


func _rune_door() -> GridWorld:
	var world := _world([_cmd(Op.CODE, 1), _cmd(Op.UNLOCK, 41), _cmd(Op.MESSAGE, 7)])
	world.level.strings = PackedStringArray(["", "1234"])
	world.player = OeCombatRules.new_player()
	world.player.armour = 10
	var cues := SoundCueData.new() # synthetic numbers
	cues.rune_symbol = 1
	cues.code_right = 2
	cues.code_wrong = 3
	cues.player_hurt = 4
	cues.code_right_ms = 3000
	cues.code_wrong_ms = 1100
	(world.scripts.handler as OeScriptHandler).sounds = cues
	return world


func test_the_right_code_resumes_the_script() -> void:
	var world := _rune_door()
	var events := world.apply(WorldCommand.Kind.USE)
	assert_true(WorldEvent.Kind.CODE_PROMPT in W.kinds(events))
	assert_false(WorldEvent.Kind.MESSAGE in W.kinds(events), "waits for the code")
	assert_eq(W.values(world.apply(WorldCommand.Kind.MOVE_FORWARD), WorldEvent.Kind.SOUND), [1], "each rune sounds")
	world.apply(WorldCommand.Kind.MOVE_BACK)
	world.apply(WorldCommand.Kind.TURN_LEFT)
	assert_eq(world.player_facing, GridDir.NORTH, "directions put in symbols while the prompt is open")
	events = world.apply(WorldCommand.Kind.TURN_RIGHT)
	assert_eq(W.values(events, WorldEvent.Kind.SOUND), [1, 2], "the last rune starts the right code's sound")
	assert_false(WorldEvent.Kind.CODE_RESULT in W.kinds(events), "the full code stays shown first")
	world.advance(2999)
	assert_ne(world.code_prompt, "", "not judged yet")
	events = world.advance(1)
	var result := W.of_kind(events, WorldEvent.Kind.CODE_RESULT)
	assert_eq(result.size(), 1)
	assert_eq(result[0].detail, 1)
	assert_true(WorldEvent.Kind.MESSAGE in W.kinds(events), "the script ran on")
	assert_false(world.is_door_locked(41))
	assert_eq(world.code_prompt, "")


func test_a_wrong_code_springs_the_trap_and_stops() -> void:
	var world := _rune_door()
	var health := world.player.health
	world.apply(WorldCommand.Kind.USE)
	for command: WorldCommand.Kind in [
		WorldCommand.Kind.MOVE_FORWARD,
		WorldCommand.Kind.TURN_RIGHT,
		WorldCommand.Kind.MOVE_BACK,
	]:
		world.apply(command)
	var events := world.apply(WorldCommand.Kind.TURN_LEFT)
	assert_eq(world.player.health, health, "judged after a pause")
	assert_eq(W.values(events, WorldEvent.Kind.SOUND), [1, 3], "the wrong code's sound")
	events = world.advance(1100)
	assert_eq(W.values(events, WorldEvent.Kind.SOUND), [4], "the trap's blow")
	assert_eq(world.player.health, health - OeScriptHandler.TRAP_DAMAGE, "all of it past armour")
	assert_eq(world.player.armour, 10)
	assert_false(WorldEvent.Kind.MESSAGE in W.kinds(events), "the run is dropped")
	assert_true(world.is_door_locked(41))
	assert_false(world.is_player_locked())


func test_cancelling_the_prompt_drops_the_run_without_harm() -> void:
	var world := _rune_door()
	var health := world.player.health
	world.apply(WorldCommand.Kind.USE)
	world.apply(WorldCommand.Kind.MOVE_FORWARD)
	var events := world.apply(WorldCommand.Kind.CANCEL)
	assert_false(WorldEvent.Kind.CODE_RESULT in W.kinds(events))
	assert_eq(world.player.health, health)
	assert_false(world.is_player_locked())
	world.apply(WorldCommand.Kind.TURN_LEFT)
	assert_eq(world.player_facing, GridDir.WEST, "moving again")


func test_notes_go_to_the_log_and_can_be_marked_done() -> void:
	var world := _world([_cmd(Op.NOTE, 2), _cmd(Op.NOTE_STATE, 0x10002)])
	world.level.strings = PackedStringArray(["", "", "The code is \u0081\u0082"])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_true(WorldEvent.Kind.NOTE_ADDED in W.kinds(events))
	assert_eq(world.player.notes, PackedStringArray(["The code is \u0081\u0082"]))
	assert_eq(world.player.notes_done, 1)
	assert_eq(world.player.copy().notes.size(), 1, "carried with the player")


func test_gallery_image_unlocks_and_becomes_the_page_shown() -> void:
	var world := _world([_cmd(Op.GALLERY_IMAGE, 4)])
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.player.gallery, 0b1000)
	assert_eq(world.player.gallery_page, 3)
	assert_eq(world.player.copy().gallery_page, 3, "kept between maps")
	assert_eq(Fighter.from_save(world.player.save_state()).gallery_page, -1, "a loaded game opens on the first")
	assert_eq(Fighter.from_save(world.player.save_state()).gallery, 0b1000, "saved")


func test_the_dialogue_right_after_a_gallery_unlock_is_flagged() -> void:
	var world := _world([_cmd(Op.GALLERY_IMAGE, 4), _cmd(Op.DIALOG, 0x002B0103)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(events[-1].detail, 3 | WorldEvent.GALLERY_UNLOCK)
	world = _world([_cmd(Op.DIALOG, 0x002B0103)])
	assert_eq(world.apply(WorldCommand.Kind.USE)[-1].detail, 3, "any other dialogue is not")


func test_the_log_holds_eight_notes() -> void:
	var world := _world([_cmd(Op.NOTE, 0)])
	world.level.strings = PackedStringArray(["a"])
	for i in OeScriptHandler.MAX_NOTES + 2:
		world.apply(WorldCommand.Kind.USE)
	assert_eq(world.player.notes.size(), OeScriptHandler.MAX_NOTES)


func test_turn_player_uses_change_map_directions() -> void:
	var world := _world([_cmd(Op.TURN_PLAYER, 0)])
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.player_facing, GridDir.WEST)
	assert_eq(world.player_tile, Vector2i(5, 5))


func test_screen_shake_lasts_bits_0_to_11_milliseconds() -> void:
	var world := _world([_cmd(Op.SHAKE, 0x11F41F4)]) # m01's start
	var shakes := W.of_kind(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.SHAKE)
	assert_eq(shakes.size(), 1)
	assert_eq(shakes[0].duration_ms, 500)


func test_require_item_stops_the_run_without_the_item() -> void:
	var commands := [_cmd(Op.REQUIRE_ITEM, 0x05030108), _cmd(Op.MESSAGE, 7)] as Array[ScriptCommand]
	var world := _world(commands)
	world.player = Fighter.new()
	assert_eq(
		W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE),
		[5],
		"no kind 8 item 1: failure message 5, the run stops",
	)
	world.inventory.add(8, 1, 1)
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7])


func test_require_item_counts_counted_kinds() -> void:
	var world := _world([_cmd(Op.REQUIRE_ITEM, (5 << 16) | (4 << 8) | 0), _cmd(Op.MESSAGE, 7)]) # at least 2
	world.player = Fighter.new()
	world.inventory.add(0, 4, 1)
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [])
	world.inventory.add(0, 4, 1)
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7])


func test_require_stat_tests_the_drink_level() -> void:
	var world := _world([_cmd(Op.REQUIRE_STAT, 0x2C9907), _cmd(Op.MESSAGE, 7)]) # at least 25, else 44
	world.player = Fighter.new()
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.values(events, WorldEvent.Kind.MESSAGE), [], "sober: the run stops")
	var lines := W.of_kind(events, WorldEvent.Kind.DIALOG)
	assert_eq(
		lines.map(
			func(e: WorldEvent) -> Array:
				return [e.value, e.detail],
		),
		[[44, 6]],
		"the failure line, as dialogue",
	)
	assert_false(world.scripts.is_awaiting_acknowledgement())
	world.player.drink_level = 40
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7])
	world = _world([_cmd(Op.REQUIRE_STAT, 0x1807), _cmd(Op.MESSAGE, 7)]) # at most 24, no message
	world.player = Fighter.new()
	world.player.drink_level = 25
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [])
	world.player.drink_level = 24
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7])


func test_flags_gate_trigger_if() -> void:
	var target := TileScript.make(
		Vector2i(8, 8),
		[ScriptCommand.make(Op.MESSAGE, 7, ScriptTrigger.USE_ANY)] as Array[ScriptCommand],
	)
	var world := _world(
		[_cmd(Op.TRIGGER_IF, (1 << 21) | (3 << 16) | 0x0808), _cmd(Op.TRIGGER_IF, (3 << 16) | 0x0808)],
		[target],
	)
	world.player = Fighter.new()
	assert_eq(
		W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE),
		[7],
		"flag 3 clear: only the second fires",
	)
	world = _world([_cmd(Op.SET_FLAG, 0x20 | 3), _cmd(Op.TRIGGER_IF, (1 << 21) | (3 << 16) | 0x0808)], [target])
	world.player = Fighter.new()
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7])
	assert_eq(world.player.story_flags, 1 << 3)
	assert_eq(Fighter.from_save(world.player.save_state()).story_flags, 1 << 3, "kept in saves")


func test_abort_move_in_a_leave_script_cancels_the_step() -> void:
	var world := _world(
		[],
		[
			TileScript.make(
				Vector2i(5, 5),
				[ScriptCommand.make(Op.ABORT_MOVE, 0, ScriptTrigger.leave(GridDir.WEST))] as Array[ScriptCommand],
			)
		],
	)
	world.apply(WorldCommand.Kind.STRAFE_LEFT)
	assert_eq(world.player_tile, Vector2i(5, 5))
	world.apply(WorldCommand.Kind.STRAFE_RIGHT)
	assert_eq(world.player_tile, Vector2i(6, 5), "other directions still move")


func test_fade_reports_direction_hold_and_time() -> void:
	var events := _world([_cmd(Op.FADE, 0x400007D0), _cmd(Op.FADE, 0x80000190)]).apply(WorldCommand.Kind.USE)
	assert_eq(W.kinds(events), [WorldEvent.Kind.BLACKOUT, WorldEvent.Kind.BLACKOUT] as Array[WorldEvent.Kind])
	assert_eq([events[0].value, events[0].detail, events[0].duration_ms], [0, 1, 2000], "out, black stays")
	assert_eq([events[1].value, events[1].detail, events[1].duration_ms], [1, 0, 400], "in")


func test_damage_and_knockback_on_the_player() -> void:
	var world := _world([_cmd(Op.DAMAGE, 0xFFFF0A05), _cmd(Op.KNOCKBACK, (3 << 16) | (5 << 8) | 2)])
	world.player = Fighter.new()
	world.player.health = 50
	world.player.armour = 5
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq([world.player.health, world.player.armour], [35, 5], "bytes 0 and 1 both taken past armour")
	var notice := W.of_kind(events, WorldEvent.Kind.CODE_MESSAGE)
	assert_eq([notice[0].value, notice[0].detail], [OeScriptHandler.DAMAGE_NOTICE, 5], "\"5 damage\": byte 0 only")
	assert_eq(world.player_tile, Vector2i(8, 5), "pushed east, away from (2, 5)")


func test_particles_ahead_of_the_player_and_at_a_thing() -> void:
	var world := _world(
		[
			_cmd(Op.PARTICLES, (0xFF << 15) | (1 << 10) | (9 << 5) | 5),
			_cmd(Op.THING_PARTICLES, (3 << 15) | (7 << 10) | 1),
		]
	)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(
		[events[0].value, events[0].detail, events[0].target],
		[5, 9, Vector3(5.5, 4.5, OeScriptHandler.PLAYER_EYE_Z)],
		"one tile north, eye height",
	)
	assert_eq([events[1].value, events[1].detail, events[1].target], [7, 3, world.thing_position(1)])
	var burst := OeParticles.for_event(world, events[0])[0]
	assert_eq(burst.colour, Color8(0xB4, 0x80, 0x5F))


func test_thing_size_layout_and_setup_override() -> void:
	var world := _world(
		[_cmd(Op.THING_SIZE, (2 << 16) | (0x20 << 8) | 7), _cmd(Op.THING_SIZE, (1 << 16) | (0x20 << 8))]
	)
	world.level.things[1].setup_size = 88
	world.level.start_script_tile = Vector2i(5, 4)
	world = GridWorld.new(world.level, OeScriptHandler.new(), 1)
	var events := world.apply(WorldCommand.Kind.START)
	var sizes := W.of_kind(events, WorldEvent.Kind.THING_SIZE)
	assert_eq(
		sizes.map(
			func(event: WorldEvent) -> Array:
				return [event.value, event.detail, event.duration_ms],
		),
		[[2, 0x20, 700], [1, 0x20, 0], [1, 88, 0]],
	)
	assert_eq(
		[world.thing_size(1), world.thing_size(2), world.thing_size(0)],
		[88, 0x20, -1],
		"setup writes its own size after the start script",
	)


func test_require_item_with_an_even_count_is_a_maximum() -> void:
	var world := _world([_cmd(Op.REQUIRE_ITEM, 0x05040400), _cmd(Op.MESSAGE, 7)]) # at most 2 of item 4
	world.player = Fighter.new()
	world.inventory.add(0, 4, 2)
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7])
	world.inventory.add(0, 4, 1)
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [5])
	world = _world([_cmd(Op.REQUIRE_ITEM, 0x0108), _cmd(Op.MESSAGE, 7)]) # kind 8 item 1 must not be held
	world.player = Fighter.new()
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7])
	world.inventory.add(8, 1, 1)
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [])


func test_the_spoken_require_item_fails_as_dialogue() -> void:
	var world := _world([_cmd(Op.REQUIRE_ITEM_SPOKEN, 0x42001000), _cmd(Op.MESSAGE, 7)]) # none of item 16
	world.player = Fighter.new()
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7])
	world.inventory.add(0, 16, 1)
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(W.values(events, WorldEvent.Kind.MESSAGE), [])
	var lines := W.of_kind(events, WorldEvent.Kind.DIALOG)
	assert_eq(
		lines.map(
			func(e: WorldEvent) -> Array:
				return [e.value, e.detail],
		),
		[[66, 6]],
	)


func test_a_fire_pit_lights_its_maps_hub_portal() -> void:
	var world := _world([_cmd(Op.ACTIVATE_FIRE_PIT, 0x102), _cmd(Op.ACTIVATE_FIRE_PIT, 0x000)])
	world.player = Fighter.new()
	world.player.portals_used = 0b11
	world.apply(WorldCommand.Kind.USE)
	assert_eq(world.player.portals_used, 0b110)


func test_lightning_is_shown_and_other_effects_are_reported() -> void:
	var world := _world([_cmd(Op.ANIM, 0x113B400), _cmd(Op.ANIM, 0x113D8AC)])
	var events := world.apply(WorldCommand.Kind.USE)
	assert_eq(
		W.kinds(events),
		[WorldEvent.Kind.LIGHTNING, WorldEvent.Kind.UNSUPPORTED_SCRIPT] as Array[WorldEvent.Kind],
	)
	assert_eq(events[0].duration_ms, 2000)


func test_stolen_gold_is_capped_and_kept_by_the_level() -> void:
	var world := _world([_cmd(Op.STEAL_GOLD, (31 << 16) | 50)])
	world.player = Fighter.new()
	world.player.gold = 70
	world.player.gold_found = 70
	var stolen := W.of_kind(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.GOLD_STOLEN)
	assert_eq([stolen[0].value, stolen[0].detail], [31, 50])
	world.apply(WorldCommand.Kind.USE)
	assert_eq([world.player.gold, world.player.gold_found, world.stolen_gold], [0, 0, 70])
	assert_eq(W.kinds(world.apply(WorldCommand.Kind.USE)), [] as Array[WorldEvent.Kind], "nothing left to take")
	assert_eq(world.copy_level_state().stolen_gold, 70)


func _monster_world(arg: int) -> GridWorld:
	var world := _world([_cmd(Op.RESPAWN_MONSTER, arg), _cmd(Op.MESSAGE, 7)])
	var monster := world.level.things[0]
	monster.category = ThingCategory.Kind.MONSTER
	monster.stats = CombatStats.new()
	monster.stats.health = 9
	world.player = Fighter.new()
	world.corpse_frame = OeScriptHandler.CORPSE_FRAME
	return world


const RESPAWN_AT_8_7 := (3 << 20) | (7 << 15) | (8 << 10)


func test_a_dead_monster_respawns_awake_on_the_tile() -> void:
	var world := _monster_world(RESPAWN_AT_8_7)
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [], "alive: the run stops")
	world.lay_corpse(0, Vector2i.ZERO)
	world.set_monster_flags(0, 0x3208)
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7])
	assert_eq(world.thing_tile(0), Vector2i(8, 7))
	assert_true(world.is_living_monster(0) and world.is_awake(0))
	assert_eq(world.fighter(0).health, 9)
	assert_not_null(world.blocker_at(Vector2i(8, 7)))
	assert_eq(world.thing_frame(0), -1)
	assert_eq(world.monster_flags(0), 8)


func test_a_monster_does_not_respawn_onto_the_player() -> void:
	var world := _monster_world(RESPAWN_AT_8_7)
	world.lay_corpse(0, Vector2i.ZERO)
	world.player_tile = Vector2i(8, 7)
	world.trigger(Vector2i(5, 4))
	assert_false(world.is_living_monster(0))


func test_abort_unless_open_stops_for_what_stands_on_the_tile() -> void:
	var world := _world([_cmd(Op.ABORT_UNLESS_OPEN, (2 << 5) | 3), _cmd(Op.MESSAGE, 7)]) # thing 1's tile
	world.level.things[1].category = ThingCategory.Kind.FURNITURE
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [])
	world.level.things[1].category = ThingCategory.Kind.ITEM
	assert_eq(W.values(world.apply(WorldCommand.Kind.USE), WorldEvent.Kind.MESSAGE), [7], "items do not count")
