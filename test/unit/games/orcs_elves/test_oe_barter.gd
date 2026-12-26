extends GutTest
## OeBarter and offers in the shop: verdicts, mood and replies.

const Op := OeScriptHandler.Op
const USE := ScriptTrigger.USE_ANY
const W := preload("res://test/fixtures/worlds.gd")


func test_offers_seen_at_asking_20_and_mood_128() -> void:
	assert_eq(OeBarter.judge(20, 18, 128), Vector2i(OeBarter.ACCEPTED_UNDER, 0))
	assert_eq(OeBarter.judge(20, 16, 128), Vector2i(OeBarter.REFUSED, -8))
	assert_eq(OeBarter.judge(20, 10, 128), Vector2i(OeBarter.REFUSED, -16))
	assert_eq(OeBarter.judge(20, 20, 128), Vector2i(OeBarter.ACCEPTED, 0))
	assert_eq(OeBarter.judge(20, 32, 128), Vector2i(3, 16))


func test_zero_overpaying_and_the_quirk() -> void:
	assert_eq(OeBarter.judge(20, 0, 255), Vector2i(OeBarter.REFUSED, -64))
	assert_eq(OeBarter.judge(20, 25, 128), Vector2i(OeBarter.ACCEPTED, 8))
	assert_eq(OeBarter.judge(1500, 2600, 128), Vector2i(5, 64))
	assert_eq(OeBarter.judge(500, 499, 128), Vector2i(OeBarter.REFUSED, 0), "1 under 500 truncates to 0 %")
	assert_eq(OeBarter.judge(500, 480, 128), Vector2i(OeBarter.ACCEPTED_UNDER, 0))
	assert_eq(OeBarter.judge(500, 450, 128), Vector2i(OeBarter.ACCEPTED_UNDER, -8))
	assert_eq(OeBarter.judge(500, 450, 0), Vector2i(OeBarter.REFUSED, -32), "no tolerance at mood 0")


func test_mood_tolerance_widens() -> void:
	assert_eq(OeBarter.judge(10, 7, 128).x, OeBarter.ACCEPTED_UNDER) # -30 % against -40 %
	assert_eq(OeBarter.judge(10, 7, 96).x, OeBarter.REFUSED) # ¾ of -40 % is -30 %
	assert_eq(OeBarter.judge(10, 6, 255).x, OeBarter.ACCEPTED_UNDER) # -40 % against -80 %


func test_mood_cap_and_bands() -> void:
	assert_eq(OeBarter.new_mood(220, 64), 224)
	assert_eq(OeBarter.new_mood(255, 64), 255)
	assert_eq(OeBarter.new_mood(10, -64), 0)
	assert_eq(
		[OeBarter.band(31), OeBarter.band(32), OeBarter.band(159), OeBarter.band(224), OeBarter.band(225)],
		[1, 2, 3, 4, 5],
	)


func test_a_refusal_keeps_the_shop_and_her_reply_takes_the_ok() -> void:
	var world := _world(128)
	world.apply(WorldCommand.Kind.USE)
	var events := world.apply(WorldCommand.Kind.SHOP_BUY, OeShop.detail(0, 16))
	var kinds := W.kinds(events)
	assert_has(kinds, WorldEvent.Kind.SHOP_REFUSED)
	assert_has(kinds, WorldEvent.Kind.DIALOG, "her reply from tile (0, band 3)")
	assert_eq(world.player.gold, 100)
	assert_eq(world.player.dragon_mood, 120)
	world.apply(WorldCommand.Kind.ACKNOWLEDGE)
	assert_true(world.shop_open, "the Ok dismissed her reply only")
	world.apply(WorldCommand.Kind.SHOP_BUY, OeShop.detail(0, 18))
	assert_eq(world.player.gold, 82, "the offer is paid, not the asking price")
	world.apply(WorldCommand.Kind.ACKNOWLEDGE)
	world.apply(WorldCommand.Kind.ACKNOWLEDGE)
	assert_false(world.shop_open)


func test_an_angry_dragon_closes_the_shop_on_a_low_offer() -> void:
	var world := _world(20)
	world.apply(WorldCommand.Kind.USE)
	var kinds := W.kinds(world.apply(WorldCommand.Kind.SHOP_BUY, OeShop.detail(0, 5)))
	assert_false(world.shop_open)
	assert_has(kinds, WorldEvent.Kind.DIALOG, "her threat, tile (0, band 1)")
	assert_does_not_have(kinds, WorldEvent.Kind.MESSAGE, "the punishment waits for the Ok")
	assert_eq(world.player.dragon_mood, 4)
	assert_has(W.kinds(world.apply(WorldCommand.Kind.ACKNOWLEDGE)), WorldEvent.Kind.MESSAGE, "then the punishment runs")


func _world(mood: int) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(5, 5)
	level.start_facing = GridDir.NORTH
	level.scripts = [
		TileScript.make(Vector2i(5, 4), [_cmd(Op.OPEN_STORE, 0)] as Array[ScriptCommand]),
		TileScript.make(Vector2i(0, 1), [_cmd(Op.DIALOG, 0x20108)] as Array[ScriptCommand]),
		TileScript.make(Vector2i(0, 3), [_cmd(Op.DIALOG, 0x20108)] as Array[ScriptCommand]),
		TileScript.make(Vector2i(1, 3), [_cmd(Op.DIALOG, 0x30108)] as Array[ScriptCommand]),
		TileScript.make(OeBarter.PUNISHMENT_TILE, [_cmd(Op.MESSAGE, 42)] as Array[ScriptCommand]),
	] as Array[TileScript]
	var world := GridWorld.new(level, OeScriptHandler.new(), 1234)
	var rules := OeCombatRules.new()
	rules.items = ItemRuleData.new()
	rules.items.potion_heal[0] = 5
	var offer := ItemRuleData.ShopOffer.new()
	offer.price = 20
	offer.quantity = 1
	rules.items.shop_offers = [offer]
	world.turn_rules = rules
	world.player.gold = 100
	world.player.dragon_mood = mood
	return world


func _cmd(op: int, arg: int) -> ScriptCommand:
	return ScriptCommand.make(op, arg, USE)


func test_potions_and_ammunition_stop_at_99() -> void:
	var world := _world(128)
	var rules := world.turn_rules as OeCombatRules
	world.inventory.add(OeCombatRules.POTION_ITEM, 0, 95)
	OeItemRules.give(world, rules.items, OeCombatRules.POTION_ITEM, 0, 25)
	assert_eq(world.inventory.count(OeCombatRules.POTION_ITEM, 0), 99, "the rest of the bundle is lost")
	assert_eq(OeShop.status(rules, world, rules.items.shop_offers[0]), OeShop.Status.FULL)
	world.apply(WorldCommand.Kind.USE)
	world.apply(WorldCommand.Kind.SHOP_BUY, OeShop.detail(0, 20))
	assert_eq(world.player.gold, 100, "no offer for what can't be carried")
