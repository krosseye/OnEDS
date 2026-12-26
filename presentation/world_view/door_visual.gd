extends RefCounted
## Renders a sliding door and its current lock state.

const SLIDE_SECONDS := 0.30
static var _lock_mark: Texture2D

var mesh: MeshInstance3D
var motion: Tween
var _closed: Vector3
var _travel: Vector3
var _unlocked_skin: Texture2D
var _locked_skin: Texture2D
var _lock_badges: Node3D


func _init(instance: MeshInstance3D, segment: Vector4, locked_image: Image) -> void:
	mesh = instance
	_closed = mesh.position
	_travel = Vector3(segment.z - segment.x, 0.0, segment.w - segment.y)
	if locked_image != null:
		var material := mesh.material_override as ShaderMaterial
		_unlocked_skin = material.get_shader_parameter("albedo_texture")
		_locked_skin = ImageTexture.create_from_image(locked_image)
	else:
		_add_lock_badges()


func set_locked(locked: bool) -> void:
	if _locked_skin != null:
		var material := mesh.material_override as ShaderMaterial
		material.set_shader_parameter("albedo_texture", _locked_skin if locked else _unlocked_skin)
	elif _lock_badges != null:
		_lock_badges.visible = locked


func set_open(opened: bool, animate: bool = true) -> void:
	if motion != null:
		motion.kill()
		motion = null
	var target := _closed + (_travel if opened else Vector3.ZERO)
	var remaining := mesh.position.distance_to(target)
	if not animate or is_zero_approx(remaining) or _travel.is_zero_approx():
		mesh.position = target
		mesh.visible = not opened
		return

	mesh.show()
	motion = mesh.create_tween()
	motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(mesh, "position", target, SLIDE_SECONDS * remaining / _travel.length())
	if opened:
		motion.tween_callback(mesh.hide)


## Use a small lock decal on each face when no alternate skin is available.
func _add_lock_badges() -> void:
	var normal := Vector3(-_travel.z, 0.0, _travel.x).normalized()
	if normal.is_zero_approx():
		return
	normal = mesh.basis.inverse() * normal
	_lock_badges = Node3D.new()
	mesh.add_child(_lock_badges)
	var bounds := mesh.get_aabb()
	for side: Vector3 in [-normal, normal]:
		var badge := Sprite3D.new()
		badge.texture = _badge_texture()
		badge.pixel_size = 0.011
		badge.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		badge.position = side * (bounds.get_support(side).dot(side) + 0.01) + Vector3.UP * 0.55
		badge.rotation.y = atan2(side.x, side.z)
		_lock_badges.add_child(badge)


static func _badge_texture() -> Texture2D:
	if _lock_mark == null:
		var icon := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		icon.fill(Color.TRANSPARENT)
		icon.fill_rect(Rect2i(4, 2, 8, 7), Color("f4c96b"))
		icon.fill_rect(Rect2i(6, 4, 4, 4), Color.TRANSPARENT)
		icon.fill_rect(Rect2i(3, 7, 10, 7), Color("e8a950"))
		icon.fill_rect(Rect2i(7, 9, 2, 3), Color("3c291c"))
		_lock_mark = ImageTexture.create_from_image(icon)
	return _lock_mark
