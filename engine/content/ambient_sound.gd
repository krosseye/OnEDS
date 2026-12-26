class_name AmbientSound
extends Resource
## One entry of a level's sound list.

@export var sound: int
## The tile it sounds from, or (-1, -1) when it is heard everywhere.
@export var tile := Vector2i(-1, -1)
## Where it sounds from in tiles: the tile's centre, or a thing's own place.
@export var position := Vector2(-1, -1)
## Hearing radius in tiles; -1 until the sound's own default is filled in.
@export var radius := -1
## Within this many tiles it plays at full volume.
@export var inner_radius := 0


static func make(sound_number: int, at: Vector2i, hearing_radius: int, full_radius := 0) -> AmbientSound:
	var entry := AmbientSound.new()
	entry.inner_radius = full_radius
	entry.sound = sound_number
	entry.tile = at
	entry.position = Vector2(at) + Vector2(0.5, 0.5) if at.x >= 0 else Vector2(-1, -1)
	entry.radius = hearing_radius
	return entry
