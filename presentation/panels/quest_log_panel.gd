extends PanelContainer
## The quest log: the player's open notes, then the done ones, ticked and dimmed;
## the newest first in each. Held up or down scrolls it.
## Our own drawing; the original shows it from the Magic Storage Bag.

const GameText := preload("res://presentation/text/game_text.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")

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
	_entries.get_v_scroll_bar().step = 0 # whole pixels would lose a fast frame's small move
	rows.add_child(_entries)
	visibility_changed.connect(
		func() -> void:
			_entries.get_v_scroll_bar().value = 0, # opens at the newest note
	)
	var hint := Label.new()
	hint.theme_type_variation = &"HintText"
	InputPrompts.show(hint, tr("{move_forward} / {move_back}  Scroll     {cancel}  Close"))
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
	var order := range(_notes.size() - 1, -1, -1)
	var open := order.filter(
		func(i: int) -> bool:
			return not _is_done(i),
	)
	order = open + order.filter(_is_done)
	for i: int in order:
		var done := _is_done(i)
		if done:
			_entries.push_color(get_theme_color(&"completed_color", &"QuestEntries"))
		GameText.add_text(_entries, ("✓  " if done else "•  ") + GameText.display(_notes[i]))
		if done:
			_entries.pop()
		if i != order[-1]:
			_entries.add_text("\n\n")


func _is_done(note: int) -> bool:
	return _done & (1 << note) != 0


func _process(delta: float) -> void:
	if visible:
		_entries.get_v_scroll_bar().value += (
			Input.get_axis(GameActions.MOVE_FORWARD, GameActions.MOVE_BACK) * GameActions.SCROLL_SPEED * delta
		)
