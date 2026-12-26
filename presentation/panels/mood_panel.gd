extends HBoxContainer
## The speaker header: a speech bubble and the name of the character the player
## faces, while a conversation box is open, and the dragon's mood whenever she
## is faced. The bar runs from angry (red, left) to pleased (green, right); the
## marker is the mood, 0–255. Our own drawing of what the original shows above
## its dialogue.

const GameText := preload("res://presentation/text/game_text.gd")
const WorldView3D := preload("res://presentation/world_view/world_view_3d.gd")
const BAR_SIZE := Vector2(180, 18)
## How far ahead the partner is looked for, in tiles: the original drops a
## faced thing that is not a monster beyond 3 tiles.
## shortcut: a tile walk stands in for the original's view trace; walls and solid tiles stop it, closed doors do not.
const REACH := 3

var _name: Label
var _mood_label: Label
var _gap: Control
var _bar: Control
var _mood := 128


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bubble := TextureRect.new()
	bubble.texture = WorldView3D._make_bubble_texture()
	bubble.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bubble.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bubble.custom_minimum_size = Vector2(24, 18)
	bubble.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bubble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(bubble)
	_name = Label.new()
	_name.theme_type_variation = &"StatusText"
	add_child(_name)
	_gap = Control.new() # sets the speaker apart from the mood
	_gap.custom_minimum_size.x = 32
	add_child(_gap)
	_mood_label = Label.new()
	_mood_label.theme_type_variation = &"StatusText"
	_mood_label.text = tr("Mood")
	add_child(_mood_label)
	_bar = Control.new()
	_bar.custom_minimum_size = BAR_SIZE
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.draw.connect(_draw_bar)
	add_child(_bar)


func handle_world_event(event: WorldEvent, _world: GridWorld) -> void:
	if event.kind == WorldEvent.Kind.MOOD_CHANGED:
		_mood = event.value
		_bar.queue_redraw()


## Shown while a thing that shows its mood is faced, or during a
## conversation while a character is faced.
func refresh(world: GridWorld, conversation := false) -> void:
	var index := partner(world, REACH)
	var faced: LevelThing = world.level.things[index] if index >= 0 else null
	var shows := faced != null and (faced.shows_mood or conversation)
	visible = shows
	_name.text = GameText.thing_name(world, index) if shows else ""
	_mood_label.visible = shows and faced.shows_mood
	_bar.visible = _mood_label.visible
	_gap.visible = _mood_label.visible
	if world.player.dragon_mood != _mood:
		_mood = world.player.dragon_mood
		_bar.queue_redraw()


## Index of the nearest shown character, or thing that shows its mood, straight
## ahead within `reach` tiles, or -1; walls and solid tiles end the search.
static func partner(world: GridWorld, reach: int) -> int:
	var step := GridDir.offset(world.player_facing)
	var tile := world.player_tile
	for i in reach:
		var next := tile + step
		if world.walls.is_step_blocked(tile, next):
			return -1
		for index in world.level.things.size():
			var thing := world.level.things[index]
			if (
				(thing.shows_mood or thing.category == ThingCategory.Kind.CHARACTER) and not thing.name.is_empty()
				and not world.is_thing_hidden(index) and world.thing_tile(index) == next
			):
				return index
		if world.level.is_solid(next):
			return -1
		tile = next
	return -1


func _draw_bar() -> void:
	var bar_size := _bar.size
	var steps := 24
	var angry := get_theme_color(&"angry", &"MoodTrack")
	var neutral := get_theme_color(&"neutral", &"MoodTrack")
	var pleased := get_theme_color(&"pleased", &"MoodTrack")
	for i in steps:
		var t := float(i) / (steps - 1)
		var colour := angry.lerp(neutral, t * 2.0) if t < 0.5 else neutral.lerp(pleased, (t - 0.5) * 2.0)
		_bar.draw_rect(Rect2(bar_size.x * i / steps, 0, bar_size.x / steps + 1, bar_size.y), colour)
	_bar.draw_rect(Rect2(Vector2.ZERO, bar_size), get_theme_color(&"border", &"MoodTrack"), false, 2.0)
	var x := bar_size.x * _mood / 255.0
	var pointer := Rect2(x - 3, -4, 6, bar_size.y + 8)
	_bar.draw_rect(pointer, get_theme_color(&"pointer", &"MoodTrack"))
	_bar.draw_rect(pointer, Color.BLACK, false, 1.0)
