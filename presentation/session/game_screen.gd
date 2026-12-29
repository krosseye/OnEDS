extends Node
## One level being played: drives a world it is given (the app composes it
## with a game's rules and a seed), owns the world clock, the 3D view and the
## layout, turns input actions into world commands, records a replay, and
## hands every world event to the view and the layout. docs/goals.md (seams 2
## and 3). Bindings: presentation/input/game_actions.gd.

const WorldView3DScene := preload("res://presentation/world_view/world_view_3d.tscn")
const WorldView3D := preload("res://presentation/world_view/world_view_3d.gd")
const SingleScreenLayout := preload("res://presentation/layouts/single_screen_layout.gd")
const SoundPlayer := preload("res://presentation/audio/sound_player.gd")

const GameActions := preload("res://presentation/input/game_actions.gd")
const GameText := preload("res://presentation/text/game_text.gd")
## The original's fade to black on leaving by portal: about 56 DS frames.
const LEAVE_FADE_SECONDS := 56.0 / 60.0
const TitleLayout := preload("res://presentation/layouts/title_layout.gd")
const ModernTheme := preload("res://presentation/themes/modern_theme.gd")
## First-pickup item pages: id prefix + item key.
const ITEM_HELP := "item_help_"
const SPELL_HELP := "spell_help_"
## The inventory's controls; each item kind adds a sentence on what {interact} does.
const INVENTORY_HELP := (
	# msgid
	"Press {potions} to open the inventory. "
	+ "Switch menus with {turn_left} or {turn_right}, choose with {move_forward} or {move_back}."
)
## The ammunition whose first pickup opens its weapon's page, and that weapon.
const PAGE_AMMO := 3
const PAGE_AMMO_WEAPON := 7
const EATING_FOOD := &"eating_food"
const BARRICADE_HELP := &"breakable_obstruction"
const RUBBLE_HELP := &"rubble_help"
const DIRT_HELP := &"unstable_dirt"
const HEALING_CRYSTAL := &"healing_crystal"
const TALK_HELP := &"talk"
const RUNE_LOCK_HELP := &"rune_lock"
const RUNE_CODES_HELP := &"rune_codes"
const GOLD_HELP := &"gold_pickup"
const NOTE_HELP := &"quest_note"
const STONE_HELP := &"black_widow_stone"
## Prison first pickup and its follow-up dialogue.
const STONE_KEY := 8 << 8
const GEM_HELP_PAGE := 157
const SPELL_COUNT := 4
const SPELL_CONTROLS := "With the wand in hand, press {cast_spell} to cast a spell." # msgid
## A complete spell's name shows this long, its sound starting before the cast.
const SPELL_NAME_SECONDS := 1.2
const SPELL_SOUND_LEAD := 0.7
## The page for a level's last secret, and its id prefix.
const SECRETS_PAGE := 22
const SECRETS_CLEARED := "secrets_cleared_"
const MONSTERS_PAGE := 23
const MONSTERS_CLEARED := "monsters_cleared_"
const STONE_HINT := 4
const DOOR_HELP := &"doors"
## CodeStrings help rows.
const TALK_PAGE := 1
const RUNE_LOCK_PAGE := 2
const RUNE_CODES_PAGE := 3
const FOOD_PAGE := 9
const GOLD_PAGE := 11
const NOTE_PAGE := 12
const DOOR_PAGE := 17
## Breakable subtypes and their help rows.
const BARRICADE_SUBTYPE := 1
const TABLE_SUBTYPE := 2
const RUBBLE_SUBTYPE := 3
const DIRT_SUBTYPE := 6
const BARRICADE_HELP_PAGE := 4
const DIRT_HELP_PAGE := 6
## "Destructible object": tables and rubble share it.
const RUBBLE_HELP_PAGE := 13
const BREAKABLE_CONTROLS := "Press {interact} to attack. Press {next_weapon} to switch weapons." # msgid
## Furniture subtype of boulders and their help row.
const BOULDER_SUBTYPE := 9
const BOULDER_HELP := &"boulders"
const BOULDER_HELP_PAGE := 29
## Crystal help in the ROM's CodeStrings table.
const CRYSTAL_HELP_PAGE := 18

## A script asked for another level. The app loads it; this screen stops
## taking input.
signal level_change_requested(change: WorldEvent)
## The defeated player chose Restart Level.
signal restart_requested
signal continue_requested
signal main_menu_requested
## The player opened the pause menu; the app shows it.
signal pause_requested
## The title's settings screen changed a setting.
signal setting_changed(section: String, key: String, value: Variant)

## Commands the original paces: turns go through while monsters move.
const FREE_TURNS: Array[WorldCommand.Kind] = [WorldCommand.Kind.TURN_LEFT, WorldCommand.Kind.TURN_RIGHT]
const UNPACED_COMMANDS: Array[WorldCommand.Kind] = [WorldCommand.Kind.NEXT_WEAPON, WorldCommand.Kind.CANCEL]
## A press taken while the player's step or turn was shown; -1 when none.
var _pending_command := -1
var world: GridWorld
var clock: WorldClock
var replay: Replay
var view: WorldView3D
var layout: SingleScreenLayout
var sounds: SoundPlayer
## The original's cue numbers, for interface sounds; null plays none.
var sound_cues: SoundCueData
## The screen shake setting, set by the app before start.
var screen_shake := true
## The minimap setting, set by the app before start.
var minimap := true
## The distant objects setting: name furniture far off as well as monsters.
var far_labels := false
## The text printing setting: false shows lines whole.
var print_text := true
## The ghostly text wobble setting: false keeps the ghosts' lines still.
var text_wobble := true
var _ui_theme: Theme
var _title_menu: TitleLayout
var _shown_tile := Vector2i(-1, -1)
var _shown_facing := -1
var _active_tutorial := &""
var _facing_rune_lock := false


## Starts playing `game_world` from its level start. `sound_source` maps a
## sound number to a SoundClip (or null); leave it empty for silence. With
## `fade_in`, the screen fades in from black over that many seconds.
func start(
	game_world: GridWorld,
	sound_source: Callable = Callable(),
	fade_in: float = 0.0,
	returning: bool = false,
	ui_theme: Theme = null,
	has_save := false,
) -> void:
	world = game_world
	_ui_theme = ui_theme if ui_theme != null else ModernTheme.build()
	var level := world.level
	replay = Replay.for_world(world)
	clock = WorldClock.new(world)
	view = WorldView3DScene.instantiate()
	view.screen_shake = screen_shake
	add_child(view)
	view.build(level)
	if returning:
		view.restore_level(world)
	sounds = SoundPlayer.new()
	sounds.source = sound_source
	add_child(sounds)
	sounds.start_ambient(world)
	layout = SingleScreenLayout.new(_ui_theme)
	layout.minimap = minimap
	layout.context_prompt.far_objects = far_labels
	layout.dialogue.instant_text = not print_text
	layout.dialogue.text_wobble = text_wobble
	add_child(layout)
	layout.dialogue.closed.connect(
		func() -> void:
			_apply(WorldCommand.Kind.ACKNOWLEDGE),
	)
	layout.shop.buy_requested.connect(
		func(index: int, gold: int) -> void:
			_apply(WorldCommand.Kind.SHOP_BUY, OeShop.detail(index, gold)),
	)
	layout.potions.select_requested.connect(_inventory_clicked)
	layout.spells.sounded.connect(
		func(cue: StringName) -> void:
			_ui_sound(_cue(cue)),
	)
	layout.spells.completed.connect(_cast)
	layout.shop.moved.connect(
		func() -> void:
			_ui_sound(_cue(&"menu_cursor")),
	)
	layout.shop.closed.connect(
		func() -> void:
			_menu_select()
			_apply(WorldCommand.Kind.CANCEL),
	)
	layout.dialogue.line_shown.connect(
		func(style: int) -> void:
			_ui_sound(speaker_sound(sound_cues, style)),
	)
	layout.tutorial.dismissed.connect(_dismiss_tutorial)
	layout.defeat.has_save = has_save
	layout.defeat.restart_requested.connect(restart_requested.emit)
	layout.defeat.load_requested.connect(continue_requested.emit)
	layout.defeat.main_menu_requested.connect(main_menu_requested.emit)
	for chosen: Signal in [
		layout.defeat.restart_requested,
		layout.defeat.load_requested,
		layout.defeat.main_menu_requested,
	]:
		chosen.connect(_menu_select)
	if fade_in > 0.0:
		layout.fade_from_black(fade_in)
	_present(world.apply(WorldCommand.Kind.START), false)


## Title mode: the level plays as a backdrop (its scripts and camera run),
## with no HUD and no player input, under the title menu.
func show_title(
	music: int = -1,
	has_save := false,
	setting_categories: Array = [],
	setting_values: Dictionary = { },
	logo: Texture2D = null,
) -> Signal:
	layout.visible = false
	set_process_unhandled_input(false)
	if music >= 0:
		sounds.play_music(music)
	_title_menu = TitleLayout.new(
		_ui_theme,
		world.level.menu_strings,
		has_save,
		setting_categories,
		setting_values,
		logo,
	)
	_title_menu.setting_changed.connect(setting_changed.emit)
	_title_menu.settings_opened.connect(_menu_select)
	_title_menu.settings_closed.connect(_menu_select)
	add_child(_title_menu)
	_title_menu.continue_chosen.connect(continue_requested.emit)
	_title_menu.continue_chosen.connect(_menu_select)
	_title_menu.new_game_chosen.connect(_menu_select)
	return _title_menu.new_game_chosen


## Opens the title menu's settings screen (the title was rebuilt in another language).
func open_title_settings() -> void:
	if _title_menu != null:
		_title_menu.open_settings()


func set_checkpoint_source_visible(on: bool) -> void:
	if _title_menu == null:
		layout.defeat.set_choices_visible(on)
	elif on:
		_title_menu.restore()
	else:
		_title_menu.hide()


## The step ends, then the screen fades to black before the prompt.
func _leave_with_fade(event: WorldEvent) -> void:
	while _player_moving():
		await get_tree().process_frame
	await layout.fade_to_black(LEAVE_FADE_SECONDS)
	level_change_requested.emit(event)


func resume_after_failed_transition() -> void:
	layout.clear_black()
	clock = WorldClock.new(world)
	set_process_unhandled_input(true)


## Shows a short tutorial. IDs should be stable across levels so dismissal
## travels with the player.
func show_tutorial(id: StringName, title: String, body: String) -> bool:
	if clock == null or not layout.visible or world.is_player_locked() or layout.has_overlay():
		return false
	if layout.dialogue.is_open():
		return false
	if id.is_empty() or id in world.player.seen_tutorials:
		return false
	_active_tutorial = id
	layout.tutorial.show_page(title, body)
	_ui_sound(_cue(&"help_page")) # the original sounds as a help page appears
	layout.refresh(world)
	return true


func _dismiss_tutorial() -> void:
	var dismissed := _active_tutorial
	world.player.seen_tutorials.append(_active_tutorial)
	world.player.pending_tutorials.erase(_active_tutorial)
	_active_tutorial = &""
	if dismissed == STONE_HELP and world.level.id == "m02" and world.level.strings.size() > STONE_HINT:
		_present([WorldEvent.scripted(WorldEvent.Kind.DIALOG, world.player_tile, STONE_HINT, 1)], false)
		return
	layout.refresh(world)


## Read the whole batch first so queued help carries through a level change.
func _queue_tutorials(events: Array[WorldEvent]) -> void:
	if not layout.visible:
		return
	for event in events:
		match event.kind:
			WorldEvent.Kind.ITEM_PICKED:
				var key := world.level.things[event.value].item_key
				if key >> 8 == OeItemRules.COINS:
					_queue_tutorial(GOLD_HELP)
				elif key == STONE_KEY and world.level.id == "m02":
					_queue_tutorial(STONE_HELP)
				else:
					_queue_item_help(key)
			WorldEvent.Kind.ITEM_GIVEN when event.value >> 8 == OeItemRules.WAND_SPELL:
				if event.detail == OeItemRules.SPELL_PAGE_COUNT:
					_queue_tutorial(StringName(SPELL_HELP + str(event.value & 0xFF)))
			WorldEvent.Kind.ITEM_GIVEN:
				if event.detail > 0:
					_queue_item_help(event.value)
			WorldEvent.Kind.HEALED:
				if event.detail >= 0:
					_queue_tutorial(EATING_FOOD)
			WorldEvent.Kind.NOTE_ADDED:
				_queue_tutorial(NOTE_HELP)
			WorldEvent.Kind.SECRETS_CLEARED:
				# The id keeps the map and bonus, so the page survives a save and shows once per map.
				_queue_tutorial(StringName("%s%s_%d" % [SECRETS_CLEARED, world.level.id, event.value]))
			WorldEvent.Kind.MONSTERS_CLEARED:
				_queue_tutorial(StringName("%s%s_%d" % [MONSTERS_CLEARED, world.level.id, event.value]))


func _queue_item_help(key: int) -> void:
	var index := key & 0xFF
	match key >> 8:
		OeCombatRules.AMMO_ITEM:
			if index != PAGE_AMMO:
				return
			key = LevelData.item_key(OeCombatRules.WEAPON_ITEM, PAGE_AMMO_WEAPON)
		OeCombatRules.WEAPON_ITEM:
			if index == 0: # the wand
				return
		OeCombatRules.POTION_ITEM, OeCombatRules.RING_ITEM, OeItemRules.ARMOUR:
			pass
		_:
			return
	_queue_tutorial(StringName(ITEM_HELP + str(key)))


## The item's second name, its description, then our prompt for the DS's closing line.
func _show_item_page(id: StringName) -> bool:
	var key := String(id).trim_prefix(ITEM_HELP).to_int()
	var description: String = world.level.item_descriptions.get(key, "")
	if description.is_empty():
		return false
	var index := key & 0xFF
	var controls := ""
	var inventory := tr(INVENTORY_HELP) + " "
	match key >> 8:
		OeCombatRules.POTION_ITEM:
			if index < 12:
				controls = inventory + tr("Then press {interact} to drink.") + "\n\n" + tr(
					"For quick healing during play, press {drink} to use a health potion."
				)
			elif index >= 16 and index < 19: # the ales
				controls = inventory + tr("Then press {interact} to drink.")
			else:
				controls = inventory + tr("Then press {interact} to use it.")
		OeCombatRules.WEAPON_ITEM:
			controls = tr("Press {next_weapon} to switch weapons.")
		OeCombatRules.RING_ITEM:
			controls = inventory + tr("Then press {interact} to wear it.")
	var body := GameText.display(description).strip_edges()
	if not controls.is_empty():
		body += "\n\n" + controls
	var title: String = world.level.item_long_names.get(key, world.level.item_names.get(key, ""))
	return show_tutorial(id, title, body)


func _queue_tutorial(id: StringName) -> void:
	var player := world.player
	if id not in player.seen_tutorials and id not in player.pending_tutorials:
		player.pending_tutorials.append(id)


func _show_pending_tutorial() -> bool:
	for id in world.player.pending_tutorials:
		if String(id).begins_with(SECRETS_CLEARED) or String(id).begins_with(MONSTERS_CLEARED):
			if _show_cleared_page(id, SECRETS_PAGE if String(id).begins_with(SECRETS_CLEARED) else MONSTERS_PAGE):
				return true
			continue
		if String(id).begins_with(ITEM_HELP):
			if _show_item_page(id):
				return true
			continue
		if String(id).begins_with(SPELL_HELP):
			var spell := String(id).trim_prefix(SPELL_HELP).to_int()
			if _show_rom_tutorial(id, layout.spells.PAGES + spell, SPELL_CONTROLS):
				return true
			continue
		match id:
			EATING_FOOD:
				if _show_rom_tutorial(id, FOOD_PAGE):
					return true
			GOLD_HELP:
				if _show_rom_tutorial(id, GOLD_PAGE):
					return true
			NOTE_HELP:
				if _show_rom_tutorial(id, NOTE_PAGE, "Press {quest_log} to open the Quest Log."):
					return true
			STONE_HELP:
				var stone_name: String = world.level.item_names.get(STONE_KEY, "")
				if not stone_name.is_empty() and _show_rom_tutorial(id, GEM_HELP_PAGE, "", stone_name):
					return true
	return false


func _show_cleared_page(id: StringName, row: int) -> bool:
	var strings := world.level.code_strings
	if row >= strings.size():
		return false
	var page := strings[row].split("|", true, 1)
	if page.size() != 2:
		return false
	var bonus := String(id).get_slice("_", String(id).get_slice_count("_") - 1)
	return show_tutorial(id, GameText.display(page[0]), GameText.display(page[1]
		.replace("%1", world.level.title)
		.replace("%2", bonus)).strip_edges())


func _show_facing_tutorial() -> bool:
	if not layout.visible or world.is_player_locked() or layout.has_overlay():
		return false
	var ahead := world.player_tile + GridDir.offset(world.player_facing)
	if _show_rune_tutorial(ahead):
		return true
	if layout.context_prompt.shows_talk():
		return _show_rom_tutorial(TALK_HELP, TALK_PAGE, "Face the character and press {interact} to talk.")
	var door := world.door_at(ahead)
	if door != null and not world.is_door_open(door.id) and not world.walls.is_step_blocked(world.player_tile, ahead):
		return _show_rom_tutorial(DOOR_HELP, DOOR_PAGE, "Face the door and press {interact} to open it.")
	return _show_obstacle_tutorial() or _show_crystal_tutorial()


func _show_rune_tutorial(ahead: Vector2i) -> bool:
	if not world.scripts.handler is OeScriptHandler or not world.scripts.defines_command(
			ahead,
			OeScriptHandler.Op.CODE,
			ScriptTrigger.use(world.player_facing),
		):
		_facing_rune_lock = false
		return false
	if _facing_rune_lock:
		return false
	if RUNE_LOCK_HELP in world.player.seen_tutorials:
		_facing_rune_lock = _show_rom_tutorial(RUNE_CODES_HELP, RUNE_CODES_PAGE)
	else:
		_facing_rune_lock = _show_rom_tutorial(
			RUNE_LOCK_HELP,
			RUNE_LOCK_PAGE,
			"Press {interact} to use the lock. "
			+ "Enter the runes with {move_forward} {move_back} {turn_left} {turn_right}.",
		)
	return _facing_rune_lock


func _show_obstacle_tutorial() -> bool:
	if not world.turn_rules is OeCombatRules:
		return false
	var ahead := world.player_tile + GridDir.offset(world.player_facing)
	var obstacle := world.blocker_at(ahead)
	if obstacle == null or not world.can_step(world.player_tile, ahead, true):
		return false
	if obstacle.category == ThingCategory.Kind.FURNITURE and obstacle.entity_subtype == BOULDER_SUBTYPE:
		return _show_rom_tutorial(BOULDER_HELP, BOULDER_HELP_PAGE, "Press {interact} to push it.")
	if obstacle.category != ThingCategory.Kind.BREAKABLE:
		return false
	match obstacle.entity_subtype:
		BARRICADE_SUBTYPE:
			return _show_rom_tutorial(BARRICADE_HELP, BARRICADE_HELP_PAGE, BREAKABLE_CONTROLS)
		TABLE_SUBTYPE, RUBBLE_SUBTYPE:
			return _show_rom_tutorial(RUBBLE_HELP, RUBBLE_HELP_PAGE, BREAKABLE_CONTROLS)
		DIRT_SUBTYPE:
			return _show_rom_tutorial(DIRT_HELP, DIRT_HELP_PAGE, BREAKABLE_CONTROLS)
	return false


func _show_crystal_tutorial() -> bool:
	return (
		layout.context_prompt.shows_crystal()
		and _show_rom_tutorial(HEALING_CRYSTAL, CRYSTAL_HELP_PAGE, "Press {interact} to use the crystal.")
	)


func _show_rom_tutorial(id: StringName, page_index: int, controls := "", item_name := "") -> bool:
	if id in world.player.seen_tutorials:
		return false
	var strings := world.level.code_strings
	if page_index >= strings.size():
		return false
	var page := strings[page_index].split("|", true, 1)
	if page.size() != 2 or page[0].is_empty() or page[1].is_empty():
		return false
	var raw: String = page[1].replace("%2", item_name) if not item_name.is_empty() else page[1]
	var body := GameText.display(raw).strip_edges()
	if not controls.is_empty():
		controls = tr(controls) # every caller passes the port's own English
		var sentences := body.split(". ")
		match page_index:
			TALK_PAGE:
				body = ""
			DOOR_PAGE:
				body = sentences[-1] if sentences.size() > 1 else ""
			BOULDER_HELP_PAGE:
				body = body.get_slice(" by ", 0) + "." # drop the DS controls clause
			RUNE_LOCK_PAGE:
				if sentences.size() > 2:
					sentences.remove_at(sentences.size() - 2)
					body = ". ".join(sentences)
			_ when page_index >= layout.spells.PAGES and page_index < layout.spells.PAGES + SPELL_COUNT:
				pass # the page has no controls to replace
			_:
				if sentences.size() > 1:
					sentences.remove_at(sentences.size() - 1)
					body = ". ".join(sentences) + "."
		body = controls if body.is_empty() else body + "\n\n" + controls
	var title := page[0] if item_name.is_empty() else page[0].replace("%1", item_name)
	return show_tutorial(id, GameText.display(title), body)


func toggle_diagnostics() -> void:
	if clock != null and layout.visible:
		layout.toggle_diagnostics()


## Applies commands from a string: F forward, B back, L turn left, R turn right, [ / ] strafe,
## P pass the turn, H quick drink, I potion list, < / > choose, D drink it, U use,
## C cancel a code prompt, J toggle the quest log, N close the dialogue box, M toggle the map,
## W one second of ticks, X close dialogue and run ticks until no script waits.
func apply_moves(moves: String) -> void:
	const KEYS := {
		"F": WorldCommand.Kind.MOVE_FORWARD,
		"B": WorldCommand.Kind.MOVE_BACK,
		"L": WorldCommand.Kind.TURN_LEFT,
		"R": WorldCommand.Kind.TURN_RIGHT,
		"U": WorldCommand.Kind.USE,
		"Q": WorldCommand.Kind.NEXT_WEAPON,
		"C": WorldCommand.Kind.CANCEL,
		"[": WorldCommand.Kind.STRAFE_LEFT,
		"]": WorldCommand.Kind.STRAFE_RIGHT,
		"P": WorldCommand.Kind.PASS_TURN,
		"H": WorldCommand.Kind.DRINK,
		"<": WorldCommand.Kind.PREVIOUS_POTION,
		">": WorldCommand.Kind.NEXT_POTION,
		"D": WorldCommand.Kind.DRINK_SELECTED,
	}
	var ticks_per_second := ceili(1000.0 / WorldClock.TICK_MS)
	for key in moves.to_upper():
		if clock == null:
			return # the level is changing
		if layout.tutorial.visible:
			return
		if key == "N":
			layout.dialogue.close()
		elif key == "M":
			layout.toggle_map(world)
		elif key == "J":
			layout.toggle_quest_log(world)
		elif key == "I":
			layout.toggle_potions(world)
		elif key == "W":
			_present(clock.run_ticks(ticks_per_second), false)
		elif key == "X":
			for i in 400:
				if layout.dialogue.is_open():
					layout.dialogue.close()
				elif world.scripts.paused_count() > 0:
					_present(clock.run_ticks(ticks_per_second / 4), false)
				else:
					break
		elif KEYS.has(key):
			var command: WorldCommand.Kind = KEYS[key]
			_present(world.apply(command), false)


## World time runs on, unanimated, until the cinematic ends; its dialogue closes
## unread. A level change ends it too.
func skip_cinematic() -> void:
	var quarter := ceili(250.0 / WorldClock.TICK_MS)
	for i in 1200: # shortcut: gives up after 5 minutes of world time; no cinematic runs that long
		if clock == null or not world.cinematic:
			return
		if layout.dialogue.is_open():
			layout.dialogue.close()
		_present(clock.run_ticks(quarter), false)


## Runs `change` (taking the world) outside any command, then shows what it
## reported and where the player now is. For dev tools.
func apply_outside(change: Callable) -> void:
	change.call(world)
	_present(world.take_events(), false)


func _process(delta: float) -> void:
	if clock == null or layout.tutorial.visible:
		return
	if _pending_command >= 0 and not _player_moving():
		var command := _pending_command as WorldCommand.Kind
		_pending_command = -1
		_act(command)
		if clock == null: # the command changed level
			return
	# Let the action and any active dialogue finish before opening a guide.
	if _show_pending_tutorial() or _show_facing_tutorial():
		return
	_present(clock.feed(delta), true)


func _unhandled_input(event: InputEvent) -> void:
	if world == null:
		return
	# A stick or trigger sends an event for every small movement; only the one that crosses into an action is a press.
	if event is InputEventJoypadMotion and not GameActions.DEFAULTS.keys().any(
			func(action: StringName) -> bool:
				return Input.is_action_just_pressed_by_event(action, event),
		):
		return
	if layout.shop.visible:
		get_viewport().set_input_as_handled()
		if layout.dialogue.is_open():
			# Gaya's reply to an offer: one Ok closes it and the result.
			if event.is_action_pressed(GameActions.INTERACT) or event.is_action_pressed(GameActions.CANCEL):
				_menu_select()
				layout.dialogue.continue_line()
			return
		if layout.shop.is_bargaining():
			# Left/right are read while held by the shop itself, at the original's rate.
			if event.is_action_pressed(GameActions.CANCEL):
				layout.shop.leave_offer()
			elif event.is_action_pressed(GameActions.INTERACT):
				layout.shop.make_offer()
			return
		# The same controls as the inventory: left/right (or the shoulders) a group, up/down an offer.
		if event.is_action_pressed(GameActions.CANCEL):
			layout.shop.closed.emit()
		elif event.is_action_pressed(GameActions.TURN_LEFT) or event.is_action_pressed(GameActions.STRAFE_LEFT):
			_ui_sound(_cue(&"menu_cursor"))
			layout.shop.change_group(-1)
		elif event.is_action_pressed(GameActions.TURN_RIGHT) or event.is_action_pressed(GameActions.STRAFE_RIGHT):
			_ui_sound(_cue(&"menu_cursor"))
			layout.shop.change_group(1)
		elif event.is_action_pressed(GameActions.MOVE_FORWARD) or event.is_action_pressed(GameActions.MOVE_BACK):
			_ui_sound(_cue(&"menu_cursor"))
			layout.shop.choose(-1 if event.is_action_pressed(GameActions.MOVE_FORWARD) else 1)
		elif event.is_action_pressed(GameActions.INTERACT):
			layout.shop.buy_selected()
		return
	if layout.spells.visible:
		get_viewport().set_input_as_handled()
		layout.spells.take_input(event)
		layout.refresh(world)
		return
	if layout.tutorial.visible:
		get_viewport().set_input_as_handled()
		if event.is_action_pressed(GameActions.INTERACT):
			_menu_select()
			layout.tutorial.dismiss()
		return
	if event.is_action_pressed(GameActions.CANCEL) and world.cinematic:
		get_viewport().set_input_as_handled() # Esc is also Pause
		skip_cinematic()
		return
	var key_event := event as InputEventKey
	if key_event != null and key_event.physical_keycode == KEY_F3 and key_event.pressed and not key_event.echo:
		get_viewport().set_input_as_handled()
		toggle_diagnostics()
		return
	if event.is_action_pressed(GameActions.TOGGLE_MAP):
		var was_open := layout.has_whole_map()
		layout.toggle_map(world)
		# The original sounds when the map opens, not when it closes.
		if not was_open and layout.has_whole_map():
			_ui_sound(_cue(&"map_open"))
		return
	# Esc is both Cancel and Pause: an open view closes first.
	if event.is_action_pressed(GameActions.CANCEL) and (layout.quest_log.visible or layout.has_whole_map()):
		if layout.quest_log.visible:
			_toggle_view(layout.quest_log, layout.toggle_quest_log)
		else:
			layout.toggle_map(world)
		return
	if event.is_action_pressed(GameActions.PAUSE_MENU) and not layout.has_overlay() and can_pause():
		get_viewport().set_input_as_handled() # the same Esc mustn't reach the menu it opens
		_menu_select()
		pause_requested.emit()
		return
	if event.is_action_pressed(GameActions.QUEST_LOG):
		_toggle_view(layout.quest_log, layout.toggle_quest_log)
		return
	if event.is_action_pressed(GameActions.CAST_SPELL):
		_open_spells()
		return
	if event.is_action_pressed(GameActions.POTIONS):
		_toggle_view(layout.potions, layout.toggle_potions)
		return
	if layout.quest_log.visible:
		return # it reads held up and down itself; nothing else acts behind it
	if layout.potions.visible:
		# The list stays open after a drink, as the original's.
		# Left/right (or the shoulders) change menu, up/down choose within it.
		var direction := 0
		var in_group := false
		if event.is_action_pressed(GameActions.TURN_LEFT) or event.is_action_pressed(GameActions.STRAFE_LEFT):
			direction = -1
		elif event.is_action_pressed(GameActions.TURN_RIGHT) or event.is_action_pressed(GameActions.STRAFE_RIGHT):
			direction = 1
		elif event.is_action_pressed(GameActions.MOVE_FORWARD) or event.is_action_pressed(GameActions.MOVE_BACK):
			direction = -1 if event.is_action_pressed(GameActions.MOVE_FORWARD) else 1
			in_group = true
		if direction != 0:
			var steps := layout.inventory_steps(world, direction, in_group)
			_ui_sound(_cue(&"menu_cursor"))
			for i in absi(steps):
				_apply(WorldCommand.Kind.NEXT_POTION if steps > 0 else WorldCommand.Kind.PREVIOUS_POTION)
		elif event.is_action_pressed(GameActions.INTERACT):
			_use_inventory_entry()
		elif event.is_action_pressed(GameActions.CANCEL):
			_toggle_view(layout.potions, layout.toggle_potions)
		return
	if event.is_action_pressed(GameActions.INTERACT):
		if layout.dialogue.is_open():
			_menu_select()
			layout.dialogue.continue_line()
		else:
			_act(WorldCommand.Kind.USE)
		return
	for action: StringName in GameActions.COMMANDS:
		if event.is_action_pressed(action):
			_act(GameActions.COMMANDS[action])
			return


## The spell circle opens with the wand in hand and charge for at least one known spell.
func _open_spells() -> void:
	var rules := world.turn_rules as OeCombatRules
	if rules == null or world.is_input_held() or layout.has_overlay():
		return
	var known := OeCombatRules.known_spells(world)
	if known.is_empty():
		return
	if world.player.weapon != OeCombatRules.WAND:
		layout.message.say(tr("Take the wand in hand to cast a spell"))
		return
	for spell in known:
		var record := rules.spell_record(world, spell)
		if record != null and rules.can_afford(world, record):
			layout.open_spells(world, rules)
			return
	_ui_sound(_cue(&"spell_wrong"))
	layout.message.say(GameText.string_of(world.level.code_strings, layout.spells.NOT_ENOUGH))


## The complete spell's name stays a moment, then the wand casts it.
func _cast(spell: int) -> void:
	await get_tree().create_timer(SPELL_NAME_SECONDS - SPELL_SOUND_LEAD).timeout
	if sound_cues != null:
		_ui_sound(sound_cues.spell_casts.get(spell, -1))
	await get_tree().create_timer(SPELL_SOUND_LEAD).timeout
	if not layout.spells.visible:
		return # something else took the screen
	layout.spells.hide()
	_apply(WorldCommand.Kind.CAST_SPELL, spell)


## After a save from the pause menu.
func show_saved_notice() -> void:
	layout.message.show_saved(world)


## Use on the selected inventory entry.
func _use_inventory_entry() -> void:
	var rules := world.turn_rules as OeCombatRules
	if rules != null and rules.selected_potion(world) == OeCombatRules.QUEST_LOG_ENTRY:
		# The pouch's Quest Log opens the log, as the original's Use does.
		_toggle_view(layout.potions, layout.toggle_potions)
		_toggle_view(layout.quest_log, layout.toggle_quest_log)
	else:
		_apply(WorldCommand.Kind.DRINK_SELECTED)


## A click in the inventory: move the selection as the keys do, then use it on a double click.
func _inventory_clicked(steps: int, use: bool) -> void:
	if steps != 0:
		_ui_sound(_cue(&"menu_cursor"))
	for i in absi(steps):
		_apply(WorldCommand.Kind.NEXT_POTION if steps > 0 else WorldCommand.Kind.PREVIOUS_POTION)
	if use:
		_use_inventory_entry()


## The pause menu opens only in free play: nothing scripted, said or shown
## moving, so a save holds a settled level.
func can_pause() -> bool:
	return (
		clock != null and world.player.health > 0 and not layout.dialogue.is_open()
		and world.code_prompt.is_empty() and not world.shop_open
		and world.scripts.paused_count() == 0 and not _player_moving() and not _monsters_sliding()
	)


## Stops or resumes play while the app's pause menu is open.
func set_paused(on: bool) -> void:
	set_process(not on)
	set_process_unhandled_input(not on)


## As the original: a press during the player's step or turn is taken when it
## ends; while monsters are still moving only a turn is taken.
func _act(command: WorldCommand.Kind) -> void:
	if command in UNPACED_COMMANDS:
		_apply(command)
	elif _player_moving():
		_pending_command = command
	elif command in FREE_TURNS or not _monsters_sliding():
		_apply(command)


func _player_moving() -> bool:
	return view != null and view.player_moving()


func _monsters_sliding() -> bool:
	return view != null and view.monsters_sliding()


## A view opened or closed from the keyboard sounds like a menu choice.
func _toggle_view(panel: Control, toggle: Callable) -> void:
	var was_visible := panel.visible
	toggle.call(world)
	if panel.visible != was_visible:
		_menu_select()


## The sound of a new dialogue line by its style: the party's (style 1) or
## another speaker's; style 4 is silent. Style 2's sound is not ported.
static func speaker_sound(cues: SoundCueData, style: int) -> int:
	if cues == null or style in [2, 4]:
		return -1
	return cues.notice_party if style == 1 else cues.notice


func _cue(cue_name: StringName) -> int:
	return sound_cues.get(cue_name) if sound_cues != null else -1


func _menu_select() -> void:
	_ui_sound(_cue(&"menu_select"))


func _ui_sound(number: int) -> void:
	if sounds != null and number >= 0:
		sounds.play(number)


func _apply(command: WorldCommand.Kind, detail := 0) -> void:
	if clock == null:
		return
	_present(world.apply(command, detail), true)


func _present(events: Array[WorldEvent], animate: bool) -> void:
	if not events.is_empty():
		_queue_tutorials(events)
	for event in events:
		if event.kind == WorldEvent.Kind.LEVEL_CHANGE:
			clock = null
			set_process_unhandled_input(false)
			if event.detail & WorldEvent.LevelChange.FADE != 0 and animate:
				_leave_with_fade.call_deferred(event)
			else:
				level_change_requested.emit.call_deferred(event)
			return
		view.show_event(event)
		var bursts := OeParticles.for_event(world, event)
		if not bursts.is_empty():
			view.show_bursts(bursts)
		var splat := OeParticles.player_splat(world, event)
		if not splat.is_empty():
			view.show_splat(splat.tile, splat.at, splat.alpha, splat.ms)
		var rules := world.turn_rules as OeCombatRules
		var flash := OeParticles.hit_flash(world, event, rules.items if rules != null else null)
		if not flash.is_empty():
			view.flash_thing(flash.thing, flash.colour, flash.ms)
		if event.kind == WorldEvent.Kind.PLAYER_PLACED:
			_shown_tile = event.to_tile # the view has snapped there already
			_shown_facing = event.facing
		layout.handle_world_event(event, world)
		sounds.handle_world_event(event, world)
		if event.kind == WorldEvent.Kind.NOTE_ADDED:
			_ui_sound(_cue(&"notice")) # "added to your quest log" is a kind-3 notice
		elif event.kind == WorldEvent.Kind.SHOP_PURCHASED:
			_menu_select()
	if world.player_tile != _shown_tile or world.player_facing != _shown_facing:
		var speed := 4.0 / 3.0 if OePotions.is_hasted(world.player) else 1.0
		view.follow_player(world.player_tile, world.player_facing, animate and _shown_facing >= 0, speed)
		_shown_tile = world.player_tile
		_shown_facing = world.player_facing
	layout.refresh(world)
