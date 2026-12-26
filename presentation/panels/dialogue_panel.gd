extends PanelContainer
## Dialogue box: shows dialogue lines one at a time. Closing a line emits
## `closed`, which the session turns into an acknowledgement for the waiting
## script. Styled by the layout's theme (type variations DialogueBox and
## DialogueBody).

signal closed
## A new line is on screen, with its style (its speaker sound).
signal line_shown(style: int)

const GameText := preload("res://presentation/text/game_text.gd")
const DialogueWobble := preload("res://presentation/text/dialogue_wobble.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")
## Dialogue style of the wand's lines (a blue box in the original).
const WAND_STYLE := 1
## Each dialogue style's box and text, after the original's frame for it;
## other styles (2: titled pages) use the plain box.
const STYLE_LOOKS := {
	1: [&"DialogueBoxWand", &"DialogueBodyWand"],
	3: [&"DialogueBoxScroll", &"DialogueBodyScroll"],
	5: [&"DialogueBoxGreen", &"DialogueBodyGreen"],
	6: [&"DialogueBoxGhost", &"DialogueBodyGhost"],
	7: [&"DialogueBoxGhost", &"DialogueBodyGhost"],
	8: [&"DialogueBoxStone", &"DialogueBodyStone"],
}
## The first segment of this page is its heading.
const ENTRANCE_INTRO_PAGE := 5
## Roughly one character per 25 ms in the DS dialogue.
const CHARACTERS_PER_SECOND := 40.0
## Long text is split into pages of at most this share of the screen's height.
const PAGE_HEIGHT_SHARE := 0.4
## Where pages may break, coarsest first: paragraphs, then sentences, then words.
const PAGE_BREAKS := [
	[
		"

"
	],
	[
		". ",
		"! ",
		"? ",
		"
",
	],
	[" "],
]
## On: each line appears whole instead of printing.
var instant_text := false
## False keeps the ghosts' lines (styles 6, 7) still.
var text_wobble := true
## True from the wand's first line until the conversation's last line closes:
## the wand is held meanwhile.
var wand_spoke := false
## Style of the line on screen.
var style := 0

var _queue: Array[Dictionary] = []
## The current line's pages and the one on screen.
var _pages := PackedStringArray()
var _page := 0
var _body: HBoxContainer
var _heading: Label
var _portrait: TextureRect
var _label: RichTextLabel
var _hint: Label
var _reveal_time := 0.0
var _body_text := ""
var _wobble: DialogueWobble
var _wobble_width := -1.0


func _init() -> void:
	theme_type_variation = &"DialogueBox"
	var rows := VBoxContainer.new()
	add_child(rows)
	_heading = Label.new()
	_heading.theme_type_variation = &"PanelHeading"
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_heading)
	var body := HBoxContainer.new()
	_body = body
	rows.add_child(body)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.custom_minimum_size = Vector2(36, 72)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait.hide()
	body.add_child(_portrait)
	_label = RichTextLabel.new()
	_label.theme_type_variation = &"DialogueBody"
	_label.fit_content = true
	_label.scroll_active = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_label)
	_hint = Label.new()
	_hint.theme_type_variation = &"HintText"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rows.add_child(_hint)
	visible = false
	set_process(false)


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	if event.kind not in [WorldEvent.Kind.DIALOG, WorldEvent.Kind.CODE_DIALOG]:
		return
	var table := world.level.code_strings if event.kind == WorldEvent.Kind.CODE_DIALOG else world.level.strings
	var text := GameText.string_of(table, event.value)
	var heading := ""
	if world.level.id == "m01" and event.value == ENTRANCE_INTRO_PAGE:
		var separator := text.find("\n")
		if separator > 0:
			heading = text.left(separator)
			text = text.substr(separator + 1)
	if event.detail & WorldEvent.GALLERY_UNLOCK:
		# The port's controls replace the original's in the last sentence.
		var cut := maxi(text.rfind(". "), text.rfind("! "))
		if cut > 0:
			text = text.left(cut + 1) + " " + InputPrompts.format(
				tr("Press {pause_menu}, then choose Gallery to view it.")
			)
	var line_style := event.detail & 0xFF
	_queue.append(
		{
			"heading": heading,
			"text": text,
			"style": line_style,
			"portrait": world.level.dialogue_images.get(line_style),
		}
	)
	if not visible:
		_show_next()


func is_open() -> bool:
	return visible


## A box of a speaking style is open; pages (2, 4) and writing (3) are not.
func in_conversation() -> bool:
	return visible and style not in [2, 3, 4]


## Interact first finishes printing, then acknowledges the complete line.
func continue_line() -> void:
	if not visible:
		return
	if _label.visible_characters >= 0:
		_finish_reveal()
	elif _page + 1 < _pages.size():
		_page += 1
		_show_page()
	else:
		close()


## Acknowledges the current line immediately, also used by scripted play.
func close() -> void:
	if not visible:
		return
	set_process(false)
	visible = false
	closed.emit()
	if not visible and not _queue.is_empty():
		_show_next()
	if not visible:
		wand_spoke = false


func _show_next() -> void:
	var line: Dictionary = _queue.pop_front()
	style = line.style
	_heading.text = line.heading
	_heading.visible = not _heading.text.is_empty()
	_wobble = DialogueWobble.new() if text_wobble and line.style in [6, 7] else null
	var portrait: Image = line.portrait
	_portrait.texture = ImageTexture.create_from_image(portrait) if portrait != null else null
	_portrait.visible = _portrait.texture != null
	var look: Array = STYLE_LOOKS.get(line.style, [&"DialogueBox", &"DialogueBody"])
	theme_type_variation = look[0]
	_label.theme_type_variation = look[1]
	_pages = paginate(str(line.text), _fits_page)
	_page = 0
	wand_spoke = wand_spoke or line.style == WAND_STYLE
	line_shown.emit(line.style)
	_show_page()


func _show_page() -> void:
	_wobble_width = -1.0
	_body_text = _pages[_page]
	_label.clear()
	if _wobble != null:
		_label.push_customfx(_wobble, { })
	GameText.add_text(_label, _body_text)
	if _wobble != null:
		_label.pop()
	_reveal_time = 0.0
	_label.visible_characters = 0
	InputPrompts.show(_hint, tr("{interact}  ·  Show text"))
	visible = true
	if _body_text.is_empty() or instant_text:
		_finish_reveal()
	else:
		set_process(true)


func _process(delta: float) -> void:
	if _wobble != null:
		# Read the new line breaks after RichTextLabel has handled the resize.
		if _wobble_width != _label.size.x:
			_wobble_width = _label.size.x
			_wobble.set_rows(_body_text, _label)
		_wobble.update_offsets(Time.get_ticks_msec())
	if _label.visible_characters == -1:
		return
	_reveal_time += delta
	var characters := floori(_reveal_time * CHARACTERS_PER_SECOND)
	if characters >= _body_text.length():
		_finish_reveal()
	else:
		_label.visible_characters = characters


func _finish_reveal() -> void:
	_label.visible_characters = -1
	var pages := "  ·  %d/%d" % [_page + 1, _pages.size()] if _pages.size() > 1 else ""
	InputPrompts.show(_hint, tr("{interact}  ·  Continue") + pages)
	set_process(_wobble != null)


## Whether this text fits one page of the box as it is now styled and sized.
## Always true before the box has a size or a screen.
func _fits_page(text: String) -> bool:
	if not is_inside_tree() or size.x <= 0.0:
		return true
	var width := size.x - get_theme_stylebox(&"panel").get_minimum_size().x
	if _portrait.visible:
		width -= _portrait.custom_minimum_size.x + _body.get_theme_constant(&"separation")
	var font := _label.get_theme_font(&"normal_font")
	var font_size := _label.get_theme_font_size(&"normal_font_size")
	var height := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size).y
	return height <= get_viewport_rect().size.y * PAGE_HEIGHT_SHARE


## Splits text into pages that each satisfy `fits`, breaking between paragraphs
## where possible, else between sentences, else between words.
static func paginate(text: String, fits: Callable) -> PackedStringArray:
	var pages := PackedStringArray()
	var page := ""
	for piece in _pieces(text, fits, 0):
		if page.is_empty() or fits.call((page + piece).strip_edges()):
			page += piece
		else:
			pages.append(page.strip_edges())
			page = piece
	pages.append(page.strip_edges())
	return pages


## The text cut at the given level's breaks, cutting finer where a piece is too long.
static func _pieces(text: String, fits: Callable, level: int) -> PackedStringArray:
	var out := PackedStringArray()
	var start := 0
	var i := 0
	while i < text.length():
		var cut := -1
		for mark: String in PAGE_BREAKS[level]:
			if text.substr(i, mark.length()) == mark:
				cut = i + mark.length()
				break
		if cut < 0:
			i += 1
			continue
		while cut < text.length() and text[cut] in " \t\n":
			cut += 1
		out.append(text.substr(start, cut - start))
		start = cut
		i = cut
	if start < text.length():
		out.append(text.substr(start))
	if level + 1 == PAGE_BREAKS.size():
		return out
	var finer := PackedStringArray()
	for piece in out:
		if fits.call(piece.strip_edges()):
			finer.append(piece)
		else:
			finer.append_array(_pieces(piece, fits, level + 1))
	return finer
