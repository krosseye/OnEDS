extends GutTest
## One playthrough: entry, Restart Level and checkpoints.

const CheckpointStore := preload("res://app/checkpoint_store.gd")
const Run := preload("res://app/run.gd")


func _world(id: String) -> GridWorld:
	var level := LevelData.new()
	level.id = id
	level.start_tile = Vector2i(2, 2)
	return GridWorld.new(level, null, 1)


func test_restart_goes_back_to_the_entry_but_keeps_the_totals() -> void:
	var run := Run.new()
	run.player.health = 80
	run.inventory.add(OeCombatRules.POTION_ITEM, 0, 2)
	var potions := run.inventory.count(OeCombatRules.POTION_ITEM, 0)
	run.enter(Vector2i(3, 4), GridDir.EAST, null)
	run.player.health = 0
	run.player.deaths = 1
	run.inventory.take(OeCombatRules.POTION_ITEM, 0, potions)
	run.restart(run.player)
	assert_eq(run.player.health, 80, "back to the entry")
	assert_eq(run.player.deaths, 1, "the death still counts")
	assert_eq(run.inventory.count(OeCombatRules.POTION_ITEM, 0), potions)
	assert_eq([run.entry_at, run.entry_facing], [Vector2i(3, 4), GridDir.EAST])
	run.player.health = 10
	assert_eq(run.entry_player.health, 80, "the restarted player is a copy")


func test_a_checkpoint_holds_every_visit_and_the_settings() -> void:
	var run := Run.new()
	run.departed["m01"] = _world("m01")
	var here := _world("m02")
	var saved := run.checkpoint("m02", Vector2i(5, 6), GridDir.SOUTH, here, 1234, 2)
	assert_eq(saved.visits.keys(), ["m01", "m02"])
	assert_eq(
		[saved.map, saved.tile, saved.facing, saved.seed, saved.difficulty],
		["m02", Vector2i(5, 6), GridDir.SOUTH, 1234, 2],
	)
	assert_true(CheckpointStore.is_checkpoint(saved))


func test_the_entry_record_keeps_a_revisited_level_progress() -> void:
	var run := Run.new()
	run.enter(Vector2i(1, 1), GridDir.NORTH, null)
	assert_eq(run.entry_record().progress, { }, "a fresh level has no progress to keep")
	run.enter(Vector2i(1, 1), GridDir.NORTH, _world("m01"))
	assert_false((run.entry_record().progress as Dictionary).is_empty())
