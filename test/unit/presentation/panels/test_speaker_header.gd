extends GutTest
## The speaker header names the character straight ahead during a conversation.

const MoodPanel := preload("res://presentation/panels/mood_panel.gd")


func _world(thing_at: Vector2, category: ThingCategory.Kind, wall_y := -1.0) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 10)
	level.start_facing = GridDir.NORTH
	var thing := LevelThing.make(thing_at, 1, 0)
	thing.category = category
	thing.name = "Dwarven Ghost"
	level.things.append(thing)
	if wall_y >= 0.0:
		level.add_wall(Vector2(5, wall_y), Vector2(6, wall_y))
	return GridWorld.new(level)


func test_finds_a_character_up_to_three_tiles_ahead() -> void:
	assert_eq(MoodPanel.partner(_world(Vector2(5.5, 7.5), ThingCategory.Kind.CHARACTER), MoodPanel.REACH), 0)
	assert_eq(
		MoodPanel.partner(_world(Vector2(5.5, 6.5), ThingCategory.Kind.CHARACTER), MoodPanel.REACH),
		-1,
		"beyond reach",
	)


func test_a_wall_ends_the_search() -> void:
	assert_eq(MoodPanel.partner(_world(Vector2(5.5, 5.5), ThingCategory.Kind.CHARACTER, 8.0), 8), -1)


func test_ignores_things_that_are_not_characters() -> void:
	assert_eq(MoodPanel.partner(_world(Vector2(5.5, 7.5), ThingCategory.Kind.ITEM), 8), -1)


func test_shown_only_in_a_conversation() -> void:
	var world := _world(Vector2(5.5, 7.5), ThingCategory.Kind.CHARACTER)
	var header := MoodPanel.new()
	add_child_autofree(header)
	header.refresh(world)
	assert_false(header.visible, "no box open")
	header.refresh(world, true)
	assert_true(header.visible)
	assert_false(header._bar.visible, "no mood for a ghost")


func test_names_the_character_as_its_level_script_does() -> void:
	var world := _world(Vector2(5.5, 7.5), ThingCategory.Kind.CHARACTER)
	world.level.strings = PackedStringArray(["", "Old Bar-kol"])
	world.name_thing(0, 1, Vector2i.ZERO)
	var header := MoodPanel.new()
	add_child_autofree(header)
	header.refresh(world, true)
	assert_eq(header._name.text, "Old Barkol")
