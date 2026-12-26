extends PanelContainer
## The inventory: the original's bottom-screen menus as tabs, one shown at a
## time. Left/right (or the shoulders) change menu, up/down choose within it,
## use takes, drinks, wears or opens, and the inventory stays open.

## A click asks to move the selection by `steps` entries (the world's own
## next/previous commands), then to use the entry on a double click.
signal select_requested(steps: int, use: bool)

const GameText := preload("res://presentation/text/game_text.gd")
const ChoiceList := preload("res://presentation/widgets/choice_list.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")

## The original's menus, in its belt order.
const GROUPS: Array[StringName] = [&"Weapons", &"Potions", &"Drinks", &"Rings", &"Pouch"]
## Rows tall; a longer menu scrolls with the selection.
const LIST_ROWS := 7

var _tabs: Array[Label] = []
var _list: ChoiceList
var _hint: Label
var _world: GridWorld


func _init() -> void:
	theme_type_variation = &"ModalCard"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stack := VBoxContainer.new()
	stack.theme_type_variation = &"CardStack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	var heading := Label.new()
	heading.theme_type_variation = &"PanelHeading"
	heading.text = tr("Inventory")
	stack.add_child(heading)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override(&"separation", 18)
	stack.add_child(tabs)
	for group in GROUPS:
		var tab := Label.new()
		tab.text = group
		tab.mouse_filter = Control.MOUSE_FILTER_STOP
		tab.gui_input.connect(_on_tab_input.bind(group))
		tabs.add_child(tab)
		_tabs.append(tab)
	stack.add_child(HSeparator.new())
	_list = ChoiceList.new(LIST_ROWS)
	_list.row_clicked.connect(_on_row_clicked)
	stack.add_child(_list)
	stack.add_child(HSeparator.new())
	_hint = Label.new()
	_hint.theme_type_variation = &"HintText"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_hint)


func refresh(world: GridWorld) -> void:
	_world = world
	if not visible:
		return
	var rules := world.turn_rules as OeCombatRules
	var entries: Array[int] = []
	if rules != null:
		entries = rules.list_entries(world)
	var selected := rules.selected_potion(world) if rules != null else -1
	var group := rules.inventory_group(selected) if selected >= 0 else &""
	var carried := { }
	for key in entries:
		carried[rules.inventory_group(key)] = true
	for i in GROUPS.size():
		_tabs[i].theme_type_variation = &"InventoryTabActive" if GROUPS[i] == group else &"InventoryTab"
		# Menus with nothing in them stay in place, faded, like the belt's icons.
		_tabs[i].modulate.a = 1.0 if carried.has(GROUPS[i]) else 0.35
	var shown := entries.filter(
		func(k: int) -> bool:
			return rules.inventory_group(k) == group,
	)
	var rows := []
	for key: int in shown:
		var parts := entry_parts(world, key)
		rows.append([parts[0], parts[1], false])
	_list.show_rows(rows, shown.find(selected), tr("Nothing carried."))
	var verb := use_verb(selected) if selected >= 0 else ""
	InputPrompts.show(
		_hint,
		tr("{turn_left} / {turn_right}  Menu     {move_forward} / {move_back}  Choose     %s{cancel}  Close")
		% ("{interact}  %s     " % verb if not verb.is_empty() else ""),
	)


func _on_row_clicked(index: int, activate: bool) -> void:
	var rules := _world.turn_rules as OeCombatRules
	var entries := rules.list_entries(_world)
	var selected := rules.selected_potion(_world)
	var group := rules.inventory_group(selected)
	var shown := entries.filter(
		func(k: int) -> bool:
			return rules.inventory_group(k) == group,
	)
	select_requested.emit(entries.find(shown[index]) - entries.find(selected), activate)


func _on_tab_input(event: InputEvent, group: StringName) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT or _world == null:
		return
	var rules := _world.turn_rules as OeCombatRules
	var entries := rules.list_entries(_world)
	var first := entries.find_custom(
		func(k: int) -> bool:
			return rules.inventory_group(k) == group,
	)
	var selected := rules.selected_potion(_world)
	if first >= 0 and rules.inventory_group(selected) != group:
		select_requested.emit(first - entries.find(selected), false)


## One entry's short name and its count, amount or mark.
static func entry_parts(world: GridWorld, key: int) -> PackedStringArray:
	var item_name := GameText.display(
		str(world.level.item_names.get(key, TranslationServer.translate("Item %d") % key))
	)
	match key >> 8:
		OeCombatRules.WEAPON_ITEM:
			return [item_name, TranslationServer.translate("✓ in hand") if key & 0xFF == world.player.weapon else ""]
		OeRings.RING_ITEM:
			return [item_name, TranslationServer.translate("✓ worn") if key & 0xFF == world.player.ring else ""]
		OeItemRules.ARMOUR:
			return [item_name, TranslationServer.translate("✓ worn")]
	if key == OeCombatRules.GOLD_ENTRY:
		return [item_name, str(world.player.gold)]
	if key == OeCombatRules.QUEST_LOG_ENTRY:
		return [item_name, ""]
	return [item_name, "×%d" % world.inventory.count(OeCombatRules.POTION_ITEM, key)]


## What Use does to an entry; empty where the original greys Use out (gold, armour).
static func use_verb(key: int) -> String:
	match key >> 8:
		OeCombatRules.WEAPON_ITEM:
			return TranslationServer.translate("Equip", &"inventory")
		OeRings.RING_ITEM:
			return TranslationServer.translate("Wear", &"inventory")
		OeItemRules.ARMOUR:
			return ""
	match key:
		OeCombatRules.GOLD_ENTRY:
			return ""
		OeCombatRules.QUEST_LOG_ENTRY:
			return TranslationServer.translate("Open", &"inventory")
		OePotions.ARMOUR_KIT:
			return TranslationServer.translate("Use", &"inventory")
	return TranslationServer.translate("Drink", &"inventory")


## Moves (negative: back) from the selected entry to the first entry of the
## next (1) or previous (-1) group, wrapping round; 0 with a single group.
static func steps_to_group(world: GridWorld, direction: int) -> int:
	var rules := world.turn_rules as OeCombatRules
	if rules == null:
		return 0
	var entries := rules.list_entries(world)
	var at := entries.find(rules.selected_potion(world))
	var starts: Array[int] = []
	for i in entries.size():
		if i == 0 or rules.inventory_group(entries[i]) != rules.inventory_group(entries[i - 1]):
			starts.append(i)
	if at < 0 or starts.size() < 2:
		return 0
	var current := 0
	while current + 1 < starts.size() and starts[current + 1] <= at:
		current += 1
	return starts[posmod(current + direction, starts.size())] - at


## Moves from the selected entry to the next (1) or previous (-1) one in its
## own group, wrapping within the group.
static func steps_in_group(world: GridWorld, direction: int) -> int:
	var rules := world.turn_rules as OeCombatRules
	if rules == null:
		return 0
	var entries := rules.list_entries(world)
	var at := entries.find(rules.selected_potion(world))
	if at < 0:
		return 0
	var group := rules.inventory_group(entries[at])
	var start := at
	while start > 0 and rules.inventory_group(entries[start - 1]) == group:
		start -= 1
	var end := at + 1
	while end < entries.size() and rules.inventory_group(entries[end]) == group:
		end += 1
	return start + posmod(at - start + direction, end - start) - at
