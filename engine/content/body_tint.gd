class_name BodyTint
extends Resource
## A model part's colour and alpha over time (docs/formats/ds-textures.md
## "Colours"). Each channel (red, green, blue, alpha) is a curve of
## BodyMotion.value in 0–255 (alpha 0–31). Unlit, red/green/blue scale the
## part's colour (255 = as drawn); lit, they are a glow added to it.

## Fields per channel: curve, phase, start, end, cycle in ms.
const STRIDE := 5

@export var lit := false
## Red, green, blue, alpha: 4 × STRIDE.
@export var channels: PackedFloat32Array


static func make(is_lit: bool, alpha: float) -> BodyTint:
	var tint := BodyTint.new()
	tint.lit = is_lit
	var rgb := 0.0 if is_lit else 255.0
	for value: float in [rgb, rgb, rgb, alpha]:
		tint.channels.append_array([BodyMotion.Shape.CONSTANT, 0, value, value, 0.0])
	return tint


func set_channel(channel: int, curve: int, phase: int, start: float, end: float, cycle_ms: float) -> void:
	var at := channel * STRIDE
	channels[at] = curve
	channels[at + 1] = phase
	channels[at + 2] = start
	channels[at + 3] = end
	channels[at + 4] = cycle_ms


func is_animated() -> bool:
	for c in 4:
		if int(channels[c * STRIDE]) != BodyMotion.Shape.CONSTANT:
			return true
	return false


func alpha_animates() -> bool:
	return int(channels[3 * STRIDE]) != BodyMotion.Shape.CONSTANT


## A still colour that changes nothing: white unlit, no glow lit. (A still
## alpha is the surface's opacity.)
func is_plain() -> bool:
	if is_animated():
		return false
	var colour := colour_at(0.0)
	var plain := 0.0 if lit else 1.0
	return colour.r == plain and colour.g == plain and colour.b == plain


## Red, green, blue in 0–1 and alpha in 0–1 at `ms`.
func colour_at(ms: float, rng: RandomNumberGenerator = null) -> Color:
	var v: Array[float] = []
	for c in 4:
		var at := c * STRIDE
		v.append(
			BodyMotion.value(
				int(channels[at]),
				int(channels[at + 1]),
				channels[at + 2],
				channels[at + 3],
				channels[at + 4],
				ms,
				rng,
			)
		)
	return Color(v[0] / 255.0, v[1] / 255.0, v[2] / 255.0, v[3] / 31.0)
