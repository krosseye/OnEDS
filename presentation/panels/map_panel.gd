extends Control
## The automap: explored floor, the walls next to it, doors by state, portals,
## markers and the player. Two modes: a small map that follows the player, and
## the whole level. The layout picks the mode and the place; colours come
## from the theme (type variation MapPanel).

enum Mode {
	FOLLOW,
	WHOLE,
}

## Tiles shown each way from the player in FOLLOW mode.
const FOLLOW_RADIUS := 6
## The whole map's smallest view, in tiles.
const MIN_WHOLE := 12.0
const InputPrompts := preload("res://presentation/input/input_prompts.gd")
## The whole map's key: theme colour and label, drawn as on the map.
const KEY := [
	# msgid: map key
	[&"player", "You"],
	[&"door_closed", "Door"],
	[&"door_locked", "Locked door"],
	[&"door_open", "Open door"],
	[&"portal", "Portal"],
	[&"marker_0", "Way back"],
	[&"marker_1", "Way on"],
	[&"marker_2", "Ladder"],
]
## Marker kinds drawn, first match on a tile; kind 3 is no marker.
const MARKER_ORDER := [0, 2, 1]
## The kind shown only once its tile is explored.
const MARKER_WHEN_EXPLORED := 1
## The kind drawn as a ladder.
const MARKER_LADDER := 2

var _header := HBoxContainer.new()
## The whole map's key, along the bottom.
var legend := HFlowContainer.new()
var mode := Mode.FOLLOW:
	set(value):
		mode = value
		_header.visible = mode == Mode.WHOLE
		legend.visible = mode == Mode.WHOLE
		_redraw()

var _world: GridWorld
## The map itself, drawn clipped inside the frame.
var _sheet := Control.new()
## Rounds the sheet's corners: it draws the rounded shape and shows its child only there.
var _mask := Control.new()
var _mask_shape := StyleBoxFlat.new()


func _init() -> void:
	theme_type_variation = &"MapPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	_header.mouse_filter = MOUSE_FILTER_IGNORE
	_header.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_header.offset_left = 16
	_header.offset_right = -16
	_header.offset_top = 12
	_sheet.mouse_filter = MOUSE_FILTER_IGNORE
	_sheet.clip_contents = true
	_sheet.theme_type_variation = &"MapPanel"
	_sheet.draw.connect(_draw_map)
	_mask.mouse_filter = MOUSE_FILTER_IGNORE
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_mask.draw.connect(
		func() -> void:
			_mask.draw_style_box(_mask_shape, Rect2(Vector2.ZERO, _mask.size)),
	)
	_mask.add_child(_sheet)
	add_child(_mask)
	_mask_shape.corner_detail = 24
	resized.connect(_redraw)
	_header.hide()
	add_child(_header)
	_header.resized.connect(_redraw)
	var heading := Label.new()
	heading.text = tr("Map")
	heading.theme_type_variation = &"PanelHeading"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(heading)
	var hint := Label.new()
	InputPrompts.show(hint, tr("{toggle_map}  ·  Close"))
	hint.theme_type_variation = &"HintText"
	_header.add_child(hint)
	legend.mouse_filter = MOUSE_FILTER_IGNORE
	legend.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	legend.grow_vertical = Control.GROW_DIRECTION_BEGIN
	legend.offset_left = 16
	legend.offset_right = -16
	legend.offset_bottom = -12
	legend.alignment = FlowContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override(&"h_separation", 18)
	legend.add_theme_constant_override(&"v_separation", 4)
	legend.hide()
	add_child(legend)
	legend.resized.connect(_redraw)
	for key: Array in KEY:
		var entry := HBoxContainer.new()
		entry.mouse_filter = MOUSE_FILTER_IGNORE
		var swatch := Control.new()
		swatch.mouse_filter = MOUSE_FILTER_IGNORE
		swatch.custom_minimum_size = Vector2(18, 18)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.theme_type_variation = &"MapPanel"
		swatch.draw.connect(_draw_key.bind(swatch, key[0]))
		entry.add_child(swatch)
		var label := Label.new()
		label.text = tr(key[1], &"map key")
		label.theme_type_variation = &"HintText"
		entry.add_child(label)
		legend.add_child(entry)


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	_world = world
	if event.kind in [
		WorldEvent.Kind.MAP_CHANGED,
		WorldEvent.Kind.MOVED,
		WorldEvent.Kind.TURNED,
		WorldEvent.Kind.DOOR_OPENED,
		WorldEvent.Kind.DOOR_CLOSED,
		WorldEvent.Kind.DOOR_LOCK_CHANGED,
	]:
		_redraw()


func refresh(world: GridWorld) -> void:
	_world = world
	_redraw()


## Walls to draw: the wall lines seen so far.
static func visible_walls(world: GridWorld) -> PackedVector4Array:
	return world.seen_walls()


## Solid tile faces seen so far, as segments in tiles. Many DS rooms are
## bounded by solid tiles rather than wall lines; the original leaves those
## edges undrawn, the port draws the ones in sight.
static func solid_edges(world: GridWorld) -> PackedVector4Array:
	return world.seen_solid_edges()


func _draw() -> void:
	draw_style_box(_frame(), Rect2(Vector2.ZERO, size))


## The frame for the mode: the cards' ornate frame, tighter round the corner map.
func _frame() -> StyleBox:
	return get_theme_stylebox(&"corner_panel" if mode == Mode.FOLLOW else &"panel")


## Where the map sheet goes: inside the frame's margins, and in WHOLE mode
## between the heading and the key.
func _sheet_rect() -> Rect2:
	var frame := _frame()
	var start := frame.get_offset()
	var area := Rect2(start, size - frame.get_minimum_size())
	if mode == Mode.WHOLE:
		var header_space := maxf(0.0, _header.position.y + _header.size.y - start.y)
		area.position.y += header_space
		area.size.y -= header_space
		area.size.y = maxf(0.0, minf(area.size.y, legend.position.y - 8.0 - area.position.y))
	return area


## One key swatch: the symbol on a patch of floor, as the map draws it.
func _draw_key(swatch: Control, color_name: StringName) -> void:
	var area := Rect2(Vector2.ZERO, swatch.size)
	var color := swatch.get_theme_color(color_name)
	swatch.draw_rect(area, swatch.get_theme_color(&"floor"))
	var mid := area.get_center()
	if String(color_name).begins_with("door"):
		swatch.draw_line(Vector2(0, mid.y), Vector2(area.size.x, mid.y), color, 3.5, true)
	elif color_name == &"marker_2":
		draw_ladder(swatch, area.grow(-2.0), color, swatch.get_theme_color(&"wall"))
	elif color_name == &"player":
		var r := area.size.x * 0.38
		swatch.draw_colored_polygon(
			PackedVector2Array(
				[mid + Vector2(0, -r), mid + Vector2(r * 0.75, r * 0.7), mid + Vector2(-r * 0.75, r * 0.7)]
			),
			color,
		)
	else:
		var half := area.size * 0.24
		swatch.draw_rect(Rect2(mid - half, half * 2.0), color)


func _redraw() -> void:
	var area := _sheet_rect()
	var frame := _frame()
	# Corners match the frame's, less its rim.
	var radius := 0
	if frame is StyleBoxFlat:
		var flat := frame as StyleBoxFlat
		radius = maxi(0, flat.corner_radius_top_left - flat.border_width_left)
	_mask_shape.set_corner_radius_all(radius)
	_mask.modulate.a = 0.9 if mode == Mode.FOLLOW else 1.0
	_mask.position = area.position
	_mask.size = area.size.max(Vector2.ZERO)
	_sheet.size = _mask.size
	queue_redraw()
	_mask.queue_redraw()
	_sheet.queue_redraw()


## Draws the map on the sheet, which clips it to the frame's inside.
func _draw_map() -> void:
	var sheet := _sheet
	if _world == null:
		return
	var view := _view_rect()
	var area := Rect2(Vector2.ZERO, sheet.size)
	var px := minf(area.size.x / view.size.x, area.size.y / view.size.y)
	if px <= 0.0:
		return
	var origin := area.get_center() - view.get_center() * px

	sheet.draw_rect(area, sheet.get_theme_color(&"sheet"))
	var floor_color := sheet.get_theme_color(&"floor")
	for y in LevelData.SIZE:
		for x in LevelData.SIZE:
			if _world.is_explored(Vector2i(x, y)):
				sheet.draw_rect(Rect2((origin + Vector2(x, y) * px), Vector2.ONE * px), floor_color)

	var wall_color := sheet.get_theme_color(&"wall")
	var width := maxf(1.5, px * 0.12)
	for edge in solid_edges(_world):
		sheet.draw_line(
			(origin + Vector2(edge.x, edge.y) * px),
			(origin + Vector2(edge.z, edge.w) * px),
			wall_color,
			width,
			true,
		)
	for wall in visible_walls(_world):
		sheet.draw_line(
			(origin + Vector2(wall.x, wall.y) * px),
			(origin + Vector2(wall.z, wall.w) * px),
			wall_color,
			width,
			true,
		)

	for door in _world.level.doors:
		if not _world.is_explored(door.tile()):
			continue
		var color := sheet.get_theme_color(&"door_open") if _world.is_door_open(door.id) \
				else sheet.get_theme_color(&"door_locked") if _world.is_door_locked(door.id) \
				else sheet.get_theme_color(&"door_closed")
		var s := door.segment
		sheet.draw_line((origin + Vector2(s.x, s.y) * px), (origin + Vector2(s.z, s.w) * px), color, width * 1.6, true)

	# Portals and markers as small blocks, as on the original's map.
	var block := func(tile: Vector2, color: Color) -> void:
		var half := Vector2.ONE * px * 0.24
		sheet.draw_rect(Rect2((origin + (tile + Vector2(0.5, 0.5)) * px) - half, half * 2.0), color)
	for tile in portal_tiles(_world):
		block.call(Vector2(tile), sheet.get_theme_color(&"portal"))
	var markers := shown_markers(_world)
	for tile: Vector2i in markers:
		var color := sheet.get_theme_color(StringName("marker_%d" % markers[tile]))
		if markers[tile] == MARKER_LADDER:
			draw_ladder(
				sheet,
				Rect2((origin + Vector2(tile) * px), Vector2.ONE * px).grow(-px * 0.12),
				color,
				wall_color,
			)
		else:
			block.call(Vector2(tile), color)

	var here: Vector2 = origin + (Vector2(_world.player_tile) + Vector2(0.5, 0.5)) * px
	var forward := Vector2(GridDir.offset(_world.player_facing))
	var side := forward.orthogonal()
	var r := px * 0.38
	sheet.draw_colored_polygon(
		PackedVector2Array(
			[here + forward * r, here - forward * r * 0.7 + side * r * 0.75, here - forward * r * 0.7 - side * r * 0.75]
		),
		sheet.get_theme_color(&"player"),
	)


## The marker kind to draw on each tile: the first of MARKER_ORDER it holds,
## the way on only once its tile is explored.
static func shown_markers(world: GridWorld) -> Dictionary[Vector2i, int]:
	var shown: Dictionary[Vector2i, int] = { }
	var markers := world.map_markers()
	for tile: Vector2i in markers:
		for kind: int in MARKER_ORDER:
			if markers[tile] & (1 << kind) and (kind != MARKER_WHEN_EXPLORED or world.is_explored(tile)):
				shown[tile] = kind
				break
	return shown


## A ladder: a filled box with rails and three rungs, as the original's map draws it.
static func draw_ladder(canvas: CanvasItem, rect: Rect2, fill: Color, ink: Color) -> void:
	canvas.draw_rect(rect, fill)
	var width := maxf(1.0, rect.size.x * 0.12)
	canvas.draw_rect(rect, ink, false, width)
	for i in 3:
		var y := rect.position.y + rect.size.y * i / 2.0
		canvas.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), ink, width)


## Explored tiles holding a portal that isn't hidden.
static func portal_tiles(world: GridWorld) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for index in world.level.things.size():
		var thing := world.level.things[index]
		var tile := Vector2i(thing.position.floor())
		if thing.category == ThingCategory.Kind.PORTAL and not world.is_thing_hidden(index) and world.is_explored(tile):
			tiles.append(tile)
	return tiles


## The whole map's view: what is explored, seen, marked or occupied, with a margin,
## at least MIN_WHOLE tiles across so a small start isn't blown up.
static func whole_view(world: GridWorld) -> Rect2:
	var bounds := Rect2(Vector2(world.player_tile), Vector2.ONE)
	for y in LevelData.SIZE:
		for x in LevelData.SIZE:
			if world.is_explored(Vector2i(x, y)):
				bounds = bounds.expand(Vector2(x, y)).expand(Vector2(x + 1, y + 1))
	for wall in world.seen_walls() + world.seen_solid_edges():
		bounds = bounds.expand(Vector2(wall.x, wall.y)).expand(Vector2(wall.z, wall.w))
	for tile: Vector2i in shown_markers(world):
		bounds = bounds.expand(Vector2(tile)).expand(Vector2(tile) + Vector2.ONE)
	bounds = bounds.grow(1.0)
	var centre := bounds.get_center()
	var extent := bounds.size.max(Vector2.ONE * MIN_WHOLE)
	return Rect2(centre - extent / 2.0, extent)


## The part of the level to show, in tiles.
func _view_rect() -> Rect2:
	if mode == Mode.WHOLE:
		return whole_view(_world)
	var centre := Vector2(_world.player_tile) + Vector2(0.5, 0.5)
	var half := Vector2.ONE * (FOLLOW_RADIUS + 0.5)
	return Rect2(centre - half, half * 2.0)
