class_name TileScript
extends Resource
## The script attached to one tile.

@export var tile: Vector2i
## Starting state, 0–9.
@export var state: int
## False: only the level and other scripts can start it, not the player.
@export var player_can_start: bool = true
@export var commands: Array[ScriptCommand]


static func make(
	at: Vector2i,
	script_commands: Array[ScriptCommand] = [],
	start_state: int = 0,
	by_player: bool = true,
) -> TileScript:
	var script := TileScript.new()
	script.tile = at
	script.commands = script_commands
	script.state = start_state
	script.player_can_start = by_player
	return script
