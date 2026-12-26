class_name DsEmitterReader
extends RefCounted
## Reads emitters.bin. Implements docs/formats/ds-emitters.md.

const CELLS := 32
const EMITTERS_AT := 128
const EMITTER_SIZE := 54
## Values read unsigned and in 50 ms steps (time between bursts, life).
const TIMES: Array[int] = [ParticleEmitter.Value.INTERVAL, ParticleEmitter.Value.LIFE]
const TIME_STEP_MS := 50


## Value: {"cells": Array[Rect2i] (atlas pixels), "emitters": Dictionary[int, ParticleEmitter] by id}.
static func read(bytes: PackedByteArray) -> DecodeResult:
	if bytes.size() <= EMITTERS_AT:
		return DecodeResult.failure("emitters.bin: too short")
	var cells: Array[Rect2i] = []
	for i in CELLS:
		var at := i * 4
		cells.append(Rect2i(bytes[at], bytes[at + 1], bytes[at + 2] - bytes[at], bytes[at + 3] - bytes[at + 1]))
	var count := bytes[EMITTERS_AT]
	if bytes.size() < EMITTERS_AT + 1 + count * EMITTER_SIZE:
		return DecodeResult.failure("emitters.bin: %d emitters do not fit" % count)
	var emitters: Dictionary[int, ParticleEmitter] = { }
	for e in count:
		var at := EMITTERS_AT + 1 + e * EMITTER_SIZE
		var emitter := ParticleEmitter.new()
		emitter.id = bytes[at]
		emitter.falls = bytes[at + 1] == 1
		for v in ParticleEmitter.Value.size():
			var field := at + 2 + v * 4
			var low := bytes[field + 2]
			var high := bytes[field + 3]
			if v in TIMES:
				low *= TIME_STEP_MS
				high *= TIME_STEP_MS
			else:
				low = low - 256 if low > 127 else low
				high = high - 256 if high > 127 else high
			emitter.values.append(Vector3i(bytes[field] & 0xF, low, high))
		emitters[emitter.id] = emitter
	return DecodeResult.success_value({ "cells": cells, "emitters": emitters })
