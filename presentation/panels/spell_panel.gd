extends PanelContainer
## The wand's spell circle: a direction chooses a spell, then the spell's runes
## are put in, in order, each shown only once the one before it is right.

const GameText := preload("res://presentation/text/game_text.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
## CodeStrings: a wrong rune; too little charge; how to use the circle.
const WRONG_RUNE := 26
const NOT_ENOUGH := 27
const CIRCLE_HELP := 28
## The spells' pages, whose titles name them, and each spell's shout once complete.
const PAGES := 214
const SHOUTS: Array[int] = [210, 212, 209, 211]
## The directions as runes and as the circle's places for spells 0 to 3.
const DIRECTIONS: Array[StringName] = [
	GameActions.MOVE_FORWARD,
	GameActions.MOVE_BACK,
	GameActions.TURN_LEFT,
	GameActions.TURN_RIGHT,
]

## Every rune of `spell` is in.
signal completed(spell: int)
## An interface sound, by its SoundCueData name.
signal sounded(cue: StringName)

var _world: GridWorld
var _rules: OeCombatRules
var _spell := -1
var _entered := 0
var _heading := Label.new()
var _body: RichTextLabel
var _hint: RichTextLabel


func _init() -> void:
	theme_type_variation = &"ModalCard"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rows := VBoxContainer.new()
	rows.theme_type_variation = &"CardStack"
	add_child(rows)
	_heading.theme_type_variation = &"PanelHeading"
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_heading)
	_body = InputPrompts.line(rows, &"DialogueBody")
	_hint = InputPrompts.line(rows, &"HintBody")


func open(world: GridWorld, rules: OeCombatRules) -> void:
	_world = world
	_rules = rules
	show()
	_choose()


func take_input(event: InputEvent) -> void:
	if _is_complete():
		return
	if event.is_action_pressed(GameActions.CANCEL):
		sounded.emit(&"menu_select")
		if _spell >= 0:
			_choose()
		else:
			hide()
		return
	for direction in DIRECTIONS.size():
		if event.is_action_pressed(DIRECTIONS[direction]):
			if _spell < 0:
				_pick(direction)
			else:
				_enter(direction)
			return


func _is_complete() -> bool:
	return _spell >= 0 and _entered == _runes().size()


func _runes() -> PackedByteArray:
	return _rules.spell_record(_world, _spell).runes


func _choose() -> void:
	_spell = -1
	var charge := _world.inventory.count(OeCombatRules.AMMO_ITEM, OeCombatRules.WAND_CHARGE)
	_heading.text = tr("Cast a spell  ·  %d charge") % charge
	var lines := PackedStringArray()
	for spell in OeCombatRules.known_spells(_world):
		var record := _rules.spell_record(_world, spell)
		if record != null:
			lines.append("%s  %s  ·  %d" % [_key(spell), _name(spell), record.ammo_per_attack])
	_show("\n".join(lines), CIRCLE_HELP)


func _pick(spell: int) -> void:
	var record := _rules.spell_record(_world, spell)
	if record == null:
		return
	if not _rules.can_afford(_world, record):
		sounded.emit(&"spell_wrong")
		_say(NOT_ENOUGH)
		return
	_spell = spell
	_entered = 0
	_heading.text = _name(spell)
	sounded.emit(&"spell_chosen")
	_show_runes()


func _enter(rune: int) -> void:
	if rune != _runes()[_entered]:
		_entered = 0
		sounded.emit(&"spell_wrong")
		_show_runes(WRONG_RUNE)
		return
	_entered += 1
	if not _is_complete():
		sounded.emit(&"spell_rune")
		_show_runes()
		return
	sounded.emit(&"spell_ready")
	_show(GameText.string_of(_world.level.code_strings, SHOUTS[_spell]))
	completed.emit(_spell)


## The runes put in, the next one, and a dash for each still hidden.
func _show_runes(notice := -1) -> void:
	var runes := _runes()
	var shown := PackedStringArray()
	for i in runes.size():
		shown.append(_key(runes[i]) if i <= _entered else "–")
	_show("  ".join(shown), notice)


func _show(body: String, notice := -1) -> void:
	InputPrompts.show(_body, body)
	_say(notice)


## `notice` (a CodeStrings row) above the keys.
func _say(notice: int) -> void:
	var line := GameText.string_of(_world.level.code_strings, notice) if notice >= 0 else ""
	InputPrompts.show(
		_hint,
		line + ("\n" if not line.is_empty() else "")
		+ tr("{move_forward} {move_back} {turn_left} {turn_right}   ·   {cancel} back"),
	)


static func _key(direction: int) -> String:
	return "{%s}" % DIRECTIONS[direction]


func _name(spell: int) -> String:
	return GameText.string_of(_world.level.code_strings, PAGES + spell).get_slice("\n", 0)
