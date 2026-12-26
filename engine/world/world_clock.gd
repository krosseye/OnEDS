class_name WorldClock
extends RefCounted
## Turns real time into fixed world ticks.

const TICK_MS := 16
const MAX_CATCH_UP := 8

var world: GridWorld
var _collected_ms := 0.0


func _init(target: GridWorld) -> void:
	world = target


## Adds real time (seconds) and runs every whole tick it covers, up to
## MAX_CATCH_UP; returns the events of all ticks run, in order.
func feed(seconds: float) -> Array[WorldEvent]:
	_collected_ms += maxf(seconds, 0.0) * 1000.0
	var events: Array[WorldEvent] = []
	var ticks := 0
	while _collected_ms >= TICK_MS and ticks < MAX_CATCH_UP:
		_collected_ms -= TICK_MS
		events.append_array(world.advance(TICK_MS))
		world.player.play_ms += TICK_MS # play time: real time fed in, not tool ticks
		ticks += 1
	if ticks == MAX_CATCH_UP and _collected_ms >= TICK_MS:
		_collected_ms = fmod(_collected_ms, TICK_MS)
	return events


## Runs `count` ticks directly (tools, replays, scripted test runs).
func run_ticks(count: int) -> Array[WorldEvent]:
	var events: Array[WorldEvent] = []
	for i in count:
		events.append_array(world.advance(TICK_MS))
	return events
