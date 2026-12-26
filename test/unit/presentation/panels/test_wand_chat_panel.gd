extends GutTest
## WandChatPanel's stock remarks.

const WandChatPanel := preload("res://presentation/panels/wand_chat_panel.gd")


func _world() -> GridWorld:
	var level := LevelData.new()
	for remark: String in ["Hit", "Defeat", "Near", "Far", "Gib"]:
		level.wand_chats.append(PackedStringArray(["100", remark]))
	level.things.append(LevelThing.make(Vector2(5.5, 5.5), 1, 0)) # not a living monster: a kill
	return GridWorld.new(level)


func _blow(from: Vector2i, to: Vector2i, damage := 3) -> WorldEvent:
	var event := WorldEvent.scripted(WorldEvent.Kind.ATTACKED, to, 0, damage)
	event.from_tile = from
	return event


func test_a_kill_picks_its_group_by_distance() -> void:
	var world := _world()
	var groups := [1, 2, 3, 4].map(
		func(d: int) -> int:
			return WandChatPanel._attack_group(_blow(Vector2i(5, 5 + d), Vector2i(5, 5)), world),
	)
	assert_eq(groups, [2, 3, 3, -1])


func test_remarks_wait_for_the_cooldown_but_a_defeat_does_not() -> void:
	var world := _world()
	var panel := WandChatPanel.new()
	add_child_autofree(panel)
	panel.handle_world_event(_blow(Vector2i(5, 6), Vector2i(5, 5)), world)
	assert_eq(panel.text, "", "a level's first 5 s are quiet")
	panel._last_ms -= WandChatPanel.COOLDOWN_MS
	panel.handle_world_event(_blow(Vector2i(5, 6), Vector2i(5, 5)), world)
	assert_eq(panel.text, "Ellon: Near")
	panel.handle_world_event(_blow(Vector2i(5, 7), Vector2i(5, 5)), world)
	assert_eq(panel.text, "Ellon: Near", "within the cooldown")
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.PLAYER_DEFEATED, Vector2i.ZERO, 7), world)
	assert_eq(panel.text, "Ellon: Defeat")


## A learnt spell is announced by the wand, its page gift is not.
func test_a_new_spell_is_announced_by_the_wand() -> void:
	var world := _world()
	world.level.code_strings.resize(WandChatPanel.NEW_SPELL + 1)
	world.level.code_strings[WandChatPanel.NEW_SPELL] = "New Spell!"
	var panel := WandChatPanel.new()
	add_child_autofree(panel)
	var spell := LevelData.item_key(OeItemRules.WAND_SPELL, 2)
	panel.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.ITEM_GIVEN, Vector2i.ZERO, spell, OeItemRules.SPELL_PAGE_COUNT),
		world,
	)
	assert_eq(panel.text, "")
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.ITEM_GIVEN, Vector2i.ZERO, spell, 1), world)
	assert_eq(panel.text, "Ellon: New Spell!")
