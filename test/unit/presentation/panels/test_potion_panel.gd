extends GutTest
## The inventory shows the original's menus as tabs.

const PotionPanel := preload("res://presentation/panels/potion_panel.gd")


class FakeRules:
	extends OeCombatRules
	var entries: Array[int] = []


	func list_entries(_world: GridWorld) -> Array[int]:
		return entries


	func selected_potion(_world: GridWorld) -> int:
		return entries[0] if not entries.is_empty() else -1


func test_one_menu_shows_at_a_time() -> void:
	var level := LevelData.new()
	level.item_names = { 2: "Strength", LevelData.item_key(OeRings.RING_ITEM, 1): "Strength" }
	var world := GridWorld.new(level)
	var rules := FakeRules.new({ })
	rules.entries = [2, LevelData.item_key(OeRings.RING_ITEM, 1)]
	world.turn_rules = rules
	world.inventory.add(OeCombatRules.POTION_ITEM, 2, 3)
	var panel := PotionPanel.new()
	add_child_autofree(panel)
	panel.visible = true
	panel.refresh(world)
	var shown := panel._list.shown()
	assert_eq(shown.size(), 1, "the ring waits in its own menu")
	assert_eq((shown[0].get_child(0).get_child(1) as Label).text, "×3")
	assert_eq(panel._tabs[1].theme_type_variation, &"InventoryTabActive", "Potions")
	assert_almost_eq(panel._tabs[2].modulate.a, 0.35, 0.001, "no drinks carried: faded")
	assert_true(panel._hint.text.contains("Drink"))


func _carrying() -> GridWorld:
	var level := LevelData.new()
	var world := GridWorld.new(level)
	var items := ItemRuleData.new()
	items.potion_heal = { 0: 40 }
	items.potion_effects = { 2: PackedInt32Array([8, 10, 30]), 16: PackedInt32Array([OePotions.ALE, 5, 10]) }
	items.armour_tiers = [ItemRuleData.ArmourTier.new(), ItemRuleData.ArmourTier.new()]
	var rules := OeCombatRules.new({ })
	rules.items = items
	world.turn_rules = rules
	world.player = OeCombatRules.new_player()
	world.player.armour_tier = 1
	world.player.gold = 249
	for entry: Array in [
		[OeCombatRules.WEAPON_ITEM, 1],
		[OeCombatRules.WEAPON_ITEM, 0],
		[0, 16],
		[0, 2],
		[0, 0],
		[OeRings.RING_ITEM, 9],
	]:
		var kind: int = entry[0]
		var parameter: int = entry[1]
		world.inventory.add(kind, parameter, 2)
	return world


func test_the_inventory_follows_the_original_menus() -> void:
	var world := _carrying()
	var rules := world.turn_rules as OeCombatRules
	var keys := rules.list_entries(world)
	assert_eq(
		keys.map(
			func(k: int) -> StringName:
				return rules.inventory_group(k),
		),
		[&"Weapons", &"Weapons", &"Potions", &"Potions", &"Drinks", &"Rings", &"Pouch", &"Pouch", &"Pouch"],
	)
	assert_eq(
		keys.slice(6),
		[OeCombatRules.QUEST_LOG_ENTRY, OeCombatRules.GOLD_ENTRY, LevelData.item_key(OeItemRules.ARMOUR, 1)],
		"the pouch: quest log, gold and the armour worn",
	)
	world.level.item_names = { OeCombatRules.GOLD_ENTRY: "Gold" }
	assert_eq(PotionPanel.entry_parts(world, OeCombatRules.GOLD_ENTRY), PackedStringArray(["Gold", "249"]))
	assert_eq(PotionPanel.use_verb(OeCombatRules.GOLD_ENTRY), "", "Use is greyed for gold")


func test_using_a_weapon_takes_it_in_hand() -> void:
	var world := _carrying()
	var rules := world.turn_rules as OeCombatRules
	world.player.weapon = OeCombatRules.SWORD
	rules.cycle_potion(world, 0) # the first entry: the wand
	assert_eq(rules.selected_potion(world), LevelData.item_key(OeCombatRules.WEAPON_ITEM, OeCombatRules.WAND))
	assert_false(rules.drink_selected(world), "no turn")
	assert_eq(world.player.weapon, OeCombatRules.WAND)


func test_left_and_right_jump_between_groups() -> void:
	var world := _carrying()
	var rules := world.turn_rules as OeCombatRules
	assert_eq(PotionPanel.steps_to_group(world, 1), 2, "weapons to potions")
	assert_eq(PotionPanel.steps_to_group(world, -1), 6, "back from weapons wraps to the pouch")
	rules.cycle_potion(world, 3) # the second potion
	assert_eq(PotionPanel.steps_to_group(world, -1), -3, "to the weapons' first")


func test_up_and_down_wrap_within_a_group() -> void:
	var world := _carrying()
	var rules := world.turn_rules as OeCombatRules
	assert_eq(PotionPanel.steps_in_group(world, 1), 1, "wand to sword")
	assert_eq(PotionPanel.steps_in_group(world, -1), 1, "back from the first wraps to the last weapon")
	rules.cycle_potion(world, 1)
	assert_eq(PotionPanel.steps_in_group(world, 1), -1, "past the last weapon wraps to the first")
	rules.cycle_potion(world, 3) # the ale, alone in Drinks
	assert_eq(PotionPanel.steps_in_group(world, 1), 0)


## Mouse (docs/goals.md: an extra): a row click selects, a double click uses; a tab click opens that menu.
func test_clicks_ask_for_the_steps_to_the_clicked_entry() -> void:
	var world := _carrying()
	var panel := PotionPanel.new()
	add_child_autofree(panel)
	panel.visible = true
	panel.refresh(world)
	watch_signals(panel)
	panel._list.row_clicked.emit(1, false) # the sword, second weapon
	assert_signal_emitted_with_parameters(panel, "select_requested", [1, false])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	panel._on_tab_input(click, &"Rings")
	assert_signal_emitted_with_parameters(panel, "select_requested", [5, false]) # to the ring, the sixth entry
	panel._list.row_clicked.emit(0, true)
	# A double click on the selected entry uses it.
	assert_signal_emitted_with_parameters(panel, "select_requested", [0, true])
