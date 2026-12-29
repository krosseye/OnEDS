extends Label
## Short messages (e.g. a locked-door notice) that fade by themselves; scripts do not
## wait for them. Changes to numbers the HUD shows (gold, experience, level,
## health, armour) are the HUD's own notices, not messages here. Styled by the
## layout's theme (type variation MessageText).

const GameText := preload("res://presentation/text/game_text.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")
const SHOW_SECONDS := 2.5
## Notices in the game's own text: right code, trap, note added, secret.
const CORRECT_CODE := 54
const TRAP_SPRUNG := 55
const NOTE_ADDED := 200
const SECRET_FOUND := 204
## The pause menu's save, in CodeStrings: the port's own notice after it (the
## DS shows "Saving Game" while it writes instead).
const GAME_SAVED := 38
const TURN_PASSED := 51
const NO_POTIONS := 53
## "Can't hold more %1": a potion left on the floor at the carry limit.
const CANT_HOLD := 143
## "Gained %1 XP!", shown with every experience gain.
const GAINED_XP := 187
## A refused drink, in MenuStrings: health potions, the kit (12), the ales
## (16–18), any other potion.
const REFUSED_HEALTH := 117
const REFUSED_KIT := 119
const REFUSED_EFFECT := 120
const REFUSED_ALE := 121
## A chest's contents in CodeStrings: heading, "%1x %2" per item, "%1 gold".
const CHEST_CONTENTS := 141
const ITEM_COUNT := 147
const GOLD := 146
const FADE_SECONDS := 0.6
## Any blow is reported this long after it, with the struck health bar; the
## original waits 20 DS frames, the port 12 (design).
const BLOW_DELAY_S := 12.0 / 60.0
## The style of names and short notices; in a cinematic it is a boss's name,
## and as a forced message a room's name.
const NAME_STYLE := 0

## A boss's or a room's name, for a title card instead of a message.
signal title_shown(title: String)

var _tween: Tween
## Frame of the last broken container: items given in it join its message.
var _loot_frame := -1
var _shown_frame := -1
var _loot_header := false
var _cinematic := false
## Events waiting behind a blow's message, with their world, in order.
var _held: Array[Array] = []


func _init() -> void:
	theme_type_variation = &"MessageText"
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modulate.a = 0.0


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	if _held.is_empty() and not is_blow(event):
		_handle(event, world)
		return
	if _held.is_empty():
		get_tree().create_timer(BLOW_DELAY_S).timeout.connect(_release)
	_held.append([event, world]) # later events keep their place behind the blow


## A blow: a hit or miss on a monster or on the player, or a breakable broken.
static func is_blow(event: WorldEvent) -> bool:
	return event.kind in [WorldEvent.Kind.THING_BROKEN, WorldEvent.Kind.ATTACKED]


func _release() -> void:
	var held := _held
	_held = []
	for entry in held:
		var event: WorldEvent = entry[0]
		var world: GridWorld = entry[1]
		_handle(event, world)


func _handle(event: WorldEvent, world: GridWorld) -> void:
	match event.kind:
		WorldEvent.Kind.CINEMATIC_STARTED, WorldEvent.Kind.CINEMATIC_ENDED:
			_cinematic = event.kind == WorldEvent.Kind.CINEMATIC_STARTED
		WorldEvent.Kind.MESSAGE when (
			event.detail == NAME_STYLE | WorldEvent.FORCED_MESSAGE or (_cinematic and event.detail == NAME_STYLE)
		):
			# Message 0 clears the name on the original; the card fades by itself.
			if event.value != 0:
				title_shown.emit(GameText.string_of(world.level.strings, event.value))
		WorldEvent.Kind.MESSAGE:
			_show(GameText.string_of(world.level.strings, event.value))
		WorldEvent.Kind.CODE_MESSAGE when (
			event.value in [OeCombatRules.NEAR_DEATH_NOTICE, OeCombatRules.LOW_HEALTH_NOTICE]
		):
			# Under the blow, script damage or trap that caused it, shown this frame.
			var notice := GameText.string_of(world.level.code_strings, event.value)
			_show(text + "\n" + notice if _shown_frame == Engine.get_process_frames() else notice)
		WorldEvent.Kind.CODE_MESSAGE:
			_show(GameText.string_of(world.level.code_strings, event.value).replace("%1", str(event.detail)))
		WorldEvent.Kind.GOLD_STOLEN:
			_show(GameText.string_of(world.level.strings, event.value).replace("%1", str(event.detail)))
		WorldEvent.Kind.THING_MESSAGE:
			_show(GameText.string_of(world.level.code_strings, event.value).replace("%1", _name(world, event.detail)))
		WorldEvent.Kind.ATTACKED:
			_show(attack_text(event, world))
		WorldEvent.Kind.THING_DIED:
			_show(tr("%s is defeated") % _name(world, event.value))
		WorldEvent.Kind.THING_BROKEN:
			_show(tr("%s destroyed!") % _name(world, event.value))
			_loot_frame = Engine.get_process_frames()
			_loot_header = world.level.things[event.value].entity_subtype == 0
		WorldEvent.Kind.ITEM_GIVEN:
			var line := item_line(event, world)
			if _loot_frame == Engine.get_process_frames():
				# A broken container's contents, one line each; a chest's
				# (subtype 0) under the original's heading.
				if _loot_header:
					_show(text + "\n" + GameText.string_of(world.level.code_strings, CHEST_CONTENTS).strip_edges())
					_loot_header = false
				_show(text + "\n-" + line)
			elif event.value >> 8 not in [OeItemRules.COINS, OeItemRules.WAND_SPELL]: # a spell: the wand says it
				_show(tr("You receive %s") % line)
		WorldEvent.Kind.WEAPON_CHANGED:
			_show(
				tr("In hand: %s")
				% world.level.item_names.get(LevelData.item_key(1, event.value), tr("weapon %d") % event.value)
			)
		WorldEvent.Kind.ATTACK_REFUSED:
			_show(
				tr("Not enough %s") % world.level.item_names.get(LevelData.item_key(3, event.value), tr("ammunition"))
			)
		WorldEvent.Kind.ITEM_PICKED when event.detail <= 0:
			var thing := world.level.things[event.value]
			_show(tr("Got %s") % (thing.long_name if not thing.long_name.is_empty() else thing.name))
		WorldEvent.Kind.EXPERIENCE:
			# Under the kill or secret that earned it, shown this frame.
			var gained := GameText.string_of(world.level.code_strings, GAINED_XP).replace("%1", str(event.value))
			_show(text + "\n" + gained if _shown_frame == Engine.get_process_frames() else gained)
		WorldEvent.Kind.ITEM_REFUSED:
			var item_name := GameText.thing_name(world, event.value, true) if event.value >= 0 \
					else GameText.display(
				world.level.item_long_names.get(event.detail, world.level.item_names.get(event.detail, ""))
			)
			var refused := GameText.string_of(world.level.code_strings, CANT_HOLD).replace("%1", item_name)
			# Under this frame's message, so a chest's refusal follows its contents (design).
			_show(text + "\n" + refused if _shown_frame == Engine.get_process_frames() else refused)
		WorldEvent.Kind.HEALTH_FULL:
			_show(
				(
					tr("Health at maximum. Come back for the food when you need it.")
					if event.value >= 0
					else tr("Health at maximum")
				)
			)
		WorldEvent.Kind.CODE_RESULT:
			_show(GameText.string_of(world.level.code_strings, CORRECT_CODE if event.detail == 1 else TRAP_SPRUNG))
		WorldEvent.Kind.NOTE_ADDED:
			_show(
				GameText.string_of(world.level.code_strings, NOTE_ADDED)
				+ "\n" + InputPrompts.format(tr("Quest log: {quest_log}"))
			)
		WorldEvent.Kind.TURN_PASSED:
			_show(GameText.string_of(world.level.code_strings, TURN_PASSED))
		WorldEvent.Kind.NO_EFFECT:
			_show(GameText.menu(world.level.menu_strings, refusal_string(event.value), "No effect", true))
		WorldEvent.Kind.EFFECT_ADDED:
			_show(
				tr("Strength %+d  Defense %+d  Accuracy %+d")
				% [world.player.strength_bonus, world.player.defense_bonus, world.player.accuracy_bonus]
			)
		WorldEvent.Kind.EFFECT_FADING:
			_show(tr("A potion is wearing off"))
		WorldEvent.Kind.NO_POTIONS:
			_show(GameText.string_of(world.level.code_strings, NO_POTIONS))
		WorldEvent.Kind.SECRET_FOUND:
			_show(GameText.string_of(world.level.code_strings, SECRET_FOUND))


## The original's refusal text for potion `index`.
static func refusal_string(index: int) -> int:
	if index <= OePotions.LARGE_HEALTH:
		return REFUSED_HEALTH
	if index == OePotions.ARMOUR_KIT:
		return REFUSED_KIT
	return REFUSED_ALE if index >= 16 else REFUSED_EFFECT


## "12 gold" for coins, else "1x " and the item's long name, in the
## original's strings when the level has them.
static func item_line(event: WorldEvent, world: GridWorld) -> String:
	var code := world.level.code_strings
	if event.value >> 8 == OeItemRules.COINS:
		return GameText.menu(code, GOLD, "%1 gold").replace("%1", str(event.detail))
	var item_name: String = world.level.item_long_names.get(
		event.value,
		world.level.item_names.get(event.value, TranslationServer.translate("an item")),
	)
	return GameText.menu(code, ITEM_COUNT, "%1x %2").replace("%1", str(event.detail)).replace(
		"%2",
		GameText.display(item_name),
	)


## Our own wording for an attack (the original's combat text is not used).
static func attack_text(event: WorldEvent, world: GridWorld) -> String:
	var by_player := event.value >= 0
	# Whole sentences per side, so each translates on its own.
	if by_player:
		var whom := _name(world, event.value)
		match event.facing:
			WorldEvent.AttackResult.MISS:
				return TranslationServer.translate("You miss %s") % whom
			WorldEvent.AttackResult.CRITICAL:
				return TranslationServer.translate_plural(
					"You hit %s hard for %d",
					"You hit %s hard for %d",
					event.detail,
				) % [whom, event.detail]
		return TranslationServer.translate_plural("You hit %s for %d", "You hit %s for %d", event.detail) % [
			whom,
			event.detail,
		]
	var who := _name(world, _attacker_at(world, event.from_tile))
	match event.facing:
		WorldEvent.AttackResult.MISS:
			return TranslationServer.translate("%s misses you") % who
		WorldEvent.AttackResult.CRITICAL:
			return TranslationServer.translate_plural(
				"%s hits you hard for %d",
				"%s hits you hard for %d",
				event.detail,
			) % [who, event.detail]
	return TranslationServer.translate_plural("%s hits you for %d", "%s hits you for %d", event.detail) % [
		who,
		event.detail,
	]


static func _name(world: GridWorld, index: int) -> String:
	var thing_name := GameText.thing_name(world, index)
	return thing_name if not thing_name.is_empty() else TranslationServer.translate("The monster")


static func _attacker_at(world: GridWorld, tile: Vector2i) -> int:
	return world.thing_at(tile)


## A line that no world event brings.
func say(message: String) -> void:
	_show(message)


## "Game Saved", in the game's own words.
func show_saved(world: GridWorld) -> void:
	_show(GameText.menu(world.level.code_strings, GAME_SAVED, "Game Saved"))


func _show(message: String) -> void:
	text = message
	_shown_frame = Engine.get_process_frames()
	modulate.a = 1.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(SHOW_SECONDS)
	_tween.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
