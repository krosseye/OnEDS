class_name OeMonsterMoves
extends RefCounted
## How Orcs & Elves monsters move: wandering, the chase toward the player,
## stepping off the player's line, and the step search. Rolls come from the
## world's generator. OeCombatRules decides when a monster moves and whether it
## attacks instead.

## North, east, south, west as tile offsets.
const WANDER_CYCLE: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
## The step search's reach in tiles and its neighbour order.
const SEARCH_REACH := 3
const SEARCH_STEPS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## One roll sets where the cycle north, east, south, west starts; the first tile
## the monster could step to is taken.
static func wander(world: GridWorld, index: int, tile: Vector2i) -> void:
	var start := world.rng.randi_range(0, 255) % 4
	for i in WANDER_CYCLE.size():
		var to: Vector2i = tile + WANDER_CYCLE[(start + i) % 4]
		if to != world.player_tile and world.can_step(tile, to):
			move(world, index, tile, to - tile)
			return


## One step to the first open tile of the original's list: on the
## player's row or column, the two sidesteps then the two steps along it;
## otherwise the two steps away, then the two toward. Each pair's order is a roll.
static func step_off(world: GridWorld, index: int, tile: Vector2i) -> void:
	var off := tile - world.player_tile
	var first: Array[Vector2i]
	var second: Array[Vector2i]
	if off.y == 0:
		first = [Vector2i(0, -1), Vector2i(0, 1)]
		second = [Vector2i(-1, 0), Vector2i(1, 0)]
	elif off.x == 0:
		first = [Vector2i(1, 0), Vector2i(-1, 0)]
		second = [Vector2i(0, -1), Vector2i(0, 1)]
	else:
		var away := off.sign()
		first = [Vector2i(away.x, 0), Vector2i(0, away.y)]
		second = [Vector2i(-away.x, 0), Vector2i(0, -away.y)]
	if world.rng.randi_range(0, 255) & 1 == 0:
		first.reverse()
	if world.rng.randi_range(0, 255) & 1 == 0:
		second.reverse()
	for step in first + second:
		var to := tile + step
		if to != world.player_tile and world.can_step(tile, to):
			move(world, index, tile, step)
			return


## The first free tile around the player in the family's order, or the player's
## own tile when all four are taken.
static func chase_target(world: GridWorld, index: int, family: int) -> Vector2i:
	var front := GridDir.offset(world.player_facing)
	var around: Array[Vector2i] = [front, -front, Vector2i(front.y, -front.x), Vector2i(-front.y, front.x)]
	for side: int in _chase_order(world, family):
		var candidate := world.player_tile + around[side]
		var blocker := world.blocker_at(candidate)
		if blocker == null or blocker == world.level.things[index]:
			return candidate
	return world.player_tile


## One step toward `target`; returns the monster's tile after it.
static func step_toward(world: GridWorld, index: int, tile: Vector2i, target: Vector2i) -> Vector2i:
	var step := path_step(world, tile, target)
	return move(world, index, tile, step) if step != Vector2i.ZERO else tile


## The order of the tiles around the player (0 front, 1 behind, 2 left,
## 3 right) a family tries, with the roll it takes.
static func _chase_order(world: GridWorld, family: int) -> Array:
	var roll := world.rng.randi_range(0, 255)
	if family in OeCombatRules.BEHIND_FIRST:
		return [1, 2, 3, 0] if roll & 1 else [1, 3, 2, 0]
	if family in OeCombatRules.FRONT_FIRST:
		return [0, 2, 3, 1] if roll & 1 else [0, 3, 2, 1]
	match roll % 4:
		0:
			return [2, 3, 0, 1]
		1:
			return [3, 2, 0, 1]
		_:
			return [0, 2, 3, 1]


## The first step of a breadth-first search over the 7 × 7 tiles centred on
## `from` (west, east, south, north), toward `target` clamped into that window;
## when it cannot be reached, toward the searched tile nearest to it. ZERO when
## already there or boxed in.
static func path_step(world: GridWorld, from: Vector2i, target: Vector2i) -> Vector2i:
	var goal := (target - from).clamp(Vector2i(-SEARCH_REACH, -SEARCH_REACH), Vector2i(SEARCH_REACH, SEARCH_REACH))
	if goal == Vector2i.ZERO:
		return Vector2i.ZERO
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	var visited := { }
	var parent := { }
	var best := Vector2i.ZERO
	var best_distance := 1 << 30
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == goal:
			best = goal
			break
		if visited.has(cell):
			continue
		visited[cell] = true
		var d := (goal - cell).length_squared()
		if d < best_distance and cell != Vector2i.ZERO:
			best_distance = d
			best = cell
		for step: Vector2i in SEARCH_STEPS:
			var next := cell + step
			if absi(next.x) > SEARCH_REACH or absi(next.y) > SEARCH_REACH or visited.has(next):
				continue
			var to := from + next
			if to == world.player_tile or not world.can_step(from + cell, to):
				continue
			# The original overwrites the parent at every queueing.
			parent[next] = cell
			queue.append(next)
	if best == Vector2i.ZERO:
		return Vector2i.ZERO
	while parent[best] != Vector2i.ZERO:
		best = parent[best]
	return best


## Moves at once; presentation slides it as the original: a ratling's pounce
## legs twice as fast.
static func move(world: GridWorld, index: int, tile: Vector2i, step: Vector2i, pounce := false) -> Vector2i:
	var next := tile + step
	var at := world.thing_position(index)
	world.move_thing(index, Vector3(next.x + 0.5, next.y + 0.5, at.z), 0, tile, OePacing.slide_ms(pounce))
	return next
