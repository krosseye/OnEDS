extends GutTest
## Rings, on a small made-up level.

const REGENERATION := 4
const W := preload("res://test/fixtures/worlds.gd")


func _world() -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	var world := GridWorld.new(level, OeScriptHandler.new(), 1)
	var rules := OeCombatRules.new({ })
	rules.items = ItemRuleData.new()
	rules.items.potion_heal = { 0: 40, 1: 80 }
	rules.items.potion_effects = { 3: PackedInt32Array([7, 10, 30]) }
	rules.items.regeneration_ring = REGENERATION
	rules.items.regeneration_heal = 2
	world.turn_rules = rules
	world.player = OeCombatRules.new_player()
	world.inventory = Inventory.new()
	return world


func _wear(world: GridWorld, ring: int) -> Array[WorldEvent]:
	var rules := world.turn_rules as OeCombatRules
	while rules.selected_potion(world) != Inventory.key(OeRings.RING_ITEM, ring):
		world.apply(WorldCommand.Kind.NEXT_POTION)
	return world.apply(WorldCommand.Kind.DRINK_SELECTED)


func test_a_worn_strength_ring_adds_a_quarter_and_takes_no_turn() -> void:
	var world := _world()
	world.player.strength = 41
	world.inventory.add(OeRings.RING_ITEM, OeRings.STRENGTH, 1)
	world.player.health = 50
	world.player.ring = REGENERATION # a turn would heal
	world.inventory.add(OeRings.RING_ITEM, REGENERATION, 1)
	var events := _wear(world, OeRings.STRENGTH)
	assert_eq(world.player.ring, OeRings.STRENGTH)
	assert_eq(world.player.strength_now(), 51)
	assert_true(WorldEvent.Kind.RING_WORN in W.kinds(events))
	assert_eq(world.player.health, 50, "no turn passed")


func test_the_ring_counts_before_timed_bonuses() -> void:
	var world := _world()
	world.inventory.add(OeRings.RING_ITEM, OeRings.ACCURACY, 1)
	world.inventory.add(OeCombatRules.POTION_ITEM, 3, 1)
	_wear(world, OeRings.ACCURACY)
	assert_eq(world.player.accuracy_now(), 31)
	world.apply(WorldCommand.Kind.PREVIOUS_POTION)
	world.apply(WorldCommand.Kind.DRINK_SELECTED)
	assert_eq(world.player.accuracy_now(), 41)


func test_regeneration_heals_each_turn() -> void:
	var world := _world()
	world.inventory.add(OeRings.RING_ITEM, REGENERATION, 1)
	_wear(world, REGENERATION)
	world.player.health = 50
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_eq(world.player.health, 52)
	var healed := W.of_kind(events, WorldEvent.Kind.HEALED)
	assert_eq(healed.size(), 1)
	assert_eq(healed[0].value, 2)


func test_regeneration_at_full_health_says_nothing() -> void:
	var world := _world()
	world.inventory.add(OeRings.RING_ITEM, REGENERATION, 1)
	_wear(world, REGENERATION)
	var events := world.apply(WorldCommand.Kind.PASS_TURN)
	assert_false(WorldEvent.Kind.HEALED in W.kinds(events))


func test_rings_follow_potions_in_the_list_and_a_ring_not_owned_cannot_be_worn() -> void:
	var world := _world()
	world.inventory.add(OeCombatRules.POTION_ITEM, 0, 1)
	world.inventory.add(OeRings.RING_ITEM, OeRings.HEIRLOOM, 1)
	world.inventory.add(OeRings.RING_ITEM, OeRings.DEFENSE, 1)
	var rules := world.turn_rules as OeCombatRules
	assert_eq(rules.list_entries(world).slice(0, 3), [0, Inventory.key(2, 3), Inventory.key(2, 9)], "then the pouch")
	assert_false(OeRings.wear(world, rules.items, OeRings.STRENGTH))
	assert_eq(world.player.ring, 0)


func test_wearing_the_worn_ring_again_changes_nothing() -> void:
	var world := _world()
	world.inventory.add(OeRings.RING_ITEM, OeRings.DEFENSE, 1)
	_wear(world, OeRings.DEFENSE)
	assert_false(WorldEvent.Kind.RING_WORN in W.kinds(_wear(world, OeRings.DEFENSE)))
	assert_eq(world.player.defense_now(), 25)


func test_a_bought_ring_is_owned_not_worn_and_shows_as_owned() -> void:
	var world := _world()
	var rules := world.turn_rules as OeCombatRules
	var offer := ItemRuleData.ShopOffer.new()
	offer.group = ItemRuleData.ShopOffer.Group.RINGS
	offer.kind = OeRings.RING_ITEM
	offer.parameter = OeRings.STRENGTH
	offer.price = 300
	offer.quantity = 1
	rules.items.shop_offers = [offer]
	world.player.gold = 1000
	world.shop_open = true
	assert_eq(OeShop.status(rules, world, offer), OeShop.Status.AVAILABLE)
	OeShop.buy(rules, world, OeShop.detail(0, 300))
	assert_eq(world.player.gold, 700)
	assert_eq(world.player.ring, 0)
	assert_eq(OeShop.status(rules, world, offer), OeShop.Status.OWNED)


func test_the_worn_ring_survives_a_save() -> void:
	var fighter := Fighter.new()
	fighter.ring = OeRings.DEFENSE
	assert_eq(Fighter.from_save(fighter.save_state()).ring, OeRings.DEFENSE)
