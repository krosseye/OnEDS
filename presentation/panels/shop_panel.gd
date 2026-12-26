extends PanelContainer
## Gaya's regular shop: the original's groups as tabs, one shown at a time, like the inventory.
## Left/right change group, up/down choose, use opens the offer view: left/right set the offer,
## use makes it, cancel goes back. Transactions go through the world command stream.

signal buy_requested(index: int, gold: int)
@warning_ignore("unused_signal") # emitted by the game screen
signal closed
## The selection or group changed by a click (the screen plays the cursor sound).
signal moved

const GameText := preload("res://presentation/text/game_text.gd")
const ChoiceList := preload("res://presentation/widgets/choice_list.gd")
const InputPrompts := preload("res://presentation/input/input_prompts.gd")
const GameActions := preload("res://presentation/input/game_actions.gd")
## Held left/right change the offer by one gold this often (the original: every 3.5 frames).
const OFFER_STEP_MS := 58.0
const GROUPS: Array[String] = ["Weapons", "Armour", "Rings", "Potions"] # msgid
## Rows tall; a longer group scrolls with the selection.
const LIST_ROWS := 7

var _gold: Label
var _tabs: Array[Label] = []
var _list: ChoiceList
var _receipt: Label
var _hint: Label
var _tab := 0
## The chosen row in each group, by position in that group's shown offers.
var _chosen: Array[int] = [0, 0, 0, 0]
var _world: GridWorld
var _offer_view: VBoxContainer
var _asking: Label
var _offer_label: Label
var _slider: HSlider
## The catalog index being bargained for; -1 while the listing shows.
var _bargaining := -1
## The listing the slider's offer belongs to; it is kept until the selection moves.
var _offer_for := -1
var _held_ms := 0.0


func _init() -> void:
	theme_type_variation = &"ModalCard"
	hide()
	var stack := VBoxContainer.new()
	stack.theme_type_variation = &"CardStack"
	add_child(stack)

	var header := HBoxContainer.new()
	stack.add_child(header)
	var heading := Label.new()
	heading.theme_type_variation = &"PanelHeading"
	heading.text = tr("Gaya's shop")
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	_gold = Label.new()
	_gold.theme_type_variation = &"DialogueText"
	header.add_child(_gold)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override(&"separation", 18)
	stack.add_child(tabs)
	for group in GROUPS:
		var tab := Label.new()
		tab.text = tr(group)
		tab.mouse_filter = Control.MOUSE_FILTER_STOP
		tab.gui_input.connect(_on_tab_input.bind(_tabs.size()))
		tabs.add_child(tab)
		_tabs.append(tab)
	stack.add_child(HSeparator.new())

	_list = ChoiceList.new(LIST_ROWS)
	_list.row_clicked.connect(_on_row_clicked)
	stack.add_child(_list)

	_offer_view = VBoxContainer.new()
	_offer_view.hide()
	stack.add_child(_offer_view)
	_asking = Label.new()
	_asking.theme_type_variation = &"DialogueText"
	_offer_view.add_child(_asking)
	_offer_label = Label.new()
	_offer_label.theme_type_variation = &"DialogueText"
	_offer_view.add_child(_offer_label)
	_slider = HSlider.new()
	_slider.focus_mode = Control.FOCUS_NONE # keys go through the game screen
	_slider.custom_minimum_size.x = 240
	_slider.value_changed.connect(
		func(_value: float) -> void:
			_show_offer(),
	)
	_offer_view.add_child(_slider)
	var make := Button.new()
	make.text = tr("Make offer")
	make.focus_mode = Control.FOCUS_NONE
	make.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	make.pressed.connect(make_offer)
	_offer_view.add_child(make)
	stack.add_child(HSeparator.new())

	_receipt = Label.new()
	_receipt.theme_type_variation = &"HintText"
	_receipt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_receipt.text = " " # keeps its line before the first purchase, so nothing shifts
	stack.add_child(_receipt)
	_hint = Label.new()
	_hint.theme_type_variation = &"HintText"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_hint)


func handle_world_event(event: WorldEvent, world: GridWorld) -> void:
	_world = world
	if event.kind == WorldEvent.Kind.SHOP_OPENED:
		_tab = 0
		_chosen = [0, 0, 0, 0]
		_bargaining = -1
		_offer_for = -1
		_receipt.text = " "
	elif event.kind == WorldEvent.Kind.SHOP_PURCHASED:
		# Accepted: back to the listing.
		_bargaining = -1
		_receipt.text = tr("Your offer was accepted! Bought %s") % _name(world, event.value, event.detail)
	elif event.kind == WorldEvent.Kind.SHOP_REFUSED:
		_receipt.text = tr("Your offer was rejected.") # the offer is kept for another try


func refresh(world: GridWorld) -> void:
	_world = world
	visible = world.shop_open
	if not visible:
		return
	var rules := world.turn_rules as OeCombatRules
	_gold.text = tr_n("%d gold", "%d gold", world.player.gold) % world.player.gold
	var shown := shown_offers(world, _tab)
	_chosen[_tab] = clampi(_chosen[_tab], 0, maxi(0, shown.size() - 1))
	for i in GROUPS.size():
		_tabs[i].theme_type_variation = &"InventoryTabActive" if i == _tab else &"InventoryTab"
		_tabs[i].modulate.a = 1.0 if not shown_offers(world, i).is_empty() else 0.35
	var rows := []
	for index in shown:
		var offer := rules.items.shop_offers[index]
		var status := OeShop.status(rules, world, offer)
		# Stock that can't be bought now is dimmed but still listed, with the reason.
		rows.append(
			[
				_name(world, Inventory.key(offer.kind, offer.parameter), offer.quantity),
				price_text(offer.price, status),
				status != OeShop.Status.AVAILABLE,
			]
		)
	_list.show_rows(rows, _chosen[_tab], tr("Nothing for sale."))
	_list.visible = _bargaining < 0
	_offer_view.visible = _bargaining >= 0
	if _bargaining >= 0:
		_show_offer()
		InputPrompts.show(_hint, tr("{turn_left} / {turn_right}  Offer     {interact}  Make offer     {cancel}  Back"))
		return
	var buyable := selected_offer() >= 0 \
			and OeShop.status(rules, world, rules.items.shop_offers[selected_offer()]) == OeShop.Status.AVAILABLE
	InputPrompts.show(
		_hint,
		tr("{turn_left} / {turn_right}  Group     {move_forward} / {move_back}  Choose     %s{cancel}  Leave")
		% (tr("{interact}  Offer     ") if buyable else ""),
	)


## The catalog indexes shown under group `group`: owned armour is left out
## (that tier and lower ones leave the stock).
static func shown_offers(world: GridWorld, group: int) -> Array[int]:
	var rules := world.turn_rules as OeCombatRules
	var shown: Array[int] = []
	for index in rules.items.shop_offers.size():
		var offer := rules.items.shop_offers[index]
		if offer.group != group:
			continue
		if offer.kind == OeItemRules.ARMOUR and OeShop.status(rules, world, offer) == OeShop.Status.OWNED:
			continue
		shown.append(index)
	return shown


## A price and, when it can't be bought, why.
static func price_text(price: int, status: OeShop.Status) -> String:
	match status:
		OeShop.Status.UNSUPPORTED:
			return TranslationServer.translate_plural("%d gold · Unavailable", "%d gold · Unavailable", price) % price
		OeShop.Status.OWNED:
			return TranslationServer.translate("Owned", &"shop")
		OeShop.Status.FULL:
			var full := TranslationServer.translate_plural(
				"%d gold · Can't carry more",
				"%d gold · Can't carry more",
				price,
			)
			return full % price
	return TranslationServer.translate_plural("%d gold", "%d gold", price) % price


## The selected catalog index, -1 when the group is empty.
func selected_offer() -> int:
	if _world == null:
		return -1
	var shown := shown_offers(_world, _tab)
	return shown[_chosen[_tab]] if _chosen[_tab] < shown.size() else -1


## Next (1) or previous (-1) group, wrapping.
func change_group(direction: int) -> void:
	_tab = posmod(_tab + direction, GROUPS.size())
	_offer_for = -1
	refresh(_world)


## Next (1) or previous (-1) offer in the group, wrapping.
func choose(direction: int) -> void:
	var count := shown_offers(_world, _tab).size()
	if count > 0:
		_chosen[_tab] = posmod(_chosen[_tab] + direction, count)
		_offer_for = -1
	refresh(_world)


## A click picks a row; a double click also buys it.
func _on_row_clicked(index: int, activate: bool) -> void:
	if index != _chosen[_tab]:
		_chosen[_tab] = index
		_offer_for = -1
		refresh(_world)
		moved.emit()
	if activate:
		buy_selected()


func _on_tab_input(event: InputEvent, group: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and group != _tab:
		change_group(group - _tab)
		moved.emit()


## Opens the offer view for the selected listing when it can be bought; false otherwise.
## The offer starts at the asking price or all the player's gold, whichever is less, or
## stays as last offered for this listing.
func buy_selected() -> bool:
	var index := selected_offer()
	var rules := _world.turn_rules as OeCombatRules
	if index < 0 or OeShop.status(rules, _world, rules.items.shop_offers[index]) != OeShop.Status.AVAILABLE:
		return false
	var asking := rules.items.shop_offers[index].price
	_bargaining = index
	_receipt.text = " "
	var kept := int(_slider.value) if _offer_for == index else asking
	_offer_for = index
	_slider.max_value = 2 * asking
	_slider.value = mini(kept, _world.player.gold)
	refresh(_world)
	return true


func is_bargaining() -> bool:
	return _bargaining >= 0


## Back from the offer view to the listing.
func leave_offer() -> void:
	_bargaining = -1
	refresh(_world)


## Raises (1) or lowers (-1) the offer by one gold; never above the player's gold.
func change_offer(direction: int) -> void:
	_slider.value = clampi(int(_slider.value) + direction, 0, _world.player.gold)


## Held left/right repeat; the game screen passes on the press itself.
func _process(delta: float) -> void:
	var direction := 0
	if visible and _bargaining >= 0 and _world != null and _world.scripts.awaiting_count() <= 1:
		direction = int(
			Input.is_action_pressed(GameActions.TURN_RIGHT) or Input.is_action_pressed(GameActions.STRAFE_RIGHT)
		) \
				- int(
			Input.is_action_pressed(GameActions.TURN_LEFT) or Input.is_action_pressed(GameActions.STRAFE_LEFT)
		)
	if direction == 0:
		_held_ms = 0.0
		return
	var before := int(_held_ms / OFFER_STEP_MS)
	_held_ms += delta * 1000.0
	for i in int(_held_ms / OFFER_STEP_MS) - before:
		change_offer(direction)


func make_offer() -> void:
	buy_requested.emit(_bargaining, int(_slider.value))


func _show_offer() -> void:
	if _world == null or _bargaining < 0:
		return
	if _slider.value > _world.player.gold:
		_slider.value = _world.player.gold # a drag past the purse stops at it
	var rules := _world.turn_rules as OeCombatRules
	var offer := rules.items.shop_offers[_bargaining]
	_asking.text = tr("%s    Asking: %d") % [
		_name(_world, Inventory.key(offer.kind, offer.parameter), offer.quantity),
		offer.price,
	]
	_offer_label.text = tr("Offer: %d") % int(_slider.value)


static func _name(world: GridWorld, key: int, quantity: int) -> String:
	var item_name := GameText.display(
		str(world.level.item_long_names.get(key, world.level.item_names.get(key, TranslationServer.translate("Item"))))
	)
	return "%s ×%d" % [item_name, quantity] if quantity > 1 else item_name
