extends Control
## A vitals bar: a rimmed track, the fill with a light top edge, a heavy tick
## at each quarter and a light one every 10 (when that stays readable), and a
## pale trail that holds what was just lost before shrinking to the fill.
## Colours: HudBar (track, rim, ticks, trail) and the bar's own role (fill).

const TRAIL_HOLD := 0.35
const MOVE_SECONDS := 0.3

## The value the bar is moving to, and its maximum.
var value := 0.0
var max_value := 1.0
var _shown := 0.0
var _trail := 0.0
var _started := false
var _tween: Tween


func _init(role: StringName = &"HealthBar") -> void:
	theme_type_variation = role
	mouse_filter = MOUSE_FILTER_IGNORE


func set_value(to: float, maximum: float) -> void:
	max_value = maxf(maximum, 1.0)
	to = clampf(to, 0.0, max_value)
	if _started and is_equal_approx(to, value):
		queue_redraw()
		return
	value = to
	if _tween:
		_tween.kill()
	if not _started or not is_inside_tree():
		_started = true
		_shown = to
		_trail = to
	elif to < _shown:
		# The fill drops at once; the trail shows the loss, then follows.
		_trail = maxf(_trail, _shown)
		_shown = to
		_tween = create_tween()
		_tween.tween_interval(TRAIL_HOLD)
		_tween.tween_method(_set_trail, _trail, to, MOVE_SECONDS)
	else:
		_trail = to
		_tween = create_tween()
		_tween.tween_method(_set_shown, _shown, to, MOVE_SECONDS)
	queue_redraw()


## Shows `to` at once, with no trail (a different fighter, not a change).
func jump_to(to: float, maximum: float) -> void:
	if _tween:
		_tween.kill()
	_started = false
	set_value(to, maximum)


func _set_trail(at: float) -> void:
	_trail = at
	queue_redraw()


func _set_shown(at: float) -> void:
	_shown = at
	queue_redraw()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	draw_rect(box, get_theme_color(&"track", &"HudBar"))
	var inner := box.grow(-2.0)
	var per := inner.size.x / max_value
	if _trail > _shown:
		draw_rect(Rect2(inner.position, Vector2(_trail * per, inner.size.y)), get_theme_color(&"trail", &"HudBar"))
	var filled := Rect2(inner.position, Vector2(_shown * per, inner.size.y))
	draw_rect(filled, get_theme_color(&"fill"))
	draw_rect(
		Rect2(filled.position, Vector2(filled.size.x, maxf(1.0, roundf(inner.size.y * 0.35)))),
		get_theme_color(&"fill_light"),
	)
	var light_step := 10.0 if max_value / 10.0 <= 16.0 and inner.size.x / (max_value / 10.0) >= 8.0 else 0.0
	if light_step > 0.0:
		var at := light_step
		while at < max_value - 0.01:
			var x := roundf(inner.position.x + at * per) + 0.5
			draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), get_theme_color(&"tick", &"HudBar"), 1.0)
			at += light_step
	for quarter: float in [0.25, 0.5, 0.75]:
		var x := roundf(inner.position.x + quarter * inner.size.x)
		draw_rect(Rect2(x - 1.0, inner.position.y, 2.0, inner.size.y), get_theme_color(&"major_tick", &"HudBar"))
	draw_rect(box.grow(-0.5), get_theme_color(&"rim", &"HudBar"), false, 1.0)
