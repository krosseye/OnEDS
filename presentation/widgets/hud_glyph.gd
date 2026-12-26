extends Control
## A small drawn HUD icon (heart, shield or coin), sized by the control.
## Every glyph is built the same way: a dark edge of even width, a body that
## is shaded along its lower right, and light from the upper left.
## Colours: HudGlyph (edge, heart, heart_light, shield, shield_light, coin,
## coin_light). The shade is derived from each body colour.

enum Kind {
	HEART,
	SHIELD,
	COIN,
}

## Below this side length the glints and the coin's ring are left out.
const DETAIL_MIN_SIDE := 20.0
## How much darker the shaded rim is than the body.
const SHADE := 0.28
## Where the glints sweep: from left round to straight up.
const GLINT_FROM := PI * 1.1
const GLINT_TO := PI * 1.45

var kind := Kind.HEART:
	set(value):
		kind = value
		queue_redraw()


func _init(glyph := Kind.HEART, side := 28.0) -> void:
	kind = glyph
	custom_minimum_size = Vector2.ONE * side
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size / 2.0
	var e := maxf(1.0, s * 0.055) # edge width, and the unit for all strokes
	var detail := s >= DETAIL_MIN_SIDE
	var edge := _color(&"edge")
	match kind:
		Kind.HEART:
			var r := s * 0.44
			_body(heart(c, r), _color(&"heart"), edge, e)
			if detail:
				# Concentric with the left lobe.
				_glint(c + Vector2(-0.5, -0.35) * r, r * 0.27, _color(&"heart_light"), e)
		Kind.SHIELD:
			var r := s * 0.46
			var lit := _body(shield(c, r), _color(&"shield"), edge, e)
			# Two-tone, heraldic style: the left half catches the light.
			var left := PackedVector2Array(
				[c + Vector2(-s, -s), c + Vector2(0, -s), c + Vector2(0, s), c + Vector2(-s, s)]
			)
			for part in lit:
				for half in Geometry2D.intersect_polygons(part, left):
					draw_colored_polygon(half, _color(&"shield_light"))
		Kind.COIN:
			var r := s * 0.42
			_body(circle(c, r), _color(&"coin"), edge, e)
			if detail:
				draw_arc(c, r * 0.62, 0, TAU, 32, Color(edge, 0.35), maxf(1.0, e * 0.8), true)
				_glint(c, r * 0.8, _color(&"coin_light"), e)


func _color(colour_name: StringName) -> Color:
	return get_theme_color(colour_name, &"HudGlyph")


## Draws `pts` with an even dark edge and a shaded lower-right rim, and
## returns the lit part of the body so callers can add detail on top of it.
func _body(pts: PackedVector2Array, fill: Color, edge: Color, e: float) -> Array[PackedVector2Array]:
	for ring in Geometry2D.offset_polygon(pts, e, Geometry2D.JOIN_ROUND):
		draw_colored_polygon(ring, edge)
		# Polygon fills are never antialiased; a thin smooth line softens the rim.
		var closed := PackedVector2Array(ring)
		closed.append(ring[0])
		draw_polyline(closed, edge, 1.0, true)
	draw_colored_polygon(pts, fill.darkened(SHADE))
	# The lit area is the body shrunk and nudged up-left, clipped to the body,
	# which leaves a shaded rim along the lower right only.
	var lit: Array[PackedVector2Array] = []
	var nudge := Transform2D(0.0, Vector2(-0.6, -0.6) * e)
	for inner in Geometry2D.offset_polygon(pts, -e, Geometry2D.JOIN_ROUND):
		for part in Geometry2D.intersect_polygons(pts, nudge * inner):
			draw_colored_polygon(part, fill)
			lit.append(part)
	return lit


## A short highlight stroke on the upper left of a circle round `centre`.
func _glint(centre: Vector2, radius: float, color: Color, e: float) -> void:
	draw_arc(centre, radius, GLINT_FROM, GLINT_TO, 8, color, e, true)


## The classic heart curve, centred on `c`, about `r` from centre to each side.
static func heart(c: Vector2, r: float, steps := 48) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps:
		var t := TAU * i / steps
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
		points.append(c + Vector2(x, -y - 2.5) * (r / 17.0))
	return points


## A heater shield: flat top, straight upper sides, curving to a point.
static func shield(c: Vector2, r: float, steps := 8) -> PackedVector2Array:
	var w := r * 0.8
	var top := -r * 0.95
	var shoulder := -r * 0.2 # where the straight sides start to curve
	var tip := r * 0.95
	var points := PackedVector2Array([c + Vector2(-w, top), c + Vector2(w, top)])
	for i in range(0, steps + 1):
		var t := float(i) / steps
		points.append(c + Vector2(w * (1.0 - t * t), lerpf(shoulder, tip, t)))
	for i in range(steps - 1, -1, -1):
		var t := float(i) / steps
		points.append(c + Vector2(-w * (1.0 - t * t), lerpf(shoulder, tip, t)))
	return points


## A circle as a polygon, so the coin is edged and shaded like the others.
static func circle(c: Vector2, r: float, steps := 40) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps:
		var t := TAU * i / steps
		points.append(c + Vector2(cos(t), sin(t)) * r)
	return points
