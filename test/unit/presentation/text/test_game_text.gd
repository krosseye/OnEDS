extends GutTest
## GameText against docs/formats/oe-text.md "Rules for a reimplementation".

const GameText := preload("res://presentation/text/game_text.gd")


func test_markers_and_breaks() -> void:
	assert_eq(GameText.display("in-tro ill--met|next"), "intro ill-met\nnext")


func test_backslash_escapes() -> void:
	assert_eq(GameText.display("Lost.\\n\\nGo?"), "Lost.\n\nGo?", "backslash n breaks the line")
	assert_eq(GameText.display("100\\% done"), "100% done", "other escaped characters stand for themselves")
	assert_eq(GameText.display("end\\"), "end\\", "a trailing backslash is kept")


func test_prose_reflows_screen_breaks() -> void:
	assert_eq(
		GameText.prose("If this,\\nyour data\\nis lost.\\n\\nGo?"),
		"If this, your data is lost.\n\nGo?",
		"blank lines stay",
	)
	assert_eq(GameText.prose("con-\\ntinue playing?"), "continue playing?", "a split word is joined")
	assert_eq(GameText.prose("ill--\\nmet"), "ill- met", "a literal hyphen before a break stays")
	assert_eq(GameText.prose("Your offer was\\n"), "Your offer was")


func test_prose_reflows_pipes_and_preserves_structural_breaks() -> void:
	assert_eq(GameText.prose("Please con-|tinue|when ready."), "Please continue when ready.")
	assert_eq(GameText.prose("First||Second|\\nThird"), "First\n\nSecond\n\nThird")
	assert_eq(GameText.prose("Sign \\| here."), "Sign | here.")


func test_menu_keeps_structure_unless_asked() -> void:
	var strings := PackedStringArray(["Credits by|A\\nB"])
	assert_eq(GameText.menu(strings, 0, "x"), "Credits by\nA\nB")
	assert_eq(GameText.menu(strings, 0, "x", true), "Credits by A B")


func test_add_text_tints_runes_without_adding_characters() -> void:
	var label: RichTextLabel = autofree(RichTextLabel.new())
	var text := GameText.display("Code: " + char(0x82) + char(0x81) + " now")
	GameText.add_text(label, text)
	assert_eq(label.get_parsed_text(), text, "glyph indices still match the text")
