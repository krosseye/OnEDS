class_name ScriptCommand
extends Resource
## One command of a tile script. `op` and `arg` are opaque to the engine; the
## game's ScriptHandler gives them meaning.

@export var op: int
@export var arg: int
## ScriptTrigger bits this command answers.
@export var triggers: int
## Bit n set = runs while the tile is in state n (0–9).
@export var states: int = 1
## Runs at most once, ever.
@export var once: bool


static func make(
	command_op: int,
	command_arg: int,
	trigger_bits: int,
	state_bits: int = 1,
	run_once: bool = false,
) -> ScriptCommand:
	var command := ScriptCommand.new()
	command.op = command_op
	command.arg = command_arg
	command.triggers = trigger_bits
	command.states = state_bits
	command.once = run_once
	return command
