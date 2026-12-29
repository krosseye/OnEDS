extends CanvasLayer
## Places the single-screen HUD, cinematic letterbox and overlays.

const DialoguePanel := preload("res://presentation/panels/dialogue_panel.gd")
const MessagePanel := preload("res://presentation/panels/message_panel.gd")
const TitleCard := preload("res://presentation/widgets/title_card.gd")
const StatusPanel := preload("res://presentation/panels/status_panel.gd")
const ContextPromptPanel := preload("res://presentation/panels/context_prompt_panel.gd")
const MapPanel := preload("res://presentation/panels/map_panel.gd")
const WandChatPanel := preload("res://presentation/panels/wand_chat_panel.gd")
const HeldWeaponPanel := preload("res://presentation/panels/held_weapon_panel.gd")
const AttackMarker := preload("res://presentation/panels/attack_marker.gd")
const DefeatPanel := preload("res://presentation/panels/defeat_panel.gd")
const MoodPanel := preload("res://presentation/panels/mood_panel.gd")
const CodePanel := preload("res://presentation/panels/code_panel.gd")
const SpellPanel := preload("res://presentation/panels/spell_panel.gd")
const QuestLogPanel := preload("res://presentation/panels/quest_log_panel.gd")
const PotionPanel := preload("res://presentation/panels/potion_panel.gd")
const ShopPanel := preload("res://presentation/panels/shop_panel.gd")
const TutorialPanel := preload("res://presentation/panels/tutorial_panel.gd")
const DiagnosticsPanel := preload("res://presentation/panels/diagnostics_panel.gd")
const ModernTheme := preload("res://presentation/themes/modern_theme.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")

const LETTERBOX_HEIGHT := 70
const CORNER_MAP := 192
## The whole map's largest side.
const WHOLE_MAP := 680
const MARGIN := 24
## The original draws the held weapon in this part of its 4:3 view.
const HELD_WEAPON_BOX := Rect2(0.465, 1.0 / 3.0, 0.5, 2.0 / 3.0)

var dialogue: DialoguePanel
var message: MessagePanel
var name_title: TitleCard
var status: StatusPanel
var context_prompt: ContextPromptPanel
var map: MapPanel
var wand_chat: WandChatPanel
var held_weapon: HeldWeaponPanel
var attack_marker: AttackMarker
var _black: ColorRect
var defeat: DefeatPanel
var mood: MoodPanel
var code: CodePanel
var spells: SpellPanel
## Off: no corner map; the whole map still opens.
var minimap := true
var quest_log: QuestLogPanel
var potions: PotionPanel
var shop: ShopPanel
var tutorial: TutorialPanel
var diagnostics: DiagnosticsPanel
var _letterbox: Array[ColorRect] = []
var _root: Control
var _scrim: ColorRect


func _init(theme: Theme = null) -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = theme if theme != null else ModernTheme.build()
	add_child(_root)
	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 1.0
		bar.anchor_bottom = bar.anchor_top
		bar.offset_top = 0 if top else -LETTERBOX_HEIGHT
		bar.offset_bottom = LETTERBOX_HEIGHT if top else 0
		bar.visible = false
		_root.add_child(bar)
		_letterbox.append(bar)
		if not top:
			# The DS's touch-screen Skip.
			var skip := Label.new()
			skip.theme_type_variation = &"HintText"
			InputPrompts.show(skip, tr("{cancel}  ·  Skip"))
			skip.set_anchors_preset(Control.PRESET_FULL_RECT)
			skip.offset_right = -MARGIN
			skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			skip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			bar.add_child(skip)

	held_weapon = HeldWeaponPanel.new()
	_root.add_child(held_weapon)
	attack_marker = AttackMarker.new()
	_root.add_child(attack_marker)

	status = StatusPanel.new()
	status.blow_delay_s = MessagePanel.BLOW_DELAY_S
	_root.add_child(status)

	context_prompt = ContextPromptPanel.new()
	context_prompt.blow_delay_s = MessagePanel.BLOW_DELAY_S
	context_prompt.set_anchors_preset(Control.PRESET_CENTER)
	context_prompt.offset_left = -132
	context_prompt.offset_right = 132
	context_prompt.offset_top = 34
	context_prompt.offset_bottom = 34
	_root.add_child(context_prompt)

	# Top left: its own corner, apart from the messages (top centre) and the
	# HUD's notices (bottom left).
	wand_chat = WandChatPanel.new()
	wand_chat.anchor_right = 0.25
	wand_chat.offset_left = MARGIN
	wand_chat.offset_top = MARGIN
	wand_chat.offset_right = -MARGIN / 2.0
	_root.add_child(wand_chat)

	mood = MoodPanel.new()
	mood.set_anchors_preset(Control.PRESET_CENTER_TOP)
	mood.grow_horizontal = Control.GROW_DIRECTION_BOTH
	mood.offset_top = MARGIN + LETTERBOX_HEIGHT
	_root.add_child(mood)

	_scrim = ColorRect.new()
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.color = _root.get_theme_color(&"scrim", &"OverlayBackdrop")
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.hide()
	_root.add_child(_scrim)

	map = MapPanel.new()
	_root.add_child(map)

	dialogue = DialoguePanel.new()
	dialogue.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dialogue.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dialogue.offset_bottom = -LETTERBOX_HEIGHT - MARGIN
	_root.add_child(dialogue)

	code = CodePanel.new()
	code.set_anchors_preset(Control.PRESET_CENTER)
	code.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(code)

	spells = SpellPanel.new()
	spells.set_anchors_preset(Control.PRESET_CENTER)
	spells.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(spells)

	quest_log = QuestLogPanel.new()
	quest_log.set_anchors_preset(Control.PRESET_CENTER)
	_root.add_child(quest_log)

	potions = PotionPanel.new()
	potions.set_anchors_preset(Control.PRESET_CENTER)
	potions.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(potions)

	shop = ShopPanel.new()
	shop.set_anchors_preset(Control.PRESET_CENTER)
	shop.grow_vertical = Control.GROW_DIRECTION_BOTH # sized by its rows, like the inventory
	_root.add_child(shop)
	# Gaya's mood and her reply to an offer show over the shop.
	_root.move_child(mood, -1)
	_root.move_child(dialogue, -1)

	message = MessagePanel.new()
	message.anchor_left = 0.25
	message.anchor_right = 0.75
	message.offset_top = MARGIN
	_root.add_child(message)
	# Bosses' and rooms' names; apart from the HUD's level title card, as the
	# HUD is hidden in cinematics.
	name_title = TitleCard.new()
	_root.add_child(name_title)
	message.title_shown.connect(name_title.show_title)

	defeat = DefeatPanel.new()
	_root.add_child(defeat)

	tutorial = TutorialPanel.new()
	tutorial.set_anchors_preset(Control.PRESET_CENTER)
	tutorial.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(tutorial)

	diagnostics = DiagnosticsPanel.new()
	diagnostics.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, MARGIN)
	_root.add_child(diagnostics)

	_root.resized.connect(_place_panels)
	_place_panels()


## Forward world events to panels that react to them.
func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	for panel: Node in [
		dialogue,
		message,
		status,
		context_prompt,
		map,
		wand_chat,
		held_weapon,
		attack_marker,
		defeat,
		mood,
		code,
		shop,
	]:
		panel.call(&"handle_world_event", event, world)
	if event.kind in [WorldEvent.Kind.CINEMATIC_STARTED, WorldEvent.Kind.CINEMATIC_ENDED]:
		for bar in _letterbox:
			bar.visible = event.kind == WorldEvent.Kind.CINEMATIC_STARTED
	if event.kind in [
		WorldEvent.Kind.CINEMATIC_STARTED,
		WorldEvent.Kind.PLAYER_DEFEATED,
		WorldEvent.Kind.DIALOG,
		WorldEvent.Kind.CODE_DIALOG,
		WorldEvent.Kind.SHOP_OPENED,
	]:
		_close_views()
	elif event.kind == WorldEvent.Kind.CODE_PROMPT and code.visible:
		_close_views()
	if event.kind == WorldEvent.Kind.BLACKOUT:
		_script_fade(event.value == 1, event.duration_ms / 1000.0, event.detail == 1)


## A fade in clears any black first; a fade out without "stays" lifts the black
## once it is done.
func _script_fade(fade_in: bool, seconds: float, stays: bool) -> void:
	clear_black()
	if fade_in:
		fade_from_black(seconds)
		return
	await fade_to_black(seconds)
	if not stays:
		clear_black()


func refresh(world: GridWorld) -> void:
	shop.refresh(world)
	var overlay := has_overlay()
	var show_hud := not (world.defeated or world.cinematic or dialogue.is_open() or overlay)
	_scrim.visible = overlay and not world.defeated
	status.visible = show_hud
	map.visible = (show_hud and minimap) or map.mode == MapPanel.Mode.WHOLE
	if status.visible:
		status.refresh(world)
	if map.visible:
		map.refresh(world)
	mood.refresh(world, dialogue.in_conversation())
	# The wand is raised in a conversation it speaks in; otherwise no weapon in
	# cinematics or while a dialogue box is open.
	var wand_talks := dialogue.is_open() and dialogue.wand_spoke
	held_weapon.refresh(world, wand_talks)
	held_weapon.visible = wand_talks or not (world.defeated or world.cinematic or dialogue.is_open() or shop.visible)
	quest_log.refresh(world)
	potions.refresh(world)
	if show_hud and not world.is_player_locked():
		context_prompt.refresh(world)
	else:
		context_prompt.hide()


## Whether the whole-level map is open (rather than the corner map).
func has_whole_map() -> bool:
	return map.mode == MapPanel.Mode.WHOLE


func has_overlay() -> bool:
	return (
		code.visible or tutorial.visible or quest_log.visible or potions.visible \
				or shop.visible
		or spells.visible or map.mode == MapPanel.Mode.WHOLE
	)


func toggle_diagnostics() -> void:
	diagnostics.set_enabled(not diagnostics.visible)


## Covers the screen in black and fades it away over `seconds`.
func fade_from_black(seconds: float) -> void:
	var cover := ColorRect.new()
	cover.color = Color.BLACK
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cover)
	var tween := cover.create_tween()
	tween.tween_property(cover, "modulate:a", 0.0, seconds)
	tween.tween_callback(cover.queue_free)


## Covers the screen with black over `seconds`; the cover stays until cleared.
func fade_to_black(seconds: float) -> Signal:
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	var tween := _black.create_tween()
	tween.tween_property(_black, "color:a", 1.0, seconds)
	return tween.finished


func clear_black() -> void:
	if _black != null:
		_black.queue_free()
		_black = null


## Moves to the inventory's next (1) or previous (-1) group's first entry,
## or with `in_group` to the next or previous entry within the group.
func inventory_steps(world: GridWorld, direction: int, in_group := false) -> int:
	return PotionPanel.steps_in_group(world, direction) if in_group else PotionPanel.steps_to_group(world, direction)


func toggle_potions(world: GridWorld) -> void:
	if _can_open_view(world):
		var opening := not potions.visible
		_close_views()
		potions.visible = opening
		refresh(world)


func open_spells(world: GridWorld, rules: OeCombatRules) -> void:
	if _can_open_view(world):
		_close_views()
		spells.open(world, rules)
		refresh(world)


func toggle_quest_log(world: GridWorld) -> void:
	if _can_open_view(world):
		var opening := not quest_log.visible
		_close_views()
		quest_log.visible = opening
		refresh(world)


func toggle_map(world: GridWorld) -> void:
	if _can_open_view(world):
		var opening := map.mode == MapPanel.Mode.FOLLOW
		_close_views()
		if opening:
			map.mode = MapPanel.Mode.WHOLE
			_place_map()
		refresh(world)


func _can_open_view(world: GridWorld) -> bool:
	return not (
		world.defeated or world.cinematic or code.visible or dialogue.is_open() or tutorial.visible or shop.visible
	)


func _close_views() -> void:
	spells.hide()
	potions.hide()
	quest_log.hide()
	if map.mode == MapPanel.Mode.WHOLE:
		map.mode = MapPanel.Mode.FOLLOW
		_place_map()


func _place_panels() -> void:
	var width := maxf(0, _root.size.x - 2 * MARGIN)
	for entry: Array in [
		[dialogue, 820],
		[quest_log, 680],
		[potions, 560],
		[shop, 620],
		[tutorial, 620],
		[code, 420],
		[spells, 520],
	]:
		var panel: Control = entry[0]
		var panel_width: float = entry[1]
		var half := minf(width, panel_width) / 2.0
		panel.offset_left = -half
		panel.offset_right = half
	var half_height := maxf(0, minf(470, _root.size.y - 2 * MARGIN)) / 2.0
	quest_log.offset_top = -half_height
	quest_log.offset_bottom = half_height
	_place_held_weapon()
	_place_map()


func _place_held_weapon() -> void:
	var screen := _root.size
	var area_width := minf(screen.x, screen.y * 4.0 / 3.0)
	var left := (screen.x - area_width) / 2.0
	held_weapon.position = Vector2(
		left + HELD_WEAPON_BOX.position.x * area_width,
		HELD_WEAPON_BOX.position.y * screen.y,
	)
	held_weapon.size = Vector2(HELD_WEAPON_BOX.size.x * area_width, HELD_WEAPON_BOX.size.y * screen.y)
	attack_marker.place(Rect2(left, 0, area_width, screen.y))


func _place_map() -> void:
	if map.mode == MapPanel.Mode.FOLLOW:
		map.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		map.offset_left = -CORNER_MAP - MARGIN
		map.offset_right = -MARGIN
		map.offset_top = MARGIN
		map.offset_bottom = MARGIN + CORNER_MAP
	else:
		map.set_anchors_preset(Control.PRESET_CENTER)
		var side := maxf(0, minf(WHOLE_MAP, minf(_root.size.x, _root.size.y) - 2 * MARGIN))
		map.offset_left = -side / 2.0
		map.offset_right = side / 2.0
		map.offset_top = -side / 2.0
		map.offset_bottom = side / 2.0
