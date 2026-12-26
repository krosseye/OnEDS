@abstract
class_name ScriptHandler
extends RefCounted
## Gives meaning to script commands. A game registers one with GridWorld.

enum Result {
	DONE, ## ran; a once-command is used up
	NOT_RUN, ## refused; a once-command stays available
	STOP, ## ran, and the rest of this run is skipped
	PAUSE, ## ran, and the thread waits (set the wait with ScriptRunner.pause_*)
	RESTART, ## ran, and this run starts again from its first command
}


## Carries out `command`. Changes the world through its API (doors, states,
## nested triggers, emit) and reports the result.
@abstract func execute(command: ScriptCommand, at: Vector2i, world: GridWorld) -> Result


## A symbol went in; `entered` holds all of them so far.
func code_symbol(_world: GridWorld, _entered: String, _code: String) -> void:
	pass


## How long a full code stays shown before it is judged; 0 judges at once.
func code_wait_ms(_world: GridWorld, _entered: String, _code: String) -> int:
	return 0


## The code prompt a script opened has ended:
## `entered` is what the player put in, empty when they cancelled. By default
## a right code resumes the waiting script and anything else drops it.
func code_finished(world: GridWorld, entered: String, code: String) -> void:
	if not entered.is_empty() and entered == code:
		world.scripts.acknowledge(world)
	else:
		world.scripts.abandon_acknowledgement()
