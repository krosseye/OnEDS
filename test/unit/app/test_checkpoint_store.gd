extends GutTest

const CheckpointStore := preload("res://app/checkpoint_store.gd")
const Op := OeScriptHandler.Op
const W := preload("res://test/fixtures/worlds.gd")

var _directory := "user://checkpoint-test-%d" % OS.get_process_id()
var _store := CheckpointStore.new(_directory)


func after_each() -> void:
	for slot in CheckpointStore.SLOT_COUNT:
		var path := _directory.path_join("slot-%d.save" % (slot + 1))
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if DirAccess.dir_exists_absolute(_directory):
		DirAccess.remove_absolute(_directory)


func test_slot_overwrite_leaves_other_slots_and_corrupt_saves_unavailable() -> void:
	assert_eq(_store.write_slot(0, { "seed": 1 }), OK)
	assert_eq(_store.write_slot(1, { "seed": 2 }), OK)
	assert_eq(_store.write_slot(0, { "seed": 3 }), OK)
	var reopened := CheckpointStore.new(_directory)
	assert_eq(reopened.read_slot(0), { "seed": 3 })
	assert_eq(reopened.read_slot(1), { "seed": 2 })
	assert_true(reopened.read_slot(2).is_empty())
	var file := FileAccess.open(_directory.path_join("slot-1.save"), FileAccess.WRITE)
	file.store_32(1)
	file.store_buffer(PackedByteArray([1, 2, 3]))
	file.close()
	assert_true(reopened.read_slot(0).is_empty())
	assert_true(reopened.has_file(0), "a damaged slot is still a file, so the list does not call it empty")
	assert_false(reopened.has_file(2))


func test_a_checkpoint_needs_each_field_with_its_type_and_range() -> void:
	assert_true(CheckpointStore.is_checkpoint(_checkpoint()))
	for key: String in _checkpoint():
		var missing := _checkpoint()
		missing.erase(key)
		assert_false(CheckpointStore.is_checkpoint(missing), "without %s" % key)
	var wrong := {
		"map": "m99",
		"tile": Vector2i(-1, 0),
		"facing": 4,
		"difficulty": 3,
		"seed": "1",
		"saved_at": 1.5,
		"player": [],
		"visits": { "m99": { } },
	}
	for key: String in wrong:
		var changed := _checkpoint()
		changed[key] = wrong[key]
		assert_false(CheckpointStore.is_checkpoint(changed), "%s = %s" % [key, wrong[key]])
	var bad_visit := _checkpoint()
	bad_visit.visits = { "m01": [] }
	assert_false(CheckpointStore.is_checkpoint(bad_visit), "a visit's progress is a dictionary")


func test_an_entry_record_is_optional_but_whole() -> void:
	var saved := _checkpoint()
	saved["entry"] = { "tile": Vector2i(5, 5), "facing": 0, "player": { }, "inventory": { }, "progress": { } }
	assert_true(CheckpointStore.is_checkpoint(saved))
	(saved.entry as Dictionary).erase("progress")
	assert_false(CheckpointStore.is_checkpoint(saved))
	saved.entry = []
	assert_false(CheckpointStore.is_checkpoint(saved))


func test_read_checkpoint_skips_slots_that_are_not_checkpoints() -> void:
	assert_eq(_store.write_slot(0, _checkpoint()), OK)
	assert_eq(_store.write_slot(1, { "seed": 2 }), OK)
	assert_eq(_store.read_checkpoint(0), _checkpoint())
	assert_true(_store.read_checkpoint(1).is_empty())
	assert_true(_store.read_checkpoint(2).is_empty())


func test_missing_fields_keep_defaults_and_wrong_types_fail() -> void:
	var world := GridWorld.new(_level(), OeScriptHandler.new(), 1234)
	world.player.health = 62
	var player_save := world.player.save_state()
	player_save.erase(&"drink_level")
	player_save.erase(&"ring_turns")
	var player := Fighter.from_save(player_save)
	assert_eq(player.health, 62)
	assert_eq(player.drink_level, 0)
	assert_eq(player.ring_turns, PackedInt32Array())
	player_save[&"health"] = "62"
	assert_null(Fighter.from_save(player_save))

	world.advance(40)
	var level_save := world.save_level_progress()
	level_save.erase(&"stolen_gold")
	level_save.erase("camera_keys")
	(level_save.scripts as Dictionary).erase("waiting")
	var restored := GridWorld.new(_level(), OeScriptHandler.new(), 1234)
	assert_true(restored.load_level_progress(level_save))
	assert_eq(restored.time_ms, 40)
	level_save[&"time_ms"] = "40"
	assert_false(GridWorld.new(_level(), OeScriptHandler.new(), 1234).load_level_progress(level_save))


func test_disk_round_trip_restores_player_and_departed_level_progress() -> void:
	var world := GridWorld.new(_level(), OeScriptHandler.new(), 1234)
	var tile := world.player_tile
	world.player.health = 62
	world.player.notes = PackedStringArray(["A note"])
	world.player.note_ids = PackedInt32Array([14])
	world.player.notes_done = 1
	world.player.seen_tutorials.append(&"test_help")
	world.inventory.add(2, 1, 4)
	world.apply(WorldCommand.Kind.START)
	world.apply(WorldCommand.Kind.USE)
	world.advance(40)
	world.open_door(1, tile)
	world.set_map_marker(tile, 2, tile)
	world.hurt_monster(0, 100, tile)
	world.spawn_thing(world.level.drop_templates[20], tile, 15, tile)
	world.rng.randi()
	assert_eq(
		_store.write_slot(
			0,
			{
				"player": world.player.save_state(),
				"inventory": world.inventory.save_state(),
				"level": world.save_level_progress(),
			},
		),
		OK,
	)

	var saved := _store.read_slot(0)
	var restored := GridWorld.new(_level(), OeScriptHandler.new(), 1234)
	var level_save: Dictionary = saved.level
	var player_save: Dictionary = saved.player
	var inventory_save: Dictionary = saved.inventory
	assert_true(restored.load_level_progress(level_save))
	var player := Fighter.from_save(player_save)
	assert_not_null(player)
	assert_eq(player.health, 62)
	assert_eq(player.notes, PackedStringArray(["A note"]))
	assert_eq(player.notes_done, 1)
	assert_eq(player.seen_tutorials, [&"test_help"] as Array[StringName])
	assert_eq(Inventory.from_save(inventory_save).count(2, 1), 4)
	assert_eq(restored.rng.state, world.rng.state)
	assert_eq(restored.time_ms, 40)
	assert_true(restored.is_door_open(1))
	assert_true(restored.is_explored(tile))
	assert_eq(restored.map_markers().get(tile), 1 << 2)
	assert_false(restored.is_living_monster(0))
	assert_eq(restored.items_at(tile), [1] as Array[int])
	assert_eq(restored.level.things[1].amount, 15)
	assert_true(restored.advance(59).is_empty())
	var events := restored.advance(1)
	assert_eq(events.size(), 1)
	assert_eq(events[0].kind, WorldEvent.Kind.MESSAGE)


## The smallest valid checkpoint: a portal save (no entry record).
func _checkpoint() -> Dictionary:
	return {
		"map": "m01",
		"tile": Vector2i(5, 5),
		"facing": 2,
		"seed": 1,
		"difficulty": 0,
		"player": { },
		"inventory": { },
		"visits": { "m01": { } },
		"saved_at": 0,
	}


func _level() -> LevelData:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.doors.append(LevelDoor.make(Vector2(6, 6.5), Vector2(7, 6.5), 1))
	var monster := W.monster(Vector2(8.5, 8.5), CombatStats.make(25, 1, 1, 1), 0)
	level.things.append(monster)
	var drop := LevelThing.make(Vector2.ZERO, 20, 0)
	drop.item_key = LevelData.item_key(6, 1)
	level.drop_templates[20] = drop
	level.scripts.append(
		TileScript.make(
			Vector2i(5, 4),
			[
				ScriptCommand.make(Op.WAIT, 100, ScriptTrigger.USE_ANY),
				ScriptCommand.make(Op.MESSAGE, 3, ScriptTrigger.USE_ANY),
			],
		)
	)
	return level
