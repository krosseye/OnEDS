extends GutTest
## Gaya's shop as tabs, like the inventory.

const ShopPanel := preload("res://presentation/panels/shop_panel.gd")


func _offer(group: int, kind: int, parameter: int, price: int) -> ItemRuleData.ShopOffer:
	var offer := ItemRuleData.ShopOffer.new()
	offer.group = group as ItemRuleData.ShopOffer.Group
	offer.kind = kind
	offer.parameter = parameter
	offer.price = price
	offer.quantity = 1
	return offer


## Armour tiers 1 and 2 (group 1), two potions (group 3), nothing else.
func _shop() -> Array:
	var world := GridWorld.new(LevelData.new())
	var rules := OeCombatRules.new({ })
	rules.items = ItemRuleData.new()
	rules.items.potion_heal = { 0: 40, 1: 80 }
	rules.items.armour_tiers = [
		ItemRuleData.ArmourTier.new(),
		ItemRuleData.ArmourTier.new(),
		ItemRuleData.ArmourTier.new(),
	]
	rules.items.shop_offers = [
		_offer(1, OeItemRules.ARMOUR, 1, 50),
		_offer(1, OeItemRules.ARMOUR, 2, 500),
		_offer(3, OeCombatRules.POTION_ITEM, 0, 10),
		_offer(3, OeCombatRules.POTION_ITEM, 1, 30),
	]
	world.turn_rules = rules
	world.player = OeCombatRules.new_player()
	world.player.gold = 100
	world.shop_open = true
	var panel := ShopPanel.new()
	add_child_autofree(panel)
	panel.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.SHOP_OPENED, Vector2i.ZERO, 0), world)
	panel.refresh(world)
	return [world, panel]


func test_groups_change_left_and_right_and_wrap() -> void:
	var made := _shop()
	var panel: ShopPanel = made[1]
	assert_eq(panel.selected_offer(), -1, "Weapons: nothing listed")
	assert_almost_eq(panel._tabs[0].modulate.a, 0.35, 0.001, "an empty group is faded")
	panel.change_group(1)
	assert_eq(panel.selected_offer(), 0, "Armour's first")
	panel.change_group(-2)
	assert_eq(panel._tabs[3].theme_type_variation, &"InventoryTabActive", "back past Weapons to Potions")
	assert_eq(panel.selected_offer(), 2)
	panel.choose(-1)
	assert_eq(panel.selected_offer(), 3, "up from the first wraps to the last")


func test_owned_armour_leaves_the_stock() -> void:
	var made := _shop()
	var world: GridWorld = made[0]
	world.player.armour_tier = 1
	assert_eq(ShopPanel.shown_offers(world, 1), [1] as Array[int])


## The offer starts at min(asking, gold), steps by one, never above the purse.
func test_use_opens_an_offer_that_stays_within_the_purse() -> void:
	var made := _shop()
	var panel: ShopPanel = made[1]
	watch_signals(panel)
	panel.change_group(1)
	panel.choose(1) # tier 2 at 500, with 100 gold
	assert_true(panel.buy_selected())
	assert_true(panel.is_bargaining())
	assert_true(panel._offer_label.text.ends_with("100"))
	panel.change_offer(1)
	panel.make_offer()
	assert_signal_emitted_with_parameters(panel, "buy_requested", [1, 100])
	panel.leave_offer()
	panel.choose(1) # tier 1 at 50
	panel.buy_selected()
	panel.change_offer(-1)
	panel.make_offer()
	assert_signal_emitted_with_parameters(panel, "buy_requested", [0, 49])


func test_the_list_keeps_its_height_whatever_the_group() -> void:
	var made := _shop()
	var panel: ShopPanel = made[1]
	panel.change_group(1)
	await wait_process_frames(2)
	var tall: float = panel._list.size.y
	panel.change_group(1) # Rings: empty
	await wait_process_frames(2)
	assert_gt(tall, 0.0)
	assert_eq(panel._list.size.y, tall)


func test_a_scroll_by_hand_stays_until_the_selection_moves() -> void:
	var made := _shop()
	var world: GridWorld = made[0]
	var panel: ShopPanel = made[1]
	var rules := world.turn_rules as OeCombatRules
	for i in 12:
		rules.items.shop_offers.append(_offer(3, OeCombatRules.POTION_ITEM, 0, 10))
	panel.change_group(-1) # Potions: 14 offers
	await wait_process_frames(3)
	panel._list.scroll_vertical = 10000 # to the bottom, away from the first row
	var bottom: int = panel._list.scroll_vertical
	assert_gt(bottom, 0)
	panel.refresh(world) # as after any world update
	await wait_process_frames(3)
	assert_eq(panel._list.scroll_vertical, bottom, "left where it was scrolled")
	panel.choose(1)
	await wait_process_frames(3)
	assert_lt(panel._list.scroll_vertical, bottom, "a new selection brings it back into view")


## Mouse (docs/goals.md: an extra): a row click picks it, a double click opens the offer, a tab click changes group.
func test_clicks_pick_buy_and_change_group() -> void:
	var made := _shop()
	var panel: ShopPanel = made[1]
	watch_signals(panel)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	panel._on_tab_input(click, 3)
	assert_eq(panel.selected_offer(), 2, "Potions, the first offer")
	panel._list.row_clicked.emit(1, false)
	assert_eq(panel.selected_offer(), 3)
	assert_signal_emit_count(panel, "moved", 2)
	assert_signal_not_emitted(panel, "buy_requested")
	panel._list.row_clicked.emit(1, true)
	assert_true(panel.is_bargaining(), "a double click opens the offer")
	panel.make_offer()
	assert_signal_emitted_with_parameters(panel, "buy_requested", [3, 30])


func test_the_empty_line_takes_no_click() -> void:
	var made := _shop()
	var panel: ShopPanel = made[1] # Weapons: nothing listed
	watch_signals(panel._list)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	panel._list._on_row_input(click, panel._list.shown()[0])
	assert_signal_not_emitted(panel._list, "row_clicked")


## Held left/right step one gold every OFFER_STEP_MS, the first after one interval.
func test_a_held_direction_repeats_at_the_original_rate() -> void:
	const GameActions := preload("res://presentation/input/game_actions.gd")
	GameActions.register_defaults()
	var made := _shop()
	var panel: ShopPanel = made[1]
	panel.change_group(1) # tier 1 at 50
	panel.buy_selected()
	Input.action_press(GameActions.TURN_LEFT)
	panel._process(0.050)
	assert_eq(int(panel._slider.value), 50, "a 50 ms tap does nothing")
	panel._process(0.010)
	assert_eq(int(panel._slider.value), 49)
	panel._process(ShopPanel.OFFER_STEP_MS * 10 / 1000.0)
	assert_eq(int(panel._slider.value), 39, "ten more steps")
	Input.action_release(GameActions.TURN_LEFT)
	panel._process(0.1)
	assert_eq(int(panel._slider.value), 39)


func test_the_last_offer_is_kept_until_the_selection_moves() -> void:
	var made := _shop()
	var panel: ShopPanel = made[1]
	panel.change_group(1)
	panel.buy_selected()
	panel.change_offer(-5)
	panel.leave_offer()
	panel.buy_selected()
	assert_eq(int(panel._slider.value), 45, "kept")
	panel.leave_offer()
	panel.choose(1)
	panel.choose(-1)
	panel.buy_selected()
	assert_eq(int(panel._slider.value), 50, "reset by moving away and back")
