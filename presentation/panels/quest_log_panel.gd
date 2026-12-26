extends PanelContainer
## The quest log: the player's notes, oldest first; done ones are ticked and
## dimmed. Our own drawing; the original shows it from the Magic Storage Bag.

const GameText := preload("res://presentation/text/game_text.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")

var _entries: RichTextLabel
var _notes := PackedStringArray()
var _done := -1


func _init() -> void:
	theme_type_variation = &"ModalCard"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rows := VBoxContainer.new()
	rows.theme_type_variation = &"CardStack"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	var heading := Label.new()
	heading.theme_type_variation = &"PanelHeading"
	heading.text = tr("Quest log")
	rows.add_child(heading)
	rows.add_child(HSeparator.new())
	_entries = RichTextLabel.new()
	_entries.theme_type_variation = &"QuestEntries"
	_entries.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(_entries)
	var hint := Label.new()
	hint.theme_type_variation = &"HintText"
	InputPrompts.show(hint, tr("{quest_log}  ·  Close"))
	rows.add_child(hint)


func refresh(world: GridWorld) -> void:
	if not visible:
		return
	if world.player.notes == _notes and world.player.notes_done == _done:
		return
	_notes = world.player.notes.duplicate()
	_done = world.player.notes_done
	_entries.clear()
	if _notes.is_empty():
		_entries.add_text(tr("No notes yet."))
	for i in _notes.size():
		var done := _done & (1 << i) != 0
		if done:
			_entries.push_color(get_theme_color(&"completed_color", &"QuestEntries"))
		GameText.add_text(_entries, ("✓  " if done else "•  ") + GameText.display(_notes[i]))
		if done:
			_entries.pop()
		if i < _notes.size() - 1:
			_entries.add_text("\n\n")
