extends TextureRect
## A red arrow at the view's edge when the player is struck from the side or
## from behind, pointing at the attacker. Drawn by us to the shape seen on the
## DS.

## Shown this long after the blow: 64 DS frames.
const SHOW_SECONDS := 64.0 / 60.0
const HIGHLIGHT := Color8(255, 60, 60)
const RED := Color8(247, 0, 0)
const SHADE := Color8(174, 0, 0)
## Top-left of each arrow on the original's 256 × 192 screen (left: mirrored, hypothesis).
const PLACES := { &"right": Vector2(231, 89), &"left": Vector2(15, 89), &"behind": Vector2(117, 159) }
const DS_SCREEN := Vector2(256, 192)

var side := &""
var _images := { }
var _hide: Tween
var _area := Rect2()


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var right := right_arrow()
	var left := right.duplicate() as Image
	left.flip_x()
	var down := right.duplicate() as Image
	down.rotate_90(CLOCKWISE)
	var by_key: Dictionary[StringName, Image] = { &"right": right, &"left": left, &"behind": down }
	for key: StringName in by_key:
		_images[key] = ImageTexture.create_from_image(by_key[key])


## The right-pointing arrow: 15 rows, a light flat edge, a shaded tip edge and
## a dark outline beyond it.
static func right_arrow() -> Image:
	var image := Image.create_empty(11, 15, false, Image.FORMAT_RGBA8)
	for y in 15:
		var length := y + 2 if y <= 7 else 17 - y
		image.set_pixel(0, y, HIGHLIGHT)
		for x in range(1, length - 1):
			image.set_pixel(x, y, RED)
		image.set_pixel(length - 1, y, SHADE)
		image.set_pixel(length, y, Color.BLACK)
	return image


## Which side a blow from `from` reaches the player on: right, left, behind,
## or empty from the front.
static func side_of(from: Vector2i, player: Vector2i, facing: int) -> StringName:
	var to := (from - player).sign()
	var ahead := GridDir.offset(facing)
	if to == ahead or to == Vector2i.ZERO:
		return &""
	if to == -ahead:
		return &"behind"
	return &"right" if to == Vector2i(-ahead.y, ahead.x) else &"left"


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	if event.kind != WorldEvent.Kind.ATTACKED or event.value != -1:
		return
	side = side_of(event.from_tile, world.player_tile, world.player_facing)
	if side.is_empty():
		return
	texture = _images[side]
	visible = true
	if _hide != null:
		_hide.kill()
	_hide = create_tween()
	_hide.tween_interval(SHOW_SECONDS)
	_hide.tween_callback(hide)
	place(_area)


## Places the arrow in the view's 4:3 area (`area`, in our pixels).
func place(area: Rect2) -> void:
	_area = area
	if side.is_empty() or texture == null:
		return
	var scale_by := area.size.x / DS_SCREEN.x
	position = area.position + PLACES[side] * scale_by
	size = Vector2(texture.get_size()) * scale_by
