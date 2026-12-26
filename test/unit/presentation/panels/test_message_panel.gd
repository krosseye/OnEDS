extends GutTest
## MessagePanel's refused-drink notices.

const MessagePanel := preload("res://presentation/panels/message_panel.gd")


func test_refusals_use_the_originals_string_for_each_potion() -> void:
	var strings := [0, 1, 2, 5, 6, 12, 16, 18].map(MessagePanel.refusal_string)
	assert_eq(strings, [117, 117, 120, 120, 120, 119, 121, 121])


func test_a_refused_drink_shows_the_menu_string_as_one_sentence() -> void:
	var level := LevelData.new()
	level.menu_strings.resize(122)
	level.menu_strings[120] = "Cannot drink potion:\\nEffect at maximum." # the ROM's escaped break
	var panel := MessagePanel.new()
	add_child_autofree(panel)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.NO_EFFECT, Vector2i.ZERO, 5), GridWorld.new(level))
	assert_eq(panel.text, "Cannot drink potion: Effect at maximum.")


func test_a_chests_contents_use_the_long_names_under_its_heading() -> void:
	var level := LevelData.new()
	level.code_strings.resize(148)
	level.code_strings[141] = "Chest contents:|"
	level.code_strings[146] = "%1 gold"
	level.code_strings[147] = "%1x %2"
	level.item_names = { LevelData.item_key(0, 2): "Strength" }
	level.item_long_names = { LevelData.item_key(0, 2): "Potion of Strength" }
	var chest := LevelThing.make(Vector2(3.5, 3.5), 1, 0)
	chest.name = "Treasure Chest"
	chest.entity_subtype = 0
	level.things.append(chest)
	var world := GridWorld.new(level)
	var panel := MessagePanel.new()
	add_child_autofree(panel)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.THING_BROKEN, Vector2i(3, 3), 0), world)
	panel.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.ITEM_GIVEN, Vector2i(3, 3), LevelData.item_key(0, 2), 1),
		world,
	)
	panel.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.ITEM_GIVEN, Vector2i(3, 3), OeItemRules.COINS << 8, 10),
		world,
	)
	await wait_seconds(MessagePanel.BLOW_DELAY_S + 0.1)
	assert_eq(panel.text, "Treasure Chest destroyed!\nChest contents:\n-1x Potion of Strength\n-10 gold")


## A chest's refused potion, named by its key, under the contents.
func test_a_chests_refused_potion_follows_its_contents() -> void:
	var level := LevelData.new()
	level.code_strings.resize(148)
	level.code_strings[MessagePanel.CANT_HOLD] = "Can't hold more %1"
	level.code_strings[147] = "%1x %2"
	level.item_long_names = { LevelData.item_key(0, 2): "Potion of Strength" }
	var chest := LevelThing.make(Vector2(3.5, 3.5), 1, 0)
	chest.name = "Barrel"
	chest.entity_subtype = 1
	level.things.append(chest)
	var world := GridWorld.new(level)
	var panel: MessagePanel = add_child_autofree(MessagePanel.new())
	var key := LevelData.item_key(0, 2)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.THING_BROKEN, Vector2i(3, 3), 0), world)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.ITEM_GIVEN, Vector2i(3, 3), key, 1), world)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.ITEM_REFUSED, Vector2i(3, 3), -1, key), world)
	await wait_seconds(MessagePanel.BLOW_DELAY_S + 0.1)
	assert_eq(panel.text, "Barrel destroyed!\n-1x Potion of Strength\nCan't hold more Potion of Strength")


func test_a_name_in_a_cinematic_goes_to_the_title_card_not_the_message() -> void:
	var level := LevelData.new()
	level.strings = PackedStringArray(["", "Sonya", "Already unlocked"])
	var world := GridWorld.new(level)
	var panel: MessagePanel = add_child_autofree(MessagePanel.new())
	var titles: Array[String] = []
	panel.title_shown.connect(titles.append)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, Vector2i.ZERO, 2), world)
	assert_eq([panel.text, titles], ["Already unlocked", []], "outside a cinematic: a message")
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.CINEMATIC_STARTED, Vector2i.ZERO, 0), world)
	panel.text = ""
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, Vector2i.ZERO, 1), world)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, Vector2i.ZERO, 0), world)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, Vector2i.ZERO, 2, 1), world)
	assert_eq([panel.text, titles], ["Already unlocked", ["Sonya"]], "in one: the name; other styles stay messages")


func test_a_forced_name_goes_to_the_title_card() -> void:
	var level := LevelData.new()
	level.strings = PackedStringArray(["", "Throne Room"])
	var world := GridWorld.new(level)
	var panel: MessagePanel = add_child_autofree(MessagePanel.new())
	var titles: Array[String] = []
	panel.title_shown.connect(titles.append)
	for number: int in [1, 0, 0]:
		panel.handle_world_event(
			WorldEvent.scripted(WorldEvent.Kind.MESSAGE, Vector2i.ZERO, number, WorldEvent.FORCED_MESSAGE),
			world,
		)
	assert_eq([panel.text, titles], ["", ["Throne Room"]])


func test_a_blows_message_and_those_after_it_wait_for_the_delay() -> void:
	var level := LevelData.new()
	level.strings = PackedStringArray(["", "A door creaks"])
	var table := LevelThing.make(Vector2(3.5, 3.5), 1, 0)
	table.name = "Broken Table"
	level.things.append(table)
	var world := GridWorld.new(level)
	var panel: MessagePanel = add_child_autofree(MessagePanel.new())
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.THING_BROKEN, Vector2i(3, 3), 0), world)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, Vector2i.ZERO, 1), world)
	assert_eq(panel.text, "", "nothing yet")
	await wait_seconds(MessagePanel.BLOW_DELAY_S + 0.1)
	assert_eq(panel.text, "A door creaks", "both shown, in order")
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, Vector2i.ZERO, 1), world)
	panel.text = ""
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, Vector2i.ZERO, 1), world)
	assert_eq(panel.text, "A door creaks", "other messages show at once")


func test_experience_and_a_refused_potion_use_the_originals_lines() -> void:
	var level := LevelData.new()
	level.code_strings.resize(MessagePanel.GAINED_XP + 1)
	level.code_strings[MessagePanel.CANT_HOLD] = "Can't hold more %1"
	level.code_strings[MessagePanel.GAINED_XP] = "Gained %1 XP!"
	var potion := LevelThing.make(Vector2(3.5, 3.5), 1, 0)
	potion.name = "Health"
	potion.long_name = "Health Potion"
	level.things.append(potion)
	var world := GridWorld.new(level)
	var panel: MessagePanel = add_child_autofree(MessagePanel.new())
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.ITEM_REFUSED, Vector2i(3, 3), 0), world)
	assert_eq(panel.text, "Can't hold more Health Potion")
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.EXPERIENCE, Vector2i.ZERO, 14, 14), world)
	assert_eq(panel.text, "Can't hold more Health Potion\nGained 14 XP!", "under this frame's message")
	await wait_physics_frames(2)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.EXPERIENCE, Vector2i.ZERO, 5, 19), world)
	assert_eq(panel.text, "Gained 5 XP!", "alone in a later frame")


func test_a_health_notice_stacks_under_the_blow() -> void:
	var level := LevelData.new()
	level.code_strings.resize(OeCombatRules.LOW_HEALTH_NOTICE + 1)
	level.code_strings[OeScriptHandler.DAMAGE_NOTICE] = "%1 damage"
	level.code_strings[OeCombatRules.NEAR_DEATH_NOTICE] = "Near Death!"
	var world := GridWorld.new(level)
	var panel := MessagePanel.new()
	add_child_autofree(panel)
	panel.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, Vector2i.ZERO, OeScriptHandler.DAMAGE_NOTICE, 5),
		world,
	)
	panel.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, Vector2i.ZERO, OeCombatRules.NEAR_DEATH_NOTICE),
		world,
	)
	assert_eq(panel.text, "5 damage\nNear Death!")
	await wait_physics_frames(2)
	panel.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, Vector2i.ZERO, OeCombatRules.NEAR_DEATH_NOTICE),
		world,
	)
	assert_eq(panel.text, "Near Death!", "alone in a later frame")
