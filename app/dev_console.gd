extends Node
## Console commands (LimboConsole; toggle with the ` key). Runtime versions
## of the command-line flags in app/main.gd, plus inspection and cheats.
## Shipped in release builds on purpose: players of a fan port may use it.

const App := preload("res://app/main.gd")
const DIRS := "nesw"

var _app: App


func _init(app: App) -> void:
	_app = app


func _ready() -> void:
	var commands: Array = [
		# Session (the flags --map, --at, --seed, --difficulty)
		[levels, "levels", "list the levels; * marks the current one"],
		[level, "level", "load a level fresh: level <id> [x] [y] [n|e|s|w]"],
		[restart, "restart", "reload the current level (stats and items carry over)"],
		[set_seed, "seed", "set the random seed and restart the level"],
		[difficulty, "difficulty", "set difficulty 0-2 and restart the level"],
		[debug_hud, "debug_hud", "toggle the in-game performance panel (F3)"],
		# Player
		[where, "where", "show level, tile, facing, stats and the tile's script state"],
		[tp, "tp", "teleport: tp <x> <y> [n|e|s|w]"],
		[heal, "heal", "restore health and armour"],
		[xp, "xp", "gain experience (levels up as in play)"],
		[give, "give", "add items: give <kind> <parameter> [count]"],
		[items, "items", "list the inventory"],
		# World
		[things, "things", "list things near the player: things [radius]"],
		[kill, "kill", "kill a monster by thing number"],
		[killall, "killall", "kill every living monster within a radius (default 3)"],
		[doors, "doors", "list doors with their state"],
		[door, "door", "door <id> open|close|lock|unlock"],
		[trigger, "trigger", "run a tile's script as the system would: trigger <x> <y>"],
		[state, "state", "show or set a tile's script state: state <x> <y> [0-9]"],
		[reveal, "reveal", "explore the whole automap"],
		[moves, "moves", "apply --moves letters (F B L R U Q N M W X)"],
		[tutorial_demo, "tutorial_demo", "try the tutorial panel once for the current player"],
		[screenshot, "screenshot", "save a screenshot (default user://screenshot.png)"],
		[save_dump, "save_dump", "write save slot 1-3 as text to user://slot-N.txt"],
	]
	for entry: Array in commands:
		var command: Callable = entry[0]
		var command_name: String = entry[1]
		var help: String = entry[2]
		LimboConsole.register_command(command, command_name, help)
	LimboConsole.add_argument_autocomplete_source(
		"level",
		0,
		func() -> PackedStringArray:
			return DsLevelImporter.LEVELS,
	)
	LimboConsole.add_argument_autocomplete_source(
		"door",
		1,
		func() -> Array:
			return ["open", "close", "lock", "unlock"],
	)
	for command_name: String in ["tp", "level"]:
		LimboConsole.add_argument_autocomplete_source(
			command_name,
			3 if command_name == "level" else 2,
			func() -> Array:
				return ["n", "e", "s", "w"],
		)


func debug_hud() -> void:
	if _world() != null:
		_app.screen.toggle_diagnostics()
		LimboConsole.close_console()


func levels() -> void:
	for id in DsLevelImporter.LEVELS:
		LimboConsole.info(("* " if id == _app.map_id else "  ") + id)


func level(id: String, x: int = -1, y: int = -1, dir: String = "") -> void:
	if id not in DsLevelImporter.LEVELS:
		LimboConsole.error("unknown level %s (see levels)" % id)
		return
	var error: String = _app.open_level(id, Vector2i(x, y), DIRS.find(dir))
	if error.is_empty():
		LimboConsole.info("loaded %s" % id)
	else:
		LimboConsole.error(error)


func restart() -> void:
	level(_app.map_id)


func set_seed(value: int) -> void:
	_app.game_seed = value
	_app.seed_fixed = true
	restart()


func difficulty(value: int) -> void:
	_app.difficulty = clampi(value, 0, 2) as OeCombatRules.Difficulty
	restart()


func where() -> void:
	var world := _world()
	if world == null:
		return
	var p := world.player
	LimboConsole.info(
		"%s \"%s\"  tile %s facing %s" % [_app.map_id, world.level.title, world.player_tile, DIRS[world.player_facing]]
	)
	LimboConsole.info(
		"health %d/%d  armour %d  level %d  xp %d  weapon %d"
		% [p.health, p.max_health, p.armour, p.level, p.experience, p.weapon]
	)
	var tile := world.player_tile
	if world.scripts.has_script(tile):
		LimboConsole.info("tile script state %d" % world.scripts.state_of(tile))
	LimboConsole.info("seed %d  difficulty %d" % [_app.game_seed, _app.difficulty])


func tp(x: int, y: int, dir: String = "") -> void:
	_change(
		func(world: GridWorld) -> void:
			world.player_tile = Vector2i(x, y)
			if DIRS.find(dir) >= 0:
				world.player_facing = DIRS.find(dir),
	)


func heal() -> void:
	_change(
		func(world: GridWorld) -> void:
			world.player.health = world.player.max_health
			world.player.armour = maxi(world.player.armour, 100),
	)


func xp(amount: int) -> void:
	_change(
		func(world: GridWorld) -> void:
			OeCombatRules.gain_experience(world, amount),
	)


func give(kind: int, parameter: int, count: int = 1) -> void:
	_change(
		func(world: GridWorld) -> void:
			world.inventory.add(kind, parameter, count),
	)
	items()


func items() -> void:
	var world := _world()
	if world == null:
		return
	for key in world.inventory.keys():
		var item_name: String = world.level.item_names.get(key, "?")
		LimboConsole.info(
			"%s  kind %d param %d  x%d" % [item_name, key >> 8, key & 0xFF, world.inventory.count(key >> 8, key & 0xFF)]
		)


func things(radius: int = 4) -> void:
	var world := _world()
	if world == null:
		return
	for i in world.level.things.size():
		var tile := world.thing_tile(i)
		if (absi(tile.x - world.player_tile.x) > radius or absi(tile.y - world.player_tile.y) > radius):
			continue
		var thing := world.level.things[i]
		var notes := PackedStringArray()
		if world.is_thing_hidden(i):
			notes.append("hidden")
		if world.is_monster(i):
			notes.append("alive %d hp" % world.fighter(i).health if world.is_living_monster(i) else "dead")
			if world.is_awake(i):
				notes.append("awake")
		LimboConsole.info(
			"#%d %s [%s] sprite %d at %s %s"
			% [
				i,
				thing.name if not thing.name.is_empty() else "-",
				ThingCategory.label(thing.category),
				thing.sprite,
				tile,
				" ".join(notes),
			]
		)


func kill(index: int) -> void:
	var world := _world()
	if world == null:
		return
	if not world.is_living_monster(index):
		LimboConsole.error("#%d is not a living monster" % index)
		return
	_change(
		func(w: GridWorld) -> void:
			w.hurt_monster(index, 1 << 20, w.player_tile),
	)


func killall(radius: int = 3) -> void:
	_change(
		func(world: GridWorld) -> void:
			for i in world.level.things.size():
				var tile := world.thing_tile(i)
				if (
					world.is_living_monster(i) and absi(tile.x - world.player_tile.x) <= radius
					and absi(tile.y - world.player_tile.y) <= radius
				):
					world.hurt_monster(i, 1 << 20, world.player_tile),
	)


func doors() -> void:
	var world := _world()
	if world == null:
		return
	for d in world.level.doors:
		LimboConsole.info(
			"door %d at %s  %s%s"
			% [
				d.id,
				d.tile(),
				"open" if world.is_door_open(d.id) else "closed",
				"  locked" if world.is_door_locked(d.id) else "",
			]
		)


func door(id: int, action: String) -> void:
	var world := _world()
	if world == null:
		return
	if not world.has_door(id):
		LimboConsole.error("no door %d (see doors)" % id)
		return
	var actions := {
		"open": func(w: GridWorld) -> void:
			w.open_door(id, w.player_tile),
		"close": func(w: GridWorld) -> void:
			w.close_door(id, w.player_tile),
		"lock": func(w: GridWorld) -> void:
			w.set_door_locked(id, true),
		"unlock": func(w: GridWorld) -> void:
			w.set_door_locked(id, false),
	}
	if not actions.has(action):
		LimboConsole.error("door action is open, close, lock or unlock")
		return
	var change: Callable = actions[action]
	_change(change)


func trigger(x: int, y: int) -> void:
	_change(
		func(world: GridWorld) -> void:
			world.trigger_detached(Vector2i(x, y)),
	)


func state(x: int, y: int, value: int = -1) -> void:
	var world := _world()
	if world == null:
		return
	var tile := Vector2i(x, y)
	if not world.scripts.has_script(tile):
		LimboConsole.error("no script on %s" % tile)
		return
	if value >= 0:
		world.scripts.set_state(tile, clampi(value, 0, 9))
	LimboConsole.info("%s state %d" % [tile, world.scripts.state_of(tile)])


func reveal() -> void:
	_change(
		func(world: GridWorld) -> void:
			world.explore_all(world.player_tile),
	)


func moves(letters: String) -> void:
	if _app.screen != null:
		_app.screen.apply_moves(letters)


func tutorial_demo() -> void:
	if _world() == null:
		return
	var opened := _app.screen.show_tutorial(
		&"dev_console",
		"Console shortcuts",
		"Press Tab to complete a command. Type help to see the available commands.",
	)
	if opened:
		LimboConsole.close_console()
	else:
		LimboConsole.info("The demo has already been dismissed or play is busy.")


func screenshot(path: String = "user://screenshot.png") -> void:
	LimboConsole.close_console()
	for i in 3:
		await RenderingServer.frame_post_draw
	var err := get_viewport().get_texture().get_image().save_png(path)
	LimboConsole.info("screenshot %s: %s" % [ProjectSettings.globalize_path(path), error_string(err)])


func save_dump(slot: int) -> void:
	var store := _app.checkpoint_store()
	if store == null or not store.has_file(slot - 1):
		LimboConsole.error("slot %d: no save" % slot)
		return
	var saved := store.read_slot(slot - 1)
	if saved.is_empty():
		LimboConsole.error("slot %d: unreadable (another layout version, or damaged)" % slot)
		return
	var path := "user://slot-%d.txt" % slot
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		LimboConsole.error("%s: %s" % [path, error_string(FileAccess.get_open_error())])
		return
	file.store_string(var_to_str(saved))
	file.close()
	LimboConsole.info(
		"slot %d: %s, written by %s, saved %s"
		% [
			slot,
			saved.get("map"),
			saved.get("game_version", "an older build"),
			Time.get_datetime_string_from_unix_time(saved.get("saved_at", 0), true),
		]
	)
	LimboConsole.info(ProjectSettings.globalize_path(path))


func _world() -> GridWorld:
	var world: GridWorld = _app.world()
	if world == null:
		LimboConsole.error("no game running")
	return world


## Changes the world outside a command and shows the result on screen.
func _change(change: Callable) -> void:
	if _world() != null:
		_app.screen.apply_outside(change)
