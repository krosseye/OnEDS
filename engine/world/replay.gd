class_name Replay
extends RefCounted
## What a world needs to reproduce a play session: the level, the seed, and
## every command and clock step in order.


## One recorded step: a command, or an amount of world time.
class Step:
	var command := -1
	var detail := 0
	var ms := 0


var level_id: String
var seed_value: int
var steps: Array[Step] = []


static func for_world(world: GridWorld) -> Replay:
	var replay := Replay.new()
	replay.level_id = world.level.id
	replay.seed_value = world.seed_value
	world.replay = replay
	return replay


func add_command(command: WorldCommand.Kind, detail := 0) -> void:
	var step := Step.new()
	step.command = command
	step.detail = detail
	steps.append(step)


func add_time(ms: int) -> void:
	var step := Step.new()
	step.ms = ms
	steps.append(step)


## Plays every step into `world` (using the original entry state and seed) and
## returns all events in order.
func play(world: GridWorld) -> Array[WorldEvent]:
	var events: Array[WorldEvent] = []
	for step in steps:
		if step.command >= 0:
			events.append_array(world.apply(step.command as WorldCommand.Kind, step.detail))
		else:
			events.append_array(world.advance(step.ms))
	return events
