extends GutTest
## Portals, on small made-up levels.

const M01_RECORD := 0x010c060b # hub, (6, 12), east
const HUB_TO_M01 := 0x02110400 # m01, (4, 17), north


func _world(id: String, portal: Vector2i, record: int, start: Vector2i, facing: int) -> GridWorld:
	var level := LevelData.new()
	level.id = id
	level.start_tile = start
	level.start_facing = facing
	var thing := LevelThing.make(Vector2(portal) + Vector2(0.5, 0.5), 145, 0)
	thing.category = ThingCategory.Kind.PORTAL
	level.things = [thing]
	level.scripts = [TileScript.make(portal, [ScriptCommand.make(OePortals.RECORD, record, 0)])]
	var world := GridWorld.new(level, OeScriptHandler.new())
	world.turn_rules = OeCombatRules.new({ })
	world.player = OeCombatRules.new_player()
	world.player.portals_used = 0 # an empty mask; the new-game mask has its own test
	return world


func _level_change(events: Array[WorldEvent]) -> WorldEvent:
	for event in events:
		if event.kind == WorldEvent.Kind.LEVEL_CHANGE:
			return event
	return null


func test_stepping_on_the_m01_portal_goes_to_the_hub() -> void:
	var world := _world("m01", Vector2i(4, 17), M01_RECORD, Vector2i(5, 17), GridDir.WEST)
	var change := _level_change(world.apply(WorldCommand.Kind.MOVE_FORWARD))
	assert_not_null(change)
	assert_eq(change.value, OePortals.HUB)
	assert_eq(change.to_tile, Vector2i(6, 12))
	assert_eq(change.facing, GridDir.EAST)
	assert_eq(change.detail, WorldEvent.LevelChange.FADE | WorldEvent.LevelChange.PORTAL)
	assert_eq(world.player.portals_used, 1, "m01's bit")


func test_stepping_onto_an_inactive_hub_portal_does_not_change_level() -> void:
	var world := _world("hub", Vector2i(6, 12), HUB_TO_M01, Vector2i(5, 12), GridDir.EAST)
	assert_null(_level_change(world.apply(WorldCommand.Kind.MOVE_FORWARD)))


func test_a_lit_hub_portal_goes_back() -> void:
	var world := _world("hub", Vector2i(6, 12), HUB_TO_M01, Vector2i(5, 12), GridDir.EAST)
	world.player.portals_used = 1
	var change := _level_change(world.apply(WorldCommand.Kind.MOVE_FORWARD))
	assert_not_null(change)
	assert_eq(change.value, 0)
	assert_eq(change.to_tile, Vector2i(4, 17))
	assert_eq(change.facing, GridDir.NORTH)


func test_arriving_on_a_portal_does_not_use_it() -> void:
	var world := _world("m01", Vector2i(4, 17), M01_RECORD, Vector2i(4, 17), GridDir.NORTH)
	assert_null(_level_change(world.apply(WorldCommand.Kind.TURN_LEFT)))


func _frame_event(world: GridWorld) -> WorldEvent:
	for event in world.apply(WorldCommand.Kind.START): # level_started lights the portals
		if event.kind == WorldEvent.Kind.THING_FRAME:
			return event
	return null


func test_a_story_portal_is_lit() -> void:
	var world := _world("m01", Vector2i(4, 17), M01_RECORD, Vector2i(5, 17), GridDir.WEST)
	var event := _frame_event(world)
	assert_not_null(event)
	assert_eq(event.detail, 1, "body frame 1: the flame")


func test_a_hub_portal_shows_its_flame_when_the_mask_bit_is_set() -> void:
	var world := _world("hub", Vector2i(6, 12), HUB_TO_M01, Vector2i(5, 12), GridDir.EAST)
	assert_eq(_frame_event(world).detail, 0)
	world.player.portals_used = 1
	assert_eq(_frame_event(world).detail, 1)


func test_a_new_game_has_the_hub_portals_to_m01_and_m02_lit() -> void:
	assert_eq(OeCombatRules.new_player().portals_used, 0b11, "3 from boot")
	var world := _world("hub", Vector2i(6, 10), 0x03011b01, Vector2i(6, 11), GridDir.NORTH) # hub portal to m02
	world.player = OeCombatRules.new_player()
	var change := _level_change(world.apply(WorldCommand.Kind.MOVE_FORWARD))
	assert_not_null(change)
	assert_eq(OeLevels.id_for(change.value), "m02")
	assert_eq(change.to_tile, Vector2i(27, 1))
