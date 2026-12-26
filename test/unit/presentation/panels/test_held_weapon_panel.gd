extends GutTest

const HeldWeaponPanel := preload("res://presentation/panels/held_weapon_panel.gd")


func _image(colour: Color, size := Vector2i(128, 128)) -> Image:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(colour)
	return image


func _panel() -> HeldWeaponPanel:
	var panel := HeldWeaponPanel.new()
	add_child_autofree(panel)
	return panel


func test_wide_image_stands_on_the_bottom_at_the_swords_scale() -> void:
	var square: Image = HeldWeaponPanel.on_square(_image(Color.WHITE, Vector2i(128, 64)))
	assert_eq(square.get_size(), Vector2i(128, 128))
	assert_eq(square.get_used_rect(), Rect2i(0, 64, 128, 64), "bottom half, not centred")


func test_narrow_image_is_centred_across() -> void:
	assert_eq(HeldWeaponPanel.on_square(_image(Color.WHITE, Vector2i(64, 128))).get_used_rect(), Rect2i(32, 0, 64, 128))


func test_cast_swaps_pose_and_repeated_cast_restarts_the_hold() -> void:
	var level := LevelData.new()
	level.held_weapon_images[OeCombatRules.WAND] = _image(Color.WHITE)
	level.held_weapon_action_images[OeCombatRules.WAND] = _image(Color.BLUE)
	var world := GridWorld.new(level)
	world.player.weapon = OeCombatRules.WAND
	var panel := _panel()
	panel.refresh(world)
	var rest: Texture2D = panel.texture
	var action := WorldEvent.scripted(WorldEvent.Kind.WEAPON_USED, world.player_tile, world.player.weapon)

	panel.handle_world_event(action, world)
	var first_motion: Tween = panel._motion
	first_motion.pause()
	first_motion.custom_step(HeldWeaponPanel.WAND_CAST_SECONDS * 0.75)
	assert_eq(panel.texture.get_image().get_pixel(0, 0), Color.BLUE)
	panel.handle_world_event(action, world)
	assert_false(first_motion.is_valid())
	var second_motion: Tween = panel._motion
	second_motion.pause()
	second_motion.custom_step(HeldWeaponPanel.WAND_CAST_SECONDS * 0.75)
	assert_eq(panel.texture.get_image().get_pixel(0, 0), Color.BLUE)
	second_motion.custom_step(HeldWeaponPanel.WAND_CAST_SECONDS)
	assert_eq(panel.texture, rest)


func test_switching_weapon_cancels_the_wand_pose() -> void:
	var level := LevelData.new()
	var image := _image(Color.WHITE)
	level.held_weapon_images[OeCombatRules.WAND] = image
	level.held_weapon_action_images[OeCombatRules.WAND] = _image(Color.BLUE)
	level.held_weapon_images[OeCombatRules.SWORD] = image
	var world := GridWorld.new(level)
	world.player.weapon = OeCombatRules.WAND
	var panel := _panel()
	panel.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.WEAPON_USED, world.player_tile, world.player.weapon),
		world,
	)
	var motion: Tween = panel._motion
	assert_eq(panel.texture.get_image().get_pixel(0, 0), Color.BLUE)

	world.player.weapon = OeCombatRules.SWORD
	panel.refresh(world)
	assert_false(motion.is_valid())
	assert_eq(panel.texture.get_image().get_pixel(0, 0), Color.WHITE)

	var rest: Texture2D = panel.texture
	panel.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.WEAPON_USED, world.player_tile, world.player.weapon),
		world,
	)
	assert_null(panel._motion, "a weapon with only an idle image has no action pose")
	assert_eq(panel.texture, rest)
	assert_eq(panel.scale, Vector2.ONE)
	assert_eq(panel.rotation_degrees, 0.0)


func test_a_conversation_raises_the_wand_and_the_weapon_returns_after() -> void:
	var level := LevelData.new()
	level.held_weapon_images[OeCombatRules.WAND] = _image(Color.BLUE)
	level.held_weapon_images[OeCombatRules.SWORD] = _image(Color.WHITE)
	var world := GridWorld.new(level)
	world.player.weapon = OeCombatRules.SWORD
	var panel := _panel()
	panel.refresh(world, true)
	assert_eq(panel.texture.get_image().get_pixel(64, 64), Color.BLUE, "the wand while talking")
	panel.refresh(world)
	assert_eq(panel.texture.get_image().get_pixel(64, 64), Color.WHITE, "the sword again after")
