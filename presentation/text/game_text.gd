extends RefCounted
## Turns stored game text into display text, following docs/formats/oe-text.md:
## single "-" marks a possible hyphenation point and is dropped, "--" is a
## literal hyphen, "|" breaks the line. Byte 0x7F is shown as a dash and
## bytes 0x81–0x84 (rune symbols) as numbered circles; both are display choices.

const _RUNES := ["①", "②", "③", "④"]
## Each rune's colour (yellow, red, green, blue), our own shades.
const RUNE_COLORS: Array[Color] = [Color("f2d54b"), Color("e8574a"), Color("5cc46a"), Color("5b9cf0")]


## Adds display text to `label`, each rune tinted in its colour. Adds no
## characters, so glyph indices match the text.
static func add_text(label: RichTextLabel, text: String) -> void:
	var start := 0
	for i in text.length():
		var rune := _RUNES.find(text[i])
		if rune < 0:
			continue
		label.add_text(text.substr(start, i - start))
		label.push_color(RUNE_COLORS[rune])
		label.add_text(text[i])
		label.pop()
		start = i + 1
	label.add_text(text.substr(start))


static func display(raw: String) -> String:
	var out := ""
	var i := 0
	while i < raw.length():
		var c := raw[i]
		var code := c.unicode_at(0)
		if c == "-":
			if i + 1 < raw.length() and raw[i + 1] == "-":
				out += "-"
				i += 1
		elif c == "|":
			out += "\n"
		elif c == "\\" and i + 1 < raw.length():
			i += 1
			out += "\n" if raw[i] == "n" else raw[i]
		elif code == 0x7F:
			out += "—"
		elif code >= 0x81 and code <= 0x84:
			out += _RUNES[code - 0x81]
		else:
			out += c
		i += 1
	return out


## What a thing is called: the name a script gave it, else its own.
static func thing_name(world: GridWorld, index: int, long_name := false) -> String:
	if index < 0 or index >= world.level.things.size():
		return ""
	var number := world.thing_name(index)
	if number >= 0 and number < world.level.strings.size():
		var name := display(world.level.strings[number]).strip_edges()
		if not name.is_empty():
			return name
	var thing := world.level.things[index]
	return thing.long_name if long_name and not thing.long_name.is_empty() else thing.name


## String `number` from a level's strings, ready to display; a placeholder
## when out of range.
static func string_of(strings: PackedStringArray, number: int) -> String:
	return display(strings[number]) if number >= 0 and number < strings.size() else "#%d" % number


## `fallback` is the port's own English, translated; `prose`: the string is a
## sentence broken only to fit the DS screen; see prose().
static func menu(strings: PackedStringArray, number: int, fallback: String, as_prose := false) -> String:
	if number < 0 or number >= strings.size() or strings[number].strip_edges().is_empty():
		return TranslationServer.translate(fallback)
	return prose(strings[number]) if as_prose else display(strings[number]).strip_edges()


## Display text that our panels wrap themselves (a display choice,
## docs/formats/oe-text.md): Single line breaks become spaces, blank lines stay,
## and a word split by a hyphenation marker at a break is joined again.
static func prose(raw: String) -> String:
	var split_word := RegEx.create_from_string("(?<!-)-(?:\\\\n|\\|)")
	var single_break := RegEx.create_from_string("(?<!\n)\n(?!\n)")
	var text := display(split_word.sub(raw, "", true))
	return single_break.sub(text, " ", true).strip_edges()
