extends PanelContainer
## Shows what the player can do with the current target in the first-person view.

const GameText := preload("res://presentation/text/game_text.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")
const HudBar := preload("res://presentation/widgets/hud_bar.gd")
const Op := OeScriptHandler.Op

var _target: Label
var _action: Label
## A monster's health under its name, as the original's label shows; drawn
## like the player's bar. `_health_of` is the thing it shows (-1 for none).
var _health := HudBar.new(&"HealthBar")
var _health_of := -1
var _crystal_prompt := false
## Name objects (not monsters) past the tile ahead, as the original does; off by default.
var far_objects := false
var _talk_prompt := false
## A struck monster's bar waits this long (the layout sets the message panel's
## delay), keeping its old value until then.
var blow_delay_s := 0.0
var _bar_held_until_ms := 0


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = &"ContextCard"
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	_target = Label.new()
	_target.theme_type_variation = &"PromptTarget"
	_target.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_target)
	_health.custom_minimum_size = Vector2(160, 10)
	_health.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rows.add_child(_health)
	_action = Label.new()
	_action.theme_type_variation = &"HintText"
	_action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_action)


## A blow on a monster: its bar changes with the message, then redraws.
func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	if (
		blow_delay_s > 0.0 and event.kind == WorldEvent.Kind.ATTACKED
		and event.value >= 0 and world.is_monster(event.value)
	):
		var until := Time.get_ticks_msec() + roundi(blow_delay_s * 1000)
		_bar_held_until_ms = until
		get_tree().create_timer(blow_delay_s).timeout.connect(_release.bind(until, world))


## The timer can fire a moment before `until`: clear this blow's hold, not a later one's.
func _release(until: int, world: GridWorld) -> void:
	if _bar_held_until_ms == until:
		_bar_held_until_ms = 0
	refresh(world)


func refresh(world: GridWorld) -> void:
	_crystal_prompt = false
	_talk_prompt = false
	_health.visible = false
	var from := world.player_tile
	var ahead := from + GridDir.offset(world.player_facing)
	if not LevelData.in_bounds(ahead):
		hide()
		return
	# Use chooses a combat target before running a script on the tile ahead.
	var target := world.turn_rules.player_target(world)
	var hidden_mimic := target >= 0 and disguised(world, target)
	# With a weapon that breaks no chest, a mimic is shown as a chest is: below.
	if target >= 0 and (not hidden_mimic or (world.turn_rules as OeCombatRules).breaks_things(world)):
		if hidden_mimic:
			_show_prompt(world.level.things[target].disguise_name, "Break", true) # a chest, for all we know
			return
		var action := "Attack" if world.is_monster(target) else "Break" # msgid: prompt
		_show_prompt(GameText.thing_name(world, target), action, true)
		_show_health(world, target)
		return

	var commands := world.scripts.commands_at(ahead, ScriptTrigger.use(world.player_facing), true)
	var blocked := world.walls.is_step_blocked(from, ahead)
	var door := world.door_at(ahead)
	if _show_script_prompt(world, ahead, commands, door, blocked):
		return
	if door != null and not blocked and not world.is_door_open(door.id) and world.is_door_locked(door.id):
		_show_prompt(_door_name(world, door), "Locked")
		return
	if world.can_step(from, ahead):
		for index in world.items_at(ahead):
			var item_name := GameText.thing_name(world, index, true)
			if not item_name.is_empty():
				_show_prompt(item_name, "Walk over it")
				return
	# Nothing to do here: name the first thing in sight, at any distance.
	var seen := thing_in_sight(world, far_objects)
	if seen >= 0 and disguised(world, seen):
		_show_prompt(world.level.things[seen].disguise_name, "")
		return
	if seen >= 0 and not GameText.thing_name(world, seen).is_empty():
		_show_prompt(GameText.thing_name(world, seen), "")
		_show_health(world, seen)
		return
	visible = false


## The first named thing straight ahead until a wall or closed door: a living
## monster at any distance, or furniture (only on the tile ahead unless
## `far`); corpses and loose items are passed over. -1 for none.
static func thing_in_sight(world: GridWorld, far := true) -> int:
	var by_tile := { } # one pass over the things, not one per tile
	for index in world.level.things.size():
		if not world.is_thing_hidden(index):
			var at := world.thing_position(index)
			var here: Array = by_tile.get_or_add(Vector2i(Vector2(at.x, at.y).floor()), [])
			here.append(index)
	var step := GridDir.offset(world.player_facing)
	var tile := world.player_tile
	for i in LevelData.SIZE:
		var next := tile + step
		if not LevelData.in_bounds(next) or world.walls.is_step_blocked(tile, next) or world.level.is_solid(next):
			return -1
		var door := world.door_at(next)
		if door != null and not world.is_door_open(door.id):
			return -1
		for index: int in by_tile.get(next, []):
			var thing := world.level.things[index]
			if world.is_monster(index) and not disguised(world, index):
				if world.is_living_monster(index):
					return index
				continue # a corpse
			# Named furniture standing in the tile; loose items and wall decoration are passed over.
			var at := world.thing_position(index)
			if (
				(far or i == 0) and thing.item_key < 0
				and not (thing.name.is_empty() and thing.disguise_name.is_empty())
				and Vector2(at.x, at.y) - Vector2(next) == Vector2(0.5, 0.5)
			):
				return index
		tile = next
	return -1


## A monster that still passes for something else: a mimic not yet woken.
static func disguised(world: GridWorld, index: int) -> bool:
	var thing := world.level.things[index]
	return not thing.disguise_name.is_empty() and world.is_living_monster(index) and not world.is_awake(index)


func _show_health(world: GridWorld, index: int) -> void:
	var fighter := world.fighter(index) if world.is_living_monster(index) else null
	_health.visible = fighter != null
	if fighter == null:
		_health_of = -1
	elif index != _health_of:
		_health_of = index
		_health.jump_to(fighter.health, fighter.max_health)
	elif Time.get_ticks_msec() >= _bar_held_until_ms:
		_health.set_value(fighter.health, fighter.max_health)


func shows_crystal() -> bool:
	return visible and _crystal_prompt


func shows_talk() -> bool:
	return visible and _talk_prompt


func _show_script_prompt(
	world: GridWorld,
	ahead: Vector2i,
	commands: Array[ScriptCommand],
	door: LevelDoor,
	blocked: bool,
) -> bool:
	for command in commands:
		match command.op:
			Op.CRYSTAL_HEAL:
				var script_handler := world.scripts.handler as OeScriptHandler
				if script_handler == null or script_handler.crystal_rules == null or blocked:
					continue
				var crystal := world.thing_at(ahead)
				_crystal_prompt = crystal >= 0
				_show_prompt(GameText.thing_name(world, crystal), "Restore", true)
				return true
			Op.CODE:
				var number := command.arg & 0xFFFF
				if number >= world.level.strings.size() or world.level.strings[number].is_empty():
					continue
				var label := _faced_wall_name(world, ahead)
				if label.is_empty():
					label = _linked_door_name(world, commands)
				_show_prompt(label, "Enter code", true)
				return true
			Op.OPEN_DOOR, Op.CLOSE_DOOR:
				if door == null or blocked or command.arg != door.id or world.is_door_locked(door.id):
					continue
				var opening := command.op == Op.OPEN_DOOR
				if opening == world.is_door_open(door.id):
					continue
				_show_prompt(_door_name(world, door), "Open" if opening else "Close", true)
				return true
			Op.DIALOG, Op.TRIGGER, Op.TRIGGER_NO_WAIT:
				if command.op != Op.DIALOG and not _triggers_dialogue(world, command):
					continue
				var speaker := _thing_ahead(world, ahead, true)
				if speaker >= 0:
					_talk_prompt = not blocked
					_show_prompt(GameText.thing_name(world, speaker), "Talk", true)
				else:
					var prop := _thing_ahead(world, ahead, false)
					_show_prompt(GameText.thing_name(world, prop), "Read" if prop >= 0 else "Interact", true)
				return true
			Op.NOTE:
				if (
					world.player.note_ids.size() >= OeScriptHandler.MAX_NOTES
					or (command.arg & 0xFFFF) >= world.level.strings.size()
				):
					continue
				var label := _faced_wall_name(world, ahead)
				if label.is_empty():
					label = GameText.thing_name(world, _thing_ahead(world, ahead, false))
				_show_prompt(label, "Read", true)
				return true
	return false


static func _triggers_dialogue(world: GridWorld, command: ScriptCommand) -> bool:
	# Random trigger destinations can only be selected when the command runs.
	if command.arg & 0x80000000 != 0:
		return false
	var tile := OeScriptHandler.tile_of(command.arg)
	for nested in world.scripts.commands_at(tile, ScriptTrigger.USE_ANY, false):
		if nested.op == Op.DIALOG:
			return true
	return false


static func _faced_wall_name(world: GridWorld, ahead: Vector2i) -> String:
	var from := Vector2(world.player_tile) + Vector2(0.5, 0.5)
	var to := Vector2(ahead) + Vector2(0.5, 0.5)
	var lines := world.wall_segments()
	for index: int in world.level.wall_names:
		var line := lines[index]
		var hit: Variant = Geometry2D.segment_intersects_segment(
			from,
			to,
			Vector2(line.x, line.y),
			Vector2(line.z, line.w),
		)
		if hit != null:
			return world.level.wall_names[index]
	return ""


static func _linked_door_name(world: GridWorld, commands: Array[ScriptCommand]) -> String:
	for command in commands:
		if command.op == Op.OPEN_DOOR:
			var door := world.door_by_id(command.arg)
			if door != null:
				return _door_name(world, door)
	return ""


static func _thing_ahead(world: GridWorld, ahead: Vector2i, speaker: bool) -> int:
	var edge := Vector2(world.player_tile + ahead) / 2.0 + Vector2(0.5, 0.5)
	for index in world.level.things.size():
		if world.is_thing_hidden(index):
			continue
		var thing := world.level.things[index]
		var person := thing.category == ThingCategory.Kind.CHARACTER or thing.shows_mood
		if person != speaker or thing.item_key >= 0 or world.is_monster(index):
			continue
		var pos := world.thing_position(index)
		var flat := Vector2(pos.x, pos.y)
		if Vector2i(flat.floor()) == ahead or flat.is_equal_approx(edge):
			if speaker or not GameText.thing_name(world, index).is_empty():
				return index
	return -1


static func _door_name(world: GridWorld, door: LevelDoor) -> String:
	var number := world.door_name(door)
	if number >= 0 and number < world.level.strings.size():
		var label := GameText.display(world.level.strings[number]).strip_edges()
		if not label.is_empty():
			return label
	return door.name


## `action`: the port's own English (every caller passes a literal), translated here.
func _show_prompt(target_name: String, action: String, uses_interact: bool = false) -> void:
	action = tr(action, &"prompt") if not action.is_empty() else ""
	_target.text = target_name
	_target.visible = not target_name.is_empty()
	InputPrompts.show(_action, "%s  ·  {interact}" % action if uses_interact else action)
	_action.visible = not action.is_empty()
	visible = true
