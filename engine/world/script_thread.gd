class_name ScriptThread
extends RefCounted
## One running script: a stack of runs (nested triggers) and what it waits
## for.


## One run of a tile script on this thread.
class Run:
	var tile: Vector2i
	var trigger_bits: int
	## The tile's state bit, read once when the run started.
	var state_bit: int
	var next_command := 0


	func _init(at: Vector2i, bits: int, state: int) -> void:
		tile = at
		trigger_bits = bits
		state_bit = 1 << state


var runs: Array[Run] = []
## World time (ms) at which a timed pause ends; -1 when not waiting for time.
var resume_at := -1
var awaiting_acknowledgement := false


## A timed wait can be resumed independently on another visit to the level.
func copy() -> ScriptThread:
	var other := ScriptThread.new()
	other.resume_at = resume_at
	other.awaiting_acknowledgement = awaiting_acknowledgement
	for run in runs:
		var copied := Run.new(run.tile, run.trigger_bits, 0)
		copied.state_bit = run.state_bit
		copied.next_command = run.next_command
		other.runs.append(copied)
	return other


func is_finished() -> bool:
	return runs.is_empty()


func is_paused() -> bool:
	return resume_at >= 0 or awaiting_acknowledgement
