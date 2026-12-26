class_name ParticleEmitter
extends Resource
## One particle burst recipe (docs/formats/ds-emitters.md).

enum Value {
	CELL,
	INTERVAL,
	COUNT,
	OFFSET_X,
	OFFSET_Y,
	OFFSET_Z,
	VELOCITY_X,
	VELOCITY_Y,
	VELOCITY_Z,
	RED,
	GREEN,
	BLUE,
	LIFE,
}

## Mode giving a random value in [low, high); mode 0 gives low.
const RANDOM := 4

@export var id: int
## Particles fall under gravity.
@export var falls := true
## (mode, low, high) for each Value.
@export var values: Array[Vector3i] = []


## One value: low, or a random value in [low, high) for the random mode.
func roll(value: Value, rng: RandomNumberGenerator) -> int:
	var v := values[value]
	if v.x == RANDOM and v.z > v.y:
		return v.y + rng.randi() % (v.z - v.y)
	return v.y
