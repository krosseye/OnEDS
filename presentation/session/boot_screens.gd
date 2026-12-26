extends Control
## Plays the prepared startup cards with hard cuts, then black.

signal finished(skipped: bool)

const GameActions := preload("res://presentation/input/game_actions.gd")

## Black after the last screen.
const BLACK_SECONDS := 0.3
## The port's engine banner (not in the original).
const BANNER_SECONDS := 3.0

var _picture: TextureRect
var _left: Array = []
var _timer := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	_picture = TextureRect.new()
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_picture)


## Plays [Texture2D, seconds] pairs in order. With `banner`, the port's own
## engine banner shows first.
func play(cards: Array[Array], banner: Texture2D = null) -> void:
	_left = cards.duplicate()
	if banner != null:
		_left.push_front([banner, BANNER_SECONDS])
	_left.append([null, BLACK_SECONDS])
	_next()


func _next() -> void:
	if _left.is_empty():
		_finish(false)
		return
	var step: Array = _left.pop_front()
	_picture.texture = step[0]
	_timer = step[1]


func _process(delta: float) -> void:
	if _timer <= 0.0:
		return
	_timer -= delta
	if _timer <= 0.0:
		_next()


func _input(event: InputEvent) -> void:
	if _timer <= 0.0:
		return
	if event.is_action_pressed(GameActions.INTERACT) or event.is_action_pressed(GameActions.CANCEL):
		get_viewport().set_input_as_handled()
		_finish(true)


func _finish(skipped: bool) -> void:
	_timer = 0.0
	_left.clear()
	finished.emit(skipped)
