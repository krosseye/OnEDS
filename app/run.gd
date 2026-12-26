extends RefCounted
## One playthrough: the player and inventory carried between levels, the
## levels left behind, and how the current level was entered, which Restart
## Level goes back to. A new game is a new Run.

## The player's fighter, kept across level changes.
var player := OeCombatRules.new_player()
var inventory := OeCombatRules.new_inventory()
## Departed levels, held for this game. The current visit uses an independent copy.
var departed: Dictionary[String, GridWorld] = { }
## The player as they entered the current level, and where.
var entry_player: Fighter
var entry_inventory: Inventory
var entry_at := Vector2i(-1, -1)
var entry_facing := -1
## The departed level the current visit started from, or null for a fresh one.
var entry_world: GridWorld


## Notes how the current level is entered: the player as they are now.
func enter(at: Vector2i, facing: int, previous: GridWorld) -> void:
	entry_player = player.copy()
	entry_inventory = inventory.copy()
	entry_at = at
	entry_facing = facing
	entry_world = previous


## Back to the entry's player and inventory; the overall totals of `current`
## (the player now, or null) carry on, this level's start again.
func restart(current: Fighter) -> void:
	if current != null:
		entry_player.take_totals(current)
	player = entry_player.copy()
	inventory = entry_inventory.copy()


## A checkpoint resuming `map` at `tile`, with every visit's progress and
## `origin`'s as it is now.
func checkpoint(
	map: String,
	tile: Vector2i,
	facing: int,
	origin: GridWorld,
	seed_value: int,
	difficulty: int,
) -> Dictionary:
	var visits := { }
	for id in departed:
		visits[id] = departed[id].save_level_progress()
	visits[origin.level.id] = origin.save_level_progress()
	return {
		"map": map,
		"tile": tile,
		"facing": facing,
		"seed": seed_value,
		"difficulty": difficulty,
		"player": player.save_state(),
		"inventory": inventory.save_state(),
		"saved_at": int(Time.get_unix_time_from_system()),
		"game_version": str(ProjectSettings.get_setting("application/config/version")),
		"visits": visits,
	}


## The entry a mid-level save keeps, so a later restart still goes back to how
## the level was entered.
func entry_record() -> Dictionary:
	return {
		"tile": entry_at,
		"facing": entry_facing,
		"player": entry_player.save_state(),
		"inventory": entry_inventory.save_state(),
		"progress": entry_world.save_level_progress() if entry_world != null else { },
	}
