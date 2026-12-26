class_name CameraPath
extends Resource
## A scripted camera path: keys the camera moves through, one segment per
## camera-key command.

## Key fields, parallel arrays. Position in 1/64 tile (x east, y south,
## z up from the floor); angles in 1/1024 turn (pitch up-positive, yaw 0 =
## east turning towards north, roll).
@export var times_ms: PackedInt32Array
@export var positions: PackedVector3Array
@export var angles: Array[Vector3i] = []
## Per key: 1 take the player's x, 2 y, 4 z (eye), 8 yaw when the path starts.
@export var copy_flags: PackedInt32Array
## The last key leads back to the first.
@export var loops := false


func size() -> int:
	return times_ms.size()


func add_key(time_ms: int, position: Vector3, angle := Vector3i.ZERO, copy := 0) -> void:
	times_ms.append(time_ms)
	positions.append(position)
	angles.append(angle)
	copy_flags.append(copy)
