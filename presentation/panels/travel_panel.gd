extends PanelContainer
## The save and entry choices. The app owns loading, writing and level flow.

signal save_requested(slot: int)
signal load_requested(slot: int)
signal enter_requested
signal back_requested
## Pause menu: Restart Level confirmed; Main Menu chosen (after any save).
signal restart_requested
signal title_requested
## The gallery now shows image `number` (the pause menu opens on it next time).
signal gallery_paged(number: int)
## New Game: the setting (difficulty 0-2) was chosen.
signal setting_chosen(setting: int)

const GameText := preload("res://presentation/text/game_text.gd")
const HelpPages := preload("res://presentation/text/help_pages.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
## Height of the scrolling Help and Status sheet.
const SHEET_HEIGHT := 340

## The original's pictures filled the screen, black round the scroll; in a
## card that black reads as a pasted box. Near-black reached from the border
## turns clear (dark ink inside the scroll is never reached), its edge faded.
const CUT_DARKNESS := 40.0 / 255.0
const CUT_SOFTNESS := 2

enum Page {
	PORTAL,
	SAVE_SLOTS,
	OVERWRITE,
	ENTER,
	LOAD_SLOTS,
	PAUSE,
	LOAD_CONFIRM,
	HELP,
	HELP_PAGE,
	STATUS,
	MAIN_MENU,
	RESTART,
	COMPLETION,
	GALLERY,
	SETTING,
	LORE,
}

var _page: Page
## Opened from the pause menu: Back returns to it, and loading asks first.
var _paused := false
var _destination: String
var _map: Texture2D
var _art: Texture2D
var _strings: PackedStringArray
var _slots: PackedStringArray
var _heading := Label.new()
var _heading_rule := HSeparator.new()
var _picture := TextureRect.new()
var _map_sprites := Node2D.new()
var _detail := Label.new()
var _error := Label.new()
var _choices := VBoxContainer.new()
## Help pages and the Status sheet scroll here.
var _sheet := ScrollContainer.new()
var _sheet_rows := VBoxContainer.new()
## Status rows from the app: [heading] or [label, value].
var _status: Array = []
## Unlocked gallery images from the app: [texture, caption, number], by number.
var _gallery: Array = []
## The position in _gallery shown.
var _gallery_at := 0
## Effects Help's icon strip (twelve 12 x 12 rows), or null: names only.
var _effect_icons: Texture2D
## New Game's lore pages and the one shown.
var _lore: Array[Texture2D] = []
var _lore_at := 0
## Main Menu's Save Game: the app goes to the title once the save is written.
var quit_after_save := false


func _init() -> void:
	theme_type_variation = &"ModalCard"
	var rows := VBoxContainer.new()
	rows.theme_type_variation = &"CardStack"
	add_child(rows)
	_heading.theme_type_variation = &"PanelHeading"
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_heading)
	rows.add_child(_heading_rule)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.custom_minimum_size.y = 220
	rows.add_child(_picture)
	_picture.add_child(_map_sprites)
	_picture.resized.connect(_place_map_sprites)
	_detail.theme_type_variation = &"DialogueText"
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_detail)
	_error.theme_type_variation = &"HintText"
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_error)
	_sheet.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet.custom_minimum_size.y = SHEET_HEIGHT
	# Room for the scroll bar on the right, as on the settings screen.
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override(&"margin_right", 18)
	_sheet_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_child(_sheet_rows)
	_sheet.add_child(inset)
	rows.add_child(_sheet)
	rows.add_child(_choices)


func offer_portal(
	destination: String,
	map: Texture2D,
	art: Texture2D,
	strings: PackedStringArray,
	slots: PackedStringArray,
	animation: Dictionary[Vector2i, SpriteFrames] = { },
) -> void:
	_destination = destination
	_map = cut_out(map)
	_art = cut_out(art)
	_strings = strings
	_slots = slots
	for child in _map_sprites.get_children():
		child.free()
	for origin in animation:
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = animation[origin]
		sprite.centered = false
		sprite.position = Vector2(origin)
		if sprite.sprite_frames.has_animation(&"pulse"):
			sprite.animation_finished.connect(sprite.play.bind(&"pulse"))
		_map_sprites.add_child(sprite)
	_portal_choices()


## The original's pause menu, its save and load rows.
func offer_pause(
	slots: PackedStringArray,
	strings: PackedStringArray,
	status: Array = [],
	gallery: Array = [],
	gallery_start := -1,
	effect_icons: Texture2D = null,
) -> void:
	_slots = slots
	_effect_icons = effect_icons
	_strings = strings
	_status = status
	_gallery = gallery
	_gallery_at = maxi(
		gallery.find_custom(
			func(page: Array) -> bool:
				return page[2] == gallery_start,
		),
		0,
	)
	_paused = true
	_pause_choices()


func offer_load(slots: PackedStringArray, strings: PackedStringArray) -> void:
	_slots = slots
	_strings = strings
	_show_slots(false)


func offer_entry(destination: String, art: Texture2D, strings: PackedStringArray) -> void:
	_destination = destination
	_art = cut_out(art)
	_strings = strings
	show_entry()


## New Game: the setting screen, the lore pages, then the first level's Entry page.
## Back on the setting screen emits back_requested.
func offer_new_game(lore: Array[Texture2D], destination: String, art: Texture2D, strings: PackedStringArray) -> void:
	_lore.assign(lore.map(cut_out))
	_destination = destination
	_art = cut_out(art)
	_strings = strings
	_choose_setting()


func _choose_setting() -> void:
	_page = Page.SETTING
	_set_page(_menu(27, "Choose Setting:"), null, "")
	var names := ["Normal", "Difficult", "Nightmare"] # msgid
	_slot_row(
		[0, 1, 2].map(
			func(setting: int) -> Array:
				return [_menu(28 + setting, names[setting]), _pick_setting.bind(setting), setting == 0],
		)
	)
	_button(_menu(21, "Back"), back_requested.emit)


func _pick_setting(setting: int) -> void:
	setting_chosen.emit(setting)
	_show_lore(0)


func _show_lore(number: int) -> void:
	if number >= _lore.size():
		show_entry()
		return
	_page = Page.LORE
	_lore_at = number
	_set_page("", _lore[number], "")
	var last := number == _lore.size() - 1
	# The original's places: Skip, Back, then More; an absent one leaves its slot empty.
	_slot_row(
		[
			[] if last else [_menu(228, "Skip"), show_entry, false],
			[] if number == 0 else [_menu(21, "Back"), _show_lore.bind(number - 1), false],
			[_menu(15, "Continue") if last else _menu(226, "More"), _show_lore.bind(number + 1), true],
		]
	)


## Shown before the first flagged exit's usual travel choices.
func show_completion(source: String, rows: Array) -> void:
	_page = Page.COMPLETION
	_set_page(_menu(70, "%1 Completed!").replace("%1", source), null, "")
	_add_stat_rows(rows)
	_sheet.show()
	_sheet.scroll_vertical = 0
	_button(_menu(68, "Continue"), _portal_choices, true)


func show_entry() -> void:
	_page = Page.ENTER
	_set_page(_destination, _art, "")
	_button(_menu(227, "Enter"), enter_requested.emit, true)


func show_error(text: String) -> void:
	_error.text = text
	_error.show()


## Whether this card is the pause menu (not a portal's travel card).
func is_pause() -> bool:
	return _paused


func cancel() -> void:
	match _page:
		Page.SAVE_SLOTS:
			if quit_after_save:
				_main_menu_choices()
			elif _paused:
				_pause_choices()
			else:
				_portal_choices()
		Page.OVERWRITE:
			_show_slots(true)
		Page.LOAD_SLOTS:
			if _paused:
				_pause_choices()
			else:
				back_requested.emit()
		Page.LOAD_CONFIRM:
			_show_slots(false)
		Page.SETTING:
			back_requested.emit()
		Page.LORE:
			if _lore_at > 0:
				_show_lore(_lore_at - 1)
		Page.PAUSE:
			back_requested.emit()
		Page.HELP_PAGE:
			_help_choices()
		Page.HELP, Page.STATUS, Page.MAIN_MENU, Page.RESTART, Page.GALLERY:
			quit_after_save = false
			_pause_choices()


func _pause_choices() -> void:
	_page = Page.PAUSE
	# The original's scroll has no heading; ours names the card with its "Menu".
	_set_page(_menu(13, "Menu"), null, "")
	# One row per group: saves, information, leaving the level, then Back.
	_button(_menu(37, "Save Game"), _show_slots.bind(true), true)
	_button(_menu(42, "Load Game"), _show_slots.bind(false))
	_row(2)
	_group_rule()
	_button(_menu(45, "Status"), _show_status)
	_button(_menu(19, "Help"), _help_choices)
	_button(_menu(263, "Gallery"), _show_gallery, false, not _gallery.is_empty())
	_row(3)
	_group_rule()
	_button(_menu(46, "Restart Level"), _restart_choices)
	_button(_menu(48, "Main Menu"), _main_menu_choices)
	_row(2)
	_group_rule()
	_button(_menu(21, "Back"), cancel)


## Help's list of pages.
func _help_choices() -> void:
	_page = Page.HELP
	_set_page(_menu(19, "Help"), null, "")
	# Grouped like the pause menu: playing, the reference pages, the fine print, Back.
	var P := HelpPages.Page
	for group: Array in [[P.HOW_TO_PLAY], [P.ARMOR, P.EFFECTS, P.ITEMS], [P.LEGALS, P.CREDITS]]:
		for page: HelpPages.Page in group:
			_button(HelpPages.title(_strings, page), _show_help.bind(page), page == P.HOW_TO_PLAY)
		if group.size() > 1:
			_row(group.size())
		_group_rule()
	_button(_menu(21, "Back"), cancel)


func _show_help(page: HelpPages.Page) -> void:
	_page = Page.HELP_PAGE
	_set_page(HelpPages.title(_strings, page), null, "")
	for section: Array in HelpPages.sections(_strings, page):
		var heading: String = section[0]
		var body: String = section[1]
		if not heading.is_empty():
			_sheet_heading(heading)
		if section.size() > 2 and _effect_icons != null:
			var effect_rows: Array = section[2]
			_add_effect_rows(effect_rows)
			continue
		var text := _sheet_label(body, &"DialogueText")
		if page == HelpPages.Page.CREDITS:
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elif page == HelpPages.Page.HOW_TO_PLAY:
			InputPrompts.show(text, body)
	_open_sheet()


## Each effect's DS icon (doubled, unfiltered) before its name.
func _add_effect_rows(rows: Array) -> void:
	var side: int = HelpPages.EFFECT_ICON_SIZE
	for row: Array in rows:
		var line := HBoxContainer.new()
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(side, side) * 2
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var icon_row: int = row[0]
		if icon_row >= 0:
			var atlas := AtlasTexture.new()
			atlas.atlas = _effect_icons
			atlas.region = Rect2(0, icon_row * side, side, side)
			icon.texture = atlas
		line.add_child(icon)
		var title_label := Label.new()
		title_label.theme_type_variation = &"DialogueText"
		title_label.text = row[1]
		line.add_child(title_label)
		_sheet_rows.add_child(line)


## The Status sheet: rows the app worked out from the game.
func _show_status() -> void:
	_page = Page.STATUS
	_set_page(_menu(45, "Status"), null, "")
	_add_stat_rows(_status)
	_open_sheet()


func _add_stat_rows(rows: Array) -> void:
	for row: Array in rows:
		if row.size() == 1:
			_sheet_heading(str(row[0]))
			continue
		var line := HBoxContainer.new()
		for text: String in row:
			var cell := Label.new()
			cell.theme_type_variation = &"DialogueText"
			cell.text = text
			line.add_child(cell)
		(line.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sheet_rows.add_child(line)


## One unlocked image and its caption; the arrows step through the unlocked
## ones and wrap.
func _show_gallery() -> void:
	_page = Page.GALLERY
	var page: Array = _gallery[_gallery_at]
	var picture: Texture2D = page[0]
	var caption: String = page[1]
	_set_page(_menu(263, "Gallery"), picture, caption)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("‹", _page_gallery.bind(-1))
	_button("›", _page_gallery.bind(1))
	_row(2)
	var arrows := _choices.get_child(-1)
	for arrow: Button in arrows.get_children():
		arrow.add_theme_font_size_override(&"font_size", 30)
	var count := Label.new()
	count.theme_type_variation = &"HintText"
	count.text = "%d / %d" % [_gallery_at + 1, _gallery.size()]
	count.custom_minimum_size.x = 96
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrows.add_child(count)
	arrows.move_child(count, 1)
	_button(_menu(21, "Back"), cancel, true)


func _page_gallery(step: int) -> void:
	_gallery_at = posmod(_gallery_at + step, _gallery.size())
	gallery_paged.emit(_gallery[_gallery_at][2])
	_show_gallery()


func _main_menu_choices() -> void:
	_page = Page.MAIN_MENU
	quit_after_save = false
	_set_page("", null, _menu(80, "Return to the main menu?", true))
	_button(
		_menu(40, "Save Game"),
		func() -> void:
			_show_slots(true)
			quit_after_save = true,
		true,
	)
	_button(_menu(41, "Don't Save"), title_requested.emit)
	_button(_menu(21, "Back"), cancel)


func _restart_choices() -> void:
	_page = Page.RESTART
	_set_page("", null, _menu(50, "Restart this level from its start?", true))
	_button(_menu(35, "Yes"), restart_requested.emit)
	_button(_menu(36, "No"), cancel, true)


## Equal slots side by side, each [text, action, primary] or [] for an empty slot.
func _slot_row(slots: Array) -> void:
	var line := HBoxContainer.new()
	_choices.add_child(line)
	for slot: Array in slots:
		var cell: Control
		if slot.is_empty():
			cell = Control.new()
			line.add_child(cell)
		else:
			var text: String = slot[0]
			var action: Callable = slot[1]
			var primary: bool = slot[2]
			cell = _button(text, action, primary, true, line)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_link_row(line)


func _row(count: int) -> void:
	var line := HBoxContainer.new()
	var buttons := _choices.get_children().slice(-count)
	_choices.add_child(line)
	for button: Button in buttons:
		var focused := button.has_focus() # leaving the tree drops focus
		button.reparent(line)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if focused:
			button.grab_focus()
	_link_row(line)


## Left and right stay in the row, stopping at its ends: the engine's nearest-control
## search would jump to a wide button below instead of the next one along.
func _link_row(line: HBoxContainer) -> void:
	var buttons := line.get_children().filter(
		func(node: Node) -> bool:
			return node is Button,
	)
	for i in buttons.size():
		var button: Button = buttons[i]
		button.focus_neighbor_left = button.get_path_to(buttons[maxi(i - 1, 0)])
		button.focus_neighbor_right = button.get_path_to(buttons[mini(i + 1, buttons.size() - 1)])


## A divider between groups of choices, with room above and below.
func _group_rule() -> void:
	var rule := HSeparator.new()
	rule.add_theme_constant_override(&"separation", 18)
	_choices.add_child(rule)


func _sheet_heading(text: String) -> void:
	if _sheet_rows.get_child_count() > 0:
		_sheet_rows.add_child(HSeparator.new())
	var heading := Label.new()
	heading.theme_type_variation = &"HudHeading"
	heading.text = text
	_sheet_rows.add_child(heading)


func _sheet_label(text: String, role: StringName) -> Label:
	var label := Label.new()
	label.theme_type_variation = role
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	_sheet_rows.add_child(label)
	return label


func _open_sheet() -> void:
	_sheet.show()
	_sheet.scroll_vertical = 0
	_button(_menu(21, "Back"), cancel, true)


## Held up or down scrolls a Help page or the Status sheet; its only button is Back.
func _process(delta: float) -> void:
	if _sheet.visible:
		_sheet.get_v_scroll_bar().value += Input.get_axis(&"ui_up", &"ui_down") * GameActions.SCROLL_SPEED * delta


func _unhandled_input(event: InputEvent) -> void:
	if _page == Page.GALLERY:
		var turn := 0
		# One push of the stick sends many events; only the one that crosses into the action turns a page.
		if Input.is_action_just_pressed_by_event(&"ui_left", event):
			turn = -1
		elif Input.is_action_just_pressed_by_event(&"ui_right", event):
			turn = 1
		if turn != 0:
			_page_gallery(turn)
			get_viewport().set_input_as_handled()
		return
	if not _sheet.visible:
		return
	var step := 0
	if event.is_action_pressed(&"ui_page_up"):
		step = -SHEET_HEIGHT
	elif event.is_action_pressed(&"ui_page_down"):
		step = SHEET_HEIGHT
	if step != 0:
		_sheet.scroll_vertical += step
		get_viewport().set_input_as_handled()


## In play, loading first warns that this game's progress goes.
func _confirm_load(slot: int) -> void:
	_page = Page.LOAD_CONFIRM
	_set_page(_slots[slot], null, _menu(240, "Your current progress will be lost.", true))
	_button(_menu(42, "Load Game"), load_requested.emit.bind(slot), true)
	_button(_menu(21, "Back"), cancel)


func _portal_choices() -> void:
	_page = Page.PORTAL
	_set_page(_destination, _map, _menu(260, "Would you like to save your game?", true))
	_button(_menu(37, "Save Game"), _show_slots.bind(true), true)
	_button(_menu(41, "Don't Save"), show_entry)


func _show_slots(saving: bool) -> void:
	_page = Page.SAVE_SLOTS if saving else Page.LOAD_SLOTS
	_set_page(_menu(38, "Saved Games"), null, "")
	var focus_first := true
	for slot in _slots.size():
		var empty := _slots[slot].is_empty()
		var slot_name := _menu(254, "Empty Slot") if empty else _slots[slot]
		var select := (
			_select_slot.bind(slot)
			if saving
			else (_confirm_load.bind(slot) if _paused else load_requested.emit.bind(slot))
		)
		var enabled := saving or not empty
		_button("%d   %s" % [slot + 1, slot_name], select, focus_first and enabled, enabled)
		if enabled:
			focus_first = false
	_button(_menu(21, "Back"), cancel, focus_first)


func _select_slot(slot: int) -> void:
	if _slots[slot].is_empty():
		save_requested.emit(slot)
		return
	_page = Page.OVERWRITE
	_set_page(_slots[slot], null, _menu(26, "Overwrite this saved game?", true))
	_button(_menu(21, "Back"), cancel, true)
	_button(_menu(39, "Save"), save_requested.emit.bind(slot))


func _menu(index: int, fallback: String, as_prose := false) -> String:
	return GameText.menu(_strings, index, fallback, as_prose)


func _set_page(heading: String, art: Texture2D, detail: String) -> void:
	_heading.text = heading
	_heading.visible = not heading.is_empty()
	_heading_rule.visible = _heading.visible # a rule under nothing looks stray
	_picture.texture = art
	_picture.visible = art != null
	_map_sprites.visible = _page == Page.PORTAL and art != null
	for sprite: AnimatedSprite2D in _map_sprites.get_children():
		if _map_sprites.visible:
			sprite.play(&"default")
		else:
			sprite.stop()
	_place_map_sprites()
	_detail.text = detail
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_detail.visible = not detail.is_empty()
	_error.hide()
	_sheet.hide()
	for child in _sheet_rows.get_children():
		_sheet_rows.remove_child(child)
		child.queue_free()
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()


func _place_map_sprites() -> void:
	if not _map_sprites.visible or _picture.texture == null:
		return
	var source_size := _picture.texture.get_size()
	var zoom := minf(_picture.size.x / source_size.x, _picture.size.y / source_size.y)
	_map_sprites.scale = Vector2.ONE * zoom
	_map_sprites.position = (_picture.size - source_size * zoom) / 2.0


func _button(text: String, action: Callable, primary := false, enabled := true, parent: Container = null) -> Button:
	var button := Button.new()
	button.text = text
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS # a long slot line never widens the card
	button.disabled = not enabled
	if primary:
		button.theme_type_variation = &"PrimaryButton"
	button.pressed.connect(action)
	(parent if parent != null else _choices).add_child(button)
	if primary:
		button.grab_focus()
	return button


## The picture with the dark ground round it made clear (see CUT_DARKNESS).
static func cut_out(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null:
		return texture
	image = image.duplicate()
	image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var w := image.get_width()
	var h := image.get_height()
	var clear := PackedByteArray()
	clear.resize(w * h)
	var queue := PackedInt32Array()
	for x in w:
		queue.append_array([x, x + (h - 1) * w])
	for y in h:
		queue.append_array([y * w, y * w + w - 1])
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		if clear[i] == 1:
			continue
		var c := image.get_pixel(i % w, i / w)
		if maxf(c.r, maxf(c.g, c.b)) > CUT_DARKNESS:
			continue
		clear[i] = 1
		var x := i % w
		if x > 0:
			queue.append(i - 1)
		if x < w - 1:
			queue.append(i + 1)
		if i >= w:
			queue.append(i - w)
		if i < w * (h - 1):
			queue.append(i + w)
	# Each pixel's opacity is the share of kept pixels round it.
	var r := CUT_SOFTNESS
	for y in h:
		for x in w:
			var kept := 0
			var total := 0
			for dy in range(maxi(y - r, 0), mini(y + r, h - 1) + 1):
				for dx in range(maxi(x - r, 0), mini(x + r, w - 1) + 1):
					total += 1
					kept += 1 - clear[dy * w + dx]
			var c := image.get_pixel(x, y)
			c.a *= float(kept) / total
			image.set_pixel(x, y, c)
	return ImageTexture.create_from_image(image)
