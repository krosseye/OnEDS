class_name OeCombatRules
extends TurnRules
## Orcs & Elves stats, difficulty, attacks and monster turns.

## Difficulty settings in menu order (our own names).
enum Difficulty {
	STANDARD = 0,
	HARDER = 1,
	HARDEST = 2,
}

## Families from this one up are the named bosses.
const FIRST_BOSS_FAMILY := 16
## Their scripts run at the end of every turn, before the monsters act (m03's crusher).
const TURN_TILES: Array[Vector2i] = [Vector2i(2, 0), Vector2i(4, 0)]
## A monster with this flag keeps 1 health.
const UNKILLABLE := 0x800
## A monster with this flag runs its tile's script as it wakes, once.
const WAKE_SCRIPT_FLAG := 0x10
## The original's mark for the fleeing boss's script (event 0x20 of its per-map table).
const FLEE_MARK := 0x20
## Family 17 sees a hidden player, and resists most weapons, only with this monster flag.
const SEES_WITH_FLAG_FAMILY := 17
const SEES_WITH_FLAG := 0x8
## Attack records below this one are the player's weapons.
const FIRST_MONSTER_ATTACK := 11
## Item kinds.
const POTION_ITEM := 0
const RING_ITEM := 2
const WEAPON_ITEM := 1
const AMMO_ITEM := 3
## The pouch's Quest Log and Gold entries: their places in the item name list
## (kind 0, 13 and 15), so the names come from the ROM.
const QUEST_LOG_ENTRY := 13
const GOLD_ENTRY := 15
const WAND := 0
const SWORD := 1
const CROSSBOW := 4
const SCROLL := 8
## The wand's refusal toward Gaya, a CodeStrings row in the wand's dialogue style.
const GAYA_REFUSAL := 20
const WAND_STYLE := 1
const WAND_CHARGE := 1
## The wand's attack records: the first, one more per map reached, and the hub's, its best.
const WAND_FIRST_RECORD := 45
const WAND_HUB_RECORD := 56
## Attack record of wand spell 0; the other spells follow.
const FIRST_SPELL_RECORD := 57
## The wand recharges this many turns after its last recharge with another
## weapon in hand, more slowly while held, and not during a fight, which ends
## this many turns after the last attack between the player and a monster.
const RECHARGE_TURNS := 2
const HELD_RECHARGE_TURNS := 7
const FIGHT_TURNS := 4
## Weapon 10 recharges it as the wand itself does.
const HELD_RECHARGE_WEAPONS: Array[int] = [WAND, 10]
## CodeStrings after a shot at no monster that leaves too little for one, two, three or four more.
const LAST_SHOT_NOTICE := 87
const LOW_AMMO_SHOTS := 4
## Health bands in 256ths of the maximum and their CodeStrings notices.
const NEAR_DEATH_BAND := 26
const NEAR_DEATH_NOTICE := 197
const LOW_HEALTH_BAND := 78
const LOW_HEALTH_NOTICE := 198
const CRUSHED_NOTICE := 201
const THING_CRUSHED_NOTICE := 202
const CRUSH_ALONG_DAMAGE := 25
const CRUSH_ASIDE_DAMAGE := 50
const OUT_OF_RANGE_PENALTY := 64
## Monster flag bit that stops waking on sight.
const NO_SIGHT_WAKE := 0x1
## Sight wakes only within this many tiles.
const SIGHT_WAKE_TILES := 6.0
## The eye stands this far behind the tile centre; the view's near plane, in tiles.
const EYE_BACK := 0.5
const NEAR_PLANE := 0.125
## A turn's yaw moves this many 1/1024 turns a frame.
const TURN_STEP := 22
## The mimics' family never wakes on sight, only when hit, used or woken by
## script.
const MIMIC_FAMILY := 2
## CodeStrings and the shake (strength, ms) as the first use from the next tile
## reveals a mimic instead of striking it; a spell strikes it at once.
const MIMIC_NOTICE := 49
const MIMIC_SHAKE := 2
const MIMIC_SHAKE_MS := 300
## Field of view used when the level has none from the ROM.
const FALLBACK_FOV_Y := 72.0
## Families that go for the tile behind the player first (the ratling's chooser)
## or the tile in front first; their pounce attack.
const BEHIND_FIRST: Array[int] = [1, 21]
const FRONT_FIRST: Array[int] = [7]
const POUNCE_ATTACK := 14
## FRONT_FIRST's Slam winds up a turn ("%1 readies Slam") and strikes next turn
## within this many tiles.
const SLAM_ATTACK := 25
const SLAM_NOTICE := 148
const SLAM_REACH := 2
## A Slam strike shakes the view (ms, strength).
const SLAM_SHAKE_MS := 1000
const SLAM_SHAKE := 3
## A Slam strike stands effect sprite 223 on the floor at the attacker for 450
## ms.
const SLAM_EFFECT := 223
const EFFECT_MS := 450
## Tiles a landed hit by these attacks pushes the player, from 1 tile
## away and from farther; attack 38 pushes KNOCK_FAR_PUSH with monster flag 0x8.
const KNOCKBACK := { 25: [2, 1], 38: [1, 1], 42: [3, 3] }
const KNOCK_FAR_ATTACK := 38
const KNOCK_FAR_FLAG := 0x8
const KNOCK_FAR_PUSH := 4
## Families that still act on a hasted player's off turns.
## shortcut: the original lets family 17 act only with a monster flag we do not
## track (bit 3 of its word at +0x40); family 17 waits here. Read the flag to fix.
const ACT_WHILE_HASTED: Array[int] = [19]
## Map numbers the score counts.
const SCORED_MAPS: Array[int] = [0, 1, 2, 5, 6, 7, 8, 9, 10]
## The boss family whose last kill gives no monsters page.
const MULTIPART_BOSS_FAMILY := 19
## The ring whose turns count as drunk on Status.
const DRUNK_RING := 8
## Families that strike on arriving from a chase step, and of those the ones
## that step twice; family 12 does both, at tier 2 only.
const STRIKE_ON_ARRIVAL: Array[int] = [2, 6, 8, 11, 20]
const STEP_TWICE: Array[int] = [6]
## Queued attacks whose line does not stop a second step.
const OFF_LINE_ATTACKS: Array[int] = [19, 21, 43, 44]
const FAST_TIER_FAMILY := 12
const FAST_TIER := 2
## Families that step off the player's line after an attack they chose, unless
## their monster flags hold this bit.
const STEP_OFF_FAMILIES: Array[int] = [8, 20]
const STAYS_ON_LINE_FLAG := 0x8
## Slimes' corpses cannot be destroyed; slimes eat other corpses.
const SLIME_FAMILY := 4
## The chance (out of 256, roll at most this) a slime goes for a corpse,
## by health: from 3/4 up, below 3/4, below 1/2, below 1/4.
const DEVOUR_CHANCE: Array[int] = [51, 153, 204, 230]
## Squared distance in tiles: corpses nearer than 3 tiles; eaten from under 1.
const DEVOUR_REACH_SQUARED := 9.0
const DEVOUR_DEFENSE := 5
const DEVOUR_MAX_HEALTH := 10
const MAX_MONSTER_HEALTH := 999
const MAX_STAT := 255
const DEVOUR_CANDIDATES := 4
## CodeStrings: "%1 devours a corpse!"
const DEVOUR_NOTICE := 149

var records: Dictionary[int, AttackRecord] = { }
var difficulty := Difficulty.STANDARD
## Pickup and drop numbers; null = no food healing, no drops.
var items: ItemRuleData
var sounds: SoundCueData
var _selected := -1
var _spell := -1 # the spell being cast
var _chase_target := Vector2i.ZERO # the last chase step's target


func _init(attack_records: Dictionary[int, AttackRecord] = { }, setting: Difficulty = Difficulty.STANDARD) -> void:
	records = attack_records
	difficulty = setting


static func new_player() -> Fighter:
	var player := Fighter.new()
	player.health = 100
	player.max_health = 100
	player.armour = 100
	player.strength = 20
	player.accuracy = 25
	player.defense = 20
	player.weapon = SWORD
	player.portals_used = OePortals.NEW_GAME_MASK
	return player


static func new_inventory() -> Inventory:
	var inventory := Inventory.new()
	inventory.add(WEAPON_ITEM, WAND, 1)
	inventory.add(WEAPON_ITEM, SWORD, 1)
	inventory.add(AMMO_ITEM, WAND_CHARGE, 10)
	# Observed at m01's start: a Health potion, an Elven Ale (potion
	# index 16) and the Heirloom ring (ring 9).
	inventory.add(POTION_ITEM, 0, 1)
	inventory.add(POTION_ITEM, 16, 1)
	inventory.add(RING_ITEM, 9, 1)
	return inventory


## The record the player's next attack uses: the spell being cast, the wand's
## for the furthest map reached, or the weapon's own.
func player_record(world: GridWorld) -> AttackRecord:
	var number := world.player.weapon
	if _spell >= 0:
		number = FIRST_SPELL_RECORD + _spell
	elif number == WAND:
		number = WAND_HUB_RECORD if world.level.id == "hub" else WAND_FIRST_RECORD + world.player.furthest_map
	return records.get(number)


func shop_buy(world: GridWorld, detail: int) -> void:
	OeShop.buy(self, world, detail)


## A monster's stats when it appears. Returns a new record.
static func starting_stats(base: CombatStats, setting: Difficulty) -> CombatStats:
	var stats := base.copy()
	var raised := setting == Difficulty.HARDEST \
			or (setting == Difficulty.HARDER and base.family >= 0 and base.family < FIRST_BOSS_FAMILY)
	if raised:
		stats.health += stats.health / 4
	return stats


## A record's least damage: the hardest setting lowers it for the player's weapons and spells.
static func least_damage(record: AttackRecord, setting: Difficulty) -> int:
	var of_player := record.number < FIRST_MONSTER_ATTACK or record.number >= WAND_FIRST_RECORD
	if setting == Difficulty.HARDEST and of_player:
		return record.min_damage - record.min_damage / 4
	return record.min_damage


static func is_spell(record: AttackRecord) -> bool:
	return record.number >= FIRST_SPELL_RECORD


## How well an attack works on a monster family, in percent. `weapon` is 0 for
## the wand and its spells, which count by their attack class.
static func family_percent(family: int, weapon: int, attack_class: int, monster_flags := 0) -> int:
	const WAND_CLASS := 1
	const FORCE := 28
	const FIRE := 29
	const LIGHTNING := 30
	const STUN := 31
	var wand := attack_class == WAND_CLASS
	var fire := attack_class == FIRE
	var lightning := attack_class == LIGHTNING
	var crossbow := weapon in [4, 5, 6]
	match family:
		0:
			return 150 if crossbow or fire or lightning else 100
		1, 3:
			return 125 if fire or lightning else 100
		2:
			if weapon == 9:
				return 200
			if weapon in [2, 7] or fire:
				return 150
			return 75 if wand or crossbow else 100
		4:
			if wand or weapon in [3, 9]:
				return 150
			if weapon == 7 or fire:
				return 125
			return 50 if weapon == 1 or crossbow else 100
		5:
			if wand or weapon == 3 or lightning:
				return 150
			if weapon == 8:
				return 0
			return 100 if weapon == 10 else 50
		6:
			return 125 if weapon in [1, 2, 3] or fire else 100
		7:
			if weapon == 9 or fire:
				return 150
			if wand:
				return 75
			return 50 if weapon in [1, 3] or crossbow else 100
		8, 20:
			return 150 if wand or weapon == 3 else 100
		9:
			if weapon == 2:
				return 75
			if weapon in [7, 9] or fire or lightning:
				return 50
			return 150 if weapon == 8 else 100
		10:
			if weapon in [1, 2, 3]:
				return 150
			return 75 if wand or crossbow or lightning else 100
		11:
			if weapon in [2, 7, 9] or fire:
				return 125
			return 25 if wand or weapon == 3 or attack_class in [FORCE, LIGHTNING, STUN] else 100
		12:
			return 80 if wand else 100
		13:
			if wand or weapon == 3 or lightning:
				return 110
			if weapon == 1:
				return 50
			if crossbow or attack_class == STUN:
				return 30
			return 5 if weapon in [2, 7, 9] or fire else 100
		14:
			if weapon in [1, 2, 3, 7] or fire:
				return 300
			if wand:
				return 175
			return 0 if weapon == 8 else 100
		17:
			if monster_flags & SEES_WITH_FLAG == 0:
				return 100
			if weapon == 10:
				return 200
			return 100 if wand or weapon == 8 else 30
		19:
			return 225 if weapon == 10 else 0
		21:
			return 25 if weapon in [2, 7, 9] or fire else 100
	return 100


static func hit_value(record: AttackRecord, attacker: Fighter, target: Fighter, distance: int) -> int:
	var outside := 0
	if distance < record.min_range:
		outside = record.min_range - distance
	elif distance > record.max_range:
		outside = distance - record.max_range
	var value := record.hit_value + (attacker.accuracy_now() - 10) * 6 - (target.defense_now() - 12) * 4
	value -= OUT_OF_RANGE_PENALTY * outside
	return maxi(value, 1)


static func critical_value(attacker: Fighter, target: Fighter, by_player: bool, setting: Difficulty) -> int:
	if not by_player and setting != Difficulty.HARDEST:
		return 0
	return maxi((attacker.accuracy_now() - 20) * 6 - (target.defense_now() - 10) * 3, 1)


## Damage for a rolled base damage: strength over 20 adds half the excess (not to
## a spell), then the target's percentage, which a critical by an accurate
## attacker raises. At least 1, unless the target is immune.
static func damage_for(
	base: int,
	attacker: Fighter,
	record: AttackRecord,
	setting: Difficulty,
	percent := 100,
	critical := false,
) -> int:
	var damage := base
	if attacker.strength_now() > 20 and not is_spell(record):
		damage += (attacker.strength_now() - 20) / 2
	if setting == Difficulty.HARDEST:
		percent = mini(percent, 100)
	var scale := percent * 256 / 100
	if scale == 0:
		return 0
	if critical and attacker.accuracy_now() > 25:
		scale += (attacker.accuracy_now() - 25) * 12 / 5
	return maxi(damage * scale / 256, 1)


## Gives every monster in `world` its starting health for `setting`.
static func apply_difficulty(world: GridWorld, setting: Difficulty) -> void:
	for index in world.level.things.size():
		var base := world.level.things[index].stats
		if world.is_monster(index) and base != null:
			world.set_monster_stat(index, CombatStats.Stat.HEALTH, starting_stats(base, setting).health)


## Experience for killing a monster with these numbers.
static func experience_for(monster: Fighter) -> int:
	return (5 * (monster.defense + monster.strength) + 6 * monster.accuracy + 5 * monster.max_health + 49) / 50


## Experience needed to leave `level`.
static func threshold(level: int) -> int:
	var below := level - 1
	return 160 * level + 20 * (below * below * below + below)


## Adds experience and applies any level-ups.
static func gain_experience(world: GridWorld, amount: int) -> void:
	var player := world.player
	player.experience += amount
	world.emit(WorldEvent.scripted(WorldEvent.Kind.EXPERIENCE, world.player_tile, amount, player.experience))
	while player.experience >= threshold(player.level):
		player.level += 1
		player.max_health = mini(player.max_health + 10, 999)
		player.health = player.max_health
		player.defense = mini(player.defense + 1, 99)
		player.strength = mini(player.strength + 2, 99)
		player.accuracy = mini(player.accuracy + 2, 99)
		world.emit(WorldEvent.scripted(WorldEvent.Kind.LEVEL_UP, world.player_tile, player.level))
		OePotions.recompute(player) # a worn ring's boost follows the base


func monster_woke(world: GridWorld, index: int) -> void:
	var flags := world.monster_flags(index)
	if flags & WAKE_SCRIPT_FLAG:
		world.set_monster_flags(index, flags & ~WAKE_SCRIPT_FLAG)
		world.run_tile_in_state(world.thing_tile(index), 0)


func monster_died(world: GridWorld, index: int, monster: Fighter) -> void:
	if sounds != null:
		_emit_sound(world, world.thing_tile(index), sounds.monster_defeated)
	world.emit(OeMonsterPoses.event(index, world.thing_tile(index), OeMonsterPoses.dying(_family(world, index))))
	gain_experience(world, experience_for(monster))
	world.player.kills += 1
	var family := _family(world, index)
	_check_monsters_cleared(world, index, family)
	OeItemRules.drop(world, items, index)
	if items != null and items.boss_death_tile_y >= 0 and family >= 0 and items.boss_death_families & (1 << family):
		world.run_tile_in_state(Vector2i(0, items.boss_death_tile_y), 0)


## A block crushes the monsters where it comes to stand and pushes the player
## out, past armour: along its way for less, else back where they came from,
## behind them or to any free side. With no way out they die.
func block_entering(world: GridWorld, tile: Vector2i, direction: Vector2i) -> void:
	for index in world.level.things.size():
		if world.is_living_monster(index) and world.thing_tile(index) == tile:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.THING_MESSAGE, tile, THING_CRUSHED_NOTICE, index))
			world.hurt_monster(index, world.fighter(index).health, tile)
			world.set_thing_hidden(index, true, tile)
	if not world.player.is_alive() or world.player_tile != tile:
		return
	world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, tile, CRUSHED_NOTICE, 0))
	var ways: Array[Vector2i] = [
		direction,
		(world.player_from - tile).sign(),
		-GridDir.offset(world.player_facing),
		Vector2i.RIGHT,
		Vector2i.UP,
		Vector2i.DOWN,
		Vector2i.LEFT,
	]
	for way in ways:
		if way == Vector2i.ZERO or way == -direction or not world.can_step(tile, tile + way):
			continue
		var damage := CRUSH_ALONG_DAMAGE if way == direction else CRUSH_ASIDE_DAMAGE
		world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, tile, OeScriptHandler.DAMAGE_NOTICE, damage))
		hurt_player(world, damage, true)
		world.place_player(tile + way, -1)
		return
	world.hurt_player(world.player.health, true)


## Status's score. Story maps only (not lava, bug or the hub).
static func score(player: Fighter, setting: int) -> int:
	var kills_part := player.kills * 50
	var secrets_part := 0
	var all_kills := true
	var all_secrets := true
	for map in SCORED_MAPS:
		if player.kills_cleared & (1 << map) != 0:
			kills_part += 100
		else:
			all_kills = false
		if player.secrets_cleared & (1 << map) != 0:
			secrets_part += 100
		else:
			all_secrets = false
	kills_part += 1000 if all_kills else 0
	secrets_part += 1000 if all_secrets else 0
	var total := kills_part * (setting + 1) + secrets_part + player.experience
	total += 1000 if player.deaths == 0 else -50 * player.deaths
	for count in player.potion_uses:
		total -= 5 * count
	return maxi(total, 0)


## The level's last monster gives the map's bonus once; a family 19 boss gives
## experience equal to the level's monster total instead of the page.
static func _check_monsters_cleared(world: GridWorld, index: int, family: int) -> void:
	var map := OeLevels.number_for(world.level.id)
	var player := world.player
	if map < 0 or player.kills_cleared & (1 << map) != 0 or world.monster_flags(index) & 0x80 != 0:
		return
	var counts := OeScriptHandler.monster_counts(world)
	if counts.x != counts.y:
		return
	if family == MULTIPART_BOSS_FAMILY:
		gain_experience(world, counts.y)
	else:
		var bonus := (threshold(player.level) - threshold(player.level - 1)) >> 4
		world.emit(WorldEvent.scripted(WorldEvent.Kind.MONSTERS_CLEARED, world.thing_tile(index), bonus))
		gain_experience(world, bonus)
	player.kills_cleared |= 1 << map


## A sleeping monster wakes once the tile-wide box around it is in view.
## A turn sweeps the view and every frame's yaw is tested on the way.
func player_looked(world: GridWorld, turned_from := -1) -> void:
	var eye := Vector2(world.player_tile) + Vector2(0.5, 0.5)
	var ahead := Vector2(GridDir.offset(world.player_facing))
	var aheads: Array[Vector2] = [ahead]
	if turned_from >= 0:
		var from := Vector2(GridDir.offset(turned_from))
		var step := signf(from.cross(ahead)) * TAU * TURN_STEP / 1024.0
		for k in range(1, 256 / TURN_STEP + 1):
			aheads.append(from.rotated(step * k))
	var half_angle := view_half_angle(world.level)
	for index in world.level.things.size():
		if not world.is_monster(index) or world.is_awake(index) or not world.is_living_monster(index):
			continue
		if world.monster_flags(index) & NO_SIGHT_WAKE or _family(world, index) == MIMIC_FAMILY:
			continue
		var p := world.thing_position(index)
		var at := Vector2(p.x, p.y)
		var to := at - eye
		if to.length_squared() <= 0.0001 or to.length_squared() > SIGHT_WAKE_TILES * SIGHT_WAKE_TILES:
			continue
		for a in aheads:
			if box_in_view(eye - a * EYE_BACK, a, half_angle, at) and _wake_leaf_visible(world, eye, a, half_angle, at):
				world.wake_monster(index, world.player_tile)
				break


## Whether the square one tile wide centred on `at` reaches into the
## view wedge from `eye` (half-angle `half_angle` about `ahead`, past the near plane).
static func box_in_view(eye: Vector2, ahead: Vector2, half_angle: float, at: Vector2) -> bool:
	var side := ahead.orthogonal()
	var spread := tan(half_angle)
	var poly: Array[Vector2] = []
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		var d := at + corner - eye
		poly.append(Vector2(d.dot(ahead), d.dot(side))) # (forward, sideways)
	# Clip to forward >= near, sideways <= forward * spread and -sideways <= forward * spread.
	for plane: Vector3 in [Vector3(1, 0, NEAR_PLANE), Vector3(spread, -1, 0), Vector3(spread, 1, 0)]:
		var kept: Array[Vector2] = []
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var da := plane.x * a.x + plane.y * a.y - plane.z
			var db := plane.x * b.x + plane.y * b.y - plane.z
			if da >= 0.0:
				kept.append(a)
			if (da >= 0.0) != (db >= 0.0):
				kept.append(a.lerp(b, da / (da - db)))
		poly = kept
		if poly.is_empty():
			return false
	return true


## The DS can draw a creature when part of its BSP leaf is visible.
func _wake_leaf_visible(world: GridWorld, eye: Vector2, ahead: Vector2, half_angle: float, point: Vector2) -> bool:
	if world.player_sees(point):
		return true
	var leaf: PackedVector2Array = world.level.bsp_leaf_tiles.get(Vector2i(point.floor()), PackedVector2Array())
	for centre in leaf:
		if centre != point and absf(ahead.angle_to(centre - eye)) <= half_angle and world.player_sees(centre):
			return true
	return false


## Half the original screen's width as an angle: its 4:3 view, whatever our
## window's shape.
static func view_half_angle(level: LevelData) -> float:
	var fov_y := level.view_fov_y if level.view_fov_y > 0.0 else FALLBACK_FOV_Y
	return atan(tan(deg_to_rad(fov_y) / 2.0) * level.view_aspect)


func level_started(world: GridWorld) -> void:
	var map := OeLevels.number_for(world.level.id)
	if map < OePortals.HUB:
		world.player.furthest_map = maxi(world.player.furthest_map, map)
	OePortals.light(world)


func player_arrived(world: GridWorld) -> void:
	if sounds != null:
		# Once per step; the water step while the water bobs, else the hasted one.
		var step := (
			sounds.step_in_water
			if world.water_bobbing
			else (sounds.step_hasted if OePotions.is_hasted(world.player) else sounds.step)
		)
		_emit_sound(world, world.player_tile, step)
	OeItemRules.pick_up(world, items, sounds)
	OePortals.step_on(world)


## Rolls one attack. Returns [WorldEvent.AttackResult, damage].
func resolve(
	world: GridWorld,
	record: AttackRecord,
	attacker: Fighter,
	target: Fighter,
	distance: int,
	by_player: bool,
	percent := 100,
) -> Array[int]:
	# A spell never misses.
	if not is_spell(record) and world.rng.randi_range(0, 255) > hit_value(record, attacker, target, distance):
		return [WorldEvent.AttackResult.MISS, 0]
	var critical := world.rng.randi_range(0, 255) < critical_value(attacker, target, by_player, difficulty)
	var base := record.max_damage * 2
	if not critical:
		base = least_damage(record, difficulty)
		if record.max_damage > base: # the most itself is never rolled
			base += world.rng.randi_range(0, 255) % (record.max_damage - base)
	var result := WorldEvent.AttackResult.CRITICAL if critical else WorldEvent.AttackResult.HIT
	return [result, damage_for(base, attacker, record, difficulty, percent, critical)]


func player_target(world: GridWorld) -> int:
	var record := player_record(world)
	var reach := 1 if record == null else maxi(record.max_range, 1)
	if world.player.weapon == WAND:
		reach = LevelData.SIZE # the wand reaches past its range
	var step := GridDir.offset(world.player_facing)
	for distance in range(1, reach + 1):
		var tile := world.player_tile + step * distance
		# The blocker, not thing_at: a corpse can share the living monster's tile.
		var index := world.level.things.find(world.blocker_at(tile))
		if world.is_living_monster(index):
			return index if _clear_line(world, world.player_tile, tile) == distance else -1
		if distance < reach and not world.can_step(tile - step, tile):
			return -1
	var front := world.player_tile + step
	# Otherwise a corpse right in front is struck.
	if not world.walls.is_step_blocked(world.player_tile, front):
		var corpse := corpse_at(world, front)
		if corpse >= 0:
			return corpse
	# Otherwise a breakable right in front is broken.
	var blocker := world.blocker_at(front)
	if (
		blocker != null and blocker.category == ThingCategory.Kind.BREAKABLE
		and breaks_things(world) and not world.walls.is_step_blocked(world.player_tile, front)
	):
		return world.level.things.find(blocker)
	return -1


## Whether the weapon in hand breaks breakables: a short-range one, but not the scroll.
func breaks_things(world: GridWorld) -> bool:
	var record := player_record(world)
	return world.player.weapon not in [WAND, SCROLL] and (record == null or record.max_range <= 1)


func player_attacks(world: GridWorld, target: int) -> bool:
	if world.is_monster(target) and not world.is_living_monster(target):
		_weapon_used(world, Vector2(world.thing_tile(target)) + Vector2(0.5, 0.5))
		gib(world, target, true)
		return true
	if not world.is_monster(target):
		_weapon_used(world, world.level.things[target].position, true)
		world.break_thing(target, world.player_tile) # one blow
		OeItemRules.loot(world, Vector2i(world.level.things[target].position.floor()), items)
		return true
	if _spell < 0 and _family(world, target) == MIMIC_FAMILY and not world.is_awake(target) \
			and world.thing_tile(target) == world.player_tile + GridDir.offset(world.player_facing):
		_reveal_mimic(world, target)
		return true
	var record := player_record(world)
	var monster := world.fighter(target)
	if record == null or monster == null or not _spend_attack_ammo(world, record):
		return false
	var tile := world.thing_tile(target)
	world.wake_monster(target, world.player_tile) # a hit wakes it
	world.player.fought_turn = world.player.turns
	var distance := absi(tile.x - world.player_tile.x) + absi(tile.y - world.player_tile.y)
	var percent := family_percent(
		_family(world, target),
		world.player.weapon,
		record.attack_class,
		world.monster_flags(target),
	)
	var outcome := resolve(world, record, world.player, monster, distance, true, percent)
	if outcome[0] == WorldEvent.AttackResult.MISS:
		_weapon_used(world, _landing_beyond(world, tile), false, true)
	else:
		_weapon_used(world, Vector2(tile) + Vector2(0.5, 0.5))
	world.emit(_attacked(world.player_tile, tile, target, outcome))
	if outcome[1] > 0:
		world.player.total_damage += outcome[1]
		world.player.heaviest_blow = maxi(world.player.heaviest_blow, outcome[1])
		var drained := OePotions.parasitic_heal(world, items, outcome[1])
		if drained > 0:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.HEALED, world.player_tile, drained, -1))
		if sounds != null and outcome[1] < monster.health:
			var hit_cue: int = sounds.monster_hit.get(_family(world, target), -1)
			_emit_sound(world, tile, hit_cue)
		if outcome[1] < monster.health: # a hit it survives
			world.emit(OeMonsterPoses.event(target, tile, OeMonsterPoses.hurt()))
		_damage_monster(world, target, outcome[1], tile)
	return true


func _reveal_mimic(world: GridWorld, index: int) -> void:
	world.wake_monster(index, world.player_tile)
	world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, world.player_tile, MIMIC_NOTICE))
	var shake := WorldEvent.scripted(WorldEvent.Kind.SHAKE, world.player_tile, MIMIC_SHAKE)
	shake.duration_ms = MIMIC_SHAKE_MS
	world.emit(shake)


## An unkillable monster keeps 1 health; the fleeing boss's first fall below
## half runs its script.
func _damage_monster(world: GridWorld, index: int, damage: int, tile: Vector2i) -> void:
	var monster := world.fighter(index)
	if world.monster_flags(index) & UNKILLABLE != 0:
		damage = mini(damage, monster.health - 1)
	world.hurt_monster(index, maxi(damage, 0), tile)
	if items == null or items.flee_family < 0 or _family(world, index) != items.flee_family:
		return
	if monster.health < monster.max_health / 2 and world.mark_event(FLEE_MARK):
		world.emit(WorldEvent.scripted(WorldEvent.Kind.THING_MESSAGE, tile, items.flee_notice, index))
		world.run_tile_in_state(Vector2i(0, items.flee_tile_y), items.flee_tile_y)


## A corpse that can be destroyed, or false.
func can_gib(world: GridWorld, index: int) -> bool:
	return (
		world.is_monster(index) and not world.is_living_monster(index)
		and not world.is_thing_hidden(index) and world.corpse_frame >= 0
		and _family(world, index) != SLIME_FAMILY and world.monster_flags(index) & UNKILLABLE == 0
	)


## The first corpse centred on `tile` that can be destroyed, or -1.
func corpse_at(world: GridWorld, tile: Vector2i) -> int:
	for index in world.level.things.size():
		if world.thing_tile(index) == tile and can_gib(world, index):
			return index
	return -1


## The corpse goes, with its sound; Status counts it.
func gib(world: GridWorld, index: int, by_player: bool) -> void:
	var tile := world.thing_tile(index)
	world.set_thing_hidden(index, true, world.player_tile)
	world.player.corpses_gibbed += 1
	world.emit(WorldEvent.scripted(WorldEvent.Kind.CORPSE_GIBBED, tile, index, 1 if by_player else 0))
	if sounds != null:
		var gib_cue: int = sounds.corpse_gibbed_by_family.get(_family(world, index), sounds.monster_defeated)
		_emit_sound(world, tile, gib_cue)


## "Sconces": a use puts out a lit sconce ahead: its unlit frame and the put-out
## sound; one already out is left alone.
func use_ahead(world: GridWorld, ahead: Vector2i) -> bool:
	if items == null or items.sconce_subtype < 0 or items.sconce_out_frame < 0:
		return false
	var edge := Vector2(world.player_tile + ahead) / 2.0 + Vector2(0.5, 0.5)
	for index in world.level.things.size():
		var thing := world.level.things[index]
		if thing.category != ThingCategory.Kind.FURNITURE or thing.entity_subtype != items.sconce_subtype:
			continue
		if world.is_thing_hidden(index) or world.thing_frame(index) == items.sconce_out_frame:
			continue
		var at := world.thing_position(index)
		var flat := Vector2(at.x, at.y)
		if Vector2i(flat.floor()) == ahead or flat.is_equal_approx(edge):
			world.emit(WorldEvent.scripted(WorldEvent.Kind.THING_FRAME, ahead, index, items.sconce_out_frame))
			if sounds != null:
				_emit_sound(world, ahead, sounds.sconce_out)
			return true
	return false


## Empty swings and shots still use the weapon.
func player_attacks_empty(world: GridWorld) -> bool:
	if world.player.weapon == WAND and aims_at_gaya(world):
		world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_DIALOG, world.player_tile, GAYA_REFUSAL, WAND_STYLE))
		return false
	var record := player_record(world)
	var fires_empty := world.player.weapon in [WAND, CROSSBOW]
	if record != null and (fires_empty or (record.max_range <= 1 and record.ammo_kind <= 0)):
		if not _spend_attack_ammo(world, record):
			return false
		_weapon_used(world, empty_landing(world))
		_notice_low_ammo(world, record)
	return true


## The spells the player knows, in order.
static func known_spells(world: GridWorld) -> Array[int]:
	var known: Array[int] = []
	for key in world.inventory.keys():
		if key >> 8 == OeItemRules.WAND_SPELL:
			known.append(key & 0xFF)
	known.sort()
	return known


## The record of a spell the player could cast with enough charge: known, with the wand in hand.
func spell_record(world: GridWorld, spell: int) -> AttackRecord:
	if world.player.weapon != WAND or spell not in known_spells(world):
		return null
	return records.get(FIRST_SPELL_RECORD + spell)


func can_afford(world: GridWorld, record: AttackRecord) -> bool:
	return world.inventory.count(AMMO_ITEM, record.ammo_kind) >= record.ammo_per_attack


## A spell is a wand attack with the spell's own record.
func cast_spell(world: GridWorld, spell: int) -> bool:
	if spell_record(world, spell) == null:
		return false
	_spell = spell
	var target := player_target(world)
	var acted := player_attacks(world, target) if target >= 0 else player_attacks_empty(world)
	_spell = -1
	return acted


## In the hub, facing south down Gaya's lines of sight (column 11 from row 11,
## columns 10 and 12 from row 15).
static func aims_at_gaya(world: GridWorld) -> bool:
	var at := world.player_tile
	return world.level.id == "hub" and world.player_facing == GridDir.SOUTH \
			and (at.x == 11 and at.y >= 11 or at.x in [10, 12] and at.y >= 15)


## An empty cast lands on the face of whatever first stops a step
## straight ahead (wall, closed door, blocking thing), in tiles.
static func empty_landing(world: GridWorld) -> Vector2:
	return _landing_beyond(world, world.player_tile)


## The face of whatever first stops a step straight ahead from `from`.
static func _landing_beyond(world: GridWorld, from: Vector2i) -> Vector2:
	var step := GridDir.offset(world.player_facing)
	var tile := from
	for i in LevelData.SIZE:
		if not LevelData.in_bounds(tile + step) or not world.can_step(tile, tile + step):
			break
		tile += step
	var face := Vector2(tile) + Vector2(0.5, 0.5) + Vector2(step) * 0.5
	# A closed door's line runs through the middle of its tile: land on it.
	var door := world.door_at(tile + step) if LevelData.in_bounds(tile + step) else null
	if door != null and not world.is_door_open(door.id) and not world.walls.is_step_blocked(tile, tile + step):
		var across := door.segment.x == door.segment.z if step.x != 0 else door.segment.y == door.segment.w
		if across:
			return face + Vector2(step) * 0.5
	return face


func _spend_attack_ammo(world: GridWorld, record: AttackRecord) -> bool:
	if record.ammo_kind <= 0:
		return true
	if not can_afford(world, record):
		world.emit(WorldEvent.scripted(WorldEvent.Kind.ATTACK_REFUSED, world.player_tile, record.ammo_kind))
		return false
	world.inventory.take(AMMO_ITEM, record.ammo_kind, record.ammo_per_attack)
	return true


## Only a shot at no monster tells how few are left.
func _notice_low_ammo(world: GridWorld, record: AttackRecord) -> void:
	if record.ammo_kind <= 0 or record.ammo_per_attack <= 0:
		return
	var shots := world.inventory.count(AMMO_ITEM, record.ammo_kind) / record.ammo_per_attack
	if shots < LOW_AMMO_SHOTS:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, world.player_tile, LAST_SHOT_NOTICE + shots))


## `landing`: where the use lands, in tiles, carried in the event's
## target; a miss sets the event's detail to 1; a spell's class is in its frames.
func _weapon_used(world: GridWorld, landing: Vector2, breaks_target := false, missed := false) -> void:
	var weapon := world.player.weapon
	world.player.count_use(&"weapon_uses", weapon)
	if sounds != null:
		var cue: int = sounds.weapon_attacks.get(weapon, -1)
		if breaks_target:
			cue = sounds.weapon_breaks.get(weapon, cue)
		if _spell < 0: # a spell's sound starts before the cast
			_emit_sound(world, world.player_tile, cue)
	var used := WorldEvent.scripted(WorldEvent.Kind.WEAPON_USED, world.player_tile, weapon, 1 if missed else 0)
	used.target = Vector3(landing.x, landing.y, 0.0)
	if _spell >= 0:
		used.frames = PackedInt32Array([player_record(world).attack_class])
	world.emit(used)


## The original's quick drink: the large health potion when more is missing than
## the threshold, else the small one.
func drink(world: GridWorld) -> bool:
	var player := world.player
	if player.health >= player.max_health:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.HEALTH_FULL, world.player_tile, -1))
		return false
	if items == null:
		return false
	var potion := -1
	if player.max_health - player.health > items.quick_large_above and world.inventory.count(POTION_ITEM, 1) > 0:
		potion = 1
	elif world.inventory.count(POTION_ITEM, 0) > 0:
		potion = 0
	if potion < 0 or not items.potion_heal.has(potion):
		world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_POTIONS, world.player_tile, 0))
		return false
	return _drink(world, potion)


## Drinks potion `index`; when drunk, plays its sound.
func _drink(world: GridWorld, index: int) -> bool:
	if not OePotions.drink(world, items, index):
		return false
	world.player.count_use(&"potion_uses", index)
	if sounds != null:
		_emit_sound(world, world.player_tile, drink_sound(sounds, index))
	return true


static func drink_sound(cues: SoundCueData, index: int) -> int:
	if index >= 16:
		return cues.drink_ale
	return cues.drink_kit if index == OePotions.ARMOUR_KIT else cues.drink


## The inventory as item keys, in the original's bottom-screen menus: weapons,
## potions, drinks (the ales), rings, then the pouch (Armor Kit, Quest Log,
## gold, the armour worn).
func list_entries(world: GridWorld) -> Array[int]:
	var weapons: Array[int] = []
	for key in world.inventory.keys():
		if key >> 8 == WEAPON_ITEM:
			weapons.append(key)
	weapons.sort()
	var potions: Array[int] = []
	var drinks: Array[int] = []
	var pouch: Array[int] = []
	for index in OePotions.carried(world, items):
		if index == OePotions.ARMOUR_KIT:
			pouch.append(index)
		elif is_drink(index):
			drinks.append(index)
		else:
			potions.append(index)
	pouch.append_array([QUEST_LOG_ENTRY, GOLD_ENTRY])
	if items != null and OeItemRules.armour_tier(items, world.player.armour_tier) != null:
		pouch.append(LevelData.item_key(OeItemRules.ARMOUR, world.player.armour_tier))
	var entries: Array[int] = weapons
	for group: Array[int] in [potions, drinks, OeRings.owned(world, items), pouch]:
		entries.append_array(group)
	return entries


## The original's menu an inventory entry sits in.
func inventory_group(key: int) -> StringName:
	match key >> 8:
		WEAPON_ITEM:
			return &"Weapons"
		RING_ITEM:
			return &"Rings"
		POTION_ITEM:
			if key in [OePotions.ARMOUR_KIT, QUEST_LOG_ENTRY, GOLD_ENTRY]:
				return &"Pouch"
			return &"Drinks" if is_drink(key) else &"Potions"
	return &"Pouch"


## An ale: a potion whose effect is the ales' kind.
func is_drink(index: int) -> bool:
	if items == null:
		return false
	var effect: PackedInt32Array = items.potion_effects.get(index, PackedInt32Array())
	return not effect.is_empty() and effect[0] == OePotions.ALE


## The entry the list points at (a potion index or a ring's item key), -1 when empty.
func selected_potion(world: GridWorld) -> int:
	var carried := list_entries(world)
	if carried.is_empty():
		return -1
	return _selected if _selected in carried else carried[0]


func cycle_potion(world: GridWorld, step: int) -> void:
	var carried := list_entries(world)
	if carried.is_empty():
		return
	var at := carried.find(selected_potion(world))
	_selected = carried[posmod(at + step, carried.size())]
	world.emit(WorldEvent.scripted(WorldEvent.Kind.POTION_SELECTED, world.player_tile, _selected))


func drink_selected(world: GridWorld) -> bool:
	var index := selected_potion(world)
	if index < 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.NO_POTIONS, world.player_tile, 0))
		return false
	if index >> 8 == OeRings.RING_ITEM:
		# Wearing a ring takes no turn.
		if OeRings.wear(world, items, index & 0xFF) and sounds != null:
			_emit_sound(world, world.player_tile, sounds.ring_worn)
		return false
	if index >> 8 == WEAPON_ITEM:
		# Taking a weapon in hand, as the weapon key does (no turn).
		if index & 0xFF != world.player.weapon:
			world.player.weapon = index & 0xFF
			world.emit(WorldEvent.scripted(WorldEvent.Kind.WEAPON_CHANGED, world.player_tile, world.player.weapon))
		return false
	if index >> 8 != POTION_ITEM or index in [QUEST_LOG_ENTRY, GOLD_ENTRY]:
		return false # gold and the armour have no use; the view opens the quest log
	# Haste is drunk without ending the turn.
	return _drink(world, index) and index != OePotions.HASTE_POTION


func next_weapon(world: GridWorld) -> void:
	var carried: Array[int] = []
	for key in world.inventory.keys():
		if key >> 8 == WEAPON_ITEM:
			carried.append(key & 0xFF)
	if carried.is_empty():
		return
	var at := carried.find(world.player.weapon)
	world.player.weapon = carried[(at + 1) % carried.size()]
	world.emit(WorldEvent.scripted(WorldEvent.Kind.WEAPON_CHANGED, world.player_tile, world.player.weapon))


func monsters_act(world: GridWorld) -> void:
	# While hasted, every other turn only some bosses act.
	var hasted := OePotions.haste_turn(world.player)
	world.player.count_use(&"ring_turns", world.player.ring) # Status's favourite ring
	if OePotions.running(world.player, OePotions.ALE) or world.player.ring == DRUNK_RING:
		world.player.turns_drunk += 1
	if OePotions.tick(world.player): # once a turn
		world.emit(WorldEvent.scripted(WorldEvent.Kind.EFFECT_FADING, world.player_tile, 0))
	var troll := OePotions.troll_heal(world, items)
	if troll > 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.HEALED, world.player_tile, troll, -1))
	var poison := OePotions.poison_damage(world.player)
	if poison > 0 and items != null and items.poison != null:
		# After the countdown, past armour.
		world.emit(
			WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, world.player_tile, items.poison.damage_notice, poison)
		)
		world.hurt_player(poison, true)
	_recharge_wand(world)
	var regenerated := OeRings.regenerate(world, items) if world.player.is_alive() else 0
	if regenerated > 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.HEALED, world.player_tile, regenerated, -1))
	if not hasted and world.player.is_alive():
		for turn_tile in TURN_TILES:
			var bits := ScriptTrigger.USE_ANY | ScriptTrigger.facing(world.player_facing)
			world.scripts.run(world, turn_tile, bits, false)
	var attackers: Array = [] # [monster, attack record] chosen this turn
	for index in world.awake_monsters():
		if not world.player.is_alive():
			return
		if not world.is_living_monster(index):
			continue
		if hasted and _family(world, index) not in ACT_WHILE_HASTED:
			continue
		var monster := world.fighter(index)
		var tile := world.thing_tile(index)
		if tile.x < 0:
			continue
		var family := _family(world, index)
		var slam := monster.readied == SLAM_ATTACK
		monster.readied = 0
		if family == SLIME_FAMILY and _seek_corpse(world, index, tile):
			continue
		if not player_seen(world) and not sees_unseen(family, world.monster_flags(index)):
			OeMonsterMoves.wander(world, index, tile)
			continue
		var distance := _clear_line(world, tile, world.player_tile)
		if slam: # second turn: strike in reach, else stand down
			if distance >= 1 and distance <= SLAM_REACH and records.has(SLAM_ATTACK):
				attackers.append([index, records[SLAM_ATTACK]])
			else:
				world.emit(OeMonsterPoses.event(index, tile, OeMonsterPoses.at_rest()))
			continue
		var record := _attack_for(world, monster, distance)
		if record != null and record.number == SLAM_ATTACK and family in FRONT_FIRST and distance <= SLAM_REACH:
			monster.readied = SLAM_ATTACK
			world.emit(OeMonsterPoses.event(index, tile, OeMonsterPoses.readied()))
			world.emit(WorldEvent.scripted(WorldEvent.Kind.THING_MESSAGE, tile, SLAM_NOTICE, index))
		elif record != null and record.number == POUNCE_ATTACK and family in BEHIND_FIRST:
			_pounce(world, index, tile, record)
		elif record != null:
			attackers.append(
				[index, record, family in STEP_OFF_FAMILIES and world.monster_flags(index) & STAYS_ON_LINE_FLAG == 0]
			)
		else:
			_chase_and_arrive(world, index, tile, family, attackers)
	# Chosen attacks wait for every move; latest chosen first, one whose line is
	# now broken chases instead.
	for i in range(attackers.size() - 1, -1, -1):
		var index: int = attackers[i][0]
		var tile := world.thing_tile(index)
		if _clear_line(world, tile, world.player_tile) == 0:
			_chase(world, index, tile, _family(world, index))
			attackers.remove_at(i)
	for entry: Array in attackers:
		if not world.player.is_alive():
			return
		var index: int = entry[0]
		var record: AttackRecord = entry[1]
		var tile := world.thing_tile(index)
		_monster_attacks(world, index, tile, record, _clear_line(world, tile, world.player_tile))
		if entry.size() > 2 and entry[2] and world.is_living_monster(index):
			OeMonsterMoves.step_off(world, index, world.thing_tile(index))


## The wand slowly regains charge, more on later maps.
func _recharge_wand(world: GridWorld) -> void:
	var player := world.player
	if player.fought_turn >= 0 and player.turns - player.fought_turn >= FIGHT_TURNS:
		player.fought_turn = -1
		player.recharged_turn = player.turns
	var held := player.weapon in HELD_RECHARGE_WEAPONS
	if held and player.fought_turn >= 0:
		return
	if player.turns - player.recharged_turn < (HELD_RECHARGE_TURNS if held else RECHARGE_TURNS):
		return
	var gain := maxi(OeLevels.number_for(world.level.id), 0) / 2 + (2 if held else 1)
	if items != null and items.crystal != null:
		OeItemRules.add_charge(world, items.crystal, gain)
	player.recharged_turn = player.turns


## A slime may go for the nearest corpse in sight and eat it once on its tile.
## True when it did either (its turn is spent).
func _seek_corpse(world: GridWorld, index: int, tile: Vector2i) -> bool:
	var slime := world.fighter(index)
	var band := (
		3
		if slime.health < slime.max_health >> 2
		else (
			2
			if slime.health < slime.max_health >> 1
			else (1
				if slime.health < slime.max_health - (slime.max_health >> 2)
				else 0)
		)
	)
	if world.rng.randi_range(0, 255) > DEVOUR_CHANCE[band]:
		return false
	var at := Vector2(tile) + Vector2(0.5, 0.5)
	var nearest := DEVOUR_REACH_SQUARED
	var found: Array[int] = []
	for corpse in world.level.things.size():
		if not can_gib(world, corpse):
			continue
		var corpse_tile := world.thing_tile(corpse)
		var holder := world.blocker_at(corpse_tile)
		if holder != null and holder != world.level.things[index]:
			continue
		var to := Vector2(corpse_tile) + Vector2(0.5, 0.5)
		var distance := at.distance_squared_to(to)
		if distance > nearest or not world.sees(at, to):
			continue
		if distance < nearest:
			nearest = distance
			found = [corpse]
		elif found.size() < DEVOUR_CANDIDATES:
			found.append(corpse)
	if found.is_empty():
		return false
	var chosen := found[world.rng.randi_range(0, 255) % found.size()]
	if nearest >= 1.0:
		var step := OeMonsterMoves.path_step(world, tile, world.thing_tile(chosen))
		if step != Vector2i.ZERO:
			OeMonsterMoves.move(world, index, tile, step)
		return true
	gib(world, chosen, false)
	slime.defense = mini(slime.defense + DEVOUR_DEFENSE, MAX_STAT)
	slime.max_health = mini(slime.max_health + DEVOUR_MAX_HEALTH, MAX_MONSTER_HEALTH)
	slime.health = slime.max_health
	world.emit(WorldEvent.scripted(WorldEvent.Kind.THING_MESSAGE, tile, DEVOUR_NOTICE, index))
	return true


## False while the player is hidden from monsters (Invisibility).
func player_seen(world: GridWorld) -> bool:
	return items == null or items.invisibility <= 0 or not OePotions.running(world.player, items.invisibility)


## Bosses see a hidden player; family 17 only with monster flag 0x8.
static func sees_unseen(family: int, flags: int) -> bool:
	if family == SEES_WITH_FLAG_FAMILY:
		return flags & SEES_WITH_FLAG != 0
	return family >= FIRST_BOSS_FAMILY


## Of the family's two attacks, those whose range holds `distance` (0 = no clear
## straight line); with both, a roll above the family's value picks the second.
func _attack_for(world: GridWorld, monster: Fighter, distance: int) -> AttackRecord:
	if distance <= 0:
		return null
	var usable: Array[AttackRecord] = []
	for number in monster.attacks.slice(0, 2):
		var record: AttackRecord = records.get(number)
		if record != null and distance >= record.min_range and distance <= record.max_range:
			usable.append(record)
	if usable.size() == 2:
		return usable[1] if world.rng.randi_range(0, 255) > monster.attack_value else usable[0]
	return usable[0] if usable.size() == 1 else null


## Each of the record's strikes rolls and hurts on its own; one line shows the sum.
func _monster_attacks(
	world: GridWorld,
	index: int,
	tile: Vector2i,
	record: AttackRecord,
	distance: int,
	leaped := false,
) -> void:
	var monster := world.fighter(index)
	world.player.fought_turn = world.player.turns
	world.emit(
		OeMonsterPoses.event(index, tile, OeMonsterPoses.attack(record, monster.attacks, _family(world, index), leaped))
	)
	var outcome: Array[int] = [WorldEvent.AttackResult.MISS, 0]
	var strikes: Array[Array] = []
	for strike in maxi(record.strikes, 1):
		var rolled := resolve(world, record, monster, world.player, distance, false)
		if OePotions.avoid(world.player, items): # rolled, then avoided
			rolled = [WorldEvent.AttackResult.MISS, 0]
		strikes.append(rolled)
		outcome[0] = maxi(outcome[0], rolled[0])
	if sounds != null:
		var attack_cue: int = sounds.monster_attacks.get(_family(world, index), -1)
		_emit_sound(world, tile, attack_cue)
	if record.number == SLAM_ATTACK:
		var shake := WorldEvent.scripted(WorldEvent.Kind.SHAKE, tile, SLAM_SHAKE)
		shake.duration_ms = SLAM_SHAKE_MS
		world.emit(shake)
		var effect := WorldEvent.scripted(WorldEvent.Kind.EFFECT_SPRITE, tile, SLAM_EFFECT)
		effect.target = Vector3(tile.x + 0.5, tile.y + 0.5, 0)
		effect.duration_ms = EFFECT_MS
		world.emit(effect)
	var attacked := _attacked(tile, world.player_tile, -1, outcome)
	attacked.frames = PackedInt32Array([record.attack_class])
	world.emit(attacked)
	var damage := 0
	for rolled in strikes:
		if not world.player.is_alive():
			break
		var reduction := _player_protection(world.player, record) # armour may run out between strikes
		damage += rolled[1]
		outcome[1] += rolled[1] - mini(rolled[1], reduction)
		hurt_player(world, rolled[1], false, reduction)
	attacked.detail = outcome[1] # the one line shows the strikes' sum
	if sounds != null and outcome[1] > 0:
		_emit_sound(world, world.player_tile, sounds.player_hurt)
	if outcome[0] != WorldEvent.AttackResult.MISS and world.player.is_alive():
		_attack_effect(world, index, record, outcome[1])
		if damage > 0 and KNOCKBACK.has(record.number):
			var push: int = KNOCKBACK[record.number][0 if distance <= 1 else 1]
			if record.number == KNOCK_FAR_ATTACK and world.monster_flags(index) & KNOCK_FAR_FLAG:
				push = KNOCK_FAR_PUSH
			world.knock_player_back(tile, push)


func _player_protection(player: Fighter, record: AttackRecord) -> int:
	var tier := OeItemRules.armour_tier(items, player.armour_tier)
	if tier == null:
		return 1 if player.armour > 0 else 0
	var protection := tier.protection if player.armour > 0 else 0
	if player.armour_tier == 3 and record.number in [20, 26, 29, 30, 42]:
		protection >>= 1
	var defense := maxi(player.defense_now() - 20, 0) >> 2
	return (protection + defense) * record.protection_scale >> 8


## A hit by a poisoning attack (half the time) or a draining one.
func _attack_effect(world: GridWorld, index: int, record: AttackRecord, damage: int) -> void:
	if items == null or items.poison == null or items.remedy.is_empty():
		return
	var protection := items.remedy[0]
	var notice := -1
	if record.attack_class == items.poison.attack_class:
		if world.rng.randi_range(0, 1) == 0:
			return
		notice = OePotions.afflict(world.player, items.poison, protection)
	elif record.attack_class == items.drain.attack_class:
		notice = OePotions.afflict(world.player, items.drain, protection)
		if notice == items.drain.notice:
			_drain_feeds(world, index, damage)
	if notice >= 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, world.player_tile, notice))


## The drainer grows (up to its base accuracy + the limit) and heals by the damage.
func _drain_feeds(world: GridWorld, index: int, damage: int) -> void:
	var monster := world.fighter(index)
	var base := world.level.things[index].stats
	if base != null and monster.accuracy < base.accuracy + items.drain.grow_below:
		monster.defense = mini(monster.defense + items.drain.grow, 255)
		monster.strength = mini(monster.strength + items.drain.grow, 255)
		monster.accuracy = mini(monster.accuracy + items.drain.grow, 255)
	monster.health = mini(monster.health + damage, monster.max_health)


static func _emit_sound(world: GridWorld, at: Vector2i, cue: int) -> void:
	if cue >= 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, at, cue))


## Run to the tile beside the player on the monster's side, step by step in the
## same turn, then strike; stops if that tile is taken.
func _pounce(world: GridWorld, index: int, tile: Vector2i, record: AttackRecord) -> void:
	var beside := world.player_tile + (tile - world.player_tile).sign()
	var start := tile
	for i in record.max_range: # the line is clear, so this many steps suffice
		if tile == beside:
			break
		if world.blocker_at(beside) != null:
			return
		var step := OeMonsterMoves.path_step(world, tile, beside)
		if step == Vector2i.ZERO:
			return
		tile = OeMonsterMoves.move(world, index, tile, step, true)
	if tile == beside:
		_monster_attacks(world, index, tile, record, 1, tile != start)


## A chase step; a family that strikes on arrival then queues an attack in
## reach, or (stepping twice) chases once more and checks again.
func _chase_and_arrive(world: GridWorld, index: int, tile: Vector2i, family: int, attackers: Array) -> void:
	var fast := family == FAST_TIER_FAMILY and world.level.things[index].stats.tier == FAST_TIER
	var steps := 2 if family in STEP_TWICE or fast else 1
	for i in steps:
		if i > 0 and _on_queued_line(world, _chase_target, attackers):
			return
		var at := _chase(world, index, tile, family)
		if at == tile or not (family in STRIKE_ON_ARRIVAL or fast):
			return
		tile = at
		# By range alone, in whole-tile bands (a diagonal neighbour is 1); the line is checked when the attack
		# comes due.
		var off := world.player_tile - tile
		var band := mini(int(sqrt(off.x * off.x + off.y * off.y)), 15)
		var record := _attack_for(world, world.fighter(index), band)
		if record != null:
			attackers.append([index, record])
			return


## The second step is skipped when the first step's target, in the
## player's row or column, lies strictly between a queued attacker that shares
## its row or column and the player (the original's test, axis by axis).
func _on_queued_line(world: GridWorld, target: Vector2i, attackers: Array) -> bool:
	var player := world.player_tile
	if target.x != player.x and target.y != player.y:
		return false
	for entry: Array in attackers:
		if (entry[1] as AttackRecord).number in OFF_LINE_ATTACKS:
			continue
		var at := world.thing_tile(entry[0])
		if at.x != target.x and at.y != target.y:
			continue
		if at.x != player.x and target.x > mini(at.x, player.x) and target.x < maxi(at.x, player.x):
			return true
		if at.y != player.y and target.y > mini(at.y, player.y) and target.y < maxi(at.y, player.y):
			return true
	return false


static func _family(world: GridWorld, index: int) -> int:
	var stats := world.level.things[index].stats
	return stats.family if stats != null else -1


## Distance along a clear straight line from `from` to `to`, or 0.
static func _clear_line(world: GridWorld, from: Vector2i, to: Vector2i) -> int:
	var delta := to - from
	if delta.x != 0 and delta.y != 0:
		return 0
	var length := absi(delta.x) + absi(delta.y)
	if length == 0:
		return 0
	var step := delta / length
	var at := from
	for i in length:
		var next := at + step
		if next != to and not world.can_step(at, next):
			return 0
		if next == to and (world.walls.is_step_blocked(at, next) or world.level.is_solid(next)):
			return 0
		at = next
	return length


## A chase step (see OeMonsterMoves.chase_target); the target is kept
## for the second step's check. Returns the monster's tile after it.
func _chase(world: GridWorld, index: int, tile: Vector2i, family: int) -> Vector2i:
	_chase_target = OeMonsterMoves.chase_target(world, index, family)
	return OeMonsterMoves.step_toward(world, index, tile, _chase_target)


## The original's shared damage routine (blows, script damage, traps; not
## poison): a hit the player survives that takes their health into a lower
## band is announced.
static func hurt_player(world: GridWorld, damage: int, past_armour := false, reduction := -1) -> void:
	var before := _health_band(world.player)
	world.hurt_player(damage, past_armour, reduction)
	var after := _health_band(world.player)
	if after <= 0:
		return
	if before > NEAR_DEATH_BAND and after <= NEAR_DEATH_BAND:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, world.player_tile, NEAR_DEATH_NOTICE))
	elif before > LOW_HEALTH_BAND and after <= LOW_HEALTH_BAND:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, world.player_tile, LOW_HEALTH_NOTICE))


static func _health_band(player: Fighter) -> int:
	return player.health * 256 / player.max_health if player.max_health > 0 else 0


static func _attacked(from: Vector2i, to: Vector2i, target: int, outcome: Array[int]) -> WorldEvent:
	var event := WorldEvent.scripted(WorldEvent.Kind.ATTACKED, to, target, outcome[1])
	event.from_tile = from
	event.facing = outcome[0]
	return event
