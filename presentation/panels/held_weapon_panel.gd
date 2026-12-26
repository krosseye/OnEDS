extends TextureRect
## The weapon in the player's hand, drawn over the first-person view.

const ACTION_POSE_SECONDS := 0.18
## An empty cast holds the raised pose for 18 DS video frames.
const WAND_CAST_SECONDS := 0.30
## The sword's held image is 128 × 128 texels; others are drawn at its scale.
const SQUARE := 128

var _weapon := -1
var _level: LevelData
var _rest_texture: Texture2D
var _action_texture: Texture2D
var _motion: Tween


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## While `talking`, the wand is held whatever the weapon.
func refresh(world: GridWorld, talking := false) -> void:
	var weapon := OeCombatRules.WAND if talking else world.player.weapon
	if world.level == _level and weapon == _weapon:
		return
	_level = world.level
	_weapon = weapon
	var rest: Image = _level.held_weapon_images.get(_weapon)
	var action: Image = _level.held_weapon_action_images.get(_weapon)
	_rest_texture = _pose_texture(rest)
	_action_texture = _pose_texture(action)
	_reset_pose()


static func _pose_texture(image: Image) -> Texture2D:
	return null if image == null else ImageTexture.create_from_image(on_square(image))


## The image at the bottom middle of a SQUARE-texel canvas, so every weapon is
## drawn at the sword's scale and stands on the screen's bottom edge.
## shortcut: the original's placement is measured for the sword only; check other weapons against the original.
static func on_square(image: Image) -> Image:
	var side := maxi(SQUARE, maxi(image.get_width(), image.get_height()))
	var square := Image.create_empty(side, side, false, image.get_format())
	square.blit_rect(
		image,
		Rect2i(Vector2i.ZERO, image.get_size()),
		Vector2i((side - image.get_width()) / 2, side - image.get_height()),
	)
	return square


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	if event.kind == WorldEvent.Kind.PLAYER_DEFEATED:
		_reset_pose()
		visible = false # the original lowers the weapon out of sight
		return
	if event.kind != WorldEvent.Kind.WEAPON_USED or event.value != world.player.weapon:
		return
	refresh(world)
	if _action_texture == null:
		return

	_reset_pose()
	texture = _action_texture
	_motion = create_tween()
	_motion.tween_interval(WAND_CAST_SECONDS if _weapon == OeCombatRules.WAND else ACTION_POSE_SECONDS)
	_motion.tween_callback(
		func() -> void:
			texture = _rest_texture
			_motion = null,
	)


func _reset_pose() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null
	texture = _rest_texture
