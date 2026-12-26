extends GutTest
## Which bursts a hit or a smashed breakable throws.

const W := preload("res://test/fixtures/worlds.gd")


## Player at (2, 2); a monster of `family` at (4, 2) with 40 health.
func _world(family: int, tier := 0) -> GridWorld:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	var monster := W.monster(Vector2(4.5, 2.5), CombatStats.make(40, 17, 5, 25))
	monster.stats.family = family
	monster.stats.tier = tier
	level.things.append(monster)
	var world := GridWorld.new(level, null, 1)
	world.player = OeCombatRules.new_player()
	return world


func _hit(world: GridWorld, damage: int, result := WorldEvent.AttackResult.HIT) -> Array[Dictionary]:
	world.fighter(0).health -= damage
	var event := WorldEvent.scripted(WorldEvent.Kind.ATTACKED, Vector2i(4, 2), 0, damage)
	event.facing = result
	return OeParticles.for_event(world, event)


func test_blood_grows_with_the_blow_against_maximum_health() -> void:
	assert_eq(_hit(_world(0), 5)[0].emitter, 6, "5 of 40: 32/256")
	assert_eq(_hit(_world(0), 10)[0].emitter, 7, "10 of 40: 64/256")
	assert_eq(_hit(_world(0), 30)[0].emitter, 8, "30 of 40, survived")
	assert_eq(_hit(_world(0), 40)[0].emitter, 9, "a kill")


func test_blood_takes_the_family_colour() -> void:
	assert_eq(_hit(_world(0), 5)[0].colour, OeParticles.GREEN)
	assert_eq(_hit(_world(4, 1), 5)[0].colour, OeParticles.SLIME_BLUE)
	assert_eq(_hit(_world(4, 0), 5)[0].colour, OeParticles.BLOOD[4])
	assert_eq(_hit(_world(13), 5)[0].colour, OeParticles.BLOOD[13])


func test_a_hit_bursts_toward_the_player_and_a_miss_does_nothing() -> void:
	var burst := _hit(_world(0), 5)[0]
	assert_almost_eq(burst.at, Vector3(4.5 - 0.75, 38.0 / 64.0, 2.5), Vector3.ONE * 0.001)
	assert_true(_hit(_world(0), 5, WorldEvent.AttackResult.MISS).is_empty())


func test_a_killed_mimic_throws_wood() -> void:
	var bursts := _hit(_world(OeParticles.MIMIC_FAMILY), 40)
	assert_eq(
		bursts.map(
			func(b: Dictionary) -> int:
				return b.emitter,
		),
		[9, 3],
	)


func test_breakables_throw_their_own_bursts() -> void:
	var level := LevelData.new()
	level.start_tile = Vector2i(2, 2)
	for subtype: int in [2, 1]:
		var thing := LevelThing.make(Vector2(3.5, 2.5), 1, 0)
		thing.category = ThingCategory.Kind.BREAKABLE
		thing.entity_subtype = subtype
		level.things.append(thing)
	var world := GridWorld.new(level)
	var emitters := func(index: int) -> Array:
		var broken := WorldEvent.scripted(WorldEvent.Kind.THING_BROKEN, Vector2i(2, 2), index)
		return OeParticles.for_event(world, broken).map(
			func(b: Dictionary) -> int:
				return b.emitter,
		)
	assert_eq(emitters.call(0), [3, 8], "a table: wood and dust")
	assert_eq(emitters.call(1), [8, 10], "the barricade: dust and the falling cloud")
	var event := WorldEvent.scripted(WorldEvent.Kind.THING_BROKEN, Vector2i(2, 2), 1)
	var cloud: Dictionary = OeParticles.for_event(world, event)[1]
	assert_eq(cloud.at.x, 3.5, "the cloud is not moved toward the player")


func _attacked(damage: int, result := WorldEvent.AttackResult.HIT) -> WorldEvent:
	var event := WorldEvent.scripted(WorldEvent.Kind.ATTACKED, Vector2i(4, 2), 0, damage)
	event.facing = result
	return event


func test_a_hit_flashes_the_monster_red_for_100_ms() -> void:
	var flash := OeParticles.hit_flash(_world(0), _attacked(5), null)
	assert_eq(flash, { "thing": 0, "colour": OeParticles.FLASH, "ms": 100 })
	assert_true(OeParticles.hit_flash(_world(0), _attacked(5, WorldEvent.AttackResult.MISS), null).is_empty())
	assert_true(OeParticles.hit_flash(_world(OeParticles.NO_FLASH_FAMILY), _attacked(5), null).is_empty())


func test_with_the_parasitic_effect_the_flash_is_blue_for_300_ms() -> void:
	var items := ItemRuleData.new()
	items.potion_effects = { OePotions.PARASITIC: PackedInt32Array([11, 0, 30]) }
	var world := _world(0)
	OePotions.add_effect(world.player, 11, 0, 30)
	var flash := OeParticles.hit_flash(world, _attacked(5), items)
	assert_eq(flash.colour, OeParticles.PARASITIC_FLASH)
	assert_eq(flash.ms, 300)


func _bitten(damage: int, attack_class: int, from := Vector2i(3, 2)) -> WorldEvent:
	var event := WorldEvent.scripted(WorldEvent.Kind.ATTACKED, Vector2i(2, 2), -1, damage)
	event.from_tile = from
	event.frames = PackedInt32Array([attack_class])
	return event


func test_a_damaging_blow_on_the_player_shows_its_class_splat() -> void:
	var world := _world(0)
	var splat := OeParticles.player_splat(world, _bitten(4, 16))
	assert_eq(splat.tile, 248, "class 16: the bite's streak")
	assert_almost_eq(splat.alpha, 16.0 / 31.0, 0.001)
	assert_eq(splat.ms, 450)
	assert_almost_eq(splat.at, Vector2(2.5 + 0.375, 2.5), Vector2.ONE * 0.001, "toward the attacker")


func test_no_splat_without_damage_or_for_other_classes() -> void:
	var world := _world(0)
	assert_true(OeParticles.player_splat(world, _bitten(0, 16)).is_empty(), "no damage")
	assert_true(OeParticles.player_splat(world, _bitten(4, 3)).is_empty(), "a class without one")
	assert_true(OeParticles.player_splat(world, _bitten(4, 22, Vector2i(5, 2))).is_empty(), "class 22 from afar")
	assert_false(OeParticles.player_splat(world, _bitten(4, 22)).is_empty(), "class 22 adjacent")
