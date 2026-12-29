extends Node3D
## Renders a level in 3D and follows the player: geometry, things, doors and
## the camera. Owns no game state and reads no input; GameScreen drives it.
## Uses the DS geometry when present, otherwise vertex-coloured walls lit from
## the level's light grid.

const LevelMeshBuilder := preload("res://presentation/world_view/level_mesh_builder.gd")
const DoorVisual := preload("res://presentation/world_view/door_visual.gd")
const SurfaceShader := preload("res://presentation/world_view/level_surface.gdshader")
const TexturedShader := preload("res://presentation/world_view/textured_surface.gdshader")
## Blocks are drawn 1/64 tile smaller on every side, so their edges show.
const BLOCK_INSET := 1.0 / 64.0
## Op 0x16's alpha below opaque (a potion's glass).
const TranslucentShader := preload("res://presentation/world_view/translucent_surface.gdshader")
const AlphaShader := preload("res://presentation/world_view/alpha_surface.gdshader")
const WaterView := preload("res://presentation/world_view/water_view.gd")
const ParticleBurst := preload("res://presentation/world_view/particle_burst.gd")
const ThingVisual := preload("res://presentation/world_view/thing_visual.gd")
const SpritePoses := preload("res://presentation/world_view/sprite_poses.gd")

## 36 of 64 units: fits the original side by side.
const EYE_HEIGHT := 0.5625
## The eye sits half a tile behind the tile centre (framing matches the
## original side by side).
const EYE_BACK := 0.5
## The original's near plane, 8 of 64 units: it hides what stands out from the
## wall behind the eye (wall torches) when the eye is on that wall.
const NEAR := 0.125
## The GridDir models face as stored: east (+x), checked by eye on the
## chair, dwarf and barrel models.
const MODEL_FRONT := GridDir.EAST
## Character tiles whose model turns to face the camera, and its turn per frame.
const TURNING_TILES := Vector2i(65, 80)
## Sprite tiles drawn at full alpha however near the player stands (others fade, _near_fade).
const NEAR_FADE_EXEMPT: Array[int] = [4, 123, 126, 127, 136, 141, 154, 222]
const NEAR_FADE_EXEMPT_RANGE := Vector2i(225, 251)
const TURN_PER_FRAME := 0x18 / 1024.0 * TAU
## A monster's move is drawn only within this many tiles of the eye (0x79000 squared units).
const SLIDE_REACH := 11.0
const FALL_SECONDS := 0.75
const FALLEN_EYE_HEIGHT := 0.12
## How far wall-mounted sprites stand off their wall, in tiles (avoids flicker).
const WALL_GAP := 0.02

const THING_COLORS: Dictionary[ThingCategory.Kind, Color] = {
	ThingCategory.Kind.MONSTER: Color("ff5d5d"),
	ThingCategory.Kind.CHARACTER: Color("c77dff"),
	ThingCategory.Kind.ITEM: Color("ffd166"),
	ThingCategory.Kind.FOOD: Color("f4a261"),
	ThingCategory.Kind.FURNITURE: Color("a0aec0"),
	ThingCategory.Kind.BREAKABLE: Color("b08968"),
	ThingCategory.Kind.HAZARD: Color("ff8c42"),
	ThingCategory.Kind.DOOR: Color("ff7eb6"),
	ThingCategory.Kind.LEVER: Color("4cc9f0"),
	ThingCategory.Kind.PORTAL: Color("80ffdb"),
	ThingCategory.Kind.SEAL: Color("80ffdb"),
	ThingCategory.Kind.OTHER: Color("e9ecef"),
}

var _camera: Camera3D
## A screen shake's size in tiles.
## shortcut: our own guess, measure on the DS if it looks wrong.
const SHAKE_TILES := 0.04
var _shake_left := 0.0
var _shake_size := 0.0
## Off: screen shakes do not move the camera (accessibility).
var screen_shake := true
var _tween: Tween
var _doors: Dictionary[int, DoorVisual] = { }
var _particle_atlas: ImageTexture
## What shows each thing, by thing index; things with nothing to draw have none.
var _things: Dictionary[int, ThingVisual] = { }
## Multi-part sprite figures.
var _figures: Array[Node3D] = []
## Character models (tiles 65–80) that turn to face the camera.
var _turners: Array[ThingVisual] = []
## Model parts that move: [node, BodyMotion] pairs, and the clock they run on.
var _moving_parts: Array = []
## Parts whose colour or alpha changes: [node, BodyTint] pairs.
var _tinted_parts: Array = []
## Textures that move: [ShaderMaterial, BodyMotion] pairs (wall insects).
var _moving_textures: Array = []
var _motion_ms := 0.0
## Monsters' frames over time, and each frame image's texture.
var _poses := SpritePoses.new()
var _frame_textures: Dictionary[Image, ImageTexture] = { }
var _motion_rng := RandomNumberGenerator.new()
## Model space (z up) to ours (y up): the swap _model_instance applies to vertices.
const MODEL_TO_VIEW := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0))
## Tiles each later figure part sits behind the one before, to break depth ties.
const FIGURE_TIE_GAP := 0.001
## When the player's current step or turn ends (ms ticks).
var _camera_until_ms := 0
var _bubble_texture: ImageTexture
var _block_nodes: Dictionary[int, Node3D] = { }
var _block_tweens: Dictionary[int, Tween] = { }
var _level: LevelData
var _water: WaterView
var _builder: LevelMeshBuilder
## The camera segment playing: [CameraPath, start key]; empty when following the player.
var _segment: Array = []
var _segment_ms := 0.0
## Last [tile, facing] given to follow_player.
var _player_view: Array = []
## Where the player stands (tile units, x and z), moving with each step but not with turns.
var _player_point := Vector2(-100, -100)


func build(level: LevelData) -> void:
	_level = level
	_particle_atlas = null
	var builder := LevelMeshBuilder.new(level)
	_builder = builder
	if level.surfaces.is_empty():
		var unshaded := _vertex_color_material()
		for mesh: Mesh in [builder.build_walls(), builder.build_floor_and_ceiling()]:
			var instance := MeshInstance3D.new()
			instance.mesh = mesh
			instance.material_override = unshaded
			add_child(instance)
	else:
		_add_surfaces(level)
	_add_things(level, builder)
	if level.water_image != null:
		_water = WaterView.new(level.water_image, level.water_height)
		add_child(_water)
	_add_doors(level, builder)
	_add_blocks(level, builder)
	_add_environment()
	_camera = Camera3D.new()
	_camera.fov = level.view_fov_y if level.view_fov_y > 0.0 else 72.0
	_camera.near = NEAR
	add_child(_camera)


## Restore the view of a visited level before showing new events.
func restore_level(world: GridWorld) -> void:
	for id: int in _doors:
		_doors[id].set_locked(world.is_door_locked(id))
		_doors[id].set_open(world.is_door_open(id), false)
	for index: int in _things:
		_things[index].node.visible = not world.is_thing_hidden(index)
		var position_event := WorldEvent.scripted(WorldEvent.Kind.THING_ARRIVED, world.player_tile, index)
		position_event.target = world.thing_position(index)
		_move_thing_node(position_event)
		var frame := world.thing_frame(index)
		if frame >= 0:
			_rest_frame(index, frame)
		if world.thing_size(index) >= 0:
			_resize(index, world.thing_size(index), 0)
		if world.has_chat_bubble(index):
			_show_bubble(index, true)
		if world.lever_state(index) >= 0:
			_show_switch(index, world.lever_state(index) == 1)
	if _water != null:
		_water.set_height(world.water_height, 0)
		_water.set_bobbing(world.water_bobbing)
	for index: int in _block_nodes:
		var at := world.block_position(index)
		_block_nodes[index].position = Vector3(at.x, 0.0, at.y)
	for event in world.continuing_moves():
		show_event(event)


## Shows what the world reports about doors and things; other events are ignored.
func show_event(event: WorldEvent) -> void:
	match event.kind:
		WorldEvent.Kind.SHAKE:
			_shake_left = event.duration_ms / 1000.0
			_shake_size = SHAKE_TILES if screen_shake else 0.0
		WorldEvent.Kind.DOOR_OPENED, WorldEvent.Kind.DOOR_CLOSED:
			if _doors.has(event.value):
				_doors[event.value].set_open(event.kind == WorldEvent.Kind.DOOR_OPENED)
		WorldEvent.Kind.DOOR_LOCK_CHANGED:
			if _doors.has(event.value):
				_doors[event.value].set_locked(event.detail != 0)
		WorldEvent.Kind.LIGHTNING:
			_show_lightning(event.duration_ms)
		WorldEvent.Kind.EFFECT_SPRITE:
			_show_effect_sprite(event)
		WorldEvent.Kind.THING_HIDDEN, WorldEvent.Kind.THING_SHOWN:
			var visual: ThingVisual = _things.get(event.value)
			if visual != null:
				visual.node.visible = event.kind == WorldEvent.Kind.THING_SHOWN
		WorldEvent.Kind.WEAPON_USED:
			if event.value == OeCombatRules.WAND:
				_show_cast(event)
		WorldEvent.Kind.THING_MOVING, WorldEvent.Kind.THING_ARRIVED:
			_move_thing_node(event)
			if event.kind == WorldEvent.Kind.THING_ARRIVED:
				var frame: Variant = _poses.stepped(event.value)
				if frame is int:
					var stepped: int = frame
					_show_frame(event.value, stepped)
		WorldEvent.Kind.THING_FRAME:
			_rest_frame(event.value, event.detail)
		WorldEvent.Kind.THING_SIZE:
			_resize(event.value, event.detail, event.duration_ms)
		WorldEvent.Kind.THING_ANIMATED:
			_show_frame(event.value, _poses.play(event.value, event.frames))
		WorldEvent.Kind.THING_SWITCHED:
			_show_switch(event.value, event.detail == 1)
		WorldEvent.Kind.WATER_CHANGED:
			if _water != null:
				_water.set_height(event.value, event.duration_ms)
		WorldEvent.Kind.WATER_BOBBING:
			if _water != null:
				_water.set_bobbing(event.value == 1)
		WorldEvent.Kind.CHAT_BUBBLE:
			_show_bubble(event.value, event.detail == 1)
		WorldEvent.Kind.BLOCK_MOVING, WorldEvent.Kind.BLOCK_ARRIVED:
			_move_block_node(event)
		WorldEvent.Kind.PLAYER_DEFEATED:
			_fall()
		WorldEvent.Kind.CAMERA_SEGMENT:
			_start_segment(event)
		WorldEvent.Kind.PLAYER_PLACED:
			follow_player(event.to_tile, event.facing, false) # a goto snaps; no glide through walls
		WorldEvent.Kind.CINEMATIC_ENDED:
			# Back to the player's eye.
			_segment = []
			if not _player_view.is_empty():
				var view_tile: Vector2i = _player_view[0]
				var view_facing: int = _player_view[1]
				follow_player(view_tile, view_facing, false)
		WorldEvent.Kind.THING_SPAWNED:
			var thing := _level.things[event.value]
			if thing.image != null:
				_things[event.value] = ThingVisual.new(_add_sprite(thing, _builder), GridWorld.DEFAULT_THING_HEIGHT)


## Tints thing `index`'s sprites by `colour` for `ms`; a later flash replaces an
## earlier one.
func flash_thing(index: int, colour: Color, ms: int) -> void:
	var node := _node(index)
	if node == null:
		return
	var sprites: Array[SpriteBase3D] = []
	for part: Node in [node] + node.get_children():
		if part is SpriteBase3D:
			sprites.append(part)
	for sprite in sprites:
		if not sprite.has_meta(&"unflashed"):
			sprite.set_meta(&"unflashed", sprite.modulate)
		var unflashed: Color = sprite.get_meta(&"unflashed")
		sprite.modulate = unflashed * colour
	var until := Time.get_ticks_msec() + ms
	node.set_meta(&"flash_until", until)
	get_tree().create_timer(ms / 1000.0).timeout.connect(
		func() -> void:
			if not is_instance_valid(node) or node.get_meta(&"flash_until", 0) != until:
				return
			for sprite in sprites:
				if is_instance_valid(sprite) and sprite.has_meta(&"unflashed"):
					sprite.modulate = sprite.get_meta(&"unflashed")
					sprite.remove_meta(&"unflashed"),
	)


## A splat's height, shift to the viewer's left (both in tiles) and size.
## shortcut: matched by eye to one DS capture; compare more to settle them.
const SPLAT_HEIGHT := 0.29
const SPLAT_LEFT := 0.22
const SPLAT_TEXELS_PER_TILE := 87.0
## The capture's splat is about half the texture's brightness (lit like a sprite).
const SPLAT_LIGHT := 0.5


## A monster's blow: its splat stands between the player and the attacker,
## at a fixed strength until it goes.
func show_splat(tile: int, at: Vector2, alpha: float, ms: int) -> void:
	var image: Image = _level.hit_images.get(tile)
	if image == null:
		return
	var splat := Sprite3D.new()
	splat.texture = ImageTexture.create_from_image(image)
	_style_sprite(splat, SPLAT_TEXELS_PER_TILE)
	splat.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	splat.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	splat.no_depth_test = true
	splat.render_priority = 1
	splat.modulate = Color(SPLAT_LIGHT, SPLAT_LIGHT, SPLAT_LIGHT, alpha)
	var right := _camera.global_transform.basis.x
	splat.position = Vector3(at.x, SPLAT_HEIGHT, at.y) - Vector3(right.x, 0.0, right.z).normalized() * SPLAT_LEFT
	add_child(splat)
	get_tree().create_timer(ms / 1000.0).timeout.connect(splat.queue_free)


## The lightning's distance from the eye: a quarter tile ahead of the player.
const LIGHTNING_AHEAD := EYE_BACK + 0.25
const LIGHTNING_TEXELS_PER_TILE := 64.0 * 64.0 / 77.0
const LIGHTNING_TURN_MS := 992.0
const LIGHTNING_PULSE_MS := 480.0
const LIGHTNING_DIM := 80.0 / 255.0


## The lightning: its picture twice, ahead of the player at eye height,
## turning opposite ways and pulsing.
func _show_lightning(ms: int) -> void:
	if _level.lightning_image == null:
		return
	var holder := Node3D.new()
	holder.position.z = -LIGHTNING_AHEAD
	_camera.add_child(holder)
	for i in 2:
		var layer := Sprite3D.new()
		layer.texture = ImageTexture.create_from_image(_level.lightning_image)
		_style_sprite(layer, LIGHTNING_TEXELS_PER_TILE)
		layer.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		layer.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		layer.no_depth_test = true
		layer.render_priority = 1
		holder.add_child(layer)
	var tween := holder.create_tween()
	tween.tween_method(
		func(at_ms: float) -> void:
			var light := BodyMotion.value(BodyMotion.Shape.SINE, 0, LIGHTNING_DIM, 1.0, LIGHTNING_PULSE_MS, at_ms)
			for i in 2:
				var layer: Sprite3D = holder.get_child(i)
				layer.rotation.z = (1 - 2 * i) * TAU * at_ms / LIGHTNING_TURN_MS
				layer.modulate = Color(light, light, light),
		0.0,
		float(ms),
		ms / 1000.0,
	)
	tween.tween_callback(holder.queue_free)


## How far an effect sprite stands behind the monster at its place, in tiles
## (on the DS the Troll hides most of the Slam's).
const EFFECT_BEHIND := 1.0 / 16.0


## An effect a monster's strike stands at a place: 64 texels a tile, its foot
## at the event's height.
func _show_effect_sprite(event: WorldEvent) -> void:
	var image: Image = _level.hit_images.get(event.value)
	if image == null:
		return
	var sprite := Sprite3D.new()
	sprite.texture = ImageTexture.create_from_image(image)
	_style_sprite(sprite, 64.0)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	var away := Vector3(event.target.x, 0.0, event.target.y) - _camera.global_position
	away.y = 0.0
	var foot := event.target.z / 64.0 + image.get_height() / 128.0
	sprite.position = Vector3(event.target.x, foot, event.target.y) + away.normalized() * EFFECT_BEHIND
	add_child(sprite)
	get_tree().create_timer(event.duration_ms / 1000.0).timeout.connect(sprite.queue_free)


## Particle bursts from OeParticles: each is {"emitter", "colour", "at"};
## emitters the level lacks are skipped.
func show_bursts(bursts: Array[Dictionary]) -> void:
	if _level.particle_atlas == null:
		return
	if _particle_atlas == null:
		_particle_atlas = ImageTexture.create_from_image(_level.particle_atlas)
	for burst in bursts:
		var emitter: ParticleEmitter = _level.particle_emitters.get(burst.emitter)
		if emitter == null:
			continue
		var node := ParticleBurst.new()
		add_child(node)
		var burst_colour: Color = burst.colour
		var burst_at: Vector3 = burst.at
		node.start(emitter, burst_colour, burst_at, _particle_atlas, _level.particle_cells)


const CAST_SPEED := 7.5 ## tiles a second
const CAST_DROP := 0.1 ## below eye height, tiles
const CAST_SPIN := 2.07 * TAU ## anticlockwise, radians a second
const CAST_ORB_TILES := 0.55 ## the orb's width
const CAST_BURST_TILES := 0.9 ## the starburst's widest
const CAST_BURST_PEAK := 0.2 ## seconds to its brightest
const CAST_BURST_END := 0.37 ## seconds until it is gone
const CAST_MISS_DEGREES := Vector2(2.0, 4.0) ## a miss turns aside this much


## The wand's cast: the orb appears a tile in front of the eye, spins and flies
## at a constant speed to where the cast lands, then the starburst grows and
## fades there.
func _show_cast(event: WorldEvent) -> void:
	var spell := event.frames[0] if not event.frames.is_empty() else -1
	var orb_image: Image = _level.spell_orb_images.get(spell, _level.cast_orb_image)
	if orb_image == null:
		return
	var centre := Vector2(event.from_tile) + Vector2(0.5, 0.5)
	var landing := Vector2(event.target.x, event.target.y)
	var ahead := (landing - centre).normalized() if landing.distance_to(centre) > 0.001 else Vector2.ZERO
	if event.detail == 1:
		# A miss leaves turned aside and keeps that heading.
		var eye := centre - ahead * EYE_BACK
		var side := 1.0 if _motion_rng.randi() % 2 == 0 else -1.0
		var turn := deg_to_rad(_motion_rng.randf_range(CAST_MISS_DEGREES.x, CAST_MISS_DEGREES.y)) * side
		landing = eye + (landing - eye).rotated(turn)
		ahead = ahead.rotated(turn)
		centre = eye + ahead * EYE_BACK
	var height := EYE_HEIGHT - CAST_DROP
	# One tile in front of the eye, which sits half a tile behind the centre.
	var start := centre + ahead * (1.0 - EYE_BACK)
	if (landing - centre).dot(ahead) < (start - centre).dot(ahead):
		start = landing
	var orb := _effect_sprite(orb_image, CAST_ORB_TILES)
	orb.billboard = BaseMaterial3D.BILLBOARD_DISABLED # turned to the camera by hand, so it can spin
	add_child(orb)
	var from := Vector3(start.x, height, start.y)
	var to := Vector3(landing.x, height, landing.y)
	var seconds := from.distance_to(to) / CAST_SPEED
	var fly := func(t: float) -> void:
		orb.position = from.lerp(to, t)
		orb.basis = _camera.global_basis * Basis(Vector3.BACK, t * seconds * CAST_SPIN)
	fly.call(0.0)
	var tween := orb.create_tween()
	tween.tween_method(fly, 0.0, 1.0, seconds)
	tween.tween_callback(
		func() -> void:
			orb.queue_free()
			_show_cast_burst(to, _level.spell_burst_images.get(spell, _level.cast_burst_image)),
	)


func _show_cast_burst(at: Vector3, image: Image) -> void:
	if image == null:
		return
	var burst := _effect_sprite(image, CAST_BURST_TILES)
	burst.billboard = BaseMaterial3D.BILLBOARD_DISABLED # faced to the camera by hand, so it can grow
	burst.position = at
	burst.modulate.a = 0.0
	add_child(burst)
	var grow := func(size: float) -> void:
		burst.basis = _camera.global_basis.scaled_local(Vector3.ONE * size)
	grow.call(0.2)
	var tween := burst.create_tween().set_parallel()
	tween.tween_method(grow, 0.2, 1.0, CAST_BURST_PEAK * 1.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(burst, "modulate:a", 1.0, CAST_BURST_PEAK)
	tween.tween_property(burst, "modulate:a", 0.0, CAST_BURST_END - CAST_BURST_PEAK).set_delay(CAST_BURST_PEAK)
	tween.chain().tween_callback(burst.queue_free)


## An unlit, soft-edged effect sprite whose visible part is `tiles` wide.
func _effect_sprite(image: Image, tiles: float) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = ImageTexture.create_from_image(image)
	_style_sprite(sprite, maxi(1, image.get_used_rect().size.x) / tiles)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	# It lands on a wall's face; the DS draws it whole there, not cut by the wall.
	sprite.no_depth_test = true
	sprite.render_priority = 10 # after the level's own transparent surfaces
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sprite


## Blocks: each face is an upright quad, one tile high, along its wall, with the
## wall's texture (the height is a hypothesis). Faces are built relative to the
## block's tile so the node can slide.
func _add_blocks(level: LevelData, builder: LevelMeshBuilder) -> void:
	for index in level.blocks.size():
		var block := level.blocks[index]
		var node := Node3D.new()
		node.position = Vector3(block.tile.x, 0, block.tile.y)
		add_child(node)
		_block_nodes[index] = node
		for k in block.walls.size():
			var image := block.face_images[k]
			if image == null:
				continue
			var w := level.walls[block.walls[k]]
			# Lit from the tile the face looks onto, like the level's walls.
			var along := Vector2(w.z - w.x, w.w - w.y).normalized()
			var front := Vector2((w.x + w.z) / 2.0, (w.y + w.w) / 2.0) + Vector2(-along.y, along.x) * 0.25
			var light := builder.light_color_at(Vector2i(front.floor()))
			if light == Color.BLACK:
				light = Color(0.6, 0.6, 0.6)
			# Each end moves into the tile and along the wall towards the other end.
			var into := Vector2(along.y, -along.x)
			var a_shift := (into + along) * BLOCK_INSET
			var b_shift := (into - along) * BLOCK_INSET
			var a := Vector3(w.x - block.tile.x + a_shift.x, 0, w.y - block.tile.y + a_shift.y)
			var b := Vector3(w.z - block.tile.x + b_shift.x, 0, w.w - block.tile.y + b_shift.y)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([a, b, b + Vector3.UP, a, b + Vector3.UP, a + Vector3.UP])
			# The image's first row is at the floor, as on the DS.
			arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(
				[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
			)
			var colors := PackedColorArray()
			colors.resize(6)
			colors.fill(light)
			arrays[Mesh.ARRAY_COLOR] = colors
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var face := MeshInstance3D.new()
			face.mesh = mesh
			var material := ShaderMaterial.new()
			material.shader = TexturedShader
			material.set_shader_parameter("albedo_texture", ImageTexture.create_from_image(image))
			face.material_override = material
			node.add_child(face)


func _move_block_node(event: WorldEvent) -> void:
	var node: Node3D = _block_nodes.get(event.value)
	if node == null:
		return
	var to := Vector3(event.to_tile.x, 0, event.to_tile.y)
	if _block_tweens.has(event.value):
		_block_tweens[event.value].kill()
	if event.kind == WorldEvent.Kind.BLOCK_ARRIVED or event.duration_ms <= 0:
		node.position = to
		return
	var tween := create_tween()
	tween.tween_property(node, "position", to, event.duration_ms / 1000.0)
	_block_tweens[event.value] = tween


## A frame a thing keeps when no animation plays (a corpse's, a script's).
func _rest_frame(index: int, frame: int) -> void:
	var now: Variant = _poses.rest(index, frame)
	if now is int:
		var shown_frame: int = now
		_show_frame(index, shown_frame)


## A lever's off or on picture, or a model lever's handle.
func _show_switch(index: int, on: bool) -> void:
	var node := _node(index)
	var thing := _level.things[index]
	if node is Sprite3D and thing.switch_images.size() == 2:
		(node as Sprite3D).texture = ImageTexture.create_from_image(thing.switch_images[int(on)])
	elif node != null and node.has_meta("light") and thing.switch_parts.size() == 2:
		for part in node.get_children():
			if part.has_meta("model_part"):
				part.free()
		var parts: Array = thing.switch_parts[int(on)]
		var light: Color = node.get_meta("light")
		var model_light: Color = node.get_meta("model_light")
		_add_parts(node, parts, light, model_light)


func _show_frame(index: int, frame: int) -> void:
	var node := _node(index)
	if node != null and node in _figures:
		var thing := _level.things[index]
		var body: Array = thing.part_frames[maxi(frame, 0)] if maxi(frame, 0) < thing.part_frames.size() else []
		if not body.is_empty():
			var images: Array = body[0]
			var offsets: PackedVector3Array = body[1]
			_fill_figure(node, images, offsets, thing.texels_per_tile)
		return
	if node is AnimatedSprite3D and node.has_meta(&"area"):
		_hold_frame(node as AnimatedSprite3D, _level.things[index].frames, frame)
		return
	if node != null and not node is SpriteBase3D:
		# A model's animated part shows only from body frame 1 on (a lit portal's flame).
		for child in node.get_children():
			if child is AnimatedSprite3D:
				(child as AnimatedSprite3D).visible = frame > 0
		return
	var sprite := node as Sprite3D
	if sprite == null or index >= _level.things.size():
		return
	var frames := _level.things[index].frames
	var wanted := 0 if frame < 0 else frame
	if wanted >= frames.size() or frames[wanted] == null:
		return
	var image: Image = frames[wanted]
	var before := sprite.region_rect.size.y
	if not _frame_textures.has(image):
		_frame_textures[image] = ImageTexture.create_from_image(image)
	sprite.texture = _frame_textures[image]
	_apply_frame_region(sprite, image, frames)
	# Keep the sprite's foot where it was (a corpse is much shorter).
	sprite.position.y += (sprite.region_rect.size.y - before) * sprite.pixel_size / 2.0


## Draws a billboard at a size byte (64 = normal, or the monster's own size
## at setup), over `duration_ms`.
func _resize(index: int, size: int, duration_ms: int) -> void:
	var sprite := _node(index) as Sprite3D
	if sprite == null:
		return # shortcut: plain billboards only; figures and cycling sprites wait for a map that resizes one
	var thing := _level.things[index]
	var to := size / (thing.texels_per_tile * (thing.setup_size if thing.setup_size > 0 else 64))
	var visual := _things[index]
	if visual.size_tween != null:
		visual.size_tween.kill()
	if duration_ms <= 0:
		_set_pixel_size(to, index, sprite)
		return
	visual.size_tween = create_tween()
	visual.size_tween.tween_method(_set_pixel_size.bind(index, sprite), sprite.pixel_size, to, duration_ms / 1000.0)


## Keeps the sprite's foot where it was, here and for later moves.
func _set_pixel_size(value: float, index: int, sprite: Sprite3D) -> void:
	var rise := sprite.region_rect.size.y * sprite.scale.y * (value - sprite.pixel_size) / 2.0
	sprite.pixel_size = value
	sprite.position.y += rise
	if _things.has(index):
		_things[index].base_y += rise


## A cycling sprite set to one of its frames holds that picture (a sconce put
## out), cropped like its cycle; the default frame cycles again.
static func _hold_frame(sprite: AnimatedSprite3D, frames: Array[Image], frame: int) -> void:
	if frame < 0 or frame >= frames.size() or frames[frame] == null:
		sprite.play(&"default")
		return
	var key := StringName("frame_%d" % frame)
	if not sprite.sprite_frames.has_animation(key):
		sprite.sprite_frames.add_animation(key)
		var area: Rect2i = sprite.get_meta(&"area")
		sprite.sprite_frames.add_frame(key, ImageTexture.create_from_image(frames[frame].get_region(area)))
	sprite.play(key)


## A frame's drawn area: its own rows, and sideways the span all the sprite's
## frames use, so the figure keeps its place as frames change.
static func frame_region(image: Image, frames: Array) -> Rect2:
	var used := image.get_used_rect()
	var across := Rect2i(used.position.x, 0, used.size.x, 1)
	for other: Image in frames:
		if other != null:
			var rect := other.get_used_rect()
			across = across.merge(Rect2i(rect.position.x, 0, rect.size.x, 1))
	return Rect2(across.position.x, used.position.y, across.size.x, used.size.y)


## Keep the shared horizontal alignment while sampling only the current
## texture. A wider pose can otherwise make a narrow frame wrap.
static func _apply_frame_region(sprite: Sprite3D, image: Image, frames: Array[Image]) -> void:
	var shared := frame_region(image, frames)
	var clipped := shared.intersection(Rect2(Vector2.ZERO, Vector2(image.get_size())))
	sprite.region_rect = clipped
	sprite.offset.x = clipped.get_center().x - shared.get_center().x


## The speech icon moves and hides with its speaker.
func _show_bubble(index: int, visible_now: bool) -> void:
	var node := _node(index)
	if node == null:
		return
	var visual := _things[index]
	if visual.bubble == null:
		if not visible_now:
			return
		if _bubble_texture == null:
			_bubble_texture = _make_bubble_texture()
		var bubble := Sprite3D.new()
		bubble.name = &"TalkBubble"
		bubble.texture = _bubble_texture
		_style_sprite(bubble, 100.0)
		bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bubble.offset.x = 18.0
		bubble.position.y = standing_height(_level.things[index]) + 0.79 - node.position.y
		node.add_child(bubble)
		visual.bubble = bubble
	visual.bubble.visible = visible_now


## The speech bubble's white rows as [first x, last x], tail last.
const BUBBLE_ROWS: Array[Vector2i] = [
	Vector2i(5, 12),
	Vector2i(3, 14),
	Vector2i(1, 16),
	Vector2i(0, 17),
	Vector2i(0, 17),
	Vector2i(0, 17),
	Vector2i(0, 17),
	Vector2i(1, 16),
	Vector2i(2, 15),
	Vector2i(3, 12),
	Vector2i(5, 7),
	Vector2i(6, 7),
	Vector2i(6, 6),
]


## The original's plain speech bubble: BUBBLE_ROWS in a one-pixel dark outline.
static func _make_bubble_texture() -> ImageTexture:
	var icon := Image.create_empty(20, BUBBLE_ROWS.size() + 2, false, Image.FORMAT_RGBA8)
	for y in BUBBLE_ROWS.size():
		icon.fill_rect(Rect2i(BUBBLE_ROWS[y].x + 1, y + 1, BUBBLE_ROWS[y].y - BUBBLE_ROWS[y].x + 1, 1), Color.WHITE)
	var outline := icon.duplicate() as Image
	for y in icon.get_height():
		for x in icon.get_width():
			if icon.get_pixel(x, y).a > 0.0:
				continue
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var at := Vector2i(x, y) + step
				if Rect2i(Vector2i.ZERO, icon.get_size()).has_point(at) and icon.get_pixelv(at).a > 0.0:
					outline.set_pixel(x, y, Color.BLACK)
					break
	return ImageTexture.create_from_image(outline)


## Glides a thing's node to the event's target over the event's duration
## (the world decides when it arrives; this only animates).
func _move_thing_node(event: WorldEvent) -> void:
	var visual: ThingVisual = _things.get(event.value)
	if visual == null:
		return
	var node := visual.node
	var to: Vector3 = Vector3(
		event.target.x,
		visual.base_y + (event.target.z - visual.base_height) / 64.0,
		event.target.y,
	) + node.get_meta(&"wall_gap", Vector3.ZERO)
	var sliding_to := visual.heading()
	if event.kind == WorldEvent.Kind.THING_ARRIVED and event.duration_ms > 0 and _slide_shown(sliding_to, to):
		_slide_thing_node(visual, to, event.duration_ms)
		return
	visual.stop_slides()
	if visual.move_tween != null:
		visual.move_tween.kill()
	if event.kind == WorldEvent.Kind.THING_ARRIVED or event.duration_ms <= 0:
		node.position = to
		return
	var tween := create_tween()
	tween.tween_property(node, "position", to, event.duration_ms / 1000.0)
	visual.move_tween = tween
	# A model that is moving turns to face where it is going: our choice for
	# most, observed for characters.
	var travel := Vector2(to.x - node.position.x, to.z - node.position.z)
	if node is MeshInstance3D and travel.length() > 0.01:
		var dir := GridDir.EAST if absf(travel.x) >= absf(travel.y) and travel.x > 0 else \
				GridDir.WEST if absf(travel.x) >= absf(travel.y) else \
						GridDir.SOUTH if travel.y > 0 else GridDir.NORTH
		node.rotation.y = facing_yaw(dir)


## A monster's move as the original shows it: once the player's step or turn
## ends, in a straight line; a thing's moves in one turn (a pounce) one after
## another; different things together.
func _slide_thing_node(visual: ThingVisual, to: Vector3, duration_ms: int) -> void:
	var node := visual.node
	var now := Time.get_ticks_msec()
	var start: int = maxi(now, maxi(_camera_until_ms, visual.slide_until_ms))
	var from := visual.heading()
	var tween := create_tween()
	if start > now:
		tween.tween_interval((start - now) / 1000.0)
	tween.tween_property(node, "position", to, duration_ms / 1000.0)
	visual.slides.append(tween)
	visual.move_tween = tween
	visual.slide_until_ms = start + duration_ms
	visual.slide_to = to
	var travel := Vector2(to.x - from.x, to.z - from.z)
	if node is MeshInstance3D and travel.length() > 0.01:
		var dir := (
			GridDir.EAST
			if absf(travel.x) >= absf(travel.y) and travel.x > 0
			else (GridDir.WEST
				if absf(travel.x) >= absf(travel.y)
				else GridDir.SOUTH if travel.y > 0 else GridDir.NORTH)
		)
		node.rotation.y = facing_yaw(dir)


## The original draws a monster's move only near the eye with either tile in
## view; stand-in: within reach and either end inside the frustum.
func _slide_shown(from: Vector3, to: Vector3) -> bool:
	if _camera == null or _camera.position.distance_to(to) > SLIDE_REACH:
		return false
	return _camera.is_position_in_frustum(from) or _camera.is_position_in_frustum(to)


## True while the player's step or turn is shown (input waits).
func player_moving() -> bool:
	return _tween != null and _tween.is_running()


## True while any monster's move is still shown (turn-taking input is dropped).
func monsters_sliding() -> bool:
	var now := Time.get_ticks_msec()
	for visual: ThingVisual in _things.values():
		if visual.slide_until_ms > now:
			return true
	return false


func _start_segment(event: WorldEvent) -> void:
	if event.value >= _level.camera_paths.size():
		return
	if _tween:
		_tween.kill()
	_segment = [_level.camera_paths[event.value], event.detail]
	_segment_ms = 0.0
	_apply_segment()


func _process(delta: float) -> void:
	_shake_left = maxf(_shake_left - delta, 0.0)
	_camera.h_offset = randf_range(-_shake_size, _shake_size) if _shake_left > 0.0 else 0.0
	_camera.v_offset = randf_range(-_shake_size, _shake_size) if _shake_left > 0.0 else 0.0
	_motion_ms += delta * 1000.0
	var changed := _poses.tick(delta * 1000.0)
	for index: int in changed:
		_show_frame(index, changed[index])
	for moving: Array in _moving_parts:
		if is_instance_valid(moving[0]):
			var motion: BodyMotion = moving[1]
			var part: Node3D = moving[0]
			part.transform = part_transform(motion, _motion_ms, _motion_rng)
	for tinted: Array in _tinted_parts:
		if is_instance_valid(tinted[0]):
			var tinted_mesh: MeshInstance3D = tinted[0]
			var tint: BodyTint = tinted[1]
			apply_tint(tinted_mesh, tint, _motion_ms, _motion_rng)
	for moving: Array in _moving_textures:
		var material: ShaderMaterial = moving[0]
		var motion: BodyMotion = moving[1]
		material.set_shader_parameter("uv_transform", Projection(motion.transform_at(_motion_ms, _motion_rng)))
	for index: int in _things:
		var node := _things[index].node
		if not is_instance_valid(node):
			continue
		if node.has_meta("model_light"):
			_relight(node)
		if _fades_near(_level.things[index].sprite):
			_near_fade(node)
	var eye := Vector2(_camera.global_position.x, _camera.global_position.z)
	for turner in _turners:
		# A walking character faces where it is going (observed).
		if not turner.is_moving():
			var node := turner.node
			node.rotation.y = turned_towards(node.rotation.y, Vector2(node.position.x, node.position.z), eye, delta)
	if _segment.is_empty():
		return
	_segment_ms += delta * 1000.0
	_apply_segment()


static func _fades_near(sprite: int) -> bool:
	return sprite not in NEAR_FADE_EXEMPT and (sprite < NEAR_FADE_EXEMPT_RANGE.x or sprite > NEAR_FADE_EXEMPT_RANGE.y)


## A thing standing at a tile centre fades as the player comes within a tile of it
## and is not drawn within a quarter tile (the original, in 1/64 tile units).
static func near_alpha(thing_at: Vector2, player_at: Vector2) -> float:
	if not is_equal_approx(fposmod(thing_at.x, 1.0), 0.5) or not is_equal_approx(fposmod(thing_at.y, 1.0), 0.5):
		return 1.0
	var level := int((thing_at - player_at).length_squared() * 64.0 * 64.0) >> 7
	return 0.0 if level < 2 else minf(level, 32) / 32.0


func _near_fade(node: Node3D) -> void:
	var alpha := near_alpha(Vector2(node.position.x, node.position.z), _player_point)
	if alpha == 1.0 and not node.has_meta(&"near_faded"):
		return
	if alpha == 1.0:
		node.remove_meta(&"near_faded")
	else:
		node.set_meta(&"near_faded", true)
	for child: Node in [node] + node.find_children("*", "GeometryInstance3D", true, false):
		var geometry := child as GeometryInstance3D
		if geometry != null:
			# shortcut: models keep their alpha in their own shaders, so they only hide, not fade;
			# fade them if one is seen fading on the DS
			geometry.layers = 0 if alpha == 0.0 else 1
			geometry.transparency = 1.0 - alpha


func _apply_segment() -> void:
	var path: CameraPath = _segment[0]
	var start: int = _segment[1]
	var pose := path_pose(path, start, clampf(_segment_ms / maxf(path.times_ms[start], 1.0), 0.0, 1.0))
	var eye: Vector3 = pose[0]
	var angles: Vector3 = pose[1]
	_camera.position = eye_behind(eye, angles.y)
	_camera.rotation = pose[1]


## The eye for a camera point: EYE_BACK tiles behind it along the yaw, level
## (the original keeps that second point through camera paths too, so a path
## ending on the player's tile meets the player's eye).
static func eye_behind(point: Vector3, yaw: float) -> Vector3:
	return point - Vector3(-sin(yaw), 0.0, -cos(yaw)) * EYE_BACK


## Camera position and rotation (Godot terms) at fraction `t` of the segment
## from key `start` to the next: a Catmull-Rom spline through the keys around
## it.
static func path_pose(path: CameraPath, start: int, t: float) -> Array:
	var keys := [
		_neighbour(path, start, -1),
		start,
		_neighbour(path, start, 1),
		_neighbour(path, _neighbour(path, start, 1), 1),
	]
	var p: Array[Vector3] = []
	var a: Array[Vector3] = []
	for k: int in keys:
		p.append(path.positions[k])
		var angle := Vector3(path.angles[k])
		# Angles go the short way round: each within half a turn of the key before.
		if not a.is_empty():
			angle = a[-1] + Vector3(
				wrapf(angle.x - a[-1].x, -512, 512),
				wrapf(angle.y - a[-1].y, -512, 512),
				wrapf(angle.z - a[-1].z, -512, 512),
			)
		a.append(angle)
	var at := p[1].cubic_interpolate(p[2], p[0], p[3], t)
	var turn := a[1].cubic_interpolate(a[2], a[0], a[3], t) * TAU / 1024.0
	# Yaw 0 faces east (+x) and turns towards north (-z); pitch is up-positive.
	return [Vector3(at.x, at.z, at.y) / 64.0, Vector3(turn.x, turn.y - PI / 2.0, turn.z)]


static func _neighbour(path: CameraPath, key: int, step: int) -> int:
	var other := key + step
	if other >= 0 and other < path.size():
		return other
	return posmod(other, path.size()) if path.loops else key


## Puts the camera at the player's eye, facing `facing`; animated or at once.
## `speed`: 4/3 while hasted (the original adds a third to each frame's move).
func follow_player(tile: Vector2i, facing: int, animate: bool, speed := 1.0) -> void:
	_player_view = [tile, facing]
	if _water != null:
		_water.player_tile = tile
	var point := Vector2(tile) + Vector2(0.5, 0.5)
	if animate and point != _player_point:
		create_tween().tween_property(self, "_player_point", point, OePacing.step_ms() / 1000.0 / speed)
	else:
		_player_point = point
	if not _segment.is_empty():
		return
	var forward := Vector2(GridDir.offset(facing))
	var target := Vector3(tile.x + 0.5 - forward.x * EYE_BACK, EYE_HEIGHT, tile.y + 0.5 - forward.y * EYE_BACK)
	var yaw := atan2(-forward.x, -forward.y)
	if _tween:
		_tween.kill()
	if not animate:
		_camera.position = target
		_camera.rotation = Vector3(0, yaw, 0)
		return
	var from_yaw := _camera.rotation.y
	var delta := wrapf(yaw - from_yaw, -PI, PI)
	# A step and a turn each at the original's own constant rate.
	var step_s := OePacing.step_ms() / 1000.0 / speed
	var turn_s := OePacing.turn_ms() / 1000.0 / speed
	var moved := _camera.position.distance_to(target) > 0.001
	var turned := absf(delta) > 0.001
	_tween = create_tween().set_parallel()
	_tween.tween_property(_camera, "position", target, step_s if moved else 0.0)
	_tween.tween_property(_camera, "rotation:y", from_yaw + delta, turn_s * absf(delta) / (PI / 2.0) if turned else 0.0)
	_camera_until_ms = Time.get_ticks_msec() + roundi(
		1000.0 * maxf(step_s if moved else 0.0, turn_s * absf(delta) / (PI / 2.0) if turned else 0.0)
	)


## Defeat: the view sinks, level, to near the floor (about 3/4 s in the
## original).
func _fall() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ease(Tween.EASE_IN)
	_tween.tween_property(_camera, "position:y", FALLEN_EYE_HEIGHT, FALL_SECONDS)


## Level geometry (tile coords x east, y south, z up) -> Godot (x, y up, z south).
func _add_surfaces(level: LevelData) -> void:
	for surface in level.surfaces:
		if surface.image == null or surface.positions.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var vertices := PackedVector3Array()
		for p in surface.positions:
			vertices.append(Vector3(p.x, p.z, p.y))
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = surface.uvs
		arrays[Mesh.ARRAY_COLOR] = surface.colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := ShaderMaterial.new()
		# Webs and mist carry their own alpha and are blended.
		material.shader = AlphaShader if surface.image.detect_alpha() == Image.ALPHA_BLEND else TexturedShader
		material.set_shader_parameter("albedo_texture", ImageTexture.create_from_image(surface.image))
		material.set_shader_parameter("front_only", surface.front_only) # alpha shader: no such uniform, ignored
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = material
		add_child(instance)


func _add_things(level: LevelData, builder: LevelMeshBuilder) -> void:
	var door_axes := _door_axes(level)
	for i in level.things.size():
		var thing := level.things[i]
		if thing.model != null:
			var on_door_axis: bool = door_axes.get(Vector2i(thing.position.floor()), false)
			var visual := _add_visual(i, _add_model(thing, builder, on_door_axis))
			if visual != null and thing.sprite >= TURNING_TILES.x and thing.sprite <= TURNING_TILES.y:
				_turners.append(visual)
			continue
		if not thing.texture_patches.is_empty():
			_add_visual(i, _add_texture_patches(thing, builder))
			continue
		if thing.image != null: # untyped things too: gold piles, rubble, wall decorations
			var visual := _add_visual(i, _add_sprite(thing, builder))
			if thing.category == ThingCategory.Kind.MONSTER and thing.frames.size() > 1 and visual.node is Sprite3D:
				_poses.add_idler(i, thing.stats.family if thing.stats != null else -1)
			continue
		if not THING_COLORS.has(thing.category):
			continue
		# Neither model nor sprite: a small coloured marker keeps the thing visible.
		var size := 0.22
		var quad := QuadMesh.new()
		quad.size = Vector2(size * 0.8, size)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		var light := builder.light_color_at(Vector2i(thing.position.floor()))
		var base: Color = THING_COLORS[thing.category]
		material.albedo_color = Color(
			base.r * clampf(light.r + 0.3, 0.4, 1.2),
			base.g * clampf(light.g + 0.3, 0.4, 1.2),
			base.b * clampf(light.b + 0.3, 0.4, 1.2),
			1.0,
		)
		material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
		quad.material = material
		var instance := MeshInstance3D.new()
		instance.mesh = quad
		var height := clampf(standing_height(thing) + size / 2.0, size / 2.0, 0.9)
		instance.position = Vector3(thing.position.x, height, thing.position.y)
		add_child(instance)
		_add_visual(i, instance)
	for i: int in _things:
		_things[i].node.visible = not level.things[i].starts_hidden # shown later by a script event


## Records `node` as thing `index`'s, measured from where it was built; null without a node.
func _add_visual(index: int, node: Node3D) -> ThingVisual:
	if node == null:
		return null
	var thing := _level.things[index]
	_things[index] = ThingVisual.new(node, thing.height if thing.height >= 0 else GridWorld.DEFAULT_THING_HEIGHT)
	return _things[index]


func _node(index: int) -> Node3D:
	var visual: ThingVisual = _things.get(index)
	return visual.node if visual != null else null


## Tiles whose door line runs north-south (true) or east-west (false).
func _door_axes(level: LevelData) -> Dictionary[Vector2i, bool]:
	var axes: Dictionary[Vector2i, bool] = { }
	for door in level.doors:
		axes[door.tile()] = door.runs_north_south()
	return axes


## Build one moving leaf at each door line, with a slab if no model is loaded.
func _add_doors(level: LevelData, builder: LevelMeshBuilder) -> void:
	for door in level.doors:
		var node: MeshInstance3D
		var s := door.segment
		var middle := Vector2(s.x + s.z, s.y + s.w) * 0.5
		if door.model != null:
			# The door body already turns its model a quarter.
			node = _model_instance(
				door.model,
				middle,
				0.0,
				0.0 if door.runs_north_south() else PI / 2.0,
				builder.light_color_at(door.tile()),
				builder.model_light(middle),
			)
		var locked_image := door.locked_image if node != null else null
		if node == null:
			node = MeshInstance3D.new()
			node.mesh = builder.build_door(door)
			node.material_override = _vertex_color_material()
			node.position = Vector3(middle.x, 0.0, middle.y)
			add_child(node)
		var visual := DoorVisual.new(node, door.segment, locked_image)
		visual.set_locked(door.locked)
		visual.set_open(door.open, false)
		_doors[door.id] = visual


## A thing drawn as a 3D model. Models face east-west by default; door models
## turn to follow a north-south door line in their tile.
func _add_model(thing: LevelThing, builder: LevelMeshBuilder, north_south: bool) -> Node3D:
	var height := standing_height(thing) + thing.lift
	var yaw := facing_yaw(thing.facing) if thing.facing >= 0 else (PI / 2.0 if north_south else 0.0)
	var light := builder.light_color_at(Vector2i(thing.position.floor()))
	var sample := builder.model_light(thing.position)
	var node := _model_instance(thing.model, thing.position, height, yaw, light, sample)
	if node == null and not thing.model_frames.is_empty():
		# Every part moves (the ghost): an empty node carries them.
		node = MeshInstance3D.new()
		node.position = Vector3(thing.position.x, height, thing.position.y)
		node.rotation.y = yaw
		add_child(node)
	if node == null:
		return node
	node.set_meta("light", light)
	node.set_meta("model_light", sample)
	_add_parts(node, thing.model_frames, light, sample)
	if not thing.overlay.is_empty():
		# An animated sprite part standing in the model (the campfire's flame).
		var flame := _animated(thing.overlay, thing.overlay_ms)
		_style_sprite(flame, thing.overlay_texels_per_tile)
		# Model x is out from the facing side and y to its left; the node's local z is model y.
		flame.position = Vector3(
			thing.overlay_offset.x,
			thing.overlay_lift + _frame_height(flame) / 2.0,
			thing.overlay_offset.y,
		)
		node.add_child(flame)
	return node


## The DS samples a lit model's light where it is each frame: resample a
## model that has moved (a rolling boulder).
func _relight(node: Node3D) -> void:
	var at := Vector2(node.position.x, node.position.z)
	if node.get_meta("lit_at", at) == at:
		node.set_meta("lit_at", at)
		return
	node.set_meta("lit_at", at)
	var sample := _builder.model_light(at)
	node.set_meta("model_light", sample)
	for mesh: Node in [node] + node.get_children():
		var geometry := mesh as GeometryInstance3D
		var material := geometry.material_override as ShaderMaterial if geometry != null else null
		while material != null:
			material.set_shader_parameter("ds_light", Vector3(sample.r, sample.g, sample.b))
			material = material.next_pass as ShaderMaterial


## Parts with another tile or frame, moving with the model.
func _add_parts(node: Node3D, surfaces: Array, light: Color, sample: Color) -> void:
	for surface: LevelSurface in surfaces:
		var part := _model_instance(surface, Vector2.ZERO, 0.0, 0.0, light, sample)
		if part != null:
			part.set_meta("model_part", true)
			part.reparent(node, false)
			if surface.motion != null:
				part.transform = part_transform(surface.motion, _motion_ms)
				if surface.motion.is_animated():
					_moving_parts.append([part, surface.motion])
			if surface.tint != null:
				apply_tint(part, surface.tint, _motion_ms)
				if surface.tint.is_animated():
					_tinted_parts.append([part, surface.tint])


## Height in tiles of the surface a thing stands on: an extended thing's z is
## that height + 64, in 1/64 tile (docs/formats/oe-map-bsp.md); plain things
## stand on 0.
static func standing_height(thing: LevelThing) -> float:
	return 0.0 if thing.height < 0 else (thing.height - 64) / 64.0


## Sets a part's colour (and alpha, when it changes) at `ms` on its material
## and the colour pass behind a depth pass. Alpha 0 hides it.
static func apply_tint(part: MeshInstance3D, tint: BodyTint, ms: float, rng: RandomNumberGenerator = null) -> void:
	var colour := tint.colour_at(ms, rng)
	var rgb := Vector3(colour.r, colour.g, colour.b)
	var material := part.material_override as ShaderMaterial
	while material != null:
		# Lit parts: the shader lights them; the tint is a glow added to it.
		material.set_shader_parameter("colour_scale", Vector3.ONE if tint.lit else rgb)
		material.set_shader_parameter("glow", rgb if tint.lit else Vector3.ZERO)
		if tint.alpha_animates():
			material.set_shader_parameter("opacity", colour.a)
		material = material.next_pass as ShaderMaterial
	if tint.alpha_animates():
		part.visible = colour.a > 0.0


## A moving part's node transform at `ms`: its motion, from model space to ours.
static func part_transform(motion: BodyMotion, ms: float, rng: RandomNumberGenerator = null) -> Transform3D:
	var to_view := Transform3D(MODEL_TO_VIEW, Vector3.ZERO)
	return to_view * motion.transform_at(ms, rng) * to_view.affine_inverse()


## A character's yaw one step towards facing `eye` from `at` (both x, z in
## tiles): the original turns it 0x18 of 1024 a frame, the shorter way, and
## snaps once within a step (60 frames a second is our assumption).
## A model faces east at yaw 0, so facing map angle θ is yaw −θ.
static func turned_towards(yaw: float, at: Vector2, eye: Vector2, delta: float) -> float:
	if at.distance_squared_to(eye) < 1e-6:
		return yaw
	var target := -(eye - at).angle()
	var step := TURN_PER_FRAME * delta * 60.0
	var diff := wrapf(target - yaw, -PI, PI)
	return target if absf(diff) <= step else yaw + signf(diff) * step


## Godot yaw that turns a model to face `facing` (a GridDir). Models are
## stored facing MODEL_FRONT; see docs/formats/ds-textures.md.
static func facing_yaw(facing: int) -> float:
	return (MODEL_FRONT - facing) * PI / 2.0


## A textured model (tile units, z up) standing at `at`, lit by `light`.
## `light` colours unlit parts (our look); `sample` is the DS's light for lit
## parts (LevelMeshBuilder.model_light), which the shader shades by normal.
func _model_instance(
	surface: LevelSurface,
	at: Vector2,
	height: float,
	yaw: float,
	light: Color,
	sample: Color,
) -> MeshInstance3D:
	if surface.image == null or surface.positions.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var vertices := PackedVector3Array()
	for p in surface.positions:
		vertices.append(Vector3(p.x, p.z, p.y))
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = surface.uvs
	if light == Color.BLACK:
		light = Color(0.5, 0.5, 0.5)
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	colors.fill(Color(minf(light.r + 0.2, 1.0), minf(light.g + 0.2, 1.0), minf(light.b + 0.2, 1.0)))
	if surface.normals.size() == vertices.size():
		# Lit vertices: the normal (y and z swapped as the positions are) and
		# UV2.x = 1; the shader lights them with `sample` (its ds_light).
		var normals := PackedVector3Array()
		var flags := PackedVector2Array()
		for i in vertices.size():
			var n := surface.normals[i]
			var lit := n != Vector3.ZERO
			normals.append(Vector3(n.x, n.z, n.y) if lit else Vector3.UP)
			flags.append(Vector2(1.0 if lit else 0.0, 0.0))
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV2] = flags
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	var translucent := surface.opacity < 1.0 or (surface.tint != null and surface.tint.alpha_animates())
	material.shader = TranslucentShader if translucent else TexturedShader
	material.set_shader_parameter("albedo_texture", ImageTexture.create_from_image(surface.image))
	material.set_shader_parameter("ds_light", Vector3(sample.r, sample.g, sample.b))
	if translucent:
		material.set_shader_parameter("opacity", surface.opacity)
		material.set_shader_parameter("front_only", surface.front_only)
		# Depth first, so only the nearest layer is blended.
		var depth := material.duplicate() as ShaderMaterial
		depth.set_shader_parameter("depth_only", true)
		depth.next_pass = material
		material = depth
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = Vector3(at.x, height, at.y)
	instance.rotation.y = yaw
	add_child(instance)
	return instance


## Quads whose texture moves (insects on a wall), turned like a model to the
## thing's facing and just off its wall: each part's motion places it over
## time, its texture motion moves one copy of the texture across it.
func _add_texture_patches(thing: LevelThing, builder: LevelMeshBuilder) -> Node3D:
	var node := Node3D.new()
	var out := Vector2(GridDir.offset(thing.facing)) if thing.facing >= 0 else Vector2.ZERO
	node.position = Vector3(
		thing.position.x + out.x * WALL_GAP,
		standing_height(thing),
		thing.position.y + out.y * WALL_GAP,
	)
	node.rotation.y = facing_yaw(thing.facing) if thing.facing >= 0 else 0.0
	var light := builder.light_color_at(Vector2i(thing.position.floor()))
	if light == Color.BLACK:
		light = Color(0.5, 0.5, 0.5)
	for surface in thing.texture_patches:
		var size := Vector2(surface.image.get_size())
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var vertices := PackedVector3Array()
		var uvs := PackedVector2Array()
		for k in surface.positions.size():
			var p := surface.positions[k]
			vertices.append(Vector3(p.x, p.z, p.y))
			uvs.append(surface.uvs[k] / size)
		var colors := PackedColorArray()
		colors.resize(vertices.size())
		colors.fill(
			Color(minf(light.r + 0.2, 1.0), minf(light.g + 0.2, 1.0), minf(light.b + 0.2, 1.0), surface.opacity)
		)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := ShaderMaterial.new()
		material.shader = AlphaShader
		material.set_shader_parameter("albedo_texture", ImageTexture.create_from_image(surface.image))
		material.set_shader_parameter("texture_texels", size)
		material.set_shader_parameter("clip_outside", true) # one copy on the DS, not tiled (observed)
		material.set_shader_parameter("uv_transform", Projection(surface.texture_motion.transform_at(_motion_ms)))
		var patch := MeshInstance3D.new()
		patch.mesh = mesh
		patch.material_override = material
		patch.transform = part_transform(surface.motion, _motion_ms)
		node.add_child(patch)
		_moving_parts.append([patch, surface.motion])
		_moving_textures.append([material, surface.texture_motion])
	add_child(node)
	return node


## Billboard for a thing with a sprite image. 64 texels = one tile.
func _add_sprite(thing: LevelThing, builder: LevelMeshBuilder) -> Node3D:
	if not thing.part_images.is_empty():
		return _add_figure(thing, builder)
	var sprite: SpriteBase3D
	var height: float
	if thing.cycle.is_empty():
		var still := Sprite3D.new()
		still.texture = ImageTexture.create_from_image(thing.image)
		still.region_enabled = true
		_apply_frame_region(still, thing.image, thing.frames)
		sprite = still
		_style_sprite(sprite, thing.texels_per_tile)
		sprite.scale.y = thing.height_scale
		height = still.region_rect.size.y * sprite.pixel_size * thing.height_scale
	else:
		var animated := _animated(thing.cycle, thing.cycle_ms)
		sprite = animated
		_style_sprite(sprite, thing.texels_per_tile)
		height = _frame_height(animated)
	if thing.sprite_opacity < 1.0 or (thing.cycle.is_empty() and thing.image.detect_alpha() == Image.ALPHA_BLEND):
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	var light := builder.light_color_at(Vector2i(thing.position.floor()))
	if light != Color.BLACK:
		sprite.modulate = Color(minf(light.r + 0.35, 1.0), minf(light.g + 0.35, 1.0), minf(light.b + 0.35, 1.0))
	sprite.modulate.a = thing.sprite_opacity
	var centre_height := standing_height(thing) + thing.sprite_draw_offset + thing.lift + height / 2.0
	sprite.position = Vector3(thing.position.x, centre_height, thing.position.y)
	if not thing.overlay.is_empty():
		# Raised by its own body part (the torch's flame onto its pole).
		var overlay := _animated(thing.overlay, thing.overlay_ms)
		_style_sprite(overlay, thing.overlay_texels_per_tile)
		overlay.position.y = thing.overlay_lift - thing.lift - height / 2.0 + _frame_height(overlay) / 2.0
		sprite.add_child(overlay)
	if is_wall_mounted(thing):
		# Flat against its wall, facing out into the room; just off the wall.
		var out := Vector2(GridDir.offset(thing.facing))
		for node: SpriteBase3D in [sprite] + sprite.get_children():
			node.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		sprite.rotation.y = atan2(out.x, out.y)
		sprite.position += Vector3(out.x, 0, out.y) * WALL_GAP
		sprite.set_meta(&"wall_gap", Vector3(out.x, 0, out.y) * WALL_GAP) # kept through moves (_move_thing_node)
	add_child(sprite)
	return sprite


## A figure of several still sprite parts (Gaya): each part an upright quad of
## its whole image, centred sideways on its offset and standing on it; the group
## stays turned to the thing's facing, as on the DS.
func _add_figure(thing: LevelThing, builder: LevelMeshBuilder) -> Node3D:
	var figure := Node3D.new()
	figure.set_meta(&"light", builder.light_color_at(Vector2i(thing.position.floor())))
	_fill_figure(figure, thing.part_images, thing.part_offsets, thing.texels_per_tile)
	figure.position = Vector3(thing.position.x, standing_height(thing) + thing.sprite_draw_offset, thing.position.y)
	if thing.facing >= 0:
		var out := GridDir.offset(thing.facing)
		figure.rotation.y = atan2(out.x, out.y) # the figure's +Z (its front) points out of its facing side
	_figures.append(figure)
	add_child(figure)
	return figure


## Replaces a figure's parts (a head-frame command switches the body).
func _fill_figure(figure: Node3D, images: Array, offsets: PackedVector3Array, texels_per_tile: float) -> void:
	for child in figure.get_children():
		if child.name != &"TalkBubble":
			child.queue_free()
	var light: Color = figure.get_meta(&"light", Color.BLACK)
	for i in images.size():
		var image: Image = images[i]
		var part := Sprite3D.new()
		part.texture = ImageTexture.create_from_image(image)
		_style_sprite(part, texels_per_tile)
		part.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		part.position = figure_part_position(offsets[i], image.get_height() * part.pixel_size)
		# Equal depths: the earlier part stays in front, as the DS's depth test keeps it.
		part.position.z -= i * FIGURE_TIE_GAP
		if light != Color.BLACK:
			part.modulate = Color(minf(light.r + 0.35, 1.0), minf(light.g + 0.35, 1.0), minf(light.b + 0.35, 1.0))
		figure.add_child(part)


## Centre of a figure part `height` tiles tall, in the figure's frame (its +Z
## towards the camera): body x is towards the viewer, y to their left, z up.
static func figure_part_position(offset: Vector3, height: float) -> Vector3:
	return Vector3(-offset.y, offset.z + height / 2.0, offset.x)


## A plain thing at the middle of a tile edge with a facing hangs on that
## wall, facing out (drawn flat).
static func is_wall_mounted(thing: LevelThing) -> bool:
	if thing.height >= 0 or thing.facing < 0:
		return false
	var fraction := thing.position - thing.position.floor()
	return fraction == Vector2(0, 0.5) or fraction == Vector2(0.5, 0)


func _style_sprite(sprite: SpriteBase3D, texels_per_tile: float) -> void:
	sprite.pixel_size = 1.0 / texels_per_tile
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST


## A looping sprite from `images`, each cropped to the area any of them uses
## so they line up, one shown every `frame_ms`.
static func _animated(images: Array[Image], frame_ms: int) -> AnimatedSprite3D:
	var area := images[0].get_used_rect()
	for image in images:
		area = area.merge(image.get_used_rect())
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default", 1000.0 / maxi(frame_ms, 1))
	for image in images:
		frames.add_frame("default", ImageTexture.create_from_image(image.get_region(area)))
	var sprite := AnimatedSprite3D.new()
	sprite.sprite_frames = frames
	sprite.autoplay = "default"
	sprite.set_meta(&"area", area)
	return sprite


static func _frame_height(sprite: AnimatedSprite3D) -> float:
	return sprite.sprite_frames.get_frame_texture("default", 0).get_height() * sprite.pixel_size


func _add_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("07080b")
	# No fog: the original's level polygons do not enable it.
	var node := WorldEnvironment.new()
	node.environment = environment
	add_child(node)


static func _vertex_color_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SurfaceShader
	return material
