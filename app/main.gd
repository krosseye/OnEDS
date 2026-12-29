extends Control
## Entry scene.
##
## The ROM comes from --rom, else the OE_ROM environment variable, else the last ROM
## that loaded; failing those, the screen offers a file picker.
## Command line (after `--`):
##   --rom=<path to .nds>   open the DS ROM directly
##   --map=<id>             level to play (see DsLevelImporter.LEVELS); without it, the
##                          title screen over the menu level
##   --moves=<keys>         apply moves before showing: F/B move, L/R turn, [/] strafe, U use,
##                          P pass, Q next weapon, C cancel, H drink, </> pick potion, D drink it,
##                          M map, J quest log, I potions, N close text, W one second passes,
##                          X run scripts until idle (GameScreen.apply_moves)
##   --at=<x>,<y>,<n|e|s|w>  debug: put the player there before starting
##   --seed=<n>             fix the seed of the game's randomness; without it each level
##                          entry (new game, load, restart, level change) gets a fresh one
##   --difficulty=<0|1|2>   difficulty setting
##   --screenshot=<png>     save a screenshot after the first frames, then quit
##   --pseudo=1             show the port's own text pseudolocalized: plain text is ROM text or a missed tr()

const CheckpointStore := preload("res://app/checkpoint_store.gd")
const GameSettings := preload("res://app/game_settings.gd")
const Run := preload("res://app/run.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")
const LanguagePickerLayout := preload("res://presentation/layouts/language_picker_layout.gd")
const RomPickerLayout := preload("res://presentation/layouts/rom_picker_layout.gd")
const TravelLayout := preload("res://presentation/layouts/travel_layout.gd")
const BootScreens := preload("res://presentation/session/boot_screens.gd")
const GameScreen := preload("res://presentation/session/game_screen.gd")
const GameText := preload("res://presentation/text/game_text.gd")
const MenuRows := preload("res://presentation/text/menu_rows.gd")
const ModernTheme := preload("res://presentation/themes/modern_theme.gd")

const SETTINGS_PATH := "user://settings.cfg"
## Played behind the title screen; New Game starts FIRST_LEVEL.
const TITLE_LEVEL := "menu"
const FIRST_LEVEL := "m01"
## The title fades in after the boot screens.
const TITLE_FADE_SECONDS := 1.7
## Shape, palette and duration of each startup card.
const BOOT_CARDS: Array[Array] = [[266, 251, 3.0], [180, 167, 3.0], [181, 168, 2.8], [182, 169, 2.7]]
## The port's own banner (docs/third_party.md), not from the game.
const ENGINE_BANNER := preload("res://presentation/art/engine_banner.png")
## Console commands (toggle with `); shipped in release builds too. Loaded at
## run time: it needs the LimboConsole autoload, which a preload can beat.
const DEV_CONSOLE := "res://app/dev_console.gd"

@onready var _status: Label = %Status
var _fs: NitroFs
var _checkpoint_store: CheckpointStore
var _ui_images: DsUiImages
## The title's logo from the ROM, loaded on first use; null when it has none.
var _title_logo: Texture2D
var _travel: TravelLayout
## Settings the next level load uses (also changed by the dev console).
var game_seed := 0
## A seed from --seed or the console: every level entry uses it, for replays and side-by-side checks.
var seed_fixed := false
var difficulty := OeCombatRules.Difficulty.STANDARD
var map_id := "m01"
## The level being played, or null before one is shown.
var screen: GameScreen
var _sound_source := Callable()
## Holds the bank `_sound_source` calls into: a Callable does not keep its object alive.
var _sound_bank: DsSoundBank
var _sound_cues: SoundCueData
## Created on first use by _game_settings().
var _settings_store: GameSettings
## The ROM's languages the port knows (GameSettings.offered()).
var _languages := PackedStringArray()
var _attack_records: Dictionary[int, AttackRecord] = { }
var _item_rules: ItemRuleData
## The playthrough: player, inventory, departed levels and the current entry.
var _run := Run.new()


func _ready() -> void:
	theme = ModernTheme.build()
	GameActions.register_defaults()
	# Before any screen can consume the event: prompts follow the device last used.
	get_tree().root.window_input.connect(
		func(event: InputEvent) -> void:
			if InputPrompts.observe(event):
				InputPrompts.refresh(get_tree()),
	)
	# Only explicit tr() translates: ROM text shown in a Label must never be looked up.
	get_tree().root.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	_game_settings().apply()
	var args := _parse_args()
	if args.has("pseudo"): # dev check: the port's own text shows accented, longer and bracketed
		ProjectSettings.set_setting("internationalization/pseudolocalization/expansion_ratio", 0.3)
		TranslationServer.pseudolocalization_enabled = true
	if not args.has("rom"):
		var path := OS.get_environment("OE_ROM")
		if path.is_empty():
			path = _settings().get_value("rom", "path", "")
		if not path.is_empty():
			args["rom"] = path
	if not args.has("rom") or not _begin(args):
		_offer_rom_picker(args)


## Shows the game for args["rom"]; false when the ROM could not be used.
func _begin(args: Dictionary) -> bool:
	map_id = args.get("map", TITLE_LEVEL)
	var rom: String = args["rom"]
	var level := _load_level(rom, map_id)
	if level == null:
		return false
	var settings := _settings()
	settings.set_value("rom", "path", rom)
	settings.save(SETTINGS_PATH)
	_status.hide()
	var at := Vector2i(-1, -1)
	var facing := -1
	if args.has("at"):
		var at_text: String = args["at"]
		var parts := at_text.split(",")
		at = Vector2i(int(parts[0]), int(parts[1]))
		facing = "nesw".find(parts[2])
	seed_fixed = args.has("seed")
	game_seed = str(args.get("seed", "0")).to_int()
	difficulty = clampi(str(args.get("difficulty", "0")).to_int(), 0, 2) as OeCombatRules.Difficulty
	var records := DsLevelImporter.load_attack_records(_fs)
	if records.ok:
		var found: Dictionary = records.value
		_attack_records.assign(found)
	var item_rules := DsLevelImporter.load_item_rules(_fs)
	if item_rules.ok:
		_item_rules = item_rules.value
	else:
		push_warning(item_rules.error)
	var bank := DsLevelImporter.open_sound_bank(_fs)
	if bank.ok:
		_sound_bank = bank.value
		_sound_source = _sound_bank.clip
		var cues := DsLevelImporter.load_sound_cues(_fs)
		if cues.ok:
			_sound_cues = cues.value
	if map_id == TITLE_LEVEL and not args.has("moves") and not args.has("screenshot"):
		if not _game_settings().has_language() and _languages.size() > 1:
			_ask_language()
		else:
			_play_boot_screens(level)
		return true
	_show(level, at, facing, 0.0)
	if map_id == TITLE_LEVEL:
		_show_title()
	if args.has("moves"):
		screen.apply_moves(args["moves"])
	if args.has("screenshot"):
		_save_screenshot_and_quit(str(args["screenshot"]))
	_add_dev_console()
	return true


func _add_dev_console() -> void:
	if not has_node("DevConsole"):
		var script: GDScript = load(DEV_CONSOLE)
		var console: Node = script.new(self)
		console.name = "DevConsole"
		add_child(console)


## Shows `id`, starting from the ROM or a previous visit.
## The player and inventory carry over. Returns an error, or "" on success.
func open_level(id: String, at := Vector2i(-1, -1), facing := -1, fade_in := 0.0, previous: GridWorld = null) -> String:
	var level: LevelData
	if previous == null:
		var loaded := DsLevelImporter.load_level(_fs, id, _language())
		if not loaded.ok:
			return loaded.error
		level = loaded.value
	else:
		level = previous.level
	map_id = id
	_show(level, at, facing, fade_in, previous)
	return ""


## The running world, or null before a level is shown.
func world() -> GridWorld:
	return screen.world if screen != null else null


func _show(level: LevelData, at: Vector2i, facing: int, fade_in: float, previous: GridWorld = null) -> void:
	_close_travel()
	if screen != null:
		screen.queue_free()
	screen = _start_game(level, at, facing, fade_in, previous)


## No usable ROM yet: ask for one. The choice is remembered (user://settings.cfg).
func _offer_rom_picker(args: Dictionary) -> void:
	_status.hide()
	var picker := RomPickerLayout.new()
	add_child(picker)
	if args.has("rom"):
		picker.show_problem(tr("Couldn't open %s. %s") % [str(args["rom"]).get_file(), _status.text])
	picker.file_chosen.connect(
		func(path: String) -> void:
			# Two frames so the resting buttons are drawn before the blocking read.
			await get_tree().process_frame
			await get_tree().process_frame
			args["rom"] = path
			if _begin(args):
				picker.queue_free()
			else:
				picker.show_problem(tr("Couldn't open %s. %s") % [path.get_file(), _status.text]),
	)


## The one settings object; the ROM path shares its file.
func _settings() -> ConfigFile:
	return _game_settings().raw()


func _game_settings() -> GameSettings:
	if _settings_store == null:
		_settings_store = GameSettings.new(SETTINGS_PATH)
	return _settings_store


func _on_setting_changed(section: String, key: String, value: Variant) -> void:
	_game_settings().set_value(section, key, value)
	_game_settings().apply()
	if section == "text":
		_reload_title()


## The language to load: the setting, or one the ROM has when it lacks that one.
func _language() -> String:
	var chosen := _game_settings().language()
	return chosen if _languages.is_empty() or _languages.has(chosen) else GameSettings.preferred(_languages)


## First run: the player picks one of the ROM's languages; the boot screens and
## title follow in it.
func _ask_language() -> void:
	var picker := LanguagePickerLayout.new(
		GameSettings.language_options(_languages),
		GameSettings.preferred(_languages),
	)
	add_child(picker)
	var chosen: String = await picker.language_chosen
	picker.queue_free()
	_game_settings().set_value("text", "language", chosen)
	_game_settings().apply()
	var loaded := DsLevelImporter.load_level(_fs, TITLE_LEVEL, _language())
	if not loaded.ok:
		_status.text = loaded.error
		_offer_rom_picker({ "rom": _settings().get_value("rom", "path", "") })
		return
	_play_boot_screens(loaded.value)


## The language changed on the title's settings screen: the title again in it,
## settings still open.
func _reload_title() -> void:
	var loaded := DsLevelImporter.load_level(_fs, TITLE_LEVEL, _language())
	if not loaded.ok:
		push_warning("Language change failed: %s" % loaded.error)
		return
	_show(loaded.value, Vector2i(-1, -1), -1, 0.0)
	_show_title()
	screen.open_title_settings()


## Composition root: the app picks the game's rules and the seed
## (docs/architecture.md), and handles level changes.
func _start_game(level: LevelData, at: Vector2i, facing: int, fade_in: float, previous: GridWorld) -> GameScreen:
	_run.enter(at, facing, previous)
	var game_world: GridWorld
	if previous == null:
		game_world = _fresh_world(level, game_seed, difficulty)
	else:
		DsLevelImporter.add_looks(_fs, previous.level)
		game_world = previous.copy_level_state()
	if not seed_fixed:
		game_world.reseed(randi()) # the original's rolls never repeat between entries
	if not _attack_records.is_empty():
		var rules := OeCombatRules.new(_attack_records, difficulty)
		rules.items = _item_rules
		rules.sounds = _sound_cues
		game_world.turn_rules = rules
	game_world.player = _run.player
	game_world.inventory = _run.inventory
	if at.x >= 0 and at != game_world.player_tile: # a loaded game stands there already
		game_world.player_tile = at
		game_world.player_from = at
	if facing >= 0:
		game_world.player_facing = facing
	var started := GameScreen.new()
	started.sound_cues = _sound_cues
	started.screen_shake = _game_settings().get_value("accessibility", "screen_shake")
	started.minimap = _game_settings().get_value("display", "minimap")
	started.print_text = _game_settings().get_value("accessibility", "print_text")
	started.text_wobble = _game_settings().get_value("accessibility", "text_wobble")
	started.far_labels = _game_settings().get_value("display", "far_labels")
	add_child(started)
	started.level_change_requested.connect(_change_level)
	started.restart_requested.connect(_restart_after_defeat)
	started.continue_requested.connect(_show_saved_games)
	started.main_menu_requested.connect(_return_to_title_after_defeat)
	started.pause_requested.connect(_open_pause)
	started.start(game_world, _sound_source, fade_in, previous != null, theme, _has_saved_game())
	return started


func _fresh_world(level: LevelData, seed_value: int, setting: OeCombatRules.Difficulty) -> GridWorld:
	var crystal := _item_rules.crystal if _item_rules != null else null
	var game_world := GridWorld.new(level, OeScriptHandler.new(crystal, _sound_cues), seed_value)
	game_world.corpse_frame = OeScriptHandler.CORPSE_FRAME
	OeCombatRules.apply_difficulty(game_world, setting)
	return game_world


## The boot screens, then the title menu.
func _play_boot_screens(title_level: LevelData) -> void:
	var cards: Array[Array] = []
	if _ui_images != null:
		for card in BOOT_CARDS:
			var shape: int = card[0]
			var palette: int = card[1]
			var image := _ui_images.image(shape, palette)
			if image != null:
				cards.append([ImageTexture.create_from_image(image), card[2]])
	var boot := BootScreens.new()
	add_child(boot)
	boot.play(cards, ENGINE_BANNER)
	var skipped: bool = await boot.finished
	boot.queue_free()
	_show(title_level, Vector2i(-1, -1), -1, 0.0 if skipped else TITLE_FADE_SECONDS)
	_show_title()
	_add_dev_console()


func _show_title() -> void:
	var music := _sound_cues.title_music if _sound_cues != null else -1
	var settings := _game_settings()
	if _title_logo == null:
		var logo := DsLevelImporter.load_title_logo(_fs)
		_title_logo = ImageTexture.create_from_image(logo) if logo != null else null
	var chosen := screen.show_title(
		music,
		_has_saved_game(),
		settings.categories(_languages),
		settings.values(),
		_title_logo,
	)
	chosen.connect(_new_game)
	if not screen.setting_changed.is_connected(_on_setting_changed):
		screen.setting_changed.connect(_on_setting_changed)


## The setting screen, lore pages and first Entry page, as Continue opens the slots.
func _new_game() -> void:
	var source := screen
	source.set_checkpoint_source_visible(false)
	var panel := _open_travel().panel
	panel.back_requested.connect(
		func() -> void:
			_close_travel()
			source.set_checkpoint_source_visible(true),
	)
	panel.setting_chosen.connect(
		func(setting: int) -> void:
			difficulty = setting as OeCombatRules.Difficulty,
	)
	panel.enter_requested.connect(_start_new_game)
	var lore: Array[Texture2D] = []
	for number in (_ui_images.lore_count() if _ui_images != null else 0):
		var page := _ui_images.lore_page(number)
		if page != null: # a missing image skips its page
			lore.append(ImageTexture.create_from_image(page))
	var title := DsLevelImporter.load_title(_fs, FIRST_LEVEL, _language())
	panel.offer_new_game(
		lore,
		title if not title.is_empty() else FIRST_LEVEL,
		_entry_texture(OeLevels.number_for(FIRST_LEVEL)),
		world().level.menu_strings,
	)


func _start_new_game() -> void:
	_close_travel()
	_run = Run.new()
	var error := open_level(FIRST_LEVEL, Vector2i(-1, -1), -1, 1.0)
	if not error.is_empty():
		push_warning("New game failed: %s" % error)


func _return_to_title_after_defeat() -> void:
	var loaded := DsLevelImporter.load_level(_fs, TITLE_LEVEL, _language())
	if not loaded.ok:
		push_warning("Return to title failed: %s" % loaded.error)
		return
	_run = Run.new()
	map_id = TITLE_LEVEL
	var title_level: LevelData = loaded.value
	_show(title_level, Vector2i(-1, -1), -1, TITLE_FADE_SECONDS)
	_show_title()


## Restart after defeat from the state and player of this visit's entry.
func _restart_after_defeat() -> void:
	_run.restart(world().player if world() != null else null)
	var error := open_level(map_id, _run.entry_at, _run.entry_facing, 1.0, _run.entry_world)
	if not error.is_empty():
		push_warning("Restart of %s failed: %s" % [map_id, error])


func _change_level(change: WorldEvent) -> void:
	var id := OeLevels.id_for(change.value)
	var origin := world()
	var previous: GridWorld = _run.departed.get(id)
	if origin != null and origin.level.id == id:
		previous = origin
	var level: LevelData
	if previous == null:
		var loaded := DsLevelImporter.load_level(_fs, id, _language())
		if not loaded.ok:
			push_warning("Level change to %s failed: %s" % [id, loaded.error])
			screen.resume_after_failed_transition()
			return
		level = loaded.value
	else:
		level = previous.level
	if origin != null:
		origin.level_totals += MenuRows.visit_share(origin.player, _run.entry_player)
	var arrive := _arrive.bind(level, change, origin, previous)
	# Both scripted exits and fire portals between playable maps use the scroll.
	if origin == null or not DsLevelImporter.LEVELS.has(origin.level.id) or not DsLevelImporter.LEVELS.has(id):
		arrive.call()
	else:
		var panel := _open_travel().panel
		panel.enter_requested.connect(arrive)
		panel.save_requested.connect(_save_at_travel.bind(change, origin))
		var title := level.title if not level.title.is_empty() else id
		var map := _ui_images.portal_map() if _ui_images != null else null
		var map_texture := ImageTexture.create_from_image(map) if map != null else null
		var animation: Dictionary[Vector2i, SpriteFrames] = { }
		if map != null:
			var known := 0
			for visited: String in _run.departed:
				var number := OeLevels.number_for(visited)
				if number >= 0:
					known |= 1 << number
			animation = _ui_images.portal_map_animation(OeLevels.number_for(origin.level.id), change.value, known)
		panel.offer_portal(
			title,
			map_texture,
			_entry_texture(change.value),
			level.menu_strings,
			_slot_names(),
			animation,
		)
		var source := OeLevels.number_for(origin.level.id)
		if source >= 0 and change.detail & WorldEvent.LevelChange.COMPLETE != 0:
			var bit := 1 << source
			if origin.player.levels_completed & bit == 0:
				origin.player.levels_completed |= bit
				# This visit is banked above.
				panel.show_completion(origin.level.title, MenuRows.completion_rows(origin, null))


func _arrive(level: LevelData, change: WorldEvent, origin: GridWorld, previous: GridWorld) -> void:
	if origin != null and origin.level.id != TITLE_LEVEL:
		origin.replay = null
		_run.departed[origin.level.id] = origin
	map_id = level.id
	var fade := 1.0 if change.detail & WorldEvent.LevelChange.FADE != 0 else 0.0
	_show(level, change.to_tile, change.facing, fade, previous)
	print("Level change to %s at %s" % [map_id, change.to_tile])


func _entry_texture(map_number: int) -> Texture2D:
	var image := _ui_images.entry_preview(map_number) if _ui_images != null else null
	return ImageTexture.create_from_image(image) if image != null else null


func _open_travel() -> TravelLayout:
	_close_travel()
	_travel = TravelLayout.new(theme)
	add_child(_travel)
	return _travel


func _close_travel() -> void:
	if _travel != null:
		_travel.hide()
		_travel.queue_free()
		_travel = null


## The save slots of the loaded ROM's release, or null before one is loaded.
func checkpoint_store() -> CheckpointStore:
	return _checkpoint_store


func _has_saved_game() -> bool:
	if _checkpoint_store == null:
		return false
	for slot in CheckpointStore.SLOT_COUNT:
		if not _checkpoint_store.read_checkpoint(slot).is_empty():
			return true
	return false


func _slot_names() -> PackedStringArray:
	var names := PackedStringArray()
	for slot in CheckpointStore.SLOT_COUNT:
		var saved := _checkpoint_store.read_checkpoint(slot)
		var title := ""
		if not saved.is_empty():
			var map: String = saved.map
			var bias: int = Time.get_time_zone_from_system().get("bias", 0)
			title = DsLevelImporter.load_title(_fs, map, _language())
			if title.is_empty():
				title = map
			title = MenuRows.slot_label(title, saved, bias)
		elif _checkpoint_store.has_file(slot):
			title = tr("Unreadable save") # not "Empty": saving over it asks first
		names.append(title)
	return names


func _save_at_travel(slot: int, change: WorldEvent, origin: GridWorld) -> void:
	var saved := _run.checkpoint(
		OeLevels.id_for(change.value),
		change.to_tile,
		change.facing,
		origin,
		game_seed,
		difficulty,
	)
	var result := _checkpoint_store.write_slot(slot, saved)
	if result == OK:
		_travel.panel.show_entry()
	else:
		_travel.panel.show_error(tr("Couldn't save the game. %s") % error_string(result))


## The pause menu: play stops until Back, a save or a load.
func _open_pause() -> void:
	screen.set_paused(true)
	var panel := _open_travel().panel
	panel.back_requested.connect(_close_pause)
	panel.save_requested.connect(_save_mid_level)
	panel.load_requested.connect(_continue_saved_game)
	panel.restart_requested.connect(
		func() -> void:
			_close_travel()
			_restart_after_defeat(),
	)
	panel.title_requested.connect(
		func() -> void:
			_close_travel()
			_return_to_title_after_defeat(),
	)
	var walker := world().player
	panel.gallery_paged.connect(
		func(number: int) -> void:
			walker.gallery_page = number,
	)
	var strings := world().level.menu_strings
	panel.offer_pause(
		_slot_names(),
		strings,
		MenuRows.status_rows(world(), _run.entry_player, difficulty, _item_rules),
		gallery_pages(_ui_images, walker.gallery, strings),
		walker.gallery_page,
		effect_icons(_ui_images),
	)


## Effects Help's icon strip, or null without the DS images.
static func effect_icons(images: DsUiImages) -> Texture2D:
	var image := images.effect_icons() if images != null else null
	return ImageTexture.create_from_image(image) if image != null else null


## The unlocked gallery images as [texture, caption, number].
static func gallery_pages(images: DsUiImages, unlocked: int, strings: PackedStringArray) -> Array:
	var pages := []
	if images == null:
		return pages
	for number in images.gallery_count():
		var image := images.gallery_image(number) if unlocked & (1 << number) else null
		if image != null:
			var caption := GameText.menu(strings, images.gallery_caption(number), "")
			pages.append([ImageTexture.create_from_image(image), caption, number])
	return pages


func _close_pause() -> void:
	_close_travel()
	if screen != null:
		screen.set_paused(false)


## Saves where the player stands; the level resumes as it is now, and a later
## restart still goes back to how it was entered.
func _save_mid_level(slot: int) -> void:
	var here := world()
	var saved := _run.checkpoint(here.level.id, here.player_tile, here.player_facing, here, game_seed, difficulty)
	saved["entry"] = _run.entry_record()
	var result := _checkpoint_store.write_slot(slot, saved)
	if result == OK and _travel.panel.quit_after_save:
		_close_travel()
		_return_to_title_after_defeat() # Main Menu's Save Game
	elif result == OK:
		_close_pause()
		screen.show_saved_notice()
	else:
		_travel.panel.show_error(tr("Couldn't save the game. %s") % error_string(result))


func _show_saved_games() -> void:
	var source := screen
	source.set_checkpoint_source_visible(false)
	var panel := _open_travel().panel
	panel.back_requested.connect(
		func() -> void:
			_close_travel()
			source.set_checkpoint_source_visible(true),
	)
	panel.load_requested.connect(_continue_saved_game)
	panel.offer_load(_slot_names(), world().level.menu_strings)


func _continue_saved_game(slot: int) -> void:
	var saved := _checkpoint_store.read_checkpoint(slot)
	if saved.is_empty() or not _prepare_checkpoint(saved):
		_travel.panel.show_error(tr("Couldn't load this saved game."))


func _prepare_checkpoint(saved: Dictionary) -> bool:
	var player_save: Dictionary = saved.player
	var inventory_save: Dictionary = saved.inventory
	var visits: Dictionary = saved.visits
	var map: String = saved.map
	var saved_player := Fighter.from_save(player_save)
	var saved_inventory := Inventory.from_save(inventory_save)
	if saved_player == null or saved_inventory == null:
		return false
	var restored: Dictionary[String, GridWorld] = { }
	for id: String in visits:
		var progress: Dictionary = visits[id]
		# The others get their looks when shown (_start_game).
		var loaded := DsLevelImporter.load_level(_fs, id, _language(), id == map)
		if not loaded.ok:
			return false
		var visit := _saved_world(loaded, saved)
		if not visit.load_level_progress(progress):
			return false
		restored[id] = visit
	var previous: GridWorld = restored.get(map)
	var level: LevelData
	if previous == null:
		var loaded := DsLevelImporter.load_level(_fs, map, _language())
		if not loaded.ok:
			return false
		level = loaded.value
	else:
		level = previous.level
	var entry: Variant = _saved_entry(saved, level)
	if entry == null:
		return false
	var panel := _travel.panel
	panel.enter_requested.connect(
		_resume_checkpoint.bind(saved, saved_player, saved_inventory, restored, level, previous, entry)
	)
	var title := level.title if not level.title.is_empty() else level.id
	panel.offer_entry(title, _entry_texture(OeLevels.number_for(level.id)), level.menu_strings)
	return true


func _resume_checkpoint(
	saved: Dictionary,
	saved_player: Fighter,
	saved_inventory: Inventory,
	restored: Dictionary[String, GridWorld],
	level: LevelData,
	previous: GridWorld,
	entry: Array,
) -> void:
	game_seed = saved.seed
	difficulty = saved.difficulty
	_run = Run.new()
	_run.player = saved_player
	_run.inventory = saved_inventory
	_run.departed = restored
	map_id = saved.map
	var tile: Vector2i = saved.tile
	var facing: int = saved.facing
	_show(level, tile, facing, 1.0, previous)
	if not entry.is_empty(): # _show entered where the save resumes; a mid-level save restarts from its own entry
		_run.entry_at = entry[0]
		_run.entry_facing = entry[1]
		_run.entry_player = entry[2]
		_run.entry_inventory = entry[3]
		_run.entry_world = entry[4]


## A mid-level save's entry record as [tile, facing, player, inventory, world
## or null]; [] when the save has none (a portal save enters where it resumes);
## null when it is damaged. `saved` passed CheckpointStore.is_checkpoint.
func _saved_entry(saved: Dictionary, level: LevelData) -> Variant:
	if not saved.has("entry"):
		return []
	var entry: Dictionary = saved.entry
	var player_save: Dictionary = entry.player
	var inventory_save: Dictionary = entry.inventory
	var entry_player := Fighter.from_save(player_save)
	var entry_inventory := Inventory.from_save(inventory_save)
	if entry_player == null or entry_inventory == null:
		return null
	var entry_world: GridWorld = null
	var progress: Dictionary = entry.progress
	if not progress.is_empty():
		var loaded := DsLevelImporter.load_level(_fs, level.id, _language(), false)
		if not loaded.ok:
			return null
		entry_world = _saved_world(loaded, saved)
		if not entry_world.load_level_progress(progress):
			return null
	return [entry.tile, entry.facing, entry_player, entry_inventory, entry_world]


## A fresh world for a loaded level with a checkpoint's seed and difficulty.
func _saved_world(loaded: DecodeResult, saved: Dictionary) -> GridWorld:
	var level: LevelData = loaded.value
	var seed_value: int = saved.seed
	var setting: OeCombatRules.Difficulty = saved.difficulty
	return _fresh_world(level, seed_value, setting)


func _load_level(rom_path: String, level_id: String) -> LevelData:
	var rom := FileAccess.get_file_as_bytes(rom_path)
	if rom.is_empty():
		_status.text = tr("The file could not be read.")
		return null
	var opened := NitroFs.open(rom)
	if not opened.ok:
		_status.text = opened.error
		return null
	_fs = opened.value
	var images := DsUiImages.open(_fs)
	_ui_images = images.value if images.ok else null
	var id := ReleaseCheck.identify(_fs, ReleaseCheck.load_known())
	# Keyed on the release's contents: a re-dumped or trimmed copy finds the same saves.
	_checkpoint_store = CheckpointStore.new("user://saves".path_join(id.release_id))
	_languages = GameSettings.offered(id.facts.get("languages", PackedStringArray()))
	match id.status:
		ReleaseCheck.Status.KNOWN:
			print(
				"Recognised release %s (%s, revision %d)"
				% [id.release.get("source"), id.facts["region"], id.facts["revision"]]
			)
		ReleaseCheck.Status.PARTIAL:
			push_warning(
				"This image differs from the known %s release in %d entries (%s); trying anyway."
				% [id.facts["game_code"], id.differing.size(), ", ".join(id.differing.slice(0, 5))]
			)
		ReleaseCheck.Status.UNKNOWN:
			push_warning("Unrecognised image (game code %s); trying anyway." % id.facts["game_code"])
	var loaded := DsLevelImporter.load_level(_fs, level_id, _language())
	if not loaded.ok:
		_status.text = loaded.error
		return null
	return loaded.value


func _save_screenshot_and_quit(path: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(path)
	print("screenshot %s: %s" % [path, error_string(err)])
	get_tree().quit()


func _parse_args() -> Dictionary:
	var args := { }
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			args[arg.trim_prefix("--").get_slice("=", 0)] = arg.get_slice("=", 1)
	return args
