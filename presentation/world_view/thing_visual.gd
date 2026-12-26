extends RefCounted
## One level thing as the 3D view shows it: its node, what its height is
## measured from, the tweens moving and resizing it, its queued monster
## slides and its talk bubble. The view creates the tweens.

var node: Node3D
## The node's height when built, and the thing's world height then (64 per tile).
var base_y: float
var base_height: float
var move_tween: Tween
var size_tween: Tween
## Monster slides queued or running, when the last one ends (ms ticks) and where.
var slides: Array[Tween] = []
var slide_until_ms := 0
var slide_to := Vector3.ZERO
## Made on first show.
var bubble: Sprite3D


func _init(shown: Node3D, world_height: float) -> void:
	node = shown
	base_y = shown.position.y
	base_height = world_height


## Where the thing is headed: its last queued slide's end, else where it stands.
func heading() -> Vector3:
	return slide_to if not slides.is_empty() else node.position


func stop_slides() -> void:
	for tween in slides:
		tween.kill()
	slides.clear()
	slide_until_ms = 0


func is_moving() -> bool:
	return move_tween != null and move_tween.is_running()
