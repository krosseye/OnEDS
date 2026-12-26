class_name ScriptRunner
extends RefCounted
## Starts, runs, pauses and resumes tile scripts: trigger matching, states,
## once-commands, nested runs and threads.

const MAX_STATE := 9
## Runs one thread may hold.
const MAX_DEPTH := 8

var handler: ScriptHandler
var _scripts: Dictionary[Vector2i, TileScript] = { }
var _states: Dictionary[Vector2i, int] = { }
## Once-commands already used up, keyed by Vector3i(tile x, tile y, index).
var _spent: Dictionary[Vector3i, bool] = { }
## Paused threads, oldest first.
var _paused: Array[ScriptThread] = []
## Threads being executed right now; the last one is current.
var _active: Array[ScriptThread] = []


func _init(scripts: Array[TileScript], script_handler: ScriptHandler = null) -> void:
	handler = script_handler
	for script in scripts:
		_scripts[script.tile] = script
		_states[script.tile] = clampi(script.state, 0, MAX_STATE)


func has_script(tile: Vector2i) -> bool:
	return _scripts.has(tile)


func state_of(tile: Vector2i) -> int:
	return _states.get(tile, 0)


func was_spent(tile: Vector2i, command_index: int) -> bool:
	return _spent.has(Vector3i(tile.x, tile.y, command_index))


## Keeps level progress and timed waits, discarding waits on the previous visit's input.
func restore_progress(source: ScriptRunner) -> void:
	_states = source._states.duplicate()
	_spent = source._spent.duplicate()
	_paused.clear()
	for thread in source._paused:
		if not thread.awaiting_acknowledgement:
			_paused.append(thread.copy())


## Records script cursors as references to the commands in the loaded level.
func save_progress() -> Dictionary:
	var waiting: Array[Dictionary] = []
	for thread in _paused:
		if thread.awaiting_acknowledgement:
			continue
		var runs: Array[Array] = []
		for part in thread.runs:
			runs.append([part.tile, part.trigger_bits, part.state_bit, part.next_command])
		waiting.append({ "at": thread.resume_at, "runs": runs })
	return { "states": _states.duplicate(), "spent": _spent.duplicate(), "waiting": waiting }


## Restores into a freshly created runner.
func load_progress(data: Dictionary) -> bool:
	var parts := [data.get("states", { }), data.get("spent", { }), data.get("waiting", [])] # missing: empty
	if not (parts[0] is Dictionary and parts[1] is Dictionary and parts[2] is Array):
		return false
	var states: Dictionary = parts[0]
	var spent: Dictionary = parts[1]
	var waiting: Array = parts[2]
	var threads: Array[ScriptThread] = []
	for item: Variant in waiting:
		if not item is Dictionary:
			return false
		var saved: Dictionary = item
		if not saved.get("at") is int or not saved.get("runs") is Array:
			return false
		var thread := ScriptThread.new()
		thread.resume_at = saved.at
		for value: Variant in saved.runs:
			if not value is Array:
				return false
			var entry: Array = value
			if entry.size() != 4 or not _scripts.has(entry[0]):
				return false
			var tile: Vector2i = entry[0]
			var trigger_bits: int = entry[1]
			var part := ScriptThread.Run.new(tile, trigger_bits, 0)
			part.state_bit = entry[2]
			part.next_command = entry[3]
			thread.runs.append(part)
		threads.append(thread)
	_states.assign(states)
	_spent.assign(spent)
	_paused = threads
	return true


## Sets a tile's state (clamped to 0–9). Tiles without a script are left alone.
func set_state(tile: Vector2i, state: int) -> void:
	if _scripts.has(tile):
		_states[tile] = clampi(state, 0, MAX_STATE)


## The commands eligible when this tile starts in its current state.
func commands_at(tile: Vector2i, trigger_bits: int, by_player: bool) -> Array[ScriptCommand]:
	var eligible: Array[ScriptCommand] = []
	var script: TileScript = _scripts.get(tile)
	if script == null or handler == null or (by_player and not script.player_can_start):
		return eligible
	var state_bit := 1 << state_of(tile)
	for index in script.commands.size():
		var command := script.commands[index]
		if _matches(command, Vector3i(tile.x, tile.y, index), trigger_bits, state_bit):
			eligible.append(command)
	return eligible


## Whether a tile defines a command, including after its script state changes.
func defines_command(tile: Vector2i, op: int, trigger_bits: int) -> bool:
	var script: TileScript = _scripts.get(tile)
	if script != null and script.player_can_start:
		for command in script.commands:
			if command.op == op and command.triggers & trigger_bits != 0:
				return true
	return false


func _matches(command: ScriptCommand, key: Vector3i, trigger_bits: int, state_bit: int) -> bool:
	return not _spent.has(key) and command.triggers & trigger_bits != 0 and command.states & state_bit != 0


## Starts the script at `tile` on a new thread. Returns true if a command
## matched. `by_player` is false for the level and for other scripts.
## `state` >= 0 runs it in that state instead of the tile's.
func run(world: GridWorld, tile: Vector2i, trigger_bits: int, by_player: bool, state := -1) -> bool:
	var script: TileScript = _scripts.get(tile)
	if script == null or handler == null:
		return false
	if by_player and not script.player_can_start:
		return false
	var thread := ScriptThread.new()
	thread.runs.append(ScriptThread.Run.new(tile, trigger_bits, state if state >= 0 else state_of(tile)))
	return _execute(world, thread)


## Runs `first` then `then` on one new thread, so `then` waits for whatever
## `first` waits for. A tile without a script is skipped.
func run_then(world: GridWorld, first: Vector2i, then: Vector2i, trigger_bits: int) -> void:
	var thread := ScriptThread.new()
	for tile in [then, first]: # runs is a stack: the last runs first
		if _scripts.has(tile):
			thread.runs.append(ScriptThread.Run.new(tile, trigger_bits, state_of(tile)))
	if handler != null and not thread.runs.is_empty():
		_execute(world, thread)


## Pushes the script at `tile` onto the current thread; without a
## current thread, starts a new one.
func run_nested(world: GridWorld, tile: Vector2i, trigger_bits: int) -> void:
	if _active.is_empty():
		run(world, tile, trigger_bits, false)
		return
	var thread: ScriptThread = _active[-1]
	if not _scripts.has(tile) or thread.runs.size() >= MAX_DEPTH:
		return
	thread.runs.append(ScriptThread.Run.new(tile, trigger_bits, state_of(tile)))


## For handlers: the current thread waits `ms` of world time after this command.
func pause_for(world: GridWorld, ms: int) -> void:
	if not _active.is_empty():
		_active[-1].resume_at = world.time_ms + maxi(ms, 0)


## For handlers: the current thread waits for the player to acknowledge.
func pause_until_acknowledged() -> void:
	if not _active.is_empty():
		_active[-1].awaiting_acknowledgement = true


func is_awaiting_acknowledgement() -> bool:
	return _paused.any(
		func(t: ScriptThread) -> bool:
			return t.awaiting_acknowledgement,
	)


func paused_count() -> int:
	return _paused.size()


## Resumes every thread whose time is up, oldest first.
func resume_due(world: GridWorld) -> void:
	for thread: ScriptThread in _paused.duplicate():
		if thread.resume_at >= 0 and thread.resume_at <= world.time_ms:
			_paused.erase(thread)
			thread.resume_at = -1
			_execute(world, thread)


## Drops the oldest thread waiting for acknowledgement without resuming it.
func abandon_acknowledgement() -> void:
	for thread in _paused:
		if thread.awaiting_acknowledgement:
			_paused.erase(thread)
			return


func awaiting_count() -> int:
	return _paused.filter(
		func(t: ScriptThread) -> bool:
			return t.awaiting_acknowledgement,
	).size()


## Resumes the oldest thread waiting for acknowledgement, or the newest.
func acknowledge(world: GridWorld, newest := false) -> void:
	var order := _paused.duplicate()
	if newest:
		order.reverse()
	for thread: ScriptThread in order:
		if thread.awaiting_acknowledgement:
			_paused.erase(thread)
			thread.awaiting_acknowledgement = false
			_execute(world, thread)
			return


func _execute(world: GridWorld, thread: ScriptThread) -> bool:
	_active.append(thread)
	var restarted := { }
	var matched := false
	while not thread.is_finished() and not thread.is_paused():
		var current: ScriptThread.Run = thread.runs[-1]
		var commands := _scripts[current.tile].commands
		if current.next_command >= commands.size():
			thread.runs.pop_back()
			continue
		var index := current.next_command
		current.next_command += 1
		var command := commands[index]
		var key := Vector3i(current.tile.x, current.tile.y, index)
		if not _matches(command, key, current.trigger_bits, current.state_bit):
			continue
		matched = true
		var result := handler.execute(command, current.tile, world)
		if command.once and (result == ScriptHandler.Result.DONE or result == ScriptHandler.Result.PAUSE):
			_spent[key] = true
		if result == ScriptHandler.Result.STOP:
			thread.runs.erase(current)
		elif result == ScriptHandler.Result.RESTART:
			# A second restart without a pause in between would never end: stop the run.
			if restarted.has(current):
				thread.runs.erase(current)
			else:
				restarted[current] = true
				current.next_command = 0
	_active.pop_back()
	if thread.is_paused() and not thread.is_finished():
		_paused.append(thread)
	return matched
