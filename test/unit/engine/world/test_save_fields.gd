extends GutTest
## Every variable of a saved object is either in its save list or named here as not
## saved, so a new variable can't be forgotten: a missing save field loads as its default
## without any error.

## Fighter: the pause menu's page (a load opens on the first).
const FIGHTER_NOT_SAVED: Array[StringName] = [&"gallery_page"]
## GridWorld: ROM data and what is built from it, parts saved on their own (scripts, rng, automap,
## fighters; the player and inventory sit in the checkpoint), and state that only exists
## outside free play, where saving is closed.
const WORLD_NOT_SAVED: Array[StringName] = [
	&"level",
	&"walls",
	&"scripts",
	&"rng",
	&"replay",
	&"turn_rules",
	&"player",
	&"inventory",
	&"cinematic",
	&"defeated",
	&"code_prompt",
	&"code_entered",
	&"_code_due",
	&"shop_open",
	&"_edge_blockers",
	&"_doors",
	&"_door_at",
	&"_events",
	&"_automap",
	&"_wall_segments",
	&"_base_thing_count",
	&"_move_aborted",
	&"_fighters",
]


func test_fighter_variables_are_saved_or_listed() -> void:
	_assert_covered(Fighter.new(), Fighter.NUMBER_FIELDS + Fighter.LIST_FIELDS, FIGHTER_NOT_SAVED)


func test_world_variables_are_saved_or_listed() -> void:
	var world := GridWorld.new(LevelData.new(), OeScriptHandler.new(), 1)
	_assert_covered(world, GridWorld.LEVEL_PROGRESS_FIELDS, WORLD_NOT_SAVED)


func test_automap_variables_are_saved_or_listed() -> void:
	_assert_covered(GridWorld.Automap.new(), GridWorld.Automap.SAVED_FIELDS, [&"_sight_buckets"])


func _assert_covered(object: Object, saved: Array, not_saved: Array[StringName]) -> void:
	for property in object.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var name: StringName = property.name
		assert_true(name in saved or name in not_saved, "%s: add it to the save list or the not-saved list" % name)
	for name: StringName in saved:
		assert_false(name in not_saved, "%s is in both lists" % name)
