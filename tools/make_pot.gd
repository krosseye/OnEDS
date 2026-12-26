extends SceneTree
## Writes translations/messages.pot, the template of the port's own text
## (docs/architecture.md "Text"). Run from the game folder:
##   godot --headless --path . --script res://tools/make_pot.gd
##
## A message is found where its literal is written:
## 1. the literal arguments of tr(), tr_n(), TranslationServer.translate() and
##    translate_plural(), with their context (a literal or &"");
## 2. a literal argument that a helper translates later (TRANSLATED_ARGS);
## 3. the strings of a statement whose first line ends `# msgid` or
##    `# msgid: <context>`, or is followed by a line holding only that marker
##    (where the formatter moves it after an opening bracket). There a
##    dictionary value under a string key is a message only under "title" or
##    "label"; other keys hold data.
## A literal joined to another by `+` is one message. In each argument
## expression every plain literal counts, so `tr("Open" if a else "Close")`
## gives two.

const ROOTS: PackedStringArray = ["app", "presentation", "games", "engine", "importers"]
const OUT := "res://translations/messages.pot"
## tr-family call -> [message, plural, context] argument indexes (-1: none).
const TR_CALLS := {
	"tr": [0, -1, 1],
	"tr_n": [0, 1, 3],
	"TranslationServer.translate": [0, -1, 1],
	"TranslationServer.translate_plural": [0, 1, 3],
}
## Helper call -> [index of the argument it passes to tr(), its context].
const TRANSLATED_ARGS := {
	"GameText.menu": [2, ""],
	"_menu": [1, ""],
	"text.call": [1, ""],
	"_show_rom_tutorial": [2, ""],
	"_show_prompt": [1, "prompt"],
}
const DICT_MESSAGE_KEYS: PackedStringArray = ["title", "label"]

static var _marker := RegEx.create_from_string("(?m)#\\s*msgid\\b(?::\\s*(.*?))?\\s*$")


func _init() -> void:
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	if file == null:
		push_error("Can't write %s: %s" % [OUT, error_string(FileAccess.get_open_error())])
		quit(1)
		return
	var messages := collect(sources())
	file.store_string(to_pot(messages, str(ProjectSettings.get_setting("application/config/name"))))
	file.close()
	print("%d messages -> %s" % [messages.size(), OUT])
	quit()


## path -> source for every script under ROOTS, sorted by path.
static func sources() -> Dictionary:
	var out := { }
	var paths := PackedStringArray()
	for root in ROOTS:
		_walk("res://" + root, paths)
	paths.sort()
	for path in paths:
		out[path] = FileAccess.get_file_as_string(path)
	return out


static func _walk(dir: String, into: PackedStringArray) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_walk(dir.path_join(sub), into)
	for name in DirAccess.get_files_at(dir):
		if name.get_extension() == "gd":
			into.append(dir.path_join(name))


## Messages in order of first appearance: each {id, plural, context, files}.
static func collect(sources: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var index := { }
	for path: String in sources:
		for m: Dictionary in extract(sources[path]):
			var key: String = m.context + "\u0004" + m.id
			if not index.has(key):
				index[key] = out.size()
				out.append({ "id": m.id, "plural": m.plural, "context": m.context, "files": PackedStringArray() })
			var entry: Dictionary = out[index[key]]
			var file := path.trim_prefix("res://")
			if file not in entry.files:
				entry.files.append(file)
	return out


## Messages in one script: each {id, plural, context, at} (at: the literal's
## offset; a plural's offset is plural_at).
static func extract(source: String) -> Array[Dictionary]:
	var scan := scan_source(source)
	var code: String = scan.code
	var lits: Array = scan.lits
	var out: Array[Dictionary] = []
	for callee: String in TR_CALLS:
		var where: Array = TR_CALLS[callee]
		for args in _calls(code, callee):
			if where[0] >= args.size():
				continue
			var context := _context(lits, args, where[2])
			var plural := { "text": "", "start": -1 }
			if where[1] >= 0 and where[1] < args.size():
				var p := _messages(code, lits, args[where[1]])
				if not p.is_empty():
					plural = p[0]
			for lit: Dictionary in _messages(code, lits, args[where[0]]):
				out.append(
					{
						"id": lit.text,
						"plural": plural.text,
						"context": context,
						"at": lit.start,
						"plural_at": plural.start,
					}
				)
	for callee: String in TRANSLATED_ARGS:
		var arg: int = TRANSLATED_ARGS[callee][0]
		for args in _calls(code, callee):
			if arg < args.size():
				for lit: Dictionary in _messages(code, lits, args[arg]):
					out.append({ "id": lit.text, "plural": "", "context": TRANSLATED_ARGS[callee][1], "at": lit.start })
	for m in _marker.search_all(source):
		var start := source.rfind("\n", m.get_start()) + 1
		if start > 0 and source.substr(start, m.get_start() - start).strip_edges().is_empty():
			start = source.rfind("\n", start - 2) + 1 # alone on its line: marks the statement begun above
		for lit: Dictionary in _messages(code, lits, [start, _statement_end(code, start)], true):
			out.append({ "id": lit.text, "plural": "", "context": m.get_string(1).strip_edges(), "at": lit.start })
	out = out.filter(
		func(m: Dictionary) -> bool:
			return not m.id.is_empty(),
	) # "" is the header's id
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return a.at < b.at,
	)
	return out


## The arguments that reach tr() but hold no literal, as written: their
## messages must be marked where they are written (case 3 of the header).
static func unextracted(source: String) -> PackedStringArray:
	var scan := scan_source(source)
	var out := PackedStringArray()
	var calls := { }
	for callee: String in TR_CALLS:
		calls[callee] = TR_CALLS[callee][0]
	for callee: String in TRANSLATED_ARGS:
		calls[callee] = TRANSLATED_ARGS[callee][0]
	for callee: String in calls:
		for args in _calls(scan.code, callee):
			var arg: int = calls[callee]
			if arg < args.size() and _messages(scan.code, scan.lits, args[arg]).is_empty():
				out.append("%s(%s)" % [callee, source.substr(args[arg][0], args[arg][1] - args[arg][0]).strip_edges()])
	return out


## `code`: the source with comments blanked and string literals filled with
## `"` (same length, newlines kept); `lits`: each literal's {start, end, text, plain}. Plain:
## a one-line "" or '' string, not &"", ^"", r"" or triple-quoted.
static func scan_source(source: String) -> Dictionary:
	var code := source
	var lits: Array[Dictionary] = []
	var i := 0
	var n := source.length()
	while i < n:
		var c := source[i]
		if c == "#":
			var stop := source.find("\n", i)
			stop = n if stop < 0 else stop
			for j in range(i, stop):
				code[j] = " "
			i = stop
		elif c == "\"" or c == "'":
			var start := i
			var prefix := source[i - 1] if i > 0 else ""
			var raw := prefix == "r" and (i < 2 or not _is_word(source[i - 2]))
			var quote := source.substr(i, 3) if source.substr(i, 3) in ["\"\"\"", "'''"] else c
			i += quote.length()
			while i < n and source.substr(i, quote.length()) != quote:
				i += 2 if source[i] == "\\" and not raw else 1
			i = mini(i + quote.length(), n)
			var plain := quote.length() == 1 and not raw and prefix != "&" and prefix != "^"
			var inner := source.substr(start + 1, i - start - 2)
			# shortcut: c_unescape() leaves \uXXXX as written, so its msgid never matches; write the character itself.
			lits.append({ "start": start, "end": i, "text": inner.c_unescape() if plain else inner, "plain": plain })
			for j in range(start, i):
				if code[j] != "\n":
					code[j] = "\""
		else:
			i += 1
	return { "code": code, "lits": lits }


static func _is_word(c: String) -> bool:
	return c == "_" or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9")


## Each call of `callee` in `code` (not its `func` line): its arguments as [start, end) ranges.
static func _calls(code: String, callee: String) -> Array:
	var out := []
	var at := RegEx.create_from_string("(?<![\\w.])(?<!func )%s\\s*\\(" % callee.replace(".", "\\."))
	for m in at.search_all(code):
		var args := []
		var depth := 0
		var start := m.get_end()
		for i in range(m.get_end(), code.length()):
			var c := code[i]
			if c in "([{":
				depth += 1
			elif c in ")]}":
				if depth == 0:
					if not code.substr(start, i - start).strip_edges().is_empty():
						args.append([start, i])
					break
				depth -= 1
			elif c == "," and depth == 0:
				args.append([start, i])
				start = i + 1
		out.append(args)
	return out


## Where the statement starting at `start` ends: a newline outside brackets
## and not after a backslash.
static func _statement_end(code: String, start: int) -> int:
	var depth := 0
	for i in range(start, code.length()):
		var c := code[i]
		if c in "([{":
			depth += 1
		elif c in ")]}":
			depth -= 1
		elif c == "\n" and depth <= 0 and (i == 0 or code[i - 1] != "\\"):
			return i
	return code.length()


static func _context(lits: Array, args: Array, index: int) -> String:
	if index < 0 or index >= args.size():
		return ""
	for lit: Dictionary in lits:
		if lit.start >= args[index][0] and lit.end <= args[index][1]:
			return lit.text
	return ""


## The plain literals inside `span`, joined where `+` joins them. With
## `dicts`, a value under a string key counts only under DICT_MESSAGE_KEYS.
static func _messages(code: String, lits: Array, span: Array, dicts := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var last_end := -1
	for lit: Dictionary in lits:
		if lit.start < span[0] or lit.end > span[1] or not lit.plain:
			continue
		if _next_char(code, lit.end) == ":":
			continue # a dictionary key
		if dicts:
			var colon := _prev_index(code, lit.start - 1)
			if colon >= 0 and code[colon] == ":":
				var key: Variant = _key_ending_at(lits, _prev_index(code, colon - 1) + 1)
				if key != null and key not in DICT_MESSAGE_KEYS:
					continue
		if last_end >= 0 and code.substr(last_end, lit.start - last_end).replace("\\", "").strip_edges() == "+":
			out[-1] = { "start": out[-1].start, "end": lit.end, "text": out[-1].text + lit.text }
		else:
			out.append(lit)
		last_end = lit.end
	return out


## The first character at or after `i` that is not blank, or "".
static func _next_char(code: String, i: int) -> String:
	while i < code.length() and code[i] in " \t\n\r\\":
		i += 1
	return code[i] if i < code.length() else ""


## The last index at or before `i` that is not blank, or -1.
static func _prev_index(code: String, i: int) -> int:
	while i >= 0 and code[i] in " \t\n\r\\":
		i -= 1
	return i


## The text of the literal ending at `end`, or null when none does.
static func _key_ending_at(lits: Array, end: int) -> Variant:
	for lit: Dictionary in lits:
		if lit.end == end:
			return lit.text
	return null


static func to_pot(messages: Array[Dictionary], project: String) -> String:
	var out := PackedStringArray(
		[
			"# Template of the port's own text. Game text comes from the ROM and is not here.",
			"# Made by tools/make_pot.gd; do not edit.",
			"msgid \"\"",
			"msgstr \"\"",
			"\"Project-Id-Version: %s\\n\"" % project,
			"\"MIME-Version: 1.0\\n\"",
			"\"Content-Type: text/plain; charset=UTF-8\\n\"",
			"\"Content-Transfer-Encoding: 8-bit\\n\"",
		]
	)
	for m in messages:
		out.append("")
		out.append("#: " + " ".join(m.files))
		if not m.context.is_empty():
			out.append("msgctxt " + _quoted(m.context))
		out.append("msgid " + _quoted(m.id))
		if m.plural.is_empty():
			out.append("msgstr \"\"")
		else:
			out.append("msgid_plural " + _quoted(m.plural))
			out.append_array(["msgstr[0] \"\"", "msgstr[1] \"\""])
	return "\n".join(out) + "\n"


static func _quoted(text: String) -> String:
	return "\"%s\"" % text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t")
