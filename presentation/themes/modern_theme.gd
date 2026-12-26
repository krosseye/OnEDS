extends RefCounted
## Procedural modern presentation. Semantic theme roles let a different skin
## supply its own typography, panels, and map colours.

const INK := Color("151817")
const PAPER := Color("f2e6cd")
const MUTED := Color("c4bbaa")
const BRONZE := Color("947347")
const GOLD := Color("edc68b")
const RIM := Color("534637")
const WAND := Color("a7dbe5")
## Speakers' dialogue boxes: one hue each (OKHSL turns, 0-1) and how
## colourful it is (1 full, 0 grey); fill, rim and text then take the same
## saturation and lightness steps, so every box has the same weight.
const SPEAKER_HUES := {
	&"Wand": [0.62, 1.0], # style 1, the party: blue
	&"Green": [0.40, 1.0], # style 5: green on black
	&"Stone": [0.07, 1.0], # style 8, Gaya: red
	&"Ghost": [0.62, 0.15], # styles 6, 7: pale silver
	&"Scroll": [0.20, 0.55], # style 3, writing: parchment
}
## [saturation, lightness] for the fill, the rim and the text.
const SPEAKER_FILL := [0.55, 0.13]
const SPEAKER_RIM := [0.70, 0.62]
const SPEAKER_TEXT := [0.80, 0.80]
const PIRATA_ONE := preload("res://presentation/fonts/pirata_one/PirataOne-Regular.ttf")
const ALEGREYA := preload("res://presentation/fonts/alegreya/Alegreya-Variable.ttf")


## A card: dark fill, bronze rim, a faint gold line inset inside it with a
## small diamond on each of its corners, and a soft shadow below.
class OrnateFrame extends StyleBox:
	var fill: Color
	var rim: Color
	var inner: Color
	var accent: Color
	var inset := 5.0


	func _draw(item: RID, rect: Rect2) -> void:
		for step in 4:
			var shadow := rect.grow(step + 1.0)
			shadow.position.y += 2.0
			RenderingServer.canvas_item_add_rect(item, shadow, Color(0, 0, 0, 0.09))
		RenderingServer.canvas_item_add_rect(item, rect, fill)
		outline(item, rect.grow(-0.5), rim)
		var inside := rect.grow(-inset - 0.5)
		outline(item, inside, inner)
		for corner: Vector2 in [
			inside.position,
			Vector2(inside.end.x, inside.position.y),
			inside.end,
			Vector2(inside.position.x, inside.end.y),
		]:
			diamond(item, corner, 3.0, accent)


	static func outline(item: RID, rect: Rect2, color: Color) -> void:
		var points := PackedVector2Array(
			[
				rect.position,
				Vector2(rect.end.x, rect.position.y),
				rect.end,
				Vector2(rect.position.x, rect.end.y),
				rect.position,
			]
		)
		RenderingServer.canvas_item_add_polyline(item, points, PackedColorArray([color]), 1.0)


	static func diamond(item: RID, at: Vector2, half: float, color: Color) -> void:
		var points := PackedVector2Array(
			[at + Vector2(0, -half), at + Vector2(half, 0), at + Vector2(0, half), at + Vector2(-half, 0)]
		)
		RenderingServer.canvas_item_add_polygon(item, points, PackedColorArray([color]))


## A divider: a line fading out at its ends round a gold diamond in the
## middle, or (not centred) a diamond at the left and a line fading to the right.
class OrnateRule extends StyleBox:
	var line: Color
	var accent: Color
	var centred := true
	var thickness := 1.0


	func _draw(item: RID, rect: Rect2) -> void:
		var y := floorf(rect.get_center().y) + 0.5
		var clear := Color(line, 0.0)
		var half := 3.5 + thickness
		if centred:
			var mid := roundf(rect.get_center().x)
			_fade(item, Vector2(rect.position.x, y), Vector2(mid - half - 6.0, y), clear, line)
			_fade(item, Vector2(mid + half + 6.0, y), Vector2(rect.end.x, y), line, clear)
			OrnateFrame.diamond(item, Vector2(mid, y), half, accent)
		else:
			OrnateFrame.diamond(item, Vector2(rect.position.x + half, y), half, accent)
			_fade(item, Vector2(rect.position.x + half * 2.0 + 6.0, y), Vector2(rect.end.x, y), line, clear)


	func _fade(item: RID, from: Vector2, to: Vector2, start: Color, end: Color) -> void:
		if to.x > from.x:
			RenderingServer.canvas_item_add_polyline(
				item,
				PackedVector2Array([from, to]),
				PackedColorArray([start, end]),
				thickness,
			)


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = ALEGREYA
	theme.default_font_size = 20
	var display := FontVariation.new()
	display.base_font = PIRATA_ONE
	display.fallbacks = [ALEGREYA]
	var strong := FontVariation.new()
	strong.base_font = ALEGREYA
	strong.variation_opentype = { TextServerManager.get_primary_interface().name_to_tag("wght"): 650 }
	# Lining figures: the old-style zero reads as an "o" in a version number.
	var lining := FontVariation.new()
	lining.base_font = ALEGREYA
	lining.opentype_features = { TextServerManager.get_primary_interface().name_to_tag("lnum"): 1 }

	_label(theme, &"DisplayTitle", 76, PAPER, display)
	_label(theme, &"PanelHeading", 34, GOLD, display)
	_label(theme, &"HudHeading", 27, PAPER, display)
	_label(theme, &"PromptTarget", 23, PAPER)
	_label(theme, &"DialogueText", 22, PAPER)
	_label(theme, &"HudText", 19, PAPER)
	_label(theme, &"HintText", 17, MUTED)
	_label(theme, &"VersionText", 17, MUTED, lining)
	_label(theme, &"ProblemText", 19, Color("e89484"))
	_label(theme, &"MessageText", 26, GOLD)
	_label(theme, &"StatusText", 22, PAPER)
	_label(theme, &"WandText", 23, WAND)
	theme.set_type_variation(&"DialogueBody", &"RichTextLabel")
	theme.set_font_size(&"normal_font_size", &"DialogueBody", 22)
	theme.set_color(&"default_color", &"DialogueBody", PAPER)
	theme.set_type_variation(&"HintBody", &"RichTextLabel")
	theme.set_font_size(&"normal_font_size", &"HintBody", 17)
	theme.set_color(&"default_color", &"HintBody", MUTED)
	theme.set_type_variation(&"QuestEntries", &"RichTextLabel")
	theme.set_font_size(&"normal_font_size", &"QuestEntries", 22)
	theme.set_color(&"default_color", &"QuestEntries", PAPER)
	theme.set_color(&"completed_color", &"QuestEntries", MUTED)
	for role: StringName in [&"DisplayTitle", &"MessageText", &"StatusText", &"WandText"]:
		theme.set_color(&"font_shadow_color", role, Color(0, 0, 0, 0.95))
		theme.set_constant(&"shadow_offset_y", role, 2)
	_hud(theme, display, strong)

	_card(theme, &"HudCard", Color(INK, 0.94), RIM, 14, 10)
	theme.set_type_variation(&"ContextCard", &"PanelContainer")
	theme.set_stylebox(&"panel", &"ContextCard", frame(Color(INK, 0.96), 20, 12))
	_card(theme, &"DialogueBox", Color(INK, 0.98), BRONZE, 24, 16)
	# Each speaker's box after the original's colour for that dialogue style,
	# all from one recipe so they read as a set (SPEAKER_HUES).
	for name: StringName in SPEAKER_HUES:
		var hue: Array = SPEAKER_HUES[name]
		_card(
			theme,
			StringName("DialogueBox" + name),
			speaker_colour(hue, SPEAKER_FILL),
			speaker_colour(hue, SPEAKER_RIM),
			24,
			16,
			2,
		)
		var body := StringName("DialogueBody" + name)
		theme.set_type_variation(body, &"RichTextLabel")
		theme.set_font_size(&"normal_font_size", body, 22)
		theme.set_color(&"default_color", body, speaker_colour(hue, SPEAKER_TEXT))
	theme.set_type_variation(&"ModalCard", &"PanelContainer")
	theme.set_stylebox(&"panel", &"ModalCard", frame(INK, 28, 24))

	theme.set_constant(&"separation", &"VBoxContainer", 8)
	theme.set_constant(&"separation", &"HBoxContainer", 10)
	theme.set_type_variation(&"CardStack", &"VBoxContainer")
	theme.set_constant(&"separation", &"CardStack", 14)
	theme.set_stylebox(&"separator", &"HSeparator", rule(true, 1.0))
	theme.set_type_variation(&"TitleRule", &"HSeparator")
	theme.set_stylebox(&"separator", &"TitleRule", rule(false, 2.0))

	_buttons(theme)
	_toggles(theme)
	_dropdowns(theme)
	_inventory(theme)

	theme.set_color(&"solid", &"TitleBackdrop", Color(INK, 0.98))
	theme.set_color(&"edge", &"TitleBackdrop", Color(INK, 0.62))
	theme.set_color(&"clear", &"TitleBackdrop", Color(INK, 0.08))
	theme.set_color(&"scrim", &"OverlayBackdrop", Color(0.035, 0.04, 0.037, 0.71))
	theme.set_color(&"angry", &"MoodTrack", Color("ba5145"))
	theme.set_color(&"neutral", &"MoodTrack", Color("d6ad68"))
	theme.set_color(&"pleased", &"MoodTrack", Color("74ae7b"))
	theme.set_color(&"border", &"MoodTrack", BRONZE)
	theme.set_color(&"pointer", &"MoodTrack", PAPER)
	theme.set_type_variation(&"MapPanel", &"Control")
	theme.set_stylebox(&"panel", &"MapPanel", frame(Color(INK, 0.97), 16, 14))
	theme.set_stylebox(&"corner_panel", &"MapPanel", frame(Color(INK, 0.97), 10, 10))
	# Light floor and dark ink on a parchment sheet, like the original's map.
	theme.set_color(&"sheet", &"MapPanel", Color("8a7a62"))
	theme.set_color(&"floor", &"MapPanel", Color("eedcbc"))
	theme.set_color(&"wall", &"MapPanel", Color("3b3128"))
	theme.set_color(&"door_closed", &"MapPanel", Color("8a4e1f"))
	theme.set_color(&"door_locked", &"MapPanel", Color("b3372b"))
	theme.set_color(&"door_open", &"MapPanel", Color("3e7d3c"))
	theme.set_color(&"player", &"MapPanel", Color("c8352a"))
	theme.set_color(&"portal", &"MapPanel", Color("3a52d0"))
	theme.set_color(&"marker_0", &"MapPanel", Color("2c9c40"))
	theme.set_color(&"marker_1", &"MapPanel", Color("9e1230"))
	theme.set_color(&"marker_2", &"MapPanel", Color("e3b93c"))
	return theme


static func _label(theme: Theme, role: StringName, size: int, color: Color, font: Font = null) -> void:
	theme.set_type_variation(role, &"Label")
	theme.set_font_size(&"font_size", role, size)
	theme.set_color(&"font_color", role, color)
	if font != null:
		theme.set_font(&"font", role, font)


static func speaker_colour(hue: Array, step: Array) -> Color:
	var h: float = hue[0]
	var saturation: float = hue[1]
	var saturation_scale: float = step[0]
	var lightness: float = step[1]
	return Color.from_ok_hsl(h, saturation_scale * saturation, lightness)


static func _card(theme: Theme, role: StringName, fill: Color, border: Color, x: int, y: int, rim := 1) -> void:
	theme.set_type_variation(role, &"PanelContainer")
	var box := _surface(fill, border, rim, 6, x, y)
	box.shadow_color = Color(0, 0, 0, 0.38)
	box.shadow_size = 5
	box.shadow_offset = Vector2(0, 2)
	theme.set_stylebox(&"panel", role, box)


## Buttons are quiet dark plates; the chosen one gets a gold rim, a faint
## gold tint and gold text. The primary (default) button is marked only by a
## brighter rim, so it never competes with the focus.
static func _buttons(theme: Theme) -> void:
	theme.set_type_variation(&"PrimaryButton", &"Button")
	var focus := _surface(Color(GOLD, 0.10), GOLD, 1, 2, 16, 9)
	for role: StringName in [&"Button", &"PrimaryButton"]:
		var primary: bool = role == &"PrimaryButton"
		theme.set_stylebox(&"normal", role, _surface(Color("23241f"), BRONZE if primary else RIM, 1, 2, 16, 9))
		theme.set_stylebox(&"hover", role, _surface(Color("312c24"), BRONZE, 1, 2, 16, 9))
		theme.set_stylebox(&"pressed", role, _surface(Color("2a251e"), GOLD, 1, 2, 16, 9))
		theme.set_stylebox(&"disabled", role, _surface(Color("1d1f1c"), Color(RIM, 0.6), 1, 2, 16, 9))
		theme.set_stylebox(&"focus", role, focus)
		_button_text(theme, role)


static func _button_text(theme: Theme, role: StringName) -> void:
	for state: StringName in [&"font_color", &"font_pressed_color", &"font_hover_color"]:
		theme.set_color(state, role, PAPER)
	theme.set_color(&"font_focus_color", role, GOLD)
	theme.set_color(&"font_hover_pressed_color", role, GOLD)
	theme.set_color(&"font_disabled_color", role, Color(MUTED, 0.45))


## On/off switches (SettingToggle): no box in any state, so hover and pressed
## look the same; the switch drawing shows the state and a gold outline the focus.
static func _toggles(theme: Theme) -> void:
	theme.set_type_variation(&"SettingToggle", &"CheckButton")
	var bare := StyleBoxEmpty.new()
	bare.content_margin_left = 6
	bare.content_margin_right = 6
	bare.content_margin_top = 4
	bare.content_margin_bottom = 4
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		theme.set_stylebox(state, &"SettingToggle", bare)
	var focus := _surface(Color.TRANSPARENT, GOLD, 2, 14, 6, 4)
	theme.set_stylebox(&"focus", &"SettingToggle", focus)
	theme.set_icon(&"checked", &"SettingToggle", _switch(true, Color("dfba80"), INK))
	theme.set_icon(&"unchecked", &"SettingToggle", _switch(false, Color("2b2c27"), MUTED))
	theme.set_icon(&"checked_disabled", &"SettingToggle", _switch(true, RIM, MUTED))
	theme.set_icon(&"unchecked_disabled", &"SettingToggle", _switch(false, Color("20221f"), RIM))
	# Sliders in the same colours: a dark rimmed track, gold where filled, a round knob.
	theme.set_type_variation(&"SettingSlider", &"HSlider")
	var track := _surface(Color("2b2c27"), BRONZE, 1, 4, 0, 3)
	var filled := _surface(Color("dfba80"), BRONZE, 1, 4, 0, 3)
	theme.set_stylebox(&"slider", &"SettingSlider", track)
	theme.set_stylebox(&"grabber_area", &"SettingSlider", filled)
	theme.set_stylebox(&"grabber_area_highlight", &"SettingSlider", filled)
	theme.set_stylebox(&"focus", &"SettingSlider", _surface(Color.TRANSPARENT, GOLD, 2, 6, 0, 0))
	theme.set_icon(&"grabber", &"SettingSlider", _knob(PAPER))
	theme.set_icon(&"grabber_highlight", &"SettingSlider", _knob(GOLD))


## Dropdowns (the settings' language): the button is a plate like any button
## with a gold chevron; its list is an ink card whose highlighted row takes the
## buttons' focus look, the current choice marked by a gold dot.
static func _dropdowns(theme: Theme) -> void:
	theme.set_icon(&"arrow", &"OptionButton", _chevron(GOLD))
	theme.set_constant(&"arrow_margin", &"OptionButton", 10)
	theme.set_stylebox(&"panel", &"PopupMenu", _surface(Color(INK, 0.98), BRONZE, 1, 2, 6, 6))
	theme.set_stylebox(&"hover", &"PopupMenu", _surface(Color(GOLD, 0.10), GOLD, 1, 2, 8, 4))
	theme.set_color(&"font_color", &"PopupMenu", PAPER)
	theme.set_color(&"font_hover_color", &"PopupMenu", GOLD)
	theme.set_color(&"font_disabled_color", &"PopupMenu", Color(MUTED, 0.45))
	theme.set_constant(&"v_separation", &"PopupMenu", 8)
	theme.set_constant(&"item_start_padding", &"PopupMenu", 8)
	theme.set_constant(&"item_end_padding", &"PopupMenu", 12)
	var dot := _dot(GOLD)
	var none := ImageTexture.create_from_image(
		Image.create_empty(dot.get_width(), dot.get_height(), false, Image.FORMAT_RGBA8)
	)
	theme.set_icon(&"radio_checked", &"PopupMenu", dot)
	theme.set_icon(&"radio_unchecked", &"PopupMenu", none)
	theme.set_icon(&"radio_checked_disabled", &"PopupMenu", dot)
	theme.set_icon(&"radio_unchecked_disabled", &"PopupMenu", none)


## A 14 × 8 downward chevron, 2 px strokes, anti-aliased.
static func _chevron(color: Color) -> ImageTexture:
	const W := 14
	const H := 8
	var image := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var left := Vector2(1.5, 1.5)
	var tip := Vector2(W / 2.0, H - 1.5)
	var right := Vector2(W - 1.5, 1.5)
	for y in H:
		for x in W:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := minf(
				Geometry2D.get_closest_point_to_segment(p, left, tip).distance_to(p),
				Geometry2D.get_closest_point_to_segment(p, tip, right).distance_to(p),
			)
			image.set_pixel(x, y, Color(color, clampf(1.5 - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)


## A 10 × 10 round dot.
static func _dot(fill: Color) -> ImageTexture:
	const S := 10
	var image := Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	var centre := Vector2(S / 2.0, S / 2.0)
	for y in S:
		for x in S:
			var edge := Vector2(x + 0.5, y + 0.5).distance_to(centre) - 3.5
			image.set_pixel(x, y, Color(fill, clampf(0.5 - edge, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)


## A 44 × 24 switch: a rounded track with a bronze rim, the knob right when on.
static func _switch(on: bool, track: Color, knob: Color) -> ImageTexture:
	const W := 44
	const H := 24
	var image := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var radius := H / 2.0
	var knob_centre := Vector2(W - radius if on else radius, radius)
	for y in H:
		for x in W:
			var p := Vector2(x + 0.5, y + 0.5)
			# Distance outside the pill (negative inside), for an anti-aliased edge.
			var nearest := Vector2(clampf(p.x, radius, W - radius), radius)
			var edge := p.distance_to(nearest) - radius
			if edge > 0.5:
				continue
			var color := BRONZE if edge > -1.5 else track
			var knob_edge := p.distance_to(knob_centre) - (radius - 4.0)
			if knob_edge < 0.5:
				color = color.lerp(knob, clampf(0.5 - knob_edge, 0.0, 1.0))
			color.a *= clampf(0.5 - edge, 0.0, 1.0)
			image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


## An 18 × 18 round knob with a bronze rim.
static func _knob(fill: Color) -> ImageTexture:
	const S := 18
	var image := Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	var centre := Vector2(S / 2.0, S / 2.0)
	for y in S:
		for x in S:
			var edge := Vector2(x + 0.5, y + 0.5).distance_to(centre) - S / 2.0
			if edge > 0.5:
				continue
			var color := BRONZE if edge > -1.5 else fill
			color.a *= clampf(0.5 - edge, 0.0, 1.0)
			image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


## The inventory's category tabs (the chosen one gold, underlined) and its
## rows (the chosen one lifted onto a bronze-rimmed strip).
static func _inventory(theme: Theme) -> void:
	_label(theme, &"InventoryTab", 22, MUTED)
	_label(theme, &"InventoryTabActive", 22, GOLD)
	var tab := _surface(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 2, 4)
	tab.border_width_bottom = 2
	theme.set_stylebox(&"normal", &"InventoryTab", tab)
	var active := tab.duplicate() as StyleBoxFlat
	active.border_color = GOLD
	theme.set_stylebox(&"normal", &"InventoryTabActive", active)
	theme.set_type_variation(&"InventoryRow", &"PanelContainer")
	theme.set_stylebox(&"panel", &"InventoryRow", _surface(Color.TRANSPARENT, Color.TRANSPARENT, 1, 4, 12, 5))
	theme.set_type_variation(&"InventoryRowSelected", &"PanelContainer")
	theme.set_stylebox(&"panel", &"InventoryRowSelected", _surface(Color("2a2620"), BRONZE, 1, 4, 12, 5))


static func frame(fill: Color, x: int, y: int) -> StyleBox:
	var box := OrnateFrame.new()
	box.fill = fill
	box.rim = BRONZE
	box.inner = Color(GOLD, 0.22)
	box.accent = Color(GOLD, 0.8)
	box.content_margin_left = x
	box.content_margin_right = x
	box.content_margin_top = y
	box.content_margin_bottom = y
	return box


static func rule(centred: bool, thickness: float) -> StyleBox:
	var line := OrnateRule.new()
	line.line = BRONZE
	line.accent = GOLD
	line.centred = centred
	line.thickness = thickness
	line.content_margin_top = 5
	line.content_margin_bottom = 5
	return line


## The in-play HUD: text straight on the view with a soft dark halo instead
## of a card, the vitals bars, the drawn icons and the level title card.
static func _hud(theme: Theme, display: Font, strong: Font) -> void:
	_label(theme, &"HudValue", 30, PAPER, strong)
	_label(theme, &"HudValueMinor", 21, MUTED, strong)
	_label(theme, &"HudWeapon", 34, PAPER, display)
	_label(theme, &"HudCaption", 15, MUTED)
	_label(theme, &"HudBonus", 17, Color("b9d8a0"))
	_label(theme, &"HudNotice", 21, PAPER, strong)
	_label(theme, &"HudNoticeGold", 21, GOLD, strong)
	_label(theme, &"HudNoticeXp", 18, Color("b9d8a0"), strong)
	_label(theme, &"LevelTitle", 62, PAPER, display)
	for role: StringName in [
		&"HudValue",
		&"HudValueMinor",
		&"HudWeapon",
		&"HudCaption",
		&"HudBonus",
		&"HudNotice",
		&"HudNoticeGold",
		&"HudNoticeXp",
		&"LevelTitle",
	]:
		theme.set_color(&"font_shadow_color", role, Color(0, 0, 0, 0.75))
		theme.set_constant(&"shadow_offset_y", role, 1)
		theme.set_constant(&"shadow_outline_size", role, 6)
	theme.set_color(&"shade", &"HudShade", Color(0.04, 0.047, 0.043, 0.8))

	theme.set_color(&"track", &"HudBar", Color(INK, 0.85))
	theme.set_color(&"rim", &"HudBar", BRONZE)
	theme.set_color(&"tick", &"HudBar", Color(0, 0, 0, 0.45))
	theme.set_color(&"major_tick", &"HudBar", Color(0, 0, 0, 0.75))
	theme.set_color(&"trail", &"HudBar", Color("f4d2c4", 0.55))
	theme.set_type_variation(&"HealthBar", &"Control")
	theme.set_type_variation(&"ArmourBar", &"Control")
	theme.set_color(&"fill", &"HealthBar", Color("d9776a"))
	theme.set_color(&"fill_light", &"HealthBar", Color("ee9e90"))
	theme.set_color(&"fill", &"ArmourBar", Color("959ea3"))
	theme.set_color(&"fill_light", &"ArmourBar", Color("d4d9dc"))

	theme.set_color(&"heart", &"HudGlyph", Color("d9776a"))
	theme.set_color(&"heart_light", &"HudGlyph", Color("f5c0b4"))
	theme.set_color(&"shield", &"HudGlyph", Color("aab1b5"))
	theme.set_color(&"shield_light", &"HudGlyph", Color("dfe3e5"))
	theme.set_color(&"coin", &"HudGlyph", GOLD)
	theme.set_color(&"coin_light", &"HudGlyph", Color("fff0cf"))
	theme.set_color(&"edge", &"HudGlyph", Color(0.08, 0.06, 0.05))


static func _surface(fill: Color, border: Color, stroke: int, radius: int, x: int, y: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(stroke)
	box.set_corner_radius_all(radius)
	box.content_margin_left = x
	box.content_margin_right = x
	box.content_margin_top = y
	box.content_margin_bottom = y
	return box
