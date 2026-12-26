class_name BodyMotion
extends Resource
## A model part's moving transform (docs/formats/ds-textures.md "Animated values"):
## steps applied in order, each a scale, move or turn whose amount
## follows a value curve over time.

enum Kind {
	SCALE,
	MOVE,
	TURN,
}
enum Shape {
	CONSTANT,
	RAMP,
	SINE,
	STEP,
	RANDOM,
	PULSE,
}

## Fields per step, in `steps`.
const STRIDE := 10
## PULSE's shape: 16 points over the cycle, 1 = full.
const PULSE_POINTS: PackedFloat32Array = [0, 1, 1, 1, 1, 0.875, 0.75, 0.625, 0.5, 0.375, 0.25, 0.125, 0, 0, 0, 0]

## Per step: kind, axis (0–2, or 3 for all three), curve, phase (sixteenths
## of a cycle), start, end, cycle in ms, offset, factor, sign. A step's
## amount is (value + offset) × factor × sign: a scale's factor, a move in
## tiles, a turn in radians.
@export var steps: PackedFloat32Array


func add_step(
	kind: int,
	axis: int,
	curve: int,
	phase: int,
	start: float,
	end: float,
	cycle_ms: float,
	offset: float,
	factor: float,
	sign_ := 1.0,
) -> void:
	steps.append_array([kind, axis, curve, phase, start, end, cycle_ms, offset, factor, sign_])


func is_animated() -> bool:
	for i in range(0, steps.size(), STRIDE):
		if int(steps[i + 2]) != Shape.CONSTANT:
			return true
	return false


## The part's transform (model space, tiles, z up) `ms` after its thing appeared.
func transform_at(ms: float, rng: RandomNumberGenerator = null) -> Transform3D:
	var transform := Transform3D.IDENTITY
	for i in range(0, steps.size(), STRIDE):
		var raw := value(int(steps[i + 2]), int(steps[i + 3]), steps[i + 4], steps[i + 5], steps[i + 6], ms, rng)
		var amount := (raw + steps[i + 7]) * steps[i + 8] * steps[i + 9]
		var axis := int(steps[i + 1])
		var along := Vector3.ONE if axis == 3 else Vector3(axis == 0, axis == 1, axis == 2)
		match int(steps[i]):
			Kind.SCALE:
				var by := Vector3.ONE
				for a in 3:
					if along[a] > 0.0:
						by[a] = amount
				transform = transform.scaled_local(by)
			Kind.MOVE:
				transform = transform.translated_local(along * amount)
			Kind.TURN:
				transform = transform.rotated_local(along, amount)
	return transform


## A curve's value `ms` into its cycle (the cycle position wraps; phase adds
## sixteenths of a cycle). A zero cycle holds the start.
static func value(
	curve: int,
	phase: int,
	start: float,
	end: float,
	cycle_ms: float,
	ms: float,
	rng: RandomNumberGenerator = null,
) -> float:
	if curve == Shape.CONSTANT or cycle_ms <= 0.0:
		return start
	var at := fposmod(ms / cycle_ms + phase / 16.0, 1.0)
	match curve:
		Shape.RAMP:
			return start + (end - start) * at
		Shape.SINE:
			return (start + end) / 2.0 + (end - start) / 2.0 * sin(TAU * at)
		Shape.STEP:
			return end if at > 0.5 else start
		Shape.RANDOM:
			return start + (end - start) * rng.randf() if rng != null else start
		Shape.PULSE:
			var point := at * 16.0
			var index := int(point) % 16
			var shape := lerpf(PULSE_POINTS[index], PULSE_POINTS[(index + 1) % 16], point - floorf(point))
			return start + (end - start) * shape
	return start
