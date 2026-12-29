extends RefCounted
## The pause menu's Help pages: ROM text split at its `%n` slots into sections
## under the original's headings. Sentences naming DS hardware are left out; How
## to Play is the port's own controls.

const GameText := preload("res://presentation/text/game_text.gd")

enum Page {
	HOW_TO_PLAY,
	ARMOR,
	EFFECTS,
	ITEMS,
	LEGALS,
	CREDITS,
}

## Menu rows: the list entry, the body, then the headings for %1, %2, %3 (-1: none).
const PAGES := {
	Page.HOW_TO_PLAY: [22, -1, 296, 297, 115],
	Page.ARMOR: [60, 305, 127, 298, 299],
	Page.EFFECTS: [64, 307, 302],
	Page.ITEMS: [62, 306, 101, 300, 301],
	Page.LEGALS: [218, 217, 303, -1],
	Page.CREDITS: [24, 216],
}
const FALLBACK_TITLES := {
	# msgid
	Page.HOW_TO_PLAY: "How to Play",
	Page.ARMOR: "Armor Help",
	Page.EFFECTS: "Effects Help",
	Page.ITEMS: "Items Help",
	Page.LEGALS: "Legals",
	Page.CREDITS: "Credits",
}
## Sentences about the DS's own screens and buttons (not true of the port).
const HARDWARE := "Touch Screen|top screen|Button|Control Pad"
## Effects Help's icon characters, in the icon strip's row order.
const EFFECT_ICON_FIRST := 0xB3
const EFFECT_ICON_COUNT := 12
## Side of one icon in the strip, in DS pixels.
const EFFECT_ICON_SIZE := 12

## The port's controls, under How to Play's three headings.
const PORT_CONTROLS: Array[String] = [
	# msgid
	"Move through the dungeon a tile at a time. Monsters act after each of your moves, attacks and uses.",
	"{move_forward}: forward\n{move_back}: back\n{turn_left}: turn left\n{turn_right}: turn right\n"
	+ "{strafe_left} and {strafe_right}: step aside",
	"{interact}: use, attack, talk\n{pass_turn}: pass the turn\n{next_weapon}: next weapon\n"
	+ "{drink}: quick drink\n{cast_spell}: cast a wand spell\n{potions}: inventory\n{quest_log}: quest log\n"
	+ "{toggle_map}: map\n{pause_menu}: this menu\n{cancel}: close, go back",
]


static func title(strings: PackedStringArray, page: Page) -> String:
	var row: int = PAGES[page][0]
	var fallback: String = FALLBACK_TITLES[page]
	return GameText.menu(strings, row, fallback)


## [[heading, text], ...]; a heading may be empty. Effects Help's section adds
## a third element, its lines as [[icon row, name], ...].
static func sections(strings: PackedStringArray, page: Page) -> Array:
	var rows: Array = PAGES[page]
	var headings := []
	for i in range(2, rows.size()):
		var row: int = rows[i]
		headings.append(GameText.menu(strings, row, "") if row >= 0 else "")
	if page == Page.HOW_TO_PLAY:
		var own := []
		for i in PORT_CONTROLS.size():
			own.append([headings[i], TranslationServer.translate(PORT_CONTROLS[i])])
		return own
	var body := strings[rows[1]] if rows[1] < strings.size() else ""
	if page == Page.CREDITS:
		return [["", GameText.display(body).strip_edges()]]
	var out := []
	# The text before %1 is nothing in these bodies; each %n starts a section.
	var parts := RegEx.create_from_string("%([1-9])").search_all(body)
	for i in parts.size():
		var slot := int(parts[i].get_string(1)) - 1
		var end := parts[i + 1].get_start() if i + 1 < parts.size() else body.length()
		var text := body.substr(parts[i].get_end(), end - parts[i].get_end())
		var heading: String = headings[slot] if slot < headings.size() else ""
		if page == Page.EFFECTS:
			var lines := _effect_rows(text)
			var names := PackedStringArray(
				lines.map(
					func(row: Array) -> String:
						return row[1],
				)
			)
			if not lines.is_empty():
				out.append([heading, "\n".join(names), lines])
			continue
		text = _without_hardware(GameText.prose(text))
		if not text.is_empty():
			out.append([heading, text])
	return out


## Leaves out each sentence that names DS hardware.
static func _without_hardware(text: String) -> String:
	var hardware := RegEx.create_from_string(HARDWARE)
	var paragraphs := PackedStringArray()
	for paragraph in text.split("\n\n"):
		var kept := PackedStringArray()
		for sentence in RegEx.create_from_string("[^.!?]+[.!?]*").search_all(paragraph):
			var s := sentence.get_string().strip_edges()
			if not s.is_empty() and hardware.search(s) == null:
				kept.append(s)
		if not kept.is_empty():
			paragraphs.append(" ".join(kept))
	return "\n\n".join(paragraphs)


## [[icon row, name], ...] for each effect line; the icon row is the line's
## first byte in 0xB3–0xBE less 0xB3, or -1 when it has none.
static func _effect_rows(text: String) -> Array:
	var rows := []
	var lead := RegEx.create_from_string("^[^A-Za-z]+")
	for line in GameText.display(text).split("\n"):
		var name := lead.sub(line, "").strip_edges()
		if name.is_empty():
			continue
		var icon := -1
		for c in line.substr(0, line.length() - name.length()):
			if c.unicode_at(0) >= EFFECT_ICON_FIRST and c.unicode_at(0) < EFFECT_ICON_FIRST + EFFECT_ICON_COUNT:
				icon = c.unicode_at(0) - EFFECT_ICON_FIRST
		rows.append([icon, name])
	return rows
