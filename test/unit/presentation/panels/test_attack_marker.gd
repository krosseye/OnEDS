extends GutTest
## The arrow for blows from the side or from behind.

const AttackMarker := preload("res://presentation/panels/attack_marker.gd")


func test_side_follows_the_player_facing() -> void:
	var at := Vector2i(5, 5)
	assert_eq(AttackMarker.side_of(Vector2i(5, 4), at, GridDir.NORTH), &"", "from the front: none")
	assert_eq(AttackMarker.side_of(Vector2i(5, 8), at, GridDir.NORTH), &"behind", "from behind, at range too")
	assert_eq(AttackMarker.side_of(Vector2i(6, 5), at, GridDir.NORTH), &"right")
	assert_eq(AttackMarker.side_of(Vector2i(4, 5), at, GridDir.NORTH), &"left")
	assert_eq(AttackMarker.side_of(Vector2i(5, 6), at, GridDir.EAST), &"right", "facing east, south is the right")


func test_a_blow_from_behind_shows_the_down_arrow_then_it_goes() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	var world := GridWorld.new(level)
	var marker := AttackMarker.new()
	add_child_autofree(marker)
	marker.place(Rect2(0, 0, 512, 384))
	var blow := WorldEvent.scripted(WorldEvent.Kind.ATTACKED, world.player_tile, -1, 8)
	blow.from_tile = Vector2i(5, 6)
	marker.handle_world_event(blow, world)
	assert_true(marker.visible)
	assert_eq(marker.position, Vector2(234, 318), "the original's place, scaled by 2")
	assert_gt(marker.size.x, marker.size.y, "pointing down: wider than tall")
	marker._hide.custom_step(AttackMarker.SHOW_SECONDS + 0.01)
	assert_false(marker.visible)


func test_blows_on_monsters_show_nothing() -> void:
	var world := GridWorld.new(LevelData.new())
	var marker := AttackMarker.new()
	add_child_autofree(marker)
	var blow := WorldEvent.scripted(WorldEvent.Kind.ATTACKED, Vector2i(3, 3), 0, 8)
	blow.from_tile = Vector2i(9, 9)
	marker.handle_world_event(blow, world)
	assert_false(marker.visible)
