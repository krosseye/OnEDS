extends GutTest
## The port's own text reaches tr() and the template (docs/architecture.md
## "Text"). The first tests check the real project; the rest check
## tools/make_pot.gd with made-up scripts.

const Pot := preload("res://tools/make_pot.gd")

## Arguments that reach tr() with no literal in them, reviewed: each one's
## strings are marked `# msgid` where they are written, or are not the port's
## text (level ids). A new one fails here until its source is marked and it
## is listed.
const KNOWN_UNEXTRACTED: PackedStringArray = [
	"presentation/panels/context_prompt_panel.gd: tr(action)",
	"presentation/panels/context_prompt_panel.gd: _show_prompt(action)",
	"presentation/panels/map_panel.gd: tr(key[1])",
	"presentation/panels/settings_panel.gd: tr(category.title)",
	"presentation/panels/settings_panel.gd: tr(item.label)",
	"presentation/panels/shop_panel.gd: tr(group)",
	"presentation/panels/travel_panel.gd: GameText.menu(fallback)",
	"presentation/panels/travel_panel.gd: _menu(names[setting])",
	"presentation/session/game_screen.gd: tr(INVENTORY_HELP)",
	"presentation/session/game_screen.gd: tr(controls)",
	"presentation/session/game_screen.gd: _show_rom_tutorial(BREAKABLE_CONTROLS)",
	"presentation/session/game_screen.gd: _show_rom_tutorial(SPELL_CONTROLS)",
	"presentation/text/game_text.gd: TranslationServer.translate(fallback)",
	"presentation/text/help_pages.gd: TranslationServer.translate(PORT_CONTROLS[i])",
	"presentation/text/help_pages.gd: GameText.menu(fallback)",
	"presentation/text/menu_rows.gd: GameText.menu(fallback)",
	"presentation/text/menu_rows.gd: GameText.menu(OeLevels.IDS[map])",
]

## Where shown text goes: a property assignment, or a call's argument.
const SINK_PROPERTY := "(?<![\\w])(text|tooltip_text|placeholder_text)\\s*\\+?=(?!=)"
const SINK_CALLS := { "InputPrompts.show": 1, "InputPrompts.format": 0 }
## Placeholders, which carry no words.
const PLACEHOLDER := "%[-+0-9.]*[a-zA-Z%]|\\{\\w+\\}"


func test_project_has_no_bare_literals() -> void:
	var problems := PackedStringArray()
	var sources := Pot.sources()
	for path: String in sources:
		for text in bare_literals(sources[path]):
			problems.append("%s: %s" % [path.trim_prefix("res://"), text])
	assert_eq(problems.size(), 0, "Shown without tr() (or mark the line # NO_TRANSLATE):\n" + "\n".join(problems))


func test_template_is_current() -> void:
	var fresh := Pot.to_pot(Pot.collect(Pot.sources()), str(ProjectSettings.get_setting("application/config/name")))
	assert_eq(FileAccess.get_file_as_string(Pot.OUT), fresh, "Run tools/make_pot.gd to rewrite " + Pot.OUT)


func test_every_unextracted_argument_is_known() -> void:
	var found := { }
	var sources := Pot.sources()
	for path: String in sources:
		for arg in Pot.unextracted(sources[path]):
			found["%s: %s" % [path.trim_prefix("res://"), arg]] = true
	var unknown := PackedStringArray()
	for key: String in found:
		if key not in KNOWN_UNEXTRACTED:
			unknown.append(key)
	var gone := PackedStringArray()
	for key in KNOWN_UNEXTRACTED:
		if not found.has(key):
			gone.append(key)
	assert_eq(unknown.size(), 0, "Mark the strings these pass with # msgid, then list them:\n" + "\n".join(unknown))
	assert_eq(gone.size(), 0, "No longer in the code; remove from KNOWN_UNEXTRACTED:\n" + "\n".join(gone))


## Literals with words that reach a sink outside any message.
static func bare_literals(source: String) -> PackedStringArray:
	var scan := Pot.scan_source(source)
	var code: String = scan.code
	var covered := { } # where message ids and plurals start: tr_n's plural is a literal too
	for m: Dictionary in Pot.extract(source):
		covered[m.at] = true
		covered[m.get("plural_at", -1)] = true
	var spans := []
	for m in RegEx.create_from_string(SINK_PROPERTY).search_all(code):
		spans.append([m.get_end(), Pot._statement_end(code, m.get_end())])
	for callee: String in SINK_CALLS:
		for args in Pot._calls(code, callee):
			if SINK_CALLS[callee] < args.size():
				spans.append(args[SINK_CALLS[callee]])
	var words := RegEx.create_from_string(PLACEHOLDER)
	var out := PackedStringArray()
	for span: Array in spans:
		for lit: Dictionary in Pot._messages(code, scan.lits, span):
			var line_start := source.rfind("\n", lit.start) + 1
			var line_end := source.find("\n", lit.start)
			var line := source.substr(line_start, (line_end if line_end >= 0 else source.length()) - line_start)
			# The marker may sit alone on the next line, where the formatter moves it after an opening bracket.
			var next := source.substr(line_start).get_slice("\n", 1)
			var marked := line.contains("# NO_TRANSLATE") or next.strip_edges().begins_with("# NO_TRANSLATE")
			if covered.has(lit.start) or marked:
				continue
			if RegEx.create_from_string("[A-Za-z]").search(words.sub(lit.text, "", true)):
				out.append(lit.text)
	return out


func test_tr_with_context_and_plural() -> void:
	var m := Pot.extract(
		"func f(n):\n\ta.text = tr(\"Open\", &\"inventory\")\n\tb = tr_n(\"%d gold\", \"%d golds\", n)\n"
	)
	assert_eq(m.size(), 2)
	assert_eq([m[0].id, m[0].context], ["Open", "inventory"])
	assert_eq([m[1].id, m[1].plural], ["%d gold", "%d golds"])


func test_ternary_concatenation_and_escapes() -> void:
	var m := Pot.extract("func f(a):\n\ttr(\"Op\" + \\\n\t\t\"en\" if a else \"Say \\\"hi\\\"\\n\")\n")
	assert_eq(
		m.map(
			func(x: Dictionary) -> String:
				return x.id,
		),
		["Open", "Say \"hi\"\n"],
	)


func test_comments_strings_and_empty_ids_are_ignored() -> void:
	var m := Pot.extract("# tr(\"no\")\nvar s := \"tr('no')\"\nfunc f():\n\tGameText.menu(x, 1, \"\")\n")
	assert_eq(m.size(), 0)


func test_helper_argument_takes_its_context() -> void:
	var m := Pot.extract("func f():\n\t_show_prompt(n, \"Open\" if o else \"Close\", true)\n")
	assert_eq(
		m.map(
			func(x: Dictionary) -> String:
				return x.context + "/" + x.id,
		),
		["prompt/Open", "prompt/Close"],
	)


func test_marked_statement_keeps_title_and_label_values_only() -> void:
	var m := Pot.extract(
		"const C := [  # msgid: menu\n\t{\"title\": \"Audio\", \"items\": [\n"
		+ "\t\t{\"key\": \"music\", \"label\": \"Music\"},\n\t]},\n\t\"Loose\",\n]\nconst D := \"Not marked\"\n"
	)
	assert_eq(
		m.map(
			func(x: Dictionary) -> String:
				return x.context + "/" + x.id,
		),
		["menu/Audio", "menu/Music", "menu/Loose"],
	)


func test_marker_alone_after_an_opening_bracket_marks_the_statement() -> void:
	var m := Pot.extract("const C := [\n\t# msgid\n\t\"One\",\n\t\"Two\",\n]\nconst D := \"Not marked\"\n")
	assert_eq(
		m.map(
			func(x: Dictionary) -> String:
				return x.id,
		),
		["One", "Two"],
	)


func test_bare_literal_at_a_sink() -> void:
	assert_eq(
		bare_literals("func f():\n\ta.text = \"Hello\"\n\tb.text = tr(\"Fine\")\n\tc.text = \"%d / %d\" % [1, 2]\n"),
		PackedStringArray(["Hello"]),
	)
	assert_eq(bare_literals("func f():\n\ta.text = \"Brand\"  # NO_TRANSLATE\n").size(), 0)
	assert_eq(bare_literals("func f():\n\ta.text = \"Brand %d\" % [\n\t\t# NO_TRANSLATE\n\t\t1,\n\t]\n").size(), 0)
	# The same words translated elsewhere in the file don't cover a bare one.
	assert_eq(bare_literals("func f():\n\ta.text = tr(\"Back\")\n\tb.text = \"Back\"\n"), PackedStringArray(["Back"]))
	assert_eq(bare_literals("func f(n):\n\ta.text = tr_n(\"%d coin\", \"%d coins\", n)\n").size(), 0)


func test_func_line_is_not_a_call() -> void:
	assert_eq(Pot.extract("func _menu(i: int, fallback := \"Hi\"):\n\tpass\n").size(), 0)


func test_pot_quotes_and_plurals() -> void:
	var pot := Pot.to_pot(
		[
			{ "id": "a \"b\"\n", "plural": "", "context": "c", "files": PackedStringArray(["x.gd"]) },
			{ "id": "%d gold", "plural": "%d golds", "context": "", "files": PackedStringArray(["x.gd", "y.gd"]) },
		],
		"P",
	)
	assert_string_contains(pot, "#: x.gd\nmsgctxt \"c\"\nmsgid \"a \\\"b\\\"\\n\"\nmsgstr \"\"\n")
	assert_string_contains(
		pot,
		"#: x.gd y.gd\nmsgid \"%d gold\"\nmsgid_plural \"%d golds\"\nmsgstr[0] \"\"\nmsgstr[1] \"\"\n",
	)
