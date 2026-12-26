class_name SoundClip
extends Resource
## A sound effect in our own terms: mono 16-bit samples at a rate.

@export var rate: int
## Signed 16-bit little-endian samples.
@export var samples: PackedByteArray
## How it plays (docs/formats/ds-sounds.md): volume 0–1; a looping sound with a
## gap waits a random time between gap_min and gap_max seconds before each play;
## variants, when listed, are the sounds played instead, one at random.
@export var volume := 1.0
@export var gap_min := 0.0
@export var gap_max := 0.0
@export var variants: PackedInt32Array


func duration_seconds() -> float:
	return samples.size() / 2.0 / maxf(rate, 1)
