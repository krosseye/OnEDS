extends GutTest
## Where things stand (docs/formats/oe-map-bsp.md: extended z = height + 64).

const WorldView3D := preload("res://presentation/world_view/world_view_3d.gd")
const W := preload("res://test/fixtures/worlds.gd")


func _thing(height: int) -> LevelThing:
	var thing := LevelThing.new()
	thing.height = height
	return thing


func test_plain_things_stand_on_the_floor() -> void:
	assert_eq(WorldView3D.standing_height(_thing(-1)), 0.0)


func test_extended_z_is_height_plus_64() -> void:
	assert_eq(WorldView3D.standing_height(_thing(64)), 0.0)
	assert_eq(WorldView3D.standing_height(_thing(128)), 1.0)
	assert_eq(WorldView3D.standing_height(_thing(52)), -0.1875)


func _placed(at: Vector2, facing: int, height: int = -1) -> LevelThing:
	var thing := _thing(height)
	thing.position = at
	thing.facing = facing
	return thing


func test_restoring_a_level_keeps_wall_sprite_draw_offsets() -> void:
	var level := LevelData.new()
	var hole := _placed(Vector2(21.0, 21.5), GridDir.WEST)
	hole.image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	hole.image.fill(Color.BLACK)
	hole.sprite_draw_offset = 1.0
	level.things.append(hole)
	var view := _build_view(level)
	var built: Vector3 = view._things[0].node.position
	assert_almost_eq(built.x, 21.0 - WorldView3D.WALL_GAP, 0.0001, "just off the wall, towards the room")
	assert_almost_eq(built.y, 1.0 + 4.0 / hole.texels_per_tile, 0.0001, "one tile above its usual sprite centre")
	view.restore_level(GridWorld.new(level))
	assert_almost_eq(view._things[0].node.position, built, Vector3.ONE * 0.0001)


func test_wall_mounted_needs_edge_facing_and_plain_record() -> void:
	assert_true(WorldView3D.is_wall_mounted(_placed(Vector2(15.0, 7.5), GridDir.WEST)))
	assert_true(WorldView3D.is_wall_mounted(_placed(Vector2(15.5, 8.0), GridDir.SOUTH)))
	assert_false(WorldView3D.is_wall_mounted(_placed(Vector2(15.5, 8.5), GridDir.SOUTH)), "tile centre")
	assert_false(WorldView3D.is_wall_mounted(_placed(Vector2(15.0, 7.5), -1)), "no facing")
	assert_false(WorldView3D.is_wall_mounted(_placed(Vector2(2.75, 10.0), -1, 64)), "extended things stand freely")


func _path() -> CameraPath:
	var path := CameraPath.new()
	for i in 4:
		path.add_key(1000, Vector3(64 * i, 128, 32), Vector3i(0, 768, 0))
	return path


func test_segment_runs_from_key_to_next() -> void:
	var path := _path()
	assert_almost_eq(
		WorldView3D.path_pose(path, 1, 0.0)[0],
		Vector3(1, 0.5, 2),
		Vector3.ONE * 1e-5,
		"Godot x, up, south in tiles",
	)
	assert_almost_eq(WorldView3D.path_pose(path, 1, 1.0)[0], Vector3(2, 0.5, 2), Vector3.ONE * 1e-5)
	assert_almost_eq(
		WorldView3D.path_pose(path, 1, 0.5)[0],
		Vector3(1.5, 0.5, 2),
		Vector3.ONE * 1e-5,
		"even keys: straight",
	)


func test_spline_swings_out_before_a_turn() -> void:
	var path := _path()
	path.positions[3] = Vector3(128, 0, 32)
	var mid: Vector3 = WorldView3D.path_pose(path, 1, 0.5)[0]
	assert_gt(mid.z, 2.0, "away from the next key, as a Catmull-Rom spline does")


func test_yaw_768_faces_south() -> void:
	var rotation: Vector3 = WorldView3D.path_pose(_path(), 1, 0.0)[1]
	var forward := Basis.from_euler(rotation) * Vector3.FORWARD
	assert_almost_eq(forward, Vector3(0, 0, 1), Vector3.ONE * 1e-5)


func test_angles_go_the_short_way_round() -> void:
	var path := _path()
	path.angles[0] = Vector3i(0, 960, 0)
	path.angles[1] = Vector3i(0, 1000, 0)
	path.angles[2] = Vector3i(0, 40, 0)
	path.angles[3] = Vector3i(0, 80, 0)
	var yaw: float = WorldView3D.path_pose(path, 1, 0.5)[1].y + PI / 2.0
	assert_almost_eq(wrapf(yaw, -PI, PI), 8.0 * TAU / 1024.0, 0.05, "through 0, not back through 512")


func test_figure_parts_stand_on_their_offsets() -> void:
	# Gaya's wing: 1/64 towards the viewer, 0.6875 to the left, 0.234 up; 1.5 tiles tall.
	var at := WorldView3D.figure_part_position(Vector3(1.0 / 64.0, 0.6875, 0.234375), 1.5)
	assert_almost_eq(at.x, -0.6875, 0.0001, "left of the viewer")
	assert_almost_eq(at.y, 0.234375 + 0.75, 0.0001, "bottom edge on the offset")
	assert_almost_eq(at.z, 1.0 / 64.0, 0.0001, "towards the camera")


func test_a_path_eye_sits_half_a_tile_behind_its_point() -> void:
	# The hub's last key: (11.5, 16.5) facing south (yaw 768) -> eye at (11.5, 16.0), as the player's.
	var path := CameraPath.new()
	for i in 3:
		path.positions.append(Vector3(736, 1056, 40))
		path.angles.append(Vector3i(0, 768, 0))
		path.times_ms.append(1000)
		path.copy_flags.append(0)
	var pose := WorldView3D.path_pose(path, 1, 1.0)
	var eye: Vector3 = pose[0]
	var angles: Vector3 = pose[1]
	assert_almost_eq(WorldView3D.eye_behind(eye, angles.y), Vector3(11.5, 40.0 / 64.0, 16.0), Vector3.ONE * 1e-4)


func _build_view(level: LevelData) -> WorldView3D:
	var view := WorldView3D.new()
	add_child_autofree(view)
	view.build(level)
	return view


func _show_events(view: WorldView3D, world: GridWorld) -> void:
	for event in world.take_events():
		view.show_event(event)


func test_mixed_width_sprite_frames_stay_inside_the_texture_and_aligned() -> void:
	var level := LevelData.new()
	var thing := _placed(Vector2(3.5, 3.5), -1)
	var idle := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	idle.fill_rect(Rect2i(2, 2, 6, 6), Color.WHITE)
	var attack := Image.create_empty(16, 8, false, Image.FORMAT_RGBA8)
	attack.fill_rect(Rect2i(1, 4, 11, 4), Color.WHITE)
	thing.image = idle
	thing.frames = [idle, null, attack]
	level.things.append(thing)
	var view := _build_view(level)
	var sprite := view._things[0].node as Sprite3D
	var idle_y := sprite.position.y

	assert_eq(sprite.region_rect, Rect2(1, 2, 7, 6))
	assert_eq(sprite.offset.x, -2.0, "missing right-hand texels leave space within the shared frame")
	view.show_event(WorldEvent.scripted(WorldEvent.Kind.THING_FRAME, Vector2i.ZERO, 0, 2))
	assert_eq(sprite.region_rect, Rect2(1, 4, 11, 4))
	assert_eq(sprite.offset.x, 0.0)
	assert_almost_eq(sprite.position.y, idle_y - sprite.pixel_size, 0.00001, "the shorter frame stays grounded")
	view.show_event(WorldEvent.scripted(WorldEvent.Kind.THING_FRAME, Vector2i.ZERO, 0, 0))
	assert_eq(sprite.region_rect, Rect2(1, 2, 7, 6))
	assert_eq(sprite.offset.x, -2.0)
	assert_almost_eq(sprite.position.y, idle_y, 0.00001)


func test_thing_that_starts_hidden_is_not_drawn_until_shown() -> void:
	var level := LevelData.new()
	var thing := W.monster(Vector2(3.5, 3.5), null, 1)
	thing.starts_hidden = true
	level.things.append(thing)
	var world := GridWorld.new(level)
	var view := _build_view(level)
	assert_false(view._things[0].node.visible)
	world.set_thing_hidden(0, false, world.player_tile)
	_show_events(view, world)
	assert_true(view._things[0].node.visible)


func test_speech_icon_follows_speaker_visibility_and_restores_from_world_state() -> void:
	var level := LevelData.new()
	var speaker := LevelThing.make(Vector2(3.5, 3.5), 1, 0)
	speaker.category = ThingCategory.Kind.CHARACTER
	level.things.append(speaker)
	var world := GridWorld.new(level)
	var view := _build_view(level)
	world.emit(WorldEvent.scripted(WorldEvent.Kind.CHAT_BUBBLE, world.player_tile, 0, 1))
	_show_events(view, world)
	var icon := view._things[0].bubble
	assert_same(icon.get_parent(), view._things[0].node)
	assert_not_null(icon.texture)
	var image := icon.texture.get_image()
	assert_eq(image.get_pixel(9, 5), Color.WHITE, "plain white inside: no dots")
	assert_eq(image.get_pixel(0, 5), Color.BLACK, "a dark outline")
	assert_eq(image.get_pixel(7, 13), Color.WHITE, "the tail's tip")
	assert_true(icon.is_visible_in_tree())
	world.set_thing_hidden(0, true, world.player_tile)
	_show_events(view, world)
	assert_false(icon.is_visible_in_tree())
	world.set_thing_hidden(0, false, world.player_tile)
	var restored := _build_view(level)
	restored.restore_level(world)
	assert_true(restored._things[0].bubble.is_visible_in_tree())
	world.emit(WorldEvent.scripted(WorldEvent.Kind.CHAT_BUBBLE, world.player_tile, 0, 0))
	_show_events(restored, world)
	assert_false(restored._things[0].bubble.is_visible_in_tree())


func test_door_slides_and_reverses_from_its_current_position() -> void:
	var level := LevelData.new()
	level.doors.append(LevelDoor.make(Vector2(5.5, 5), Vector2(5.5, 6), 7))
	var world := GridWorld.new(level)
	var view := _build_view(level)
	var door := view._doors[7]
	var closed := door.mesh.position
	var beside := Vector2i(4, 5)

	assert_true(world.open_door(7, beside))
	_show_events(view, world)
	door.motion.custom_step(0.15)
	assert_true(door.mesh.visible)
	assert_eq(door.mesh.position.x, closed.x)
	assert_between(door.mesh.position.z, closed.z + 0.1, closed.z + 0.9)
	var partly_open := door.mesh.position

	assert_true(world.close_door(7, beside))
	_show_events(view, world)
	assert_eq(door.mesh.position, partly_open)
	door.motion.custom_step(1.0)
	assert_eq(door.mesh.position, closed)
	assert_true(door.mesh.visible, "The cancelled opening cannot hide the closed door")

	world.open_door(7, beside)
	_show_events(view, world)
	door.motion.custom_step(1.0)
	assert_eq(door.mesh.position, closed + Vector3.BACK)
	assert_false(door.mesh.visible)


func _image(color: Color) -> Image:
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func test_lock_events_swap_each_doors_own_skin() -> void:
	var surface := _surface(Color.DIM_GRAY)
	var level := LevelData.new()
	for i in 2:
		var door := LevelDoor.make(Vector2(5.5, 5 + i), Vector2(5.5, 6 + i), i, 0, true)
		door.model = surface
		door.locked_image = _image(Color.GOLD)
		level.doors.append(door)
	var world := GridWorld.new(level)
	var view := _build_view(level)
	var first := view._doors[0]
	var second := view._doors[1]
	var material := first.mesh.material_override as ShaderMaterial
	var other := second.mesh.material_override as ShaderMaterial
	assert_eq(material.get_shader_parameter("albedo_texture"), first._locked_skin)

	world.set_door_locked(0, false)
	_show_events(view, world)
	assert_eq(material.get_shader_parameter("albedo_texture"), first._unlocked_skin)
	assert_eq(other.get_shader_parameter("albedo_texture"), second._locked_skin)
	world.set_door_locked(0, true)
	_show_events(view, world)
	assert_eq(material.get_shader_parameter("albedo_texture"), first._locked_skin)


func test_breaking_a_thing_hides_it() -> void:
	var level := LevelData.new()
	var thing := LevelThing.make(Vector2(4.5, 5.5), 1, 0)
	thing.category = ThingCategory.Kind.BREAKABLE
	level.things.append(thing)
	var world := GridWorld.new(level)
	var view := _build_view(level)
	world.break_thing(0, Vector2i(3, 5))
	_show_events(view, world)
	assert_false(view._things[0].node.visible)
	assert_true(world.can_step(Vector2i(3, 5), Vector2i(4, 5)))


func test_a_flash_tints_the_sprite_then_restores_it() -> void:
	var level := LevelData.new()
	var thing := LevelThing.make(Vector2(4.5, 5.5), 1, 0)
	thing.image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	level.things.append(thing)
	var view := _build_view(level)
	var sprite: SpriteBase3D = view._things[0].node
	var base := sprite.modulate
	view.flash_thing(0, Color(1, 0.5, 0.5), 50)
	assert_eq(sprite.modulate, base * Color(1, 0.5, 0.5))
	view.flash_thing(0, Color(1, 0.5, 0.5), 50)
	assert_eq(sprite.modulate, base * Color(1, 0.5, 0.5), "not tinted twice")
	await wait_seconds(0.12)
	assert_eq(sprite.modulate, base)


func test_a_splat_stands_at_its_strength_then_goes() -> void:
	var level := LevelData.new()
	level.hit_images[248] = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	var view := _build_view(level)
	view.show_splat(248, Vector2(2.9, 2.5), 0.5, 50)
	view.show_splat(999, Vector2(2.9, 2.5), 0.5, 50)
	var splats := view.get_children().filter(
		func(node: Node) -> bool:
			return node is Sprite3D and (node as Sprite3D).no_depth_test,
	)
	assert_eq(splats.size(), 1, "an unknown tile shows nothing")
	var splat: Sprite3D = splats[0]
	assert_almost_eq(splat.modulate.a, 0.5, 0.001)
	await wait_seconds(0.1)
	assert_false(is_instance_valid(splat) and not splat.is_queued_for_deletion(), "gone after its time")


func test_an_effect_sprite_stands_on_the_floor_behind_its_place_then_goes() -> void:
	var level := LevelData.new()
	level.hit_images[223] = Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	var view := _build_view(level)
	view.follow_player(Vector2i(2, 4), GridDir.NORTH, false)
	var event := WorldEvent.scripted(WorldEvent.Kind.EFFECT_SPRITE, Vector2i(2, 3), 223)
	event.target = Vector3(2.5, 3.5, 0)
	event.duration_ms = 50
	view.show_event(event)
	var shown := view.get_children().filter(
		func(node: Node) -> bool:
			return node is Sprite3D,
	)
	assert_eq(shown.size(), 1)
	var sprite: Sprite3D = shown[0]
	assert_almost_eq(sprite.position.y, 0.25, 0.001, "its foot on the floor")
	assert_lt(sprite.position.z, 3.5, "a little behind its place, seen from the south")
	await wait_seconds(0.1)
	assert_false(is_instance_valid(sprite) and not sprite.is_queued_for_deletion(), "gone after its time")


func test_a_burst_falls_fades_and_frees_itself() -> void:
	var level := LevelData.new()
	level.particle_atlas = Image.create_empty(64, 128, false, Image.FORMAT_RGBA8)
	level.particle_cells.assign([Rect2i(1, 65, 5, 5)])
	var emitter := ParticleEmitter.new()
	emitter.id = 6
	for v in ParticleEmitter.Value.size():
		emitter.values.append(Vector3i.ZERO)
	emitter.values[ParticleEmitter.Value.COUNT] = Vector3i(0, 3, 3)
	emitter.values[ParticleEmitter.Value.LIFE] = Vector3i(0, 100, 100)
	level.particle_emitters[6] = emitter
	var view := _build_view(level)
	view.show_bursts(
		[
			{ "emitter": 6, "colour": Color.GREEN, "at": Vector3(1, 0.5, 1) },
			{ "emitter": 99, "colour": Color.RED, "at": Vector3.ZERO },
		]
	)
	var bursts := view.get_children().filter(
		func(node: Node) -> bool:
			return node is MultiMeshInstance3D,
	)
	assert_eq(bursts.size(), 1, "the unknown emitter is skipped")
	var burst: WorldView3D.ParticleBurst = bursts[0]
	assert_eq(burst.multimesh.instance_count, 3)
	burst._process(0.2)
	assert_almost_eq(burst.particle_at(0).y, 0.5 - 1.875 * 0.04, 0.001, "falls 1.875 t²")
	assert_almost_eq(burst.particle_alpha(0), 0.75, 0.01, "100 ms into the 400 ms fade")
	burst._process(0.4)
	assert_true(burst.is_queued_for_deletion(), "gone once faded")


func _surface(color: Color) -> LevelSurface:
	var surface := LevelSurface.new()
	surface.image = _image(color)
	surface.positions = [Vector3(0, -0.5, 0), Vector3(0, 0.5, 0), Vector3(0, 0.5, 1)]
	surface.uvs = [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE]
	return surface


## The model part nodes of the view's first thing.
func _model_parts(view: WorldView3D) -> Array:
	return view._things[0].node.get_children().filter(
		func(n: Node) -> bool:
			return n.has_meta("model_part"),
	)


## docs/formats/ds-light.md: lit model vertices carry their normal and the DS light.
func test_lit_model_vertices_are_flagged_for_the_shader() -> void:
	var level := LevelData.new()
	var rock := LevelThing.make(Vector2(3.5, 3.5), 123, 0)
	rock.model = _surface(Color.WHITE)
	rock.model.normals = [Vector3(1, 0, 0), Vector3.ZERO, Vector3(0, 0, 1)]
	level.things.append(rock)
	var view := _build_view(level)
	var node := view._things[0].node as MeshInstance3D
	var arrays := node.mesh.surface_get_arrays(0)
	assert_eq(
		arrays[Mesh.ARRAY_TEX_UV2],
		PackedVector2Array([Vector2(1, 0), Vector2.ZERO, Vector2(1, 0)]),
		"zero normal: unlit",
	)
	assert_almost_eq(arrays[Mesh.ARRAY_NORMAL][2], Vector3(0, 1, 0), Vector3.ONE * 0.001, "model z up is our y")
	assert_not_null((node.material_override as ShaderMaterial).get_shader_parameter("ds_light"))


func test_model_lever_swaps_its_handle_part() -> void:
	var level := LevelData.new()
	var lever := LevelThing.make(Vector2(3.5, 3.5), 173, 0)
	lever.category = ThingCategory.Kind.LEVER
	lever.entity_subtype = 2
	lever.model = _surface(Color.GRAY)
	var off := _surface(Color.RED)
	var on := _surface(Color.GREEN)
	lever.model_frames.assign([off])
	lever.switch_parts = [[off] as Array[LevelSurface], [on] as Array[LevelSurface]]
	level.things.append(lever)
	var world := GridWorld.new(level)
	var view := _build_view(level)
	var handle := func() -> Image:
		var parts: Array = _model_parts(view)
		assert_eq(parts.size(), 1)
		var part: MeshInstance3D = parts[0]
		var texture: Texture2D = (part.material_override as ShaderMaterial).get_shader_parameter("albedo_texture")
		return texture.get_image()
	var before_switch: Image = handle.call()
	assert_eq(before_switch.get_pixel(0, 0), Color.RED)
	world.switch_levers(Vector2i(3, 3), 2, true, Vector2i(3, 3))
	_show_events(view, world)
	var after_switch: Image = handle.call()
	assert_eq(after_switch.get_pixel(0, 0), Color.GREEN)


## A character's yaw steps 0x18/1024 of a turn a frame the short way, then snaps.
func test_turned_towards_steps_the_short_way_then_snaps() -> void:
	var step := WorldView3D.TURN_PER_FRAME
	var south := WorldView3D.turned_towards(0.0, Vector2.ZERO, Vector2(0, 2), 10.0)
	assert_almost_eq(
		south,
		WorldView3D.facing_yaw(GridDir.SOUTH),
		0.0001,
		"a long frame reaches the camera to the south",
	)
	assert_almost_eq(
		WorldView3D.turned_towards(0.0, Vector2.ZERO, Vector2(0, 2), 1.0 / 60.0),
		-step,
		0.0001,
		"one frame: one step",
	)
	assert_almost_eq(
		WorldView3D.turned_towards(2.9, Vector2.ZERO, Vector2.from_angle(2.9) * 2.0, 1.0 / 60.0),
		2.9 + step,
		0.0001,
		"across the half turn, not back round",
	)


## Character models (tiles 65–80) turn to face the camera; others keep their facing.
func test_character_models_face_the_camera() -> void:
	var level := LevelData.new()
	var ghost := LevelThing.make(Vector2(3.5, 3.5), 66, 0)
	ghost.model = _surface(Color.WHITE)
	var barrel := LevelThing.make(Vector2(5.5, 3.5), 30, 0)
	barrel.model = _surface(Color.BROWN)
	level.things.append_array([ghost, barrel])
	var view := _build_view(level)
	view._camera.position = Vector3(3.5, 0.5, 6.5) # south of the ghost
	var barrel_yaw: float = view._things[1].node.rotation.y
	view._process(10.0)
	assert_almost_eq(view._things[0].node.rotation.y, WorldView3D.facing_yaw(GridDir.SOUTH), 0.0001)
	assert_eq(view._things[1].node.rotation.y, barrel_yaw)


func test_a_walking_character_faces_its_way_then_the_camera() -> void:
	var level := LevelData.new()
	var ghost := LevelThing.make(Vector2(3.5, 3.5), 66, 0)
	ghost.model = _surface(Color.WHITE)
	level.things.append(ghost)
	var view := _build_view(level)
	view._camera.position = Vector3(3.5, 0.5, 6.5) # south of the ghost
	var move := WorldEvent.new()
	move.kind = WorldEvent.Kind.THING_MOVING
	move.value = 0
	move.target = Vector3(6.5, 3.5, GridWorld.DEFAULT_THING_HEIGHT) # east
	move.duration_ms = 1000
	view.show_event(move)
	view._process(10.0)
	assert_almost_eq(view._things[0].node.rotation.y, WorldView3D.facing_yaw(GridDir.EAST), 0.0001, "walking east")
	view._things[0].move_tween.kill()
	view._process(10.0)
	assert_almost_eq(
		view._things[0].node.rotation.y,
		WorldView3D.facing_yaw(GridDir.SOUTH),
		0.0001,
		"stopped: back to the camera",
	)


func test_screen_shake_off_keeps_the_camera_still() -> void:
	var view := _build_view(LevelData.new())
	view.screen_shake = false
	var shake := WorldEvent.new()
	shake.kind = WorldEvent.Kind.SHAKE
	shake.duration_ms = 500
	view.show_event(shake)
	view._process(0.1)
	assert_eq([view._camera.h_offset, view._camera.v_offset], [0.0, 0.0])


func test_moving_parts_follow_their_motion() -> void:
	var level := LevelData.new()
	var fire := LevelThing.make(Vector2(3.5, 3.5), 116, 0)
	fire.model = _surface(Color.GRAY)
	var meat := _surface(Color.RED)
	meat.motion = BodyMotion.new()
	meat.motion.add_step(BodyMotion.Kind.MOVE, 2, BodyMotion.Shape.RAMP, 0, 128.0, 192.0, 1000.0, -128.0, 1.0 / 64.0)
	fire.model_frames.assign([meat])
	level.things.append(fire)
	var view := _build_view(level)
	var part: Node3D = _model_parts(view)[0]
	view._process(0.5)
	assert_almost_eq(part.position.y, 0.5, 0.0001, "model z (up) is our y: half way through a 1-tile ramp")


## A tinted part's colour follows its tint; lit parts glow, alpha 0 hides.
func test_tinted_parts_follow_their_colour() -> void:
	var level := LevelData.new()
	var coins := LevelThing.make(Vector2(3.5, 3.5), 114, 0)
	coins.model = _surface(Color.YELLOW)
	var pile := _surface(Color.YELLOW)
	pile.tint = BodyTint.make(false, 31)
	for channel in 3:
		pile.tint.set_channel(channel, BodyMotion.Shape.SINE, 0, 128.0, 255.0, 1000.0)
	coins.model_frames.assign([pile])
	level.things.append(coins)
	var view := _build_view(level)
	var part: MeshInstance3D = _model_parts(view)[0]
	view._process(0.75) # three quarters: dimmest
	var scale: Vector3 = (part.material_override as ShaderMaterial).get_shader_parameter("colour_scale")
	assert_almost_eq(scale.x, 128.0 / 255.0, 0.001)
	var glass := _surface(Color.WHITE)
	glass.tint = BodyTint.make(true, 31)
	glass.tint.set_channel(1, BodyMotion.Shape.CONSTANT, 0, 160.0, 160.0, 0.0)
	glass.tint.set_channel(3, BodyMotion.Shape.STEP, 0, 0.0, 31.0, 1000.0)
	var lit := MeshInstance3D.new()
	add_child_autofree(lit)
	lit.material_override = ShaderMaterial.new()
	WorldView3D.apply_tint(lit, glass.tint, 100.0)
	var material := lit.material_override as ShaderMaterial
	assert_eq(material.get_shader_parameter("glow"), Vector3(0, 160.0 / 255.0, 0))
	assert_false(lit.visible, "alpha 0 in the first half: hidden")


## A size byte relative to the monster's own, foot kept.
func test_thing_size_scales_against_the_setup_size_and_stays_grounded() -> void:
	var level := LevelData.new()
	var thing := _placed(Vector2(3.5, 3.5), -1)
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	thing.image = image
	thing.texels_per_tile = 96.0 * 64 / 44
	thing.setup_size = 44
	level.things.append(thing)
	var view := _build_view(level)
	var sprite := view._things[0].node as Sprite3D
	var foot := sprite.position.y - 4 * sprite.pixel_size
	view.show_event(WorldEvent.scripted(WorldEvent.Kind.THING_SIZE, Vector2i.ZERO, 0, 0x20))
	assert_almost_eq(sprite.pixel_size, 0x20 / 96.0 / 64.0, 0.000001, "drawn at size 32, as 96 texels a tile at 64")
	assert_almost_eq(sprite.position.y - 4 * sprite.pixel_size, foot, 0.00001)


func test_things_at_a_tile_centre_fade_near_the_player() -> void:
	var thing := Vector2(14.5, 10.5)
	assert_eq(WorldView3D.near_alpha(thing, Vector2(14.5, 11.5)), 1.0, "a tile away: whole")
	assert_eq(WorldView3D.near_alpha(thing, Vector2(14.5, 11.0)), 0.25, "half a step: 32 units, 1024 >> 7 = 8 of 32")
	assert_eq(
		WorldView3D.near_alpha(thing, Vector2(14.5, 10.75)),
		2.0 / 32.0,
		"a quarter tile: 256 >> 7 = 2, still drawn",
	)
	assert_eq(WorldView3D.near_alpha(thing, Vector2(14.5, 10.7)), 0.0, "nearer: under 2, not drawn")
	assert_eq(WorldView3D.near_alpha(thing, Vector2(14.5, 10.5)), 0.0, "on its tile: not drawn")
	assert_eq(WorldView3D.near_alpha(Vector2(14.5, 10.0), Vector2(14.5, 10.5)), 1.0, "off the centre: never faded")


func test_lightning_shows_two_layers_before_the_eyes_then_goes() -> void:
	var level := LevelData.new()
	level.lightning_image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	var view := _build_view(level)
	var before: int = view._camera.get_child_count()
	var event := WorldEvent.scripted(WorldEvent.Kind.LIGHTNING, Vector2i.ZERO, 0)
	event.duration_ms = 50
	view.show_event(event)
	assert_eq(view._camera.get_child_count(), before + 1)
	assert_eq(view._camera.get_child(before).get_child_count(), 2)
	await wait_seconds(0.2)
	assert_eq(view._camera.get_child_count(), before)
