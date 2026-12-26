extends GutTest
## Map panel helpers.

const MapPanel := preload("res://presentation/panels/map_panel.gd")
const SingleScreenLayout := preload("res://presentation/layouts/single_screen_layout.gd")
const ModernTheme := preload("res://presentation/themes/modern_theme.gd")


func test_only_walls_next_to_explored_tiles_are_drawn() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.add_wall(Vector2(5, 5), Vector2(6, 5)) # north edge of (5,5): next to the start
	level.add_wall(Vector2(20, 20), Vector2(21, 20)) # far away
	var world := GridWorld.new(level)
	world.apply(WorldCommand.Kind.START)
	var shown := MapPanel.visible_walls(world)
	assert_eq(shown, PackedVector4Array([Vector4(5, 5, 6, 5)]))


func test_nothing_explored_draws_no_walls() -> void:
	var level := LevelData.new()
	level.add_wall(Vector2(5, 5), Vector2(6, 5))
	assert_eq(MapPanel.visible_walls(GridWorld.new(level)).size(), 0)


func test_edges_against_solid_tiles_are_drawn() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.set_solid(Vector2i(5, 4))
	var world := GridWorld.new(level)
	world.apply(WorldCommand.Kind.START)
	var edges := MapPanel.solid_edges(world)
	assert_true(Array(edges).has(Vector4(6, 5, 5, 5)) or Array(edges).has(Vector4(5, 5, 6, 5)), "north edge of (5,5)")
	assert_eq(edges.size(), 1)


func test_switching_overlays_hides_the_previous_view_and_restores_the_hud() -> void:
	var world := GridWorld.new(LevelData.new())
	var theme := ModernTheme.build()
	var layout := SingleScreenLayout.new(theme)
	add_child_autofree(layout)
	layout.refresh(world)
	layout.toggle_map(world)
	assert_eq(layout.map.mode, MapPanel.Mode.WHOLE)
	assert_true(layout.map.visible)
	assert_false(layout.status.visible)
	layout.toggle_quest_log(world)
	assert_eq(layout.map.mode, MapPanel.Mode.FOLLOW)
	assert_false(layout.map.visible)
	assert_true(layout.quest_log.visible)
	layout.toggle_potions(world)
	assert_false(layout.quest_log.visible)
	assert_true(layout.potions.visible)
	layout.toggle_potions(world)
	assert_true(layout.status.visible)
	assert_true(layout.map.visible)
	assert_false(layout.has_overlay())


func test_the_whole_map_fits_what_is_explored_and_marked() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	var world := GridWorld.new(level)
	world.apply(WorldCommand.Kind.START)
	var view := MapPanel.whole_view(world)
	assert_eq(view.size, Vector2.ONE * MapPanel.MIN_WHOLE, "a small start keeps the smallest view")
	assert_eq(view.get_center(), Vector2(5.5, 5.5))
	world.set_map_marker(Vector2i(28, 5), 0, Vector2i.ZERO)
	view = MapPanel.whole_view(world)
	assert_true(
		view.has_point(Vector2(4, 5.5)) and view.has_point(Vector2(29, 5.5)),
		"explored and marked tiles, with a margin",
	)
	assert_lt(view.size.x, float(LevelData.SIZE))


func test_portals_show_once_their_tile_is_explored() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	for at: Vector2 in [Vector2(5.5, 4.5), Vector2(20.5, 20.5)]:
		var portal := LevelThing.new()
		portal.category = ThingCategory.Kind.PORTAL
		portal.position = at
		level.things.append(portal)
	var world := GridWorld.new(level)
	world.apply(WorldCommand.Kind.START)
	assert_eq(MapPanel.portal_tiles(world), [Vector2i(5, 4)] as Array[Vector2i])


func test_the_whole_map_shows_a_key_below_the_sheet() -> void:
	var layout := SingleScreenLayout.new(ModernTheme.build())
	add_child_autofree(layout)
	var world := GridWorld.new(LevelData.new())
	layout.refresh(world)
	assert_false(layout.map.legend.visible, "the corner map has no key")
	layout.toggle_map(world)
	await wait_process_frames(2)
	assert_true(layout.map.legend.visible)
	assert_eq(layout.map.legend.get_child_count(), MapPanel.KEY.size())
	var sheet: Control = layout.map._mask
	assert_lt(sheet.position.y + sheet.size.y, layout.map.legend.position.y, "the sheet ends above the key")


func test_markers_shown_by_kind_order_and_the_way_on_once_explored() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	var world := GridWorld.new(level)
	world.apply(WorldCommand.Kind.START)
	world.set_map_marker(Vector2i(20, 20), 1, Vector2i.ZERO) # way on, unexplored
	world.set_map_marker(Vector2i(5, 4), 1, Vector2i.ZERO) # way on, explored
	world.set_map_marker(Vector2i(9, 9), 1, Vector2i.ZERO)
	world.set_map_marker(Vector2i(9, 9), 2, Vector2i.ZERO) # ladder beats the way on
	world.set_map_marker(Vector2i(9, 9), 0, Vector2i.ZERO) # way back beats both
	assert_eq(MapPanel.shown_markers(world), { Vector2i(5, 4): 1, Vector2i(9, 9): 0 } as Dictionary[Vector2i, int])
