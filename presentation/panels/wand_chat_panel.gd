extends Label
## The wand's short remarks: a line shown for a few seconds; 0 clears it. Styled
## by the layout's theme (type variation WandText). Stock remarks: a group is
## picked by what happened, then its chance is rolled and one of its remarks
## shown.

const GameText := preload("res://presentation/text/game_text.gd")
## shortcut: how long the original shows a remark is unknown; measure it on the DS.
const SHOW_SECONDS := 4.0
## WandChats groups by what they remark on.
const HIT_GROUP := 0
const DEFEAT_GROUP := 1
const NEAR_KILL_GROUP := 2
const FAR_KILL_GROUP := 3
const GIB_GROUP := 4
## A stock remark waits this long after the last one (a defeat does not wait).
const COOLDOWN_MS := 5000
## CodeStrings "New Spell!", said when a spell is learnt.
const NEW_SPELL := 218

var _tween: Tween
var _rng := RandomNumberGenerator.new()
var _last_ms := Time.get_ticks_msec()


func _init() -> void:
	theme_type_variation = &"WandText"
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modulate.a = 0.0


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	var line := ""
	match event.kind:
		WorldEvent.Kind.WAND_CHAT:
			line = GameText.string_of(world.level.strings, event.value) if event.value != 0 else ""
		WorldEvent.Kind.ITEM_GIVEN when (
			event.value >> 8 == OeItemRules.WAND_SPELL and event.detail != OeItemRules.SPELL_PAGE_COUNT
		):
			line = GameText.string_of(world.level.code_strings, NEW_SPELL)
		WorldEvent.Kind.PLAYER_DEFEATED:
			line = _stock(world, DEFEAT_GROUP, true, event.value)
		WorldEvent.Kind.ATTACKED when event.value >= 0:
			line = _stock(world, _attack_group(event, world), false, -1)
		WorldEvent.Kind.CORPSE_GIBBED when event.detail == 1:
			line = _stock(world, GIB_GROUP, false, -1)
		WorldEvent.Kind.LEVEL_CHANGE:
			_last_ms = Time.get_ticks_msec()
			return
		_:
			return
	if line.is_empty() and event.kind != WorldEvent.Kind.WAND_CHAT:
		return
	if _tween:
		_tween.kill()
	if line.is_empty():
		modulate.a = 0.0
		return
	text = tr("Ellon: %s") % line
	modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_interval(SHOW_SECONDS)
	_tween.tween_property(self, "modulate:a", 0.0, 0.5)


## The player's blow: a kill by distance in whole tiles (1: near, 0 or 2–3:
## far, beyond: none), else a hit that did damage; -1 for nothing.
static func _attack_group(event: WorldEvent, world: GridWorld) -> int:
	if world.is_living_monster(event.value):
		return HIT_GROUP if event.detail > 0 else -1
	var band := int(Vector2(event.to_tile - event.from_tile).length())
	return NEAR_KILL_GROUP if band == 1 else FAR_KILL_GROUP if band <= 3 else -1


## A remark of `group`, or "" when the roll, the wait or the data says none.
## `pick` (0–255) chooses the remark when given, else the panel rolls.
func _stock(world: GridWorld, group: int, forced: bool, pick: int) -> String:
	if group < 0 or group >= world.level.wand_chats.size():
		return ""
	var now := Time.get_ticks_msec()
	if not forced and now - _last_ms < COOLDOWN_MS:
		return ""
	var remarks := world.level.wand_chats[group]
	# The percent becomes 0–256 and a byte at or under it shows a remark.
	if remarks.size() < 2 or _rng.randi_range(0, 255) > remarks[0].to_int() * 256 / 100:
		return ""
	_last_ms = now
	if pick < 0:
		pick = _rng.randi_range(0, 255)
	return GameText.display(remarks[1 + pick % (remarks.size() - 1)])
