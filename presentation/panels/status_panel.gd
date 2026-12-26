extends Control
## The in-play HUD, straight on the view: vitals bottom left, the weapon and
## its ammunition bottom right, short notices for gold, experience and level
## ups and health or armour gained at the centre left, and the level's name as
## a title card on arrival.
## Covers the screen; ignores the mouse.

const GameText := preload("res://presentation/text/game_text.gd")
const HudBar := preload("res://presentation/widgets/hud_bar.gd")
const HudGlyph := preload("res://presentation/widgets/hud_glyph.gd")
const TitleCard := preload("res://presentation/widgets/title_card.gd")

const EDGE := 32
const VITALS_WIDTH := 380
const NOTICE_SECONDS := 2.6
const FADE_SECONDS := 0.7
const MAX_NOTICES := 4

var _title := TitleCard.new()
var _health_value := Label.new()
var _health_bar := HudBar.new(&"HealthBar")
var _armour_value := Label.new()
var _armour_bar := HudBar.new(&"ArmourBar")
var _bonuses := Label.new()
var _notices := VBoxContainer.new()
var _equipment := Label.new()
var _ammo := Label.new()
## The world shown last and its gold, experience, level, health and armour, for the notices.
var _world: GridWorld
var _last := PackedInt32Array()


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_shade())

	var vitals := VBoxContainer.new()
	vitals.mouse_filter = MOUSE_FILTER_IGNORE
	vitals.set_anchors_preset(PRESET_BOTTOM_LEFT)
	vitals.grow_vertical = GROW_DIRECTION_BEGIN
	vitals.offset_left = EDGE
	vitals.offset_right = EDGE + VITALS_WIDTH
	vitals.offset_bottom = -EDGE + 4
	add_child(vitals)
	# Centre left, clear of the vitals; the list grows both ways from the middle.
	_notices.mouse_filter = MOUSE_FILTER_IGNORE
	_notices.add_theme_constant_override(&"separation", 2)
	_notices.set_anchors_preset(PRESET_CENTER_LEFT)
	_notices.grow_vertical = GROW_DIRECTION_BOTH
	_notices.offset_left = EDGE
	add_child(_notices)
	_bonuses.theme_type_variation = &"HudBonus"
	vitals.add_child(_bonuses)
	vitals.add_child(_vital_row(HudGlyph.Kind.HEART, 32, _health_value, &"HudValue", _health_bar, 20))
	vitals.add_child(_vital_row(HudGlyph.Kind.SHIELD, 24, _armour_value, &"HudValueMinor", _armour_bar, 10))

	var weapon := VBoxContainer.new()
	weapon.mouse_filter = MOUSE_FILTER_IGNORE
	weapon.add_theme_constant_override(&"separation", 0)
	weapon.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	weapon.grow_horizontal = GROW_DIRECTION_BEGIN
	weapon.grow_vertical = GROW_DIRECTION_BEGIN
	weapon.offset_right = -EDGE
	weapon.offset_bottom = -EDGE + 4
	add_child(weapon)
	_equipment.theme_type_variation = &"HudWeapon"
	_equipment.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon.add_child(_equipment)
	_ammo.theme_type_variation = &"HudCaption"
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo.uppercase = true
	weapon.add_child(_ammo)

	add_child(_title)


## A dark gradient up from the bottom edge, so the HUD text reads on bright floors.
func _shade() -> TextureRect:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([get_theme_color(&"shade", &"HudShade"), Color(0, 0, 0, 0)])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 1
	texture.height = 64
	texture.fill_from = Vector2(0, 1)
	texture.fill_to = Vector2(0, 0)
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(PRESET_BOTTOM_WIDE)
	shade.offset_top = -190
	# The theme reaches this node only once it is in the tree.
	shade.theme_changed.connect(
		func() -> void:
			gradient.set_color(0, shade.get_theme_color(&"shade", &"HudShade")),
	)
	return shade


func _vital_row(
	glyph: HudGlyph.Kind,
	side: float,
	value: Label,
	role: StringName,
	bar: HudBar,
	height: int,
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	var icon := HudGlyph.new(glyph, side)
	icon.custom_minimum_size.x = 32 # both rows' values line up
	row.add_child(icon)
	value.theme_type_variation = role
	value.custom_minimum_size.x = 48
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	bar.custom_minimum_size.y = height
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(bar)
	return row


## A blow on the player moves its health and armour with the blow's message,
## this long after it (the layout sets it).
var blow_delay_s := 0.0
var _vitals_held_until_ms := 0


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	if blow_delay_s > 0.0 and event.kind == WorldEvent.Kind.ATTACKED and event.value == -1:
		var until := Time.get_ticks_msec() + roundi(blow_delay_s * 1000)
		_vitals_held_until_ms = until
		get_tree().create_timer(blow_delay_s).timeout.connect(_release.bind(until, world))


## The timer can fire a moment before `until`: clear this blow's hold, not a later one's.
func _release(until: int, world: GridWorld) -> void:
	if _vitals_held_until_ms == until:
		_vitals_held_until_ms = 0
	refresh(world)


## Refreshes from the world; called after every command.
func refresh(world: GridWorld) -> void:
	var player := world.player
	var progress := PackedInt32Array([player.gold, player.experience, player.level, player.health, player.armour])
	if world != _world:
		_world = world
		_title.show_title(world.level.title)
	elif progress != _last:
		_notify_progress(_last, progress)
	_last = progress

	if Time.get_ticks_msec() >= _vitals_held_until_ms:
		_health_value.text = str(player.health)
		_health_bar.set_value(player.health, player.max_health)
		_armour_value.text = str(player.armour)
		_armour_bar.set_value(player.armour, armour_capacity(world))
	var bonuses := PackedStringArray()
	for pair: Array in [
		[tr("Str", &"stat abbreviation"), player.strength_bonus],
		[tr("Def", &"stat abbreviation"), player.defense_bonus],
		[tr("Acc", &"stat abbreviation"), player.accuracy_bonus],
	]:
		if pair[1] != 0:
			bonuses.append("%s %+d" % pair)
	_bonuses.text = "   ".join(bonuses)
	_bonuses.visible = not bonuses.is_empty()
	var equipment := equipment_lines(world)
	_equipment.text = equipment[0]
	_ammo.text = equipment[1]


## The worn armour's full amount, else the current amount (a full bar).
static func armour_capacity(world: GridWorld) -> int:
	var rules := world.turn_rules as OeCombatRules
	var tier := OeItemRules.armour_tier(rules.items if rules != null else null, world.player.armour_tier)
	return maxi(tier.capacity if tier != null else 0, world.player.armour)


## [weapon name, "Melee" or the ammunition's name and count].
static func equipment_lines(world: GridWorld) -> PackedStringArray:
	var weapon := world.player.weapon
	var key := LevelData.item_key(OeCombatRules.WEAPON_ITEM, weapon)
	var weapon_name := GameText.display(
		str(world.level.item_names.get(key, TranslationServer.translate("Weapon %d") % weapon))
	)
	var rules := world.turn_rules as OeCombatRules
	var record: AttackRecord = rules.records.get(OeCombatRules.record_number(weapon)) if rules != null else null
	var ammo_kind := OeCombatRules.WAND_CHARGE if weapon == OeCombatRules.WAND else 0
	if record != null:
		ammo_kind = record.ammo_kind
	if ammo_kind <= 0:
		return PackedStringArray([weapon_name, TranslationServer.translate("Melee", &"weapon")])
	var ammo_key := LevelData.item_key(OeCombatRules.AMMO_ITEM, ammo_kind)
	var fallback := (
		TranslationServer.translate("Charge", &"weapon")
		if ammo_kind == OeCombatRules.WAND_CHARGE
		else TranslationServer.translate("Ammo", &"weapon")
	)
	var ammo_name := GameText.display(str(world.level.item_names.get(ammo_key, fallback)))
	return PackedStringArray(
		[weapon_name, "%s %d" % [ammo_name, world.inventory.count(OeCombatRules.AMMO_ITEM, ammo_kind)]]
	)


## A notice per number that went up: a new level, gold, experience, health, armour.
func _notify_progress(before: PackedInt32Array, now: PackedInt32Array) -> void:
	if now[2] > before[2]:
		_notice(tr("Level %d", &"character level") % now[2], &"HudNotice")
	if now[0] > before[0]:
		_notice(
			tr_n("+%d Gold", "+%d Gold", now[0] - before[0]) % (now[0] - before[0]),
			&"HudNoticeGold",
			HudGlyph.Kind.COIN,
		)
	if now[1] > before[1]:
		_notice(tr_n("+%d XP", "+%d XP", now[1] - before[1]) % (now[1] - before[1]), &"HudNoticeXp")
	if now[3] > before[3]:
		_notice(
			tr_n("+%d Health", "+%d Health", now[3] - before[3]) % (now[3] - before[3]),
			&"HudNotice",
			HudGlyph.Kind.HEART,
		)
	if now[4] > before[4]:
		_notice(
			tr_n("+%d Armour", "+%d Armour", now[4] - before[4]) % (now[4] - before[4]),
			&"HudNotice",
			HudGlyph.Kind.SHIELD,
		)


func _notice(text: String, role: StringName, glyph := -1) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 8)
	if glyph >= 0:
		row.add_child(HudGlyph.new(glyph, 20))
	var label := Label.new()
	label.theme_type_variation = role
	label.text = text
	row.add_child(label)
	_notices.add_child(row)
	while _notices.get_child_count() > MAX_NOTICES:
		_notices.get_child(0).free()
	if not is_inside_tree():
		return
	var tween := row.create_tween()
	tween.tween_interval(NOTICE_SECONDS)
	tween.tween_property(row, "modulate:a", 0.0, FADE_SECONDS)
	tween.tween_callback(row.queue_free)
