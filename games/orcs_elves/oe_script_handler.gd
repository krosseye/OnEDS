class_name OeScriptHandler
extends ScriptHandler
## Orcs & Elves script events. Event numbers and argument layouts are from
## docs/formats/oe-map-scripts.md.

enum Op {
	GOTO = 1,
	HEAD_FRAME = 86,
	SET_MOOD = 88,
	REQUIRE_MOOD = 94,
	CODE = 10,
	NOTE = 40,
	NOTE_STATE = 115,
	CRYSTAL_HEAL = 83,
	AWARD_SECRET = 84,
	SHAKE = 29,
	TURN_PLAYER = 108,
	CHANGE_MAP = 2,
	TRIGGER = 3,
	GIVE_MAP = 9,
	MARK_TILE = 105,
	UNMARK_TILE = 110,
	MESSAGE = 4,
	SHOW = 7,
	DIALOG = 8,
	SET_STATE = 11,
	LOCK = 12,
	UNLOCK = 13,
	TOGGLE_LOCK = 14,
	OPEN_DOOR = 15,
	CLOSE_DOOR = 16,
	HIDE = 18,
	NEXT_STATE = 19,
	PREVIOUS_STATE = 20,
	FORCED_MESSAGE = 24,
	OPEN_STORE = 33,
	WAIT = 37,
	PLAY_SOUND = 42,
	WAND_CHAT = 44,
	WAKE_MONSTER = 45,
	NAME_ENTITY = 67,
	MONSTER_FLAGS = 69,
	MONSTER_STAT = 68,
	GIVE_ITEM = 26,
	TAKE_ITEM = 74,
	CHAT_BUBBLE = 61,
	THING_FRAME = 99,
	THING_SIZE = 82,
	CAMERA_TIME = 53,
	CAMERA_KEY = 54,
	START_CINEMATIC = 62,
	END_CINEMATIC = 63,
	RANDOM_STATE = 49,
	TRIGGER_NO_WAIT = 76,
	MOVE_BLOCK = 73,
	MOVE_BLOCK_97 = 97,
	MOVE_THING = 48,
	MOVE_THING_NO_WAIT = 75,
	MOVE_THING_TO_THING = 95,
	MOVE_THING_KEEP_OFFSET = 96,
	MOVE_THING_119 = 119,
	SHOW_ALSO = 103,
	SHOW_CORPSE = 80,
	RESET_COMMAND_INDEX = 100,
	FLAT_CHANGE = 46,
	SWITCH_ON = 50,
	SWITCH_OFF = 51,
	GLOBAL_FLOOR = 64,
	GLOBAL_CEILING = 65,
	BOBBING = 66,
	AMBIENT_SWITCH = 116,
	SLEEP_MONSTER = 71,
	SLEEP_ALL = 102,
	GALLERY_IMAGE = 117,
	ABORT_MOVE = 28,
	REQUIRE_ITEM = 38,
	REQUIRE_STAT = 23,
	SET_FLAG = 111,
	TRIGGER_IF = 112,
	FADE = 92,
	DAMAGE = 87,
	KNOCKBACK = 93,
	PARTICLES = 35,
	THING_PARTICLES = 101,
	CHANGE_SPRITE = 34,
	ANIM = 25,
	ACTIVATE_FIRE_PIT = 60,
	STEAL_GOLD = 85,
	RESPAWN_MONSTER = 109,
	ABORT_UNLESS_OPEN = 114,
	REQUIRE_ITEM_SPOKEN = 118,
}

## Map marker kinds: 1 marks the way on, 3 is an entity, not a marker.
const MARKER_WAY_ON := 1
const MARKER_ENTITY := 3

## The sound a switch command plays.
const SOUND_SWITCH := 228

## Require stat (op 23): the stat that is the player's drink level.
const STAT_DRINK_LEVEL := 7
## The dialogue style its failure line is shown in.
const STAT_FAILURE_STYLE := 6

## CodeStrings row of a script's damage notice, "%1 damage".
const DAMAGE_NOTICE := 196
## A wrong code's trap: damage past armour.
const TRAP_DAMAGE := 25
## Experience for a secret that is not the level's last.
const SECRET_EXPERIENCE := 5
## Notes the quest log holds.
const MAX_NOTES := 8

## Sprite frame of a monster's remains.
const CORPSE_FRAME := 8

## The sound of coins being stolen.
const SOUND_STEAL := 147
## Anim (op 25): the lightning effect, held before the player's eyes.
const ANIM_LIGHTNING := 237
const LIGHTNING_MS := 2000
## Respawn (op 109): the monster flags it clears, and the family that may share the tile.
const RESPAWN_CLEARS := 0x3200
const RESPAWN_SHARES_FAMILY := 14
## Categories abort-unless-open (op 114) looks past.
const OPEN_CATEGORIES: Array[ThingCategory.Kind] = [
	ThingCategory.Kind.UNDEFINED,
	ThingCategory.Kind.ITEM,
	ThingCategory.Kind.SEAL,
]

## Sounds the original plays when a door opens or closes.
const SOUND_DOOR_OPEN := 57
const SOUND_DOOR_CLOSE := 54
## Played when a spell is learnt.
const SOUND_NEW_SPELL := 220

## The player's eye height in 1/64 tile.
const PLAYER_EYE_Z := 36
## Camera yaw (1/1024 turn, 0 east turning towards north) by GridDir.
const FACING_YAW: Array[int] = [256, 0, 768, 512]

var crystal_rules: ItemRuleData.Crystal
var sounds: SoundCueData
var _last_op := -1


func _init(crystal: ItemRuleData.Crystal = null, sound_cues: SoundCueData = null) -> void:
	crystal_rules = crystal
	sounds = sound_cues


func execute(command: ScriptCommand, at: Vector2i, world: GridWorld) -> Result:
	var arg := command.arg
	var previous_op := _last_op
	_last_op = command.op
	match command.op:
		Op.OPEN_STORE:
			var rules := world.turn_rules as OeCombatRules
			if arg != 0 or rules == null or rules.items == null or rules.items.shop_offers.is_empty():
				return Result.NOT_RUN
			world.shop_open = true
			world.emit(WorldEvent.scripted(WorldEvent.Kind.SHOP_OPENED, at, 0))
			world.scripts.pause_until_acknowledged()
			return Result.PAUSE
		Op.OPEN_DOOR:
			if not world.open_door(arg, at):
				return Result.NOT_RUN
			world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, at, SOUND_DOOR_OPEN))
		Op.CLOSE_DOOR:
			if not world.close_door(arg, at):
				return Result.NOT_RUN
			world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, at, SOUND_DOOR_CLOSE))
		Op.MOVE_BLOCK, Op.MOVE_BLOCK_97:
			# Source x 15–19, y 10–14; destination x 5–9, y 0–4; duration 20–31.
			var from := Vector2i((arg >> 15) & 0x1F, (arg >> 10) & 0x1F)
			var to := Vector2i((arg >> 5) & 0x1F, arg & 0x1F)
			var noticed := _hears_block(world, from) or _hears_block(world, to)
			var hold := GridWorld.SlideHold.NONE
			if command.op == Op.MOVE_BLOCK:
				hold = GridWorld.SlideHold.PLAYER if noticed else GridWorld.SlideHold.TURN_END
			if (
				world.move_block(from, to, (arg >> 20) * 100, at, hold)
				and noticed and sounds != null and sounds.block_slide >= 0
			):
				world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, from, sounds.block_slide))
		Op.CHANGE_MAP:
			# Bits 0–7 level, 8–17 tile, 18–19 direction, 29 fade, 31 completion.
			var number := arg & 0xFF
			if OeLevels.id_for(number).is_empty():
				return Result.NOT_RUN
			var tile := (arg >> 8) & 0x3FF
			var event := WorldEvent.scripted(
				WorldEvent.Kind.LEVEL_CHANGE,
				at,
				number,
				WorldEvent.LevelChange.FADE if arg & (1 << 29) else 0,
			)
			if arg & (1 << 31):
				event.detail |= WorldEvent.LevelChange.COMPLETE
			event.to_tile = Vector2i(tile % LevelData.SIZE, tile / LevelData.SIZE)
			event.facing = OeLevels.DIRECTIONS[(arg >> 18) & 0x3]
			world.emit(event)
			return Result.STOP
		Op.GOTO:
			# Bits 0–7 x, 8–15 y, 16–25 direction as change-map's (0xFF: keep;
			# 4–7 are diagonals, kept as they are).
			var direction := (arg >> 16) & 0x3FF
			world.place_player(
				Vector2i(arg & 0xFF, (arg >> 8) & 0xFF),
				OeLevels.DIRECTIONS[direction] if direction < 4 else -1,
			)
			if direction < 4:
				world.run_facing_script()
			return Result.DONE
		Op.HEAD_FRAME:
			# Bits 0–7 x, 8–15 y: the furniture there takes body frame bits 16–23.
			var tile := Vector2i(arg & 0xFF, (arg >> 8) & 0xFF)
			for index in world.level.things.size():
				var thing := world.level.things[index]
				if thing.category == ThingCategory.Kind.FURNITURE and Vector2i(thing.position.floor()) == tile:
					world.emit(WorldEvent.scripted(WorldEvent.Kind.THING_FRAME, at, index, (arg >> 16) & 0xFF))
					return Result.DONE
			return Result.NOT_RUN
		Op.SET_MOOD:
			if arg < 0 or arg > 0xFF:
				return Result.NOT_RUN
			world.player.dragon_mood = arg
			world.emit(WorldEvent.scripted(WorldEvent.Kind.MOOD_CHANGED, at, arg))
		Op.REQUIRE_MOOD:
			# Runs on while the mood is within [bits 16–23, bits 24–31]; else shows
			# message bits 0–15 (0: none) and stops the run.
			var mood := world.player.dragon_mood
			if mood >= (arg >> 16) & 0xFF and mood <= (arg >> 24) & 0xFF:
				return Result.DONE
			if arg & 0xFFFF != 0:
				world.emit(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, at, arg & 0xFFFF))
			return Result.STOP
		Op.CODE:
			# Bits 0–15: the string holding the code, digits 1–4.
			var number := arg & 0xFFFF
			if number >= world.level.strings.size() or world.level.strings[number].is_empty():
				return Result.NOT_RUN
			world.open_code_prompt(world.level.strings[number])
			world.scripts.pause_until_acknowledged()
			return Result.PAUSE
		Op.NOTE:
			# Bits 0–15: the note's string; the log holds 8.
			var number := arg & 0xFFFF
			if world.player.note_ids.size() >= MAX_NOTES or number >= world.level.strings.size():
				return Result.NOT_RUN
			world.player.note_ids.append(number)
			world.player.notes.append(world.level.strings[number])
			world.emit(WorldEvent.scripted(WorldEvent.Kind.NOTE_ADDED, at, number))
		Op.NOTE_STATE:
			# Bits 0–15 a note's string, bits 16–23 1: done; 0 clears.
			var index := world.player.note_ids.find(arg & 0xFFFF)
			if index >= 0:
				match byte(arg, 2):
					1:
						world.player.notes_done |= 1 << index
					0:
						world.player.notes_done &= ~(1 << index)
					_:
						return Result.NOT_RUN # 2: a second mark, meaning unknown
		Op.GALLERY_IMAGE:
			# Unlocks image arg − 1 and makes it the one the gallery opens on.
			if arg < 1 or arg > 31:
				return Result.NOT_RUN
			world.player.gallery |= 1 << (arg - 1)
			world.player.gallery_page = arg - 1
		Op.CRYSTAL_HEAL:
			if crystal_rules == null:
				return Result.NOT_RUN
			_use_crystal(world, at)
		Op.TURN_PLAYER:
			# Change-map's directions; 4–7 (diagonals) are not supported.
			if arg < 0 or arg > 3:
				return Result.NOT_RUN
			var turned := OeLevels.DIRECTIONS[arg] != world.player_facing
			world.place_player(world.player_tile, OeLevels.DIRECTIONS[arg])
			if turned:
				world.run_facing_script()
		Op.AWARD_SECRET:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.SECRET_FOUND, at, 0))
			if sounds != null:
				for cue in sounds.secret_discovery:
					if cue >= 0:
						world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, at, cue))
			_reward_secret(world, at)
		Op.SHAKE:
			# Bits 0–11 milliseconds; 12–23 and 24–31 passed on, meaning unknown.
			var event := WorldEvent.scripted(WorldEvent.Kind.SHAKE, at, (arg >> 12) & 0xFFF)
			event.duration_ms = arg & 0xFFF
			world.emit(event)
		Op.WAKE_MONSTER:
			return Result.DONE if world.wake_monster(arg, at) else Result.NOT_RUN
		Op.SLEEP_MONSTER:
			# Only an awake monster.
			if not world.is_awake(arg & 0x3FF):
				return Result.NOT_RUN
			world.sleep_monster(arg & 0x3FF)
		Op.SLEEP_ALL:
			for index in world.awake_monsters():
				world.sleep_monster(index)
		Op.SHOW_CORPSE:
			# The argument is a thing number.
			return Result.DONE if world.lay_corpse(arg, at) else Result.NOT_RUN
		Op.MONSTER_FLAGS:
			var index := arg & 0x3FF
			var value := (arg >> 10) & 0xFFFF
			match arg >> 26:
				1:
					world.set_monster_flags(index, world.monster_flags(index) | value)
				2:
					world.set_monster_flags(index, world.monster_flags(index) & ~value)
				_:
					world.set_monster_flags(index, value)
		Op.MONSTER_STAT:
			# Thing 21–30, stat 17–20, value 0–15; stat 0 is health.
			var index := (arg >> 21) & 0x3FF
			var stat := (arg >> 17) & 0xF
			var value := arg & 0xFFFF
			world.set_monster_stat(index, stat, value if stat == 0 else mini(value, 255))
		Op.GIVE_ITEM, Op.TAKE_ITEM:
			# Item subtype 0–7, parameter 8–15, count 16–23.
			var kind := byte(arg, 0)
			var parameter := byte(arg, 1)
			var amount := byte(arg, 2)
			var item := Inventory.key(kind, parameter)
			if command.op == Op.GIVE_ITEM:
				var rules := world.turn_rules as OeCombatRules
				OeItemRules.give(world, rules.items if rules != null else null, kind, parameter, amount)
				world.emit(WorldEvent.scripted(WorldEvent.Kind.ITEM_GIVEN, at, item, amount))
				if kind == OeItemRules.WAND_SPELL and amount != OeItemRules.SPELL_PAGE_COUNT:
					world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, at, SOUND_NEW_SPELL))
			else:
				var removed := world.inventory.take(kind, parameter, amount)
				world.emit(WorldEvent.scripted(WorldEvent.Kind.ITEM_TAKEN, at, item, removed))
		Op.NAME_ENTITY:
			var target := (arg >> 16) & 0x7FFF
			if arg & 0x80000000:
				var tile := Vector2i((arg >> 16) & 0x1F, (arg >> 21) & 0x1F)
				target = world.thing_at(tile)
				var door := world.door_at(tile)
				if target < 0 and door != null:
					world.name_door(door, arg & 0xFFFF)
			world.name_thing(target, arg & 0xFFFF, at)
		Op.CHAT_BUBBLE:
			var kind := byte(arg, 2)
			if kind > 1:
				world.emit(WorldEvent.scripted(WorldEvent.Kind.UNSUPPORTED_SCRIPT, at, command.op, arg))
			else:
				world.emit(WorldEvent.scripted(WorldEvent.Kind.CHAT_BUBBLE, at, arg & 0xFFFF, kind))
		Op.THING_FRAME:
			var frame := byte(arg, 2)
			world.emit(
				WorldEvent.scripted(WorldEvent.Kind.THING_FRAME, at, arg & 0xFFFF, -1 if frame == 0xFF else frame & 0xF)
			)
		Op.THING_SIZE:
			# Bits 16–31 the thing, 8–15 the size byte (64 = normal), 0–7 tenths of a second.
			var resize := WorldEvent.scripted(WorldEvent.Kind.THING_SIZE, at, arg >> 16, byte(arg, 1))
			resize.duration_ms = (arg & 0xFF) * 100
			world.emit(resize)
		Op.WAND_CHAT:
			if not world.cinematic:
				world.emit(WorldEvent.scripted(WorldEvent.Kind.WAND_CHAT, at, arg & 0xFFFF))
		Op.PLAY_SOUND:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, at, arg & 0xFFFF))
		Op.FLAT_CHANGE:
			# Bits 0–7 channel; only channel 0, the water, is shown.
			if byte(arg, 0) == 0:
				world.set_water(byte(arg, 1), (arg >> 16) & 0xFFFF, at)
		Op.BOBBING:
			world.set_water_bobbing(arg == 1, at)
		Op.AMBIENT_SWITCH:
			world.set_ambient(byte(arg, 0), arg & 0x10000 != 0, at)
		Op.GLOBAL_FLOOR, Op.GLOBAL_CEILING:
			pass # flags whose effect is not known
		Op.SWITCH_ON, Op.SWITCH_OFF:
			var on := command.op == Op.SWITCH_ON
			world.switch_levers(Vector2i(byte(arg, 0), byte(arg, 1)), 2 if on else 1, on, at)
			world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, at, SOUND_SWITCH))
		Op.LOCK:
			world.set_door_locked(arg, true)
		Op.UNLOCK:
			world.set_door_locked(arg, false)
		Op.TOGGLE_LOCK:
			world.set_door_locked(arg, not world.is_door_locked(arg))
		Op.SET_STATE:
			world.scripts.set_state(tile_of(arg), byte(arg, 2))
		Op.NEXT_STATE:
			var tile := tile_of(arg)
			world.scripts.set_state(tile, world.scripts.state_of(tile) + 1)
		Op.PREVIOUS_STATE:
			var tile := tile_of(arg)
			world.scripts.set_state(tile, world.scripts.state_of(tile) - 1)
		Op.RANDOM_STATE:
			var low := byte(arg, 2)
			var high := maxi(byte(arg, 3), low)
			world.scripts.set_state(tile_of(arg), world.rng.randi_range(low, high))
		Op.TRIGGER:
			world.trigger(_trigger_target(arg, world))
		Op.TRIGGER_NO_WAIT:
			world.trigger_detached(_trigger_target(arg, world))
		Op.TRIGGER_IF:
			# Bits 0–15 the tile; runs when flag bit 16–20 is set (bit 21 on) or clear (off).
			var flag_set := world.player.story_flags & (1 << ((arg >> 16) & 0x1F)) != 0
			if flag_set == bool((arg >> 21) & 1):
				world.trigger(tile_of(arg))
		Op.SET_FLAG:
			# Bits 0–4 the flag; any higher bit sets it, none clears it.
			if arg >> 5:
				world.player.story_flags |= 1 << (arg & 0x1F)
			else:
				world.player.story_flags &= ~(1 << (arg & 0x1F))
		Op.FADE:
			# Bits 0–15 ms; bit 31 in from black (else out to black), bit 30 black stays after.
			var fade := WorldEvent.scripted(WorldEvent.Kind.BLACKOUT, at, (arg >> 31) & 1, (arg >> 30) & 1)
			fade.duration_ms = arg & 0xFFFF
			world.emit(fade)
		Op.DAMAGE:
			# Bits 16–31 the target (0xFFFF the player); bits 0–7 damage with its "N damage"
			# notice, then bits 8–15 more health taken silently; both past armour.
			if (arg >> 16) & 0xFFFF != 0xFFFF:
				world.emit(WorldEvent.scripted(WorldEvent.Kind.UNSUPPORTED_SCRIPT, at, command.op, arg))
			else:
				world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, at, DAMAGE_NOTICE, arg & 0xFF))
				OeCombatRules.hurt_player(world, (arg & 0xFF) + byte(arg, 1), true)
		Op.KNOCKBACK:
			# The player is pushed bits 16–23 tiles away from tile (bits 0–7, 8–15) on each axis.
			world.knock_player_back(tile_of(arg), byte(arg, 2))
		Op.PARTICLES:
			# Bits 0–4 emitter, 5–9 colour, 10–14 tiles ahead of the player, 15–22 height (0xFF: eye).
			var step := Vector2(GridDir.offset(world.player_facing)) * ((arg >> 10) & 0x1F)
			var ahead := Vector2(world.player_tile) + Vector2(0.5, 0.5) + step
			var height := (arg >> 15) & 0xFF
			_particles(
				world,
				at,
				arg & 0x1F,
				(arg >> 5) & 0x1F,
				Vector3(ahead.x, ahead.y, PLAYER_EYE_Z if height == 0xFF else height),
			)
		Op.THING_PARTICLES:
			# Bits 0–9 thing, 10–14 emitter, 15–19 colour.
			var thing := arg & 0x3FF
			if thing < world.level.things.size():
				_particles(world, at, (arg >> 10) & 0x1F, (arg >> 15) & 0x1F, world.thing_position(thing))
		Op.ABORT_MOVE:
			world.abort_move()
		Op.REQUIRE_ITEM, Op.REQUIRE_ITEM_SPOKEN:
			return _require_item(command.op, arg, at, world)
		Op.CHANGE_SPRITE:
			pass # skips monsters; its only two uses name a tile that holds just one
		Op.ANIM:
			# Bits 0–9 the tile, 10–17 the effect, 18–25 offsets; the lightning ignores the place.
			if (arg >> 10) & 0xFF == ANIM_LIGHTNING:
				var lightning := WorldEvent.scripted(WorldEvent.Kind.LIGHTNING, at, 0)
				lightning.duration_ms = LIGHTNING_MS
				world.emit(lightning)
			else:
				# shortcut: effects placed on a tile are not shown; needed from m04 on
				world.emit(WorldEvent.scripted(WorldEvent.Kind.UNSUPPORTED_SCRIPT, at, command.op, arg))
		Op.ACTIVATE_FIRE_PIT:
			# Bits 0–7 the map whose hub portal is lit (bit 8 on) or put out.
			if arg & 0x100:
				world.player.portals_used |= 1 << byte(arg, 0)
			else:
				world.player.portals_used &= ~(1 << byte(arg, 0))
		Op.STEAL_GOLD:
			_steal_gold(arg, at, world)
		Op.RESPAWN_MONSTER:
			return _respawn_monster(arg, at, world)
		Op.ABORT_UNLESS_OPEN:
			if arg & 0x40000:
				# shortcut: bit 18's other test is not decoded; only the bug map uses it
				world.emit(WorldEvent.scripted(WorldEvent.Kind.UNSUPPORTED_SCRIPT, at, command.op, arg))
				return Result.DONE
			# Bits 0–4 x, 5–9 y.
			var tile := _tile_from_index(arg & 0x3FF)
			if tile == world.player_tile:
				return Result.STOP
			for index: int in _standing_on(world, tile):
				if world.level.things[index].category not in OPEN_CATEGORIES:
					return Result.STOP
		Op.REQUIRE_STAT:
			# Bits 0–7 the stat, 8–15 the bound (bit 15 on: at least bits 8–14, else at
			# most), 16–31 a line shown as dialogue style 6 on failure (0: none); then stops.
			if byte(arg, 0) != STAT_DRINK_LEVEL:
				# shortcut: stats 0, 5 and 6 read other player fields, not decoded; unused before m04
				world.emit(WorldEvent.scripted(WorldEvent.Kind.UNSUPPORTED_SCRIPT, at, command.op, arg))
				return Result.DONE
			var bound := byte(arg, 1) & 0x7F
			var level := world.player.drink_level
			if (level >= bound) if byte(arg, 1) & 0x80 else (level <= bound):
				return Result.DONE
			if arg >> 16 != 0:
				world.emit(WorldEvent.scripted(WorldEvent.Kind.DIALOG, at, arg >> 16, STAT_FAILURE_STYLE))
			return Result.STOP
		Op.MESSAGE, Op.FORCED_MESSAGE:
			var forced := WorldEvent.FORCED_MESSAGE if command.op == Op.FORCED_MESSAGE else 0
			world.emit(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, at, arg & 0xFFFF, byte(arg, 2) | forced))
		Op.DIALOG:
			var unlock := WorldEvent.GALLERY_UNLOCK if previous_op == Op.GALLERY_IMAGE else 0
			world.emit(WorldEvent.scripted(WorldEvent.Kind.DIALOG, at, (arg >> 16) & 0xFFFF, byte(arg, 0) | unlock))
			world.scripts.pause_until_acknowledged()
			return Result.PAUSE
		Op.SHOW, Op.SHOW_ALSO:
			world.set_thing_hidden(arg & 0xFFFF, false, at)
		Op.HIDE:
			world.set_thing_hidden(arg & 0xFFFF, true, at)
		Op.WAIT:
			world.scripts.pause_for(world, arg)
			return Result.PAUSE
		Op.MOVE_THING, Op.MOVE_THING_NO_WAIT, Op.MOVE_THING_TO_THING, Op.MOVE_THING_KEEP_OFFSET, Op.MOVE_THING_119:
			return _move_thing(command.op, arg, at, world)
		Op.MARK_TILE, Op.UNMARK_TILE:
			# Kind 3 places a spare entity instead, not a map marker.
			var kind := (arg >> 16) & 0x3
			if kind == MARKER_ENTITY:
				pass # shortcut: kind 3's spare entity is not modelled, add it once its use is known
			elif command.op == Op.MARK_TILE:
				world.set_map_marker(_tile_from_index(arg & 0x3FF), kind, at)
			else:
				world.clear_map_marker(_tile_from_index(arg & 0x3FF), kind, at)
		Op.GIVE_MAP:
			# Bytes from the top: x, y, width, height; reveals way-on markers.
			world.give_map(
				Rect2i((arg >> 24) & 0xFF, (arg >> 16) & 0xFF, (arg >> 8) & 0xFF, arg & 0xFF),
				MARKER_WAY_ON,
				at,
			)
		Op.START_CINEMATIC:
			world.set_cinematic(true, at)
		Op.END_CINEMATIC:
			world.set_cinematic(false, at)
		Op.CAMERA_TIME:
			pass
		Op.CAMERA_KEY:
			return _camera_key(arg, at, world)
		Op.RESET_COMMAND_INDEX:
			return Result.RESTART
		_:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.UNSUPPORTED_SCRIPT, at, command.op, arg))
	return Result.DONE


## Approximate the original's recently visible BSP leaves. A block in an
## adjacent tile ahead stays audible as it turns a corner.
static func _hears_block(world: GridWorld, tile: Vector2i) -> bool:
	var ahead := Vector2(GridDir.offset(world.player_facing))
	var offset := Vector2(tile - world.player_tile)
	if offset.length_squared() <= 2.0 and ahead.dot(offset) > 0.0:
		return true
	var eye := Vector2(world.player_tile) + Vector2(0.5, 0.5)
	var half_angle := OeCombatRules.view_half_angle(world.level)
	for x: float in [0.0, 0.5, 1.0]:
		for y: float in [0.0, 0.5, 1.0]:
			var point := Vector2(tile) + Vector2(x, y)
			if absf(ahead.angle_to(point - eye)) <= half_angle and world.player_sees(point):
				return true
	return false


## The hub's crystal fills the wand to capacity on each use.
func _use_crystal(world: GridWorld, at: Vector2i) -> void:
	var current_charge := world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE)
	var in_refill_map := OeLevels.number_for(world.level.id) == crystal_rules.refill_map
	var capacity := crystal_rules.charge_capacity
	var new_charge := capacity if in_refill_map else mini(capacity, current_charge + crystal_rules.charge)
	var gained_charge := maxi(new_charge - current_charge, 0)
	world.inventory.add(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE, gained_charge)
	var gained_health := world.heal_player(crystal_rules.health)
	if gained_health > 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, at, crystal_rules.heal_notice, gained_health))
	if gained_health > 0 or gained_charge > 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, at, crystal_rules.sound, 1))
	else:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_MESSAGE, at, crystal_rules.full_notice))


## Every rune sounds; the last also starts the right or wrong code's sound,
## which plays through the wait.
func code_symbol(world: GridWorld, entered: String, code: String) -> void:
	if sounds == null:
		return
	_sound(world, sounds.rune_symbol)
	if entered.length() == code.length():
		_sound(world, sounds.code_right if entered == code else sounds.code_wrong)


func code_wait_ms(_world: GridWorld, entered: String, code: String) -> int:
	if sounds == null:
		return 0
	return maxi(sounds.code_right_ms if entered == code else sounds.code_wrong_ms, 0)


func _sound(world: GridWorld, cue: int) -> void:
	if cue >= 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, world.player_tile, cue))


## A right code says so and resumes the door's script; a wrong one
## springs the trap and drops it; a cancelled prompt just drops it.
func code_finished(world: GridWorld, entered: String, code: String) -> void:
	if not entered.is_empty():
		world.emit(WorldEvent.scripted(WorldEvent.Kind.CODE_RESULT, world.player_tile, 0, 1 if entered == code else 0))
		if entered != code:
			if sounds != null:
				_sound(world, sounds.player_hurt) # the trap's blow
			OeCombatRules.hurt_player(world, TRAP_DAMAGE, true)
	super(world, entered, code)


## The level's secrets found (spent award-secret commands) and in all.
static func secret_counts(world: GridWorld) -> Vector2i:
	var counts := Vector2i.ZERO
	for script in world.level.scripts:
		for i in script.commands.size():
			if script.commands[i].op == Op.AWARD_SECRET:
				counts.y += 1
				if world.scripts.was_spent(script.tile, i):
					counts.x += 1
	return counts


## Monsters killed and in all: things that are monsters, less flag 0x80 and
## corpses placed by spent set-up commands. A counted family 19 boss leaves out
## the three things after it (its summons).
static func monster_counts(world: GridWorld) -> Vector2i:
	var corpses: Dictionary[int, bool] = { }
	for script in world.level.scripts:
		for i in script.commands.size():
			var command := script.commands[i]
			if command.op == Op.SHOW_CORPSE and world.scripts.was_spent(script.tile, i):
				corpses[command.arg] = true
	var counts := Vector2i.ZERO
	var index := 0
	while index < world.level.things.size():
		if world.is_monster(index) and not corpses.has(index) and world.monster_flags(index) & 0x80 == 0:
			counts.y += 1
			if not world.fighter(index).is_alive():
				counts.x += 1
			var stats := world.level.things[index].stats
			if stats != null and stats.family == OeCombatRules.MULTIPART_BOSS_FAMILY:
				index += 3
		index += 1
	return counts


## 5 experience, or the map's bonus for its last secret.
static func _reward_secret(world: GridWorld, at: Vector2i) -> void:
	var counts := secret_counts(world)
	var map := OeLevels.number_for(world.level.id)
	var player := world.player
	if map >= 0 and counts.x + 1 == counts.y and player.secrets_cleared & (1 << map) == 0:
		var bonus := (OeCombatRules.threshold(player.level) - OeCombatRules.threshold(player.level - 1)) >> 4
		player.secrets_cleared |= 1 << map
		world.emit(WorldEvent.scripted(WorldEvent.Kind.SECRETS_CLEARED, at, bonus))
		OeCombatRules.gain_experience(world, bonus)
	else:
		OeCombatRules.gain_experience(world, SECRET_EXPERIENCE)


## Bits 0–7 kind, 8–15 item, 16–23 count (bit 16 on: at least bits 17–23, off:
## at most), 24–31 a line shown on failure (0: none): a message, or dialogue
## style 6 for op 118. Owned-bit kinds need the item, or with "at most 0" need
## it not held. Fails like require mood (STOP).
static func _require_item(op: int, arg: int, at: Vector2i, world: GridWorld) -> Result:
	var kind := byte(arg, 0)
	var counted := byte(arg, 2)
	var at_least := counted & 1 != 0
	var bound := counted >> 1
	var held := world.inventory.count(kind, byte(arg, 1))
	match kind:
		0, 3:
			pass
		1, 2, 8, 11:
			at_least = at_least or bound > 0
			bound = 1 if at_least else 0
		_: # shortcut: kinds 4 and 7 test other fields, not decoded; no map uses them
			world.emit(WorldEvent.scripted(WorldEvent.Kind.UNSUPPORTED_SCRIPT, at, op, arg))
			return Result.DONE
	if (held >= bound) if at_least else (held <= bound):
		return Result.DONE
	if byte(arg, 3) != 0:
		if op == Op.REQUIRE_ITEM_SPOKEN:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.DIALOG, at, byte(arg, 3), STAT_FAILURE_STYLE))
		else:
			world.emit(WorldEvent.scripted(WorldEvent.Kind.MESSAGE, at, byte(arg, 3)))
	return Result.STOP


## Up to bits 0–15 coins go from the player to the level's stolen gold; bits
## 16–31 the line that says so (negative: none).
static func _steal_gold(arg: int, at: Vector2i, world: GridWorld) -> void:
	var taken := mini(arg & 0xFFFF, world.player.gold)
	if taken <= 0:
		return
	world.player.gold -= taken
	world.player.gold_found -= taken
	world.stolen_gold += taken
	if arg & 0x80000000 == 0:
		world.emit(WorldEvent.scripted(WorldEvent.Kind.GOLD_STOLEN, at, (arg >> 16) & 0xFFFF, taken))
	world.emit(WorldEvent.scripted(WorldEvent.Kind.SOUND, at, SOUND_STEAL))


## Bits 0–9 a dead monster, 10–14 x, 15–19 y where it stands again; bit 20 wakes
## it, bit 21 stops the run when it cannot.
static func _respawn_monster(arg: int, at: Vector2i, world: GridWorld) -> Result:
	var index := arg & 0x3FF
	if not world.is_monster(index):
		return Result.NOT_RUN
	var tile := _tile_from_index((arg >> 10) & 0x3FF)
	var taken := tile == world.player_tile
	for other: int in _standing_on(world, tile):
		var thing := world.level.things[other]
		if (
			thing.category == ThingCategory.Kind.BREAKABLE
			or (thing.category == ThingCategory.Kind.MONSTER and thing.stats.family != RESPAWN_SHARES_FAMILY)
		):
			taken = true
	if taken or world.fighter(index).is_alive():
		return Result.STOP if arg & (1 << 21) else Result.DONE
	world.respawn_monster(index, tile, at)
	world.set_monster_flags(index, world.monster_flags(index) & ~RESPAWN_CLEARS)
	if arg & (1 << 20):
		world.wake_monster(index, at)
	return Result.DONE


## Shown things centred on `tile`, corpses left out.
static func _standing_on(world: GridWorld, tile: Vector2i) -> Array[int]:
	var found: Array[int] = []
	for index in world.level.things.size():
		if (
			world.thing_tile(index) == tile and not world.is_thing_hidden(index)
			and (not world.is_monster(index) or world.is_living_monster(index))
		):
			found.append(index)
	return found


static func _particles(world: GridWorld, at: Vector2i, emitter: int, colour: int, where: Vector3) -> void:
	var event := WorldEvent.scripted(WorldEvent.Kind.PARTICLES, at, emitter, colour)
	event.target = where
	world.emit(event)


## A tile named by an argument: x in bits 0–7, y in bits 8–15.
static func tile_of(arg: int) -> Vector2i:
	return Vector2i(byte(arg, 0), byte(arg, 1))


static func byte(value: int, index: int) -> int:
	return (value >> (8 * index)) & 0xFF


## Trigger target; with bit 31 set, a random tile in the rectangle from
## (bits 0–7, 8–15) to (bits 16–23, 24–31).
static func _trigger_target(arg: int, world: GridWorld) -> Vector2i:
	if arg & 0x80000000 == 0:
		return tile_of(arg)
	var low := tile_of(arg)
	var high := Vector2i(byte(arg, 2), byte(arg, 3) & 0x7F)
	return Vector2i(
		world.rng.randi_range(low.x, maxi(low.x, high.x)),
		world.rng.randi_range(low.y, maxi(low.y, high.y)),
	)


## Move-thing ops: argument layout in docs/formats/oe-map-scripts.md.
static func _move_thing(op: int, arg: int, at: Vector2i, world: GridWorld) -> Result:
	var index := (arg >> 7) & 0x3FF
	var duration := (arg & 0x7F) * 100
	var target: Vector3
	if op == Op.MOVE_THING_TO_THING:
		target = world.thing_position((arg >> 17) & 0x3FF)
	else:
		var now := world.thing_position(index)
		var offset := Vector2(0.5, 0.5)
		if op == Op.MOVE_THING_KEEP_OFFSET:
			offset = Vector2(now.x, now.y) - Vector2(now.x, now.y).floor()
		var tile := Vector2((arg >> 17) & 0x1F, (arg >> 22) & 0x1F)
		target = Vector3(tile.x + offset.x, tile.y + offset.y, ((arg >> 27) & 0x1F) * 8 - 32)
	world.move_thing(index, target, duration, at)
	if op == Op.MOVE_THING_NO_WAIT or duration == 0:
		return Result.DONE
	world.scripts.pause_for(world, duration)
	return Result.PAUSE


## Key byte k plays segment k − 1 → k of the path.
static func _camera_key(arg: int, at: Vector2i, world: GridWorld) -> Result:
	var key := byte(arg, 1)
	var number := byte(arg, 0)
	if key == 0 or key >= 128 or number >= world.level.camera_paths.size():
		return Result.DONE
	var path := world.level.camera_paths[number]
	var start := key - 1
	if start >= path.size():
		return Result.DONE
	if start == 0:
		_copy_player_into(path, world)
	var event := WorldEvent.scripted(WorldEvent.Kind.CAMERA_SEGMENT, at, number, start)
	event.duration_ms = path.times_ms[start]
	world.emit(event)
	world.scripts.pause_for(world, path.times_ms[start])
	return Result.PAUSE


static func _copy_player_into(path: CameraPath, world: GridWorld) -> void:
	var eye := Vector3(world.player_tile.x * 64 + 32, world.player_tile.y * 64 + 32, PLAYER_EYE_Z)
	for i in path.size():
		var flags := path.copy_flags[i]
		var p := path.positions[i]
		path.positions[i] = Vector3(
			eye.x if flags & 1 else p.x,
			eye.y if flags & 2 else p.y,
			eye.z if flags & 4 else p.z,
		)
		if flags & 8:
			var angle := path.angles[i]
			angle.y = FACING_YAW[world.player_facing]
			path.angles[i] = angle


static func _tile_from_index(index: int) -> Vector2i:
	return Vector2i(index % LevelData.SIZE, index / LevelData.SIZE)
