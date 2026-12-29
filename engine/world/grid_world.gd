class_name GridWorld
extends RefCounted
## The playable world: a level plus the player's tile and facing, doors and
## tile scripts. Commands in, events out.

const NoTurnRules := preload("res://engine/world/no_turn_rules.gd")
const Automap := preload("res://engine/world/automap.gd")

var level: LevelData
var walls: WallGrid
var player_tile: Vector2i
var player_facing: int
## The tile the player was on before this one.
var player_from: Vector2i
var scripts: ScriptRunner
## Seed of `rng` when the world was made; part of a replay.
var seed_value: int
## Seeded randomness for game rules; never the global generator.
var rng: RandomNumberGenerator
## When set, every command and clock step is appended to it.
var replay: Replay
## Combat and monster turns, set by the game; never null (the default has no combat).
var turn_rules: TurnRules = NoTurnRules.new()
## The player's fighter; set by the game.
var player := Fighter.new()
## What the player carries; set by the game to carry it across levels.
var inventory := Inventory.new()
## World time in milliseconds; advances only through advance().
var time_ms := 0
## True between start and end cinematic.
var cinematic := false
## True once the player's health reached 0: no more commands.
var defeated := false
## The code an open prompt asks for (symbols "1"–"4"), empty when none is open,
## and what has been put in so far.
var code_prompt := ""
var code_entered := ""
## When a full code is judged; -1 when none waits.
var _code_due := -1
var shop_open := false
## Tiles occupied by things that block movement, with the thing's index.
var _occupied: Dictionary[Vector2i, int] = { }
## Blocking things on tile edges, by the tile their position floors to.
var _edge_blockers: Dictionary[Vector2i, Array] = { }
var _hidden: Dictionary[int, bool] = { }
var _doors: Dictionary[int, LevelDoor] = { }
var _door_at: Dictionary[Vector2i, int] = { }
var _door_open: Dictionary[int, bool] = { }
var _door_locked: Dictionary[int, bool] = { }
var _events: Array[WorldEvent] = []
## Where things are (x, y in tiles; z = height, 64 per tile) once they have
## moved; things not listed are where the level put them.
var _positions: Dictionary[int, Vector3] = { }
## Moves in progress, by thing index: [from, to, start_ms, duration_ms].
var _moves: Dictionary[int, Array] = { }
var _thing_frames: Dictionary[int, int] = { }
## Script-set size bytes (64 = normal) by thing index.
var _thing_sizes: Dictionary[int, int] = { }
var _chat_bubbles: Dictionary[int, bool] = { }

## Explored tiles, seen walls and markers; saved with these fields under its own names.
var _automap := Automap.new()

## Where each block is now (by index into level.blocks), and moves in
## progress: [from, to, start_ms, duration_ms, SlideHold]. Walls of blocks live in
## `_wall_segments`, a copy of level.walls that block moves change.
var _block_tiles: Dictionary[int, Vector2i] = { }
var _block_moves: Dictionary[int, Array] = { }
var _wall_segments: PackedVector4Array
var _base_thing_count: int

const LEVEL_PROGRESS_FIELDS := [
	&"player_tile",
	&"player_facing",
	&"player_from",
	&"time_ms",
	&"seed_value",
	&"corpse_frame",
	&"_occupied",
	&"_hidden",
	&"_door_open",
	&"_door_locked",
	&"_positions",
	&"_moves",
	&"_thing_frames",
	&"_thing_sizes",
	&"_chat_bubbles",
	&"_block_tiles",
	&"_block_moves",
	&"_awake",
	&"_monster_flags",
	&"_names",
	&"_door_names",
	&"water_height",
	&"water_bobbing",
	&"_switched",
	&"_ambient_off",
	&"_event_marks",
	&"level_totals",
	&"stolen_gold",
]

## Play time (ms), turns and experience gained in this level's earlier visits.
var level_totals := Vector3i.ZERO

## Coins taken from the player here, until their thief drops them.
var stolen_gold := 0

## One-off game events already done in this level (the original's per-map marks).
var _event_marks: Dictionary[int, bool] = { }

## Entries of the level's sound list switched off.
var _ambient_off: Dictionary[int, bool] = { }

## Water height above the floor in 1/64 tile, and whether it ripples.
var water_height := 0
var water_bobbing := false
## Levers shown switched: thing index -> true on, false off.
var _switched: Dictionary[int, bool] = { }

## Height of things whose record has none.
const DEFAULT_THING_HEIGHT := 32


## `world_seed` seeds all randomness, so the same seed and inputs always give
## the same events (docs/goals.md).
func _init(level_data: LevelData, handler: ScriptHandler = null, world_seed: int = 0) -> void:
	level = level_data
	_base_thing_count = level_data.things.size()
	_wall_segments = level_data.walls.duplicate()
	walls = WallGrid.new(_wall_segments)
	for i in level_data.blocks.size():
		_block_tiles[i] = level_data.blocks[i].tile
	player_tile = level_data.start_tile
	player_from = player_tile
	player_facing = level_data.start_facing
	water_height = level_data.water_height
	seed_value = world_seed
	rng = RandomNumberGenerator.new()
	rng.seed = world_seed
	for i in level_data.things.size():
		var thing := level_data.things[i]
		if thing.starts_hidden:
			_hidden[i] = true
		if not (ThingCategory.blocks_movement(thing.category) or thing.solid):
			continue
		var tile := thing.occupied_tile()
		if tile.x >= 0:
			_occupied[tile] = i
		elif thing.facing >= 0 and thing.category != ThingCategory.Kind.MONSTER and _on_edge(thing.position):
			var key := Vector2i(thing.position.floor())
			if not _edge_blockers.has(key):
				_edge_blockers[key] = []
			_edge_blockers[key].append(i)
	for door in level_data.doors:
		_doors[door.id] = door
		_door_at[door.tile()] = door.id
		_door_open[door.id] = door.open
		_door_locked[door.id] = door.locked
	scripts = ScriptRunner.new(level_data.scripts, handler)


## Starts the random sequence again from `world_seed`.
func reseed(world_seed: int) -> void:
	seed_value = world_seed
	rng.seed = world_seed


## A separate copy of the level's progress. The caller attaches the shared
## player state. The new visit starts with player input available.
func copy_level_state() -> GridWorld:
	# Static resources can be shared. Things can be appended and camera keys can change.
	var data := level.duplicate() as LevelData
	data.held_weapon_images = level.held_weapon_images
	data.held_weapon_action_images = level.held_weapon_action_images
	data.cast_orb_image = level.cast_orb_image
	data.cast_burst_image = level.cast_burst_image
	data.spell_orb_images = level.spell_orb_images
	data.spell_burst_images = level.spell_burst_images
	data.things = level.things.duplicate()
	var paths: Array[CameraPath] = []
	for path in level.camera_paths:
		paths.append(path.duplicate() as CameraPath)
	data.camera_paths = paths
	var other := GridWorld.new(data, scripts.handler, seed_value)
	other._base_thing_count = _base_thing_count
	other._load_fields(_save_fields())
	other.scripts.restore_progress(scripts)
	other._wall_segments = _wall_segments.duplicate()
	other.walls = WallGrid.new(other._wall_segments)
	for index: int in _fighters:
		other._fighters[index] = _fighters[index].copy()
	return other


func _save_fields() -> Dictionary:
	var state := { "rng": rng.state }
	_save_into(state, self, LEVEL_PROGRESS_FIELDS)
	_save_into(state, _automap, Automap.SAVED_FIELDS)
	return state


static func _save_into(state: Dictionary, object: Object, fields: Array) -> void:
	for field: StringName in fields:
		var value: Variant = object.get(field)
		if value is Dictionary:
			var dict: Dictionary = value
			value = dict.duplicate(true)
		elif value is PackedByteArray:
			var bytes: PackedByteArray = value
			value = bytes.duplicate()
		state[field] = value


func _load_fields(state: Dictionary) -> bool:
	if not state.get("rng") is int:
		return false
	if not (_load_from(state, self, LEVEL_PROGRESS_FIELDS) and _load_from(state, _automap, Automap.SAVED_FIELDS)):
		return false
	rng.seed = seed_value
	rng.state = state.rng
	_automap.forget_sight()
	return true


static func _load_from(state: Dictionary, object: Object, fields: Array) -> bool:
	for field: StringName in fields:
		var current: Variant = object.get(field)
		var value: Variant = state.get(field, current) # missing: keep the fresh world's
		if typeof(value) != typeof(current):
			return false
		if value is Dictionary:
			var dict: Dictionary = value
			var current_dict: Dictionary = current
			if not dict.is_same_typed(current_dict):
				return false
		object.set(field, value)
	return true


## Visit state stored as values and references into the ROM-loaded level.
func save_level_progress() -> Dictionary:
	var state := _save_fields()
	state["scripts"] = scripts.save_progress()
	var fighters := { }
	for index: int in _fighters:
		fighters[index] = _fighters[index].save_state()
	state["fighters"] = fighters
	var drops: Array[Array] = []
	for index in range(_base_thing_count, level.things.size()):
		var thing := level.things[index]
		drops.append([thing.sprite, Vector2i(thing.position.floor()), thing.amount])
	state["drops"] = drops
	var camera_keys := { }
	for number in level.camera_paths.size():
		var path := level.camera_paths[number]
		for key in path.size():
			if path.copy_flags[key] != 0:
				camera_keys[Vector2i(number, key)] = [path.positions[key], path.angles[key]]
	state["camera_keys"] = camera_keys
	return state


## Loads progress into a fresh world with the matching level data.
func load_level_progress(state: Dictionary) -> bool:
	# A missing part (a save from before it existed) loads as empty; a wrong type fails.
	var parts := [
		state.get("scripts", { }),
		state.get("fighters", { }),
		state.get("drops", []),
		state.get("camera_keys", { }),
	]
	if not (parts[0] is Dictionary and parts[1] is Dictionary and parts[2] is Array and parts[3] is Dictionary):
		return false
	var script_state: Dictionary = parts[0]
	var fighters: Dictionary = parts[1]
	var drops: Array = parts[2]
	var camera_keys: Dictionary = parts[3]
	if not _load_fields(state) or not scripts.load_progress(script_state):
		return false
	for item: Variant in drops:
		if not item is Array:
			return false
		var drop: Array = item
		if drop.size() != 3 or not drop[1] is Vector2i or not drop[2] is int:
			return false
		var template: LevelThing = level.drop_templates.get(drop[0])
		if template == null:
			return false
		var at: Vector2i = drop[1]
		var amount: int = drop[2]
		spawn_thing(template, at, amount, at)
	for key: Variant in fighters:
		if not key is int or not fighters[key] is Dictionary:
			return false
		var index: int = key
		if not is_monster(index):
			return false
		var fighter_save: Dictionary = fighters[key]
		var saved := Fighter.from_save(fighter_save)
		if saved == null:
			return false
		_fighters[index] = saved
	for index: int in _block_tiles:
		if index < 0 or index >= level.blocks.size():
			return false
		var from := level.blocks[index].tile
		var to := _block_tiles[index]
		if from != to:
			_shift_block(index, from, to)
	for key: Variant in camera_keys:
		if not key is Vector2i or key.x < 0 or key.x >= level.camera_paths.size():
			return false
		var path := level.camera_paths[key.x]
		var item: Variant = camera_keys[key]
		if key.y < 0 or key.y >= path.size() or not item is Array:
			return false
		var values: Array = item
		if values.size() != 2 or not values[0] is Vector3 or not values[1] is Vector3i:
			return false
		path.positions[key.y] = values[0]
		path.angles[key.y] = values[1]
	_events.clear()
	return true


func apply(command: WorldCommand.Kind, detail := 0) -> Array[WorldEvent]:
	_events = []
	if replay != null:
		replay.add_command(command, detail)
	if shop_open:
		match command:
			WorldCommand.Kind.SHOP_BUY:
				turn_rules.shop_buy(self, detail)
			WorldCommand.Kind.ACKNOWLEDGE, WorldCommand.Kind.CANCEL:
				# A newer thread waiting is the shopkeeper's reply: dismiss it, the shop stays.
				if scripts.awaiting_count() > 1:
					scripts.acknowledge(self, true)
				else:
					shop_open = false
					scripts.acknowledge(self)
		return _take_events()
	if not code_prompt.is_empty() and command != WorldCommand.Kind.START:
		_enter_code(command)
		return _take_events()
	if (
		is_input_held()
		and command
		in [
			WorldCommand.Kind.MOVE_FORWARD,
			WorldCommand.Kind.MOVE_BACK,
			WorldCommand.Kind.TURN_LEFT,
			WorldCommand.Kind.TURN_RIGHT,
			WorldCommand.Kind.USE,
			WorldCommand.Kind.NEXT_WEAPON,
			WorldCommand.Kind.STRAFE_LEFT,
			WorldCommand.Kind.STRAFE_RIGHT,
			WorldCommand.Kind.PASS_TURN,
			WorldCommand.Kind.DRINK,
			WorldCommand.Kind.DRINK_SELECTED,
			WorldCommand.Kind.CAST_SPELL,
		]
	):
		return _events
	var turned_from := player_facing if command in [WorldCommand.Kind.TURN_LEFT, WorldCommand.Kind.TURN_RIGHT] else -1
	match command:
		WorldCommand.Kind.TURN_LEFT:
			player_facing = GridDir.turned_left(player_facing)
			emit(WorldEvent.turned(player_tile, player_facing))
			_explore_around(player_tile)
			run_facing_script()
		WorldCommand.Kind.TURN_RIGHT:
			player_facing = GridDir.turned_right(player_facing)
			emit(WorldEvent.turned(player_tile, player_facing))
			_explore_around(player_tile)
			run_facing_script()
		WorldCommand.Kind.MOVE_FORWARD:
			if _step(player_facing):
				_take_turn()
		WorldCommand.Kind.MOVE_BACK:
			if _step(GridDir.opposite(player_facing)):
				_take_turn()
		WorldCommand.Kind.STRAFE_LEFT, WorldCommand.Kind.STRAFE_RIGHT:
			# A sideways step keeps the facing.
			var left := command == WorldCommand.Kind.STRAFE_LEFT
			if _step(GridDir.turned_left(player_facing) if left else GridDir.turned_right(player_facing)):
				_take_turn()
		WorldCommand.Kind.PASS_TURN:
			emit(WorldEvent.scripted(WorldEvent.Kind.TURN_PASSED, player_tile, 0))
			_take_turn()
		WorldCommand.Kind.DRINK:
			if turn_rules.drink(self):
				_take_turn()
		WorldCommand.Kind.DRINK_SELECTED:
			if turn_rules.drink_selected(self):
				_take_turn()
		WorldCommand.Kind.NEXT_POTION, WorldCommand.Kind.PREVIOUS_POTION:
			turn_rules.cycle_potion(self, 1 if command == WorldCommand.Kind.NEXT_POTION else -1)
		WorldCommand.Kind.USE:
			var target := player_tile + GridDir.offset(player_facing)
			var attack_target := turn_rules.player_target(self)
			if attack_target >= 0:
				var breaking := not is_monster(attack_target)
				if turn_rules.player_attacks(self, attack_target):
					if breaking: # breaking runs the tile's script as the system, even one the player cannot start
						scripts.run(self, target, ScriptTrigger.USE_ANY, false)
					_take_turn()
			else:
				var interacted := scripts.run(self, target, ScriptTrigger.use(player_facing), true)
				if not interacted:
					interacted = turn_rules.use_ahead(self, target)
				if interacted or turn_rules.player_attacks_empty(self):
					_take_turn()
		WorldCommand.Kind.CAST_SPELL:
			if turn_rules.cast_spell(self, detail):
				_take_turn()
		WorldCommand.Kind.NEXT_WEAPON:
			turn_rules.next_weapon(self)
		WorldCommand.Kind.START:
			_explore_around(player_tile)
			if level.start_script_tile.x >= 0:
				scripts.run(self, level.start_script_tile, ScriptTrigger.USE_ANY, false)
			# Monster setup follows the level-start script and writes its own size.
			for index: int in _thing_sizes.keys():
				if level.things[index].setup_size > 0:
					emit(
						WorldEvent.scripted(
							WorldEvent.Kind.THING_SIZE,
							player_tile,
							index,
							level.things[index].setup_size,
						)
					)
			turn_rules.level_started(self)
		WorldCommand.Kind.ACKNOWLEDGE:
			scripts.acknowledge(self)
	if not cinematic and not defeated:
		turn_rules.player_looked(self, turned_from)
	return _take_events()


## Lets `ms` milliseconds of world time pass; paused scripts whose time is up
## resume. Only WorldClock and Replay call this (docs/goals.md seam 2).
func advance(ms: int) -> Array[WorldEvent]:
	_events = []
	if replay != null:
		replay.add_time(ms)
	time_ms += maxi(ms, 0)
	if _code_due >= 0 and time_ms >= _code_due:
		_code_due = -1
		_judge_code()
	_finish_moves()
	_update_block_moves()
	scripts.resume_due(self)
	return _take_events()


## True while a script waits for the player or a cinematic runs.
func is_player_locked() -> bool:
	return defeated or cinematic or scripts.is_awaiting_acknowledgement()


## True while the player's commands do nothing: also during a script's timed wait
## and while a block that holds them slides.
func is_input_held() -> bool:
	return is_player_locked() or scripts.paused_count() > 0 or _is_slide_holding(SlideHold.PLAYER)


## Opens a prompt for `code`; the script that asks should then wait for
## acknowledgement.
func open_code_prompt(code: String) -> void:
	code_prompt = code
	code_entered = ""
	emit(WorldEvent.scripted(WorldEvent.Kind.CODE_PROMPT, player_tile, code.length(), 0))


## Forward, back, left and right put in symbols 1–4; cancel closes the prompt;
## other commands do nothing while it is open.
func _enter_code(command: WorldCommand.Kind) -> void:
	const SYMBOLS := {
		WorldCommand.Kind.MOVE_FORWARD: "1",
		WorldCommand.Kind.MOVE_BACK: "2",
		WorldCommand.Kind.TURN_LEFT: "3",
		WorldCommand.Kind.TURN_RIGHT: "4",
	}
	if _code_due >= 0:
		return # the full code is being judged
	if command == WorldCommand.Kind.CANCEL:
		code_entered = ""
	elif SYMBOLS.has(command):
		code_entered += SYMBOLS[command]
		emit(WorldEvent.scripted(WorldEvent.Kind.CODE_PROMPT, player_tile, code_prompt.length(), code_entered.length()))
		scripts.handler.code_symbol(self, code_entered, code_prompt)
		if code_entered.length() < code_prompt.length():
			return
		var wait := scripts.handler.code_wait_ms(self, code_entered, code_prompt)
		if wait > 0:
			_code_due = time_ms + wait
			return
	else:
		return
	_judge_code()


func _judge_code() -> void:
	var code := code_prompt
	var entered := code_entered
	code_prompt = ""
	code_entered = ""
	emit(WorldEvent.scripted(WorldEvent.Kind.CODE_PROMPT, player_tile, 0, entered.length()))
	scripts.handler.code_finished(self, entered, code)


func set_cinematic(on: bool, at: Vector2i) -> void:
	cinematic = on
	emit(WorldEvent.scripted(WorldEvent.Kind.CINEMATIC_STARTED if on else WorldEvent.Kind.CINEMATIC_ENDED, at, 0))


## Events emitted outside a command (dev tools change the world directly);
## clears them.
func take_events() -> Array[WorldEvent]:
	return _take_events()


func _take_events() -> Array[WorldEvent]:
	var events := _events
	_events = []
	return events


## Adds an event to the result of the command being applied.
func emit(event: WorldEvent) -> void:
	match event.kind:
		WorldEvent.Kind.THING_FRAME:
			_thing_frames[event.value] = event.detail
		WorldEvent.Kind.THING_SIZE:
			_thing_sizes[event.value] = event.detail
		WorldEvent.Kind.CHAT_BUBBLE:
			_chat_bubbles[event.value] = event.detail == 1
	_events.append(event)


## Runs a tile's script for the system on a new thread in `state`.
func run_tile_in_state(tile: Vector2i, state: int) -> void:
	scripts.run(self, tile, ScriptTrigger.USE_ANY, false, state)


## Sets one-off event `mark` for this level; false when it was already set.
func mark_event(mark: int) -> bool:
	if _event_marks.has(mark):
		return false
	_event_marks[mark] = true
	return true


## Runs another tile's script for the system on the current thread.
func trigger(tile: Vector2i) -> void:
	scripts.run_nested(self, tile, ScriptTrigger.USE_ANY)


## Runs another tile's script for the system on a new thread.
func trigger_detached(tile: Vector2i) -> void:
	scripts.run(self, tile, ScriptTrigger.USE_ANY, false)


## Ignore the destination occupant only when asking whether something else blocks the step.
func can_step(from: Vector2i, to: Vector2i, ignore_occupant: bool = false) -> bool:
	if walls.is_step_blocked(from, to):
		return false
	if level.is_solid(to):
		return false
	if _door_at.has(to) and not _door_open[_door_at[to]]:
		return false
	if _edge_blocked(from, to):
		return false
	return ignore_occupant or blocker_at(to) == null


## A blocking thing on a tile edge is a line along that edge (its facing gives
## the axis); a step whose centre-to-centre segment crosses it is blocked. Only
## things in the two tiles count.
func _edge_blocked(from: Vector2i, to: Vector2i) -> bool:
	for key: Vector2i in [from, to]:
		for index: int in _edge_blockers.get(key, []):
			if _hidden.has(index):
				continue
			var thing := level.things[index]
			var across_y := thing.facing == GridDir.NORTH or thing.facing == GridDir.SOUTH
			var a := from.y + 0.5 if across_y else from.x + 0.5
			var b := to.y + 0.5 if across_y else to.x + 0.5
			var line := thing.position.y if across_y else thing.position.x
			if a != b and line >= minf(a, b) and line <= maxf(a, b):
				return true
	return false


static func _on_edge(at: Vector2) -> bool:
	var fraction := at - at.floor()
	return fraction == Vector2(0, 0.5) or fraction == Vector2(0.5, 0)


## The blocking thing in `tile`, or null.
func blocker_at(tile: Vector2i) -> LevelThing:
	if not _occupied.has(tile) or _hidden.has(_occupied[tile]):
		return null
	return level.things[_occupied[tile]]


## Tiles reachable from `from` by steps alone, with doors as they are now.
func reachable_from(from: Vector2i) -> Array[Vector2i]:
	var seen := { from: true }
	var queue: Array[Vector2i] = [from]
	var result: Array[Vector2i] = []
	while not queue.is_empty():
		var tile: Vector2i = queue.pop_front()
		result.append(tile)
		for dir in 4:
			var next := tile + GridDir.offset(dir)
			if not seen.has(next) and can_step(tile, next):
				seen[next] = true
				queue.append(next)
	return result


func has_door(id: int) -> bool:
	return _doors.has(id)


func door_at(tile: Vector2i) -> LevelDoor:
	return _doors.get(_door_at[tile]) if _door_at.has(tile) else null


func door_by_id(id: int) -> LevelDoor:
	return _doors.get(id)


func is_door_open(id: int) -> bool:
	return _door_open.get(id, false)


func is_door_locked(id: int) -> bool:
	return _door_locked.get(id, false)


## Opens a door; false when it is locked, already open or unknown.
func open_door(id: int, at: Vector2i) -> bool:
	if not _doors.has(id) or _door_locked[id] or _door_open[id]:
		return false
	_door_open[id] = true
	emit(WorldEvent.scripted(WorldEvent.Kind.DOOR_OPENED, at, id))
	return true


## Closes a door; false when it is locked, already closed or unknown.
func close_door(id: int, at: Vector2i) -> bool:
	if not _doors.has(id) or _door_locked[id] or not _door_open[id]:
		return false
	_door_open[id] = false
	emit(WorldEvent.scripted(WorldEvent.Kind.DOOR_CLOSED, at, id))
	return true


func set_door_locked(id: int, locked: bool) -> void:
	var door: LevelDoor = _doors.get(id)
	if door == null or _door_locked[id] == locked:
		return
	_door_locked[id] = locked
	emit(WorldEvent.scripted(WorldEvent.Kind.DOOR_LOCK_CHANGED, door.tile(), id, int(locked)))


## Sets the water height; the view shows the change over `duration_ms`.
func set_water(height: int, duration_ms: int, at: Vector2i) -> void:
	water_height = height
	var event := WorldEvent.scripted(WorldEvent.Kind.WATER_CHANGED, at, height)
	event.duration_ms = duration_ms
	emit(event)


func set_water_bobbing(on: bool, at: Vector2i) -> void:
	water_bobbing = on
	emit(WorldEvent.scripted(WorldEvent.Kind.WATER_BOBBING, at, int(on)))


## Shows levers of entity `subtype` on `tile` or its edges switched on or off.
func switch_levers(tile: Vector2i, subtype: int, on: bool, at: Vector2i) -> void:
	for i in level.things.size():
		var thing := level.things[i]
		var p := thing.position
		var on_tile := p.x >= tile.x and p.x <= tile.x + 1 and p.y >= tile.y and p.y <= tile.y + 1
		if thing.category == ThingCategory.Kind.LEVER and thing.entity_subtype == subtype and on_tile:
			_switched[i] = on
			emit(WorldEvent.scripted(WorldEvent.Kind.THING_SWITCHED, at, i, int(on)))


## Switches an entry of the level's sound list.
func set_ambient(entry: int, on: bool, at: Vector2i) -> void:
	if on:
		_ambient_off.erase(entry)
	else:
		_ambient_off[entry] = true
	emit(WorldEvent.scripted(WorldEvent.Kind.AMBIENT_SWITCHED, at, entry, int(on)))


func is_ambient_on(entry: int) -> bool:
	return not _ambient_off.has(entry)


## Whether a lever shows switched on, off, or -1 when no script has switched it.
func lever_state(index: int) -> int:
	return int(_switched[index]) if _switched.has(index) else -1


## Shows or hides a thing; hidden things do not block.
func set_thing_hidden(index: int, hidden: bool, at: Vector2i) -> void:
	if index < 0 or index >= level.things.size():
		return
	if hidden:
		_hidden[index] = true
	else:
		_hidden.erase(index)
		_reclaim_tile(index)
	emit(WorldEvent.scripted(WorldEvent.Kind.THING_HIDDEN if hidden else WorldEvent.Kind.THING_SHOWN, at, index))


## A blocker shown again takes back its tile when free: a monster may have
## walked over it while it was hidden, and leaving erased the tile's entry.
func _reclaim_tile(index: int) -> void:
	var thing := level.things[index]
	if not (ThingCategory.blocks_movement(thing.category) or thing.solid):
		return
	if is_monster(index) and not is_living_monster(index):
		return
	var tile := _tile_at_centre(thing_position(index))
	if tile.x >= 0 and blocker_at(tile) == null:
		_occupied[tile] = index


## Adds a copy of `template` standing at the centre of `tile` (a monster's
## drop); returns its thing index. It does not block.
func spawn_thing(template: LevelThing, tile: Vector2i, amount: int, at: Vector2i) -> int:
	var thing: LevelThing = template.duplicate()
	thing.position = Vector2(tile) + Vector2(0.5, 0.5)
	thing.amount = amount
	level.things.append(thing)
	var index := level.things.size() - 1
	emit(WorldEvent.scripted(WorldEvent.Kind.THING_SPAWNED, at, index))
	return index


## Visible things with an item key standing at the centre of `tile`.
func items_at(tile: Vector2i) -> Array[int]:
	var out: Array[int] = []
	for index in level.things.size():
		if (
			level.things[index].item_key >= 0 and not _hidden.has(index)
			and _tile_at_centre(thing_position(index)) == tile
		):
			out.append(index)
	return out


## Heals the player up to the maximum; returns the health gained.
func heal_player(amount: int) -> int:
	var gained := clampi(amount, 0, player.max_health - player.health)
	player.health += gained
	return gained


func is_thing_hidden(index: int) -> bool:
	return _hidden.has(index)


func thing_frame(index: int) -> int:
	return _thing_frames.get(index, -1)


## The size byte a script gave a thing; -1 when none did.
func thing_size(index: int) -> int:
	return _thing_sizes.get(index, -1)


func has_chat_bubble(index: int) -> bool:
	return _chat_bubbles.get(index, false)


## Ongoing moves after restoring a visit, with their remaining durations.
func continuing_moves() -> Array[WorldEvent]:
	var events: Array[WorldEvent] = []
	for index: int in _moves:
		var move: Array = _moves[index]
		var event := WorldEvent.scripted(WorldEvent.Kind.THING_MOVING, player_tile, index)
		event.target = move[1]
		event.duration_ms = move[2] + move[3] - time_ms
		events.append(event)
	for index: int in _block_moves:
		var move: Array = _block_moves[index]
		var event := WorldEvent.scripted(WorldEvent.Kind.BLOCK_MOVING, player_tile, index)
		event.from_tile = move[0]
		event.to_tile = move[1]
		event.duration_ms = move[2] + move[3] - time_ms
		events.append(event)
	return events


## A thing's position now (x, y in tiles, z height), part-way along a move
## when one is in progress.
func thing_position(index: int) -> Vector3:
	if _moves.has(index):
		var move := _moves[index]
		var start: Vector3 = move[0]
		var end: Vector3 = move[1]
		var began: int = move[2]
		var duration: int = move[3]
		var t := clampf(float(time_ms - began) / maxf(duration, 1), 0.0, 1.0)
		return start.lerp(end, t)
	if _positions.has(index):
		return _positions[index]
	var thing := level.things[index]
	return Vector3(thing.position.x, thing.position.y, thing.height if thing.height >= 0 else DEFAULT_THING_HEIGHT)


func is_thing_moving(index: int) -> bool:
	return _moves.has(index)


## Moves a thing in a straight line to `to` over `duration_ms` of world time.
## With `duration_ms` 0 it arrives at once; `slide_ms` then tells presentation
## how long to show the move (the world does not wait).
func move_thing(index: int, to: Vector3, duration_ms: int, at: Vector2i, slide_ms := 0) -> void:
	if index < 0 or index >= level.things.size():
		return
	var from := thing_position(index)
	_moves.erase(index)
	if duration_ms <= 0:
		_arrive(index, to, slide_ms)
		return
	_moves[index] = [from, to, time_ms, duration_ms]
	var event := WorldEvent.scripted(WorldEvent.Kind.THING_MOVING, at, index)
	event.target = to
	event.duration_ms = duration_ms
	emit(event)


func _finish_moves() -> void:
	var done: Array = []
	for index: int in _moves:
		var move := _moves[index]
		if time_ms >= move[2] + move[3]:
			done.append([move[2] + move[3], index])
	done.sort()
	for entry: Array in done:
		var index: int = entry[1]
		var to: Vector3 = _moves[index][1]
		_moves.erase(index)
		_arrive(index, to)


func _arrive(index: int, to: Vector3, slide_ms := 0) -> void:
	var before := _tile_at_centre(thing_position(index))
	_positions[index] = to
	if ThingCategory.blocks_movement(level.things[index].category):
		if _occupied.get(before, -1) == index:
			_occupied.erase(before)
		var after := _tile_at_centre(to)
		if after.x >= 0:
			_occupied[after] = index
	var event := WorldEvent.scripted(WorldEvent.Kind.THING_ARRIVED, Vector2i(int(to.x), int(to.y)), index)
	event.target = to
	event.duration_ms = slide_ms
	emit(event)


## The tile whose centre `p` is at, or (-1, -1).
static func _tile_at_centre(p: Vector3) -> Vector2i:
	var flat := Vector2(p.x, p.y)
	if flat - flat.floor() != Vector2(0.5, 0.5):
		return Vector2i(-1, -1)
	return Vector2i(flat.floor())


## Monsters act after a turn-taking action.
func _take_turn() -> void:
	player.turns += 1
	if player.is_alive():
		turn_rules.monsters_act(self)
	if not _is_slide_holding(SlideHold.PLAYER):
		for index: int in _block_moves.keys():
			var move := _block_moves[index]
			if move.size() > 4 and move[4] == SlideHold.TURN_END:
				_block_arrive(index)


var _move_aborted := false


## A leave script cancels the step being taken.
func abort_move() -> void:
	_move_aborted = true


## A step runs scripts in order: leave, move, enter. True if the player moved.
func _step(dir: int) -> bool:
	var target := player_tile + GridDir.offset(dir)
	if not can_step(player_tile, target):
		emit(WorldEvent.bumped(player_tile, target, player_facing))
		return false
	var from := player_tile
	_move_aborted = false
	scripts.run(self, from, ScriptTrigger.leave(dir), true)
	if _move_aborted:
		return false
	player_tile = target
	player_from = from
	emit(WorldEvent.moved(from, target, player_facing))
	_explore_around(target)
	scripts.run(self, target, ScriptTrigger.enter(dir) | ScriptTrigger.facing(player_facing), true)
	turn_rules.player_arrived(self)
	return true


func is_explored(tile: Vector2i) -> bool:
	return _automap.is_explored(tile)


## Markers by tile, as bits: bit k set = a kind k marker (kinds stack).
func map_markers() -> Dictionary[Vector2i, int]:
	return _automap.markers()


func set_map_marker(tile: Vector2i, kind: int, at: Vector2i) -> void:
	if _automap.set_marker(tile, kind):
		emit(WorldEvent.scripted(WorldEvent.Kind.MAP_CHANGED, at, 0))


## Clears one kind from the tile.
func clear_map_marker(tile: Vector2i, kind: int, at: Vector2i) -> void:
	if _automap.clear_marker(tile, kind):
		emit(WorldEvent.scripted(WorldEvent.Kind.MAP_CHANGED, at, 0))


## Gives the map inside `rect`; see Automap.give_map.
func give_map(rect: Rect2i, revealed_kind: int, at: Vector2i) -> void:
	_map_changed(_automap.give_map(self, rect, revealed_kind), at)


## Explores every tile inside the level (the console's whole-map cheat).
func explore_all(at: Vector2i) -> void:
	_map_changed(_automap.explore_all(self), at)


## Wall segments seen so far, as they are now.
func seen_walls() -> PackedVector4Array:
	return _automap.seen_walls(_wall_segments)


## Solid tile faces seen so far, as segments in tiles.
func seen_solid_edges() -> PackedVector4Array:
	return _automap.seen_solid_edges()


## Explores around the player's tile and marks what they see.
func _explore_around(tile: Vector2i) -> void:
	_map_changed(_automap.explore_around(self, tile), tile)


func _map_changed(changed: int, at: Vector2i) -> void:
	if changed > 0:
		emit(WorldEvent.scripted(WorldEvent.Kind.MAP_CHANGED, at, changed))


## The script under the player answers the way they now face, after a turn or a placement.
func run_facing_script() -> void:
	scripts.run(self, player_tile, ScriptTrigger.facing(player_facing), true)


## Puts the player on `tile` without a step: no leave or enter scripts, no
## pickups. `facing` < 0 keeps the facing.
func place_player(tile: Vector2i, facing: int) -> void:
	var from := player_tile
	player_tile = tile
	if tile != from: # a turn on the spot is not a move
		player_from = from
	if facing >= 0:
		player_facing = facing
	_explore_around(tile)
	emit(WorldEvent.placed(from, tile, player_facing))


## Pushes the player `tiles` away from `from` on each axis in turn, x first,
## stopping on an axis at the first blocked step.
func knock_player_back(from: Vector2i, tiles: int) -> void:
	var to := player_tile
	var away := (player_tile - from).sign()
	for axis: Vector2i in [Vector2i(away.x, 0), Vector2i(0, away.y)]:
		if axis == Vector2i.ZERO:
			continue
		for i in tiles:
			if not can_step(to, to + axis):
				break
			to += axis
	if to != player_tile:
		place_player(to, -1)


## Index of the block in `tile` now, or -1.
func block_at(tile: Vector2i) -> int:
	for index: int in _block_tiles:
		if _block_tiles[index] == tile:
			return index
	return -1


func block_tile(index: int) -> Vector2i:
	return _block_tiles.get(index, Vector2i(-1, -1))


## Exact position of a block while its movement is in progress.
func block_position(index: int) -> Vector2:
	var move: Array = _block_moves.get(index, [])
	if move.is_empty():
		return Vector2(block_tile(index))
	var from: Vector2i = move[0]
	var to: Vector2i = move[1]
	var began: int = move[2]
	var duration: int = move[3]
	var fraction := clampf(float(time_ms - began) / maxi(duration, 1), 0.0, 1.0)
	return Vector2(from).lerp(Vector2(to), fraction)


## True when the straight line from the player's tile centre to `point`
## (tiles) crosses no wall and no closed door.
func player_sees(point: Vector2) -> bool:
	return sees(Vector2(player_tile) + Vector2(0.5, 0.5), point)


## No wall or closed door crosses the line from `eye` to `point` (in tiles).
func sees(eye: Vector2, point: Vector2) -> bool:
	for w in _wall_segments:
		if _line_meets(eye, point, Vector2(w.x, w.y), Vector2(w.z, w.w)):
			return false
	for door in level.doors:
		var s := door.segment
		if not _door_open[door.id] and _line_meets(eye, point, Vector2(s.x, s.y), Vector2(s.z, s.w)):
			return false
	return true


## Segments p-q and a-b cross or touch, p and q excluded from touching.
static func _line_meets(p: Vector2, q: Vector2, a: Vector2, b: Vector2) -> bool:
	var d1 := (b - a).cross(p - a)
	var d2 := (b - a).cross(q - a)
	var d3 := (q - p).cross(a - p)
	var d4 := (q - p).cross(b - p)
	return d1 * d2 < 0.0 and d3 * d4 <= 0.0


## Wall segments as they are now (blocks moved); same order as level.walls.
func wall_segments() -> PackedVector4Array:
	return _wall_segments


## Whether a sliding block keeps the player from acting: never, until it is
## there, or not at all but then it is there by the end of the turn.
enum SlideHold {
	NONE,
	PLAYER,
	TURN_END,
}


## Slides the block in `from` to `to` over `duration_ms`; false when no block is there.
func move_block(from: Vector2i, to: Vector2i, duration_ms: int, at: Vector2i, hold := SlideHold.NONE) -> bool:
	var index := block_at(from)
	if index < 0 or _block_moves.has(index):
		return false
	_block_moves[index] = [from, to, time_ms, duration_ms, hold]
	if duration_ms <= 0:
		_block_arrive(index)
		return true
	var event := WorldEvent.scripted(WorldEvent.Kind.BLOCK_MOVING, at, index)
	event.from_tile = from
	event.to_tile = to
	event.duration_ms = duration_ms
	emit(event)
	return true


## A sliding block fills the tile its centre is in.
func _update_block_moves() -> void:
	for index: int in _block_moves.keys():
		var move := _block_moves[index]
		if time_ms >= move[2] + move[3]:
			_block_arrive(index)
		else:
			_block_enter(index, Vector2i((block_position(index) + Vector2(0.5, 0.5)).floor()))


func _block_arrive(index: int) -> void:
	var move := _block_moves[index]
	var to: Vector2i = move[1]
	_block_moves.erase(index)
	_block_enter(index, to)
	var event := WorldEvent.scripted(WorldEvent.Kind.BLOCK_ARRIVED, to, index)
	event.from_tile = move[0]
	emit(event)


func _block_enter(index: int, tile: Vector2i) -> void:
	var from := _block_tiles[index]
	if tile == from:
		return
	turn_rules.block_entering(self, tile, (tile - from).sign())
	_shift_block(index, from, tile)


func _shift_block(index: int, from: Vector2i, to: Vector2i) -> void:
	var shift := Vector2(to - from)
	for wall_index in level.blocks[index].walls:
		var w := _wall_segments[wall_index]
		_wall_segments[wall_index] = Vector4(w.x + shift.x, w.y + shift.y, w.z + shift.x, w.w + shift.y)
	walls = WallGrid.new(_wall_segments)
	_automap.forget_sight()
	_block_tiles[index] = to


func _is_slide_holding(hold: SlideHold) -> bool:
	return _block_moves.values().any(
		func(move: Array) -> bool:
			return move.size() > 4 and move[4] == hold, # absent in older saves
	)


var _awake: Dictionary[int, bool] = { }
var _monster_flags: Dictionary[int, int] = { }
var _names: Dictionary[int, int] = { }
## Door id → string number of its script-given name.
var _door_names: Dictionary[int, int] = { }


func is_monster(index: int) -> bool:
	return index >= 0 and index < level.things.size() and level.things[index].category == ThingCategory.Kind.MONSTER


func is_awake(index: int) -> bool:
	return _awake.has(index)


## Wakes a monster; false when the thing does not exist. Non-monsters are
## left alone (still true: the command ran).
func wake_monster(index: int, at: Vector2i) -> bool:
	if index < 0 or index >= level.things.size():
		return false
	if is_monster(index) and not _awake.has(index):
		_awake[index] = true
		emit(WorldEvent.scripted(WorldEvent.Kind.MONSTER_WOKE, at, index))
		turn_rules.monster_woke(self, index)
	return true


func monster_flags(index: int) -> int:
	return _monster_flags.get(index, 0)


func set_monster_flags(index: int, value: int) -> void:
	if is_monster(index):
		_monster_flags[index] = value & 0xFFFF


## String number of a thing's script-given name, or -1.
func thing_name(index: int) -> int:
	return _names.get(index, -1)


func name_thing(index: int, string_number: int, at: Vector2i) -> void:
	if index < 0 or index >= level.things.size():
		return
	_names[index] = string_number
	emit(WorldEvent.scripted(WorldEvent.Kind.THING_NAMED, at, index, string_number))


## A name command aimed at a door's tile names the door (the original's doors are things).
func name_door(door: LevelDoor, string_number: int) -> void:
	_door_names[door.id] = string_number


## String number of the door's script-given name, or -1.
func door_name(door: LevelDoor) -> int:
	return _door_names.get(door.id, -1)


## Index of a thing standing at the centre of `tile`, or -1.
func thing_at(tile: Vector2i) -> int:
	for index in level.things.size():
		if _hidden.has(index):
			continue
		var p := thing_position(index)
		if _tile_at_centre(p) == tile:
			return index
	return -1


## Fighters for monsters, made from their starting stats on first use.
var _fighters: Dictionary[int, Fighter] = { }
## Sprite frame a dead monster is shown with; -1 hides it instead. Set by the game.
var corpse_frame := -1


## The monster's fighter (all zero when it has no starting stats), or null
## for a thing that is not a monster.
func fighter(index: int) -> Fighter:
	if _fighters.has(index):
		return _fighters[index]
	if not is_monster(index):
		return null
	var stats := level.things[index].stats
	_fighters[index] = Fighter.new() if stats == null else Fighter.from_stats(stats)
	return _fighters[index]


func is_living_monster(index: int) -> bool:
	if not is_monster(index) or is_thing_hidden(index):
		return false
	var f: Fighter = _fighters.get(index)
	if f != null:
		return f.is_alive()
	var stats := level.things[index].stats
	return stats != null and stats.health > 0


## A monster's stat by CombatStats.Stat number, or -1.
func monster_stat(index: int, stat: int) -> int:
	var f := fighter(index)
	return -1 if f == null else f.stat(stat)


func set_monster_stat(index: int, stat: int, value: int) -> void:
	var f := fighter(index)
	if f != null:
		f.set_stat(stat, value)


## Takes `damage` off a monster; at 0 it dies.
func hurt_monster(index: int, damage: int, at: Vector2i) -> void:
	var f := fighter(index)
	if f == null or not f.is_alive():
		return
	f.health = maxi(f.health - damage, 0)
	if not f.is_alive():
		emit(WorldEvent.scripted(WorldEvent.Kind.THING_DIED, at, index))
		_remains(index, at)
		turn_rules.monster_died(self, index, f)


## Smashes a breakable thing, with the other pieces of the same sprite on
## its tile and the tile's edges (a barricade's side panels); they stop
## blocking.
func break_thing(index: int, at: Vector2i) -> void:
	var thing := level.things[index]
	var tile := Vector2i(thing.position.floor())
	for i in level.things.size():
		var p := level.things[i].position
		var on_tile := p.x >= tile.x and p.x <= tile.x + 1 and p.y >= tile.y and p.y <= tile.y + 1
		if i == index or (level.things[i].sprite == thing.sprite and on_tile):
			set_thing_hidden(i, true, at)
	emit(WorldEvent.scripted(WorldEvent.Kind.THING_BROKEN, at, index))


## A monster that is dead from the start (a script's "show corpse"): no fight,
## no experience. False when the thing is not a monster.
func lay_corpse(index: int, at: Vector2i) -> bool:
	var f := fighter(index)
	if f == null:
		return false
	f.health = 0
	if is_thing_hidden(index):
		set_thing_hidden(index, false, at)
	_remains(index, at)
	return true


## A dead monster stands again on `tile` with its starting stats, asleep.
func respawn_monster(index: int, tile: Vector2i, at: Vector2i) -> void:
	_fighters.erase(index)
	if is_thing_hidden(index):
		set_thing_hidden(index, false, at)
	emit(WorldEvent.scripted(WorldEvent.Kind.THING_FRAME, at, index, -1))
	move_thing(index, Vector3(tile.x + 0.5, tile.y + 0.5, DEFAULT_THING_HEIGHT), 0, at)


## A dead monster stops acting and blocking; it stays as its corpse frame, or
## is hidden when the game has none.
func _remains(index: int, at: Vector2i) -> void:
	_awake.erase(index)
	if corpse_frame < 0:
		set_thing_hidden(index, true, at)
		return
	var tile := _tile_at_centre(thing_position(index))
	if _occupied.get(tile, -1) == index:
		_occupied.erase(tile)
	emit(WorldEvent.scripted(WorldEvent.Kind.THING_FRAME, at, index, corpse_frame))


## Applies a hit. Armour loses one durability on a hit that goes through it.
## `reduction` includes any defense bonus for this particular attack.
func hurt_player(damage: int, past_armour := false, reduction := -1) -> void:
	if damage <= 0 or not player.is_alive():
		return
	var to_armour := 1 if player.armour > 0 and not past_armour else 0
	player.armour -= to_armour
	var absorbed := to_armour
	if not past_armour and reduction >= 0:
		absorbed = mini(reduction, damage)
	player.health = maxi(player.health - (damage - absorbed), 0)
	if not player.is_alive():
		defeated = true
		player.deaths += 1
		# The roll picks the wand's remark.
		emit(WorldEvent.scripted(WorldEvent.Kind.PLAYER_DEFEATED, player_tile, rng.randi_range(0, 255)))


## The tile a thing stands on now, or (-1, -1).
func thing_tile(index: int) -> Vector2i:
	return _tile_at_centre(thing_position(index))


## Takes an awake monster out of play until it is woken again.
func sleep_monster(index: int) -> void:
	_awake.erase(index)


## Awake monsters in the order they woke (the original's active list).
func awake_monsters() -> Array[int]:
	var out: Array[int] = []
	out.assign(_awake.keys())
	return out
