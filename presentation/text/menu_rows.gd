extends RefCounted
## Rows the travel panel's menus show: the pause menu's Status sheet, a level's
## completion page and the save slots' lines. [heading] or [label, value] rows,
## labels from the level's menu strings with our English as the fallback.

const GameText := preload("res://presentation/text/game_text.gd")


## A slot's line, as the original's list: title, date and play time;
## `bias_minutes` turns the saved UTC time into local time.
static func slot_label(title: String, saved: Dictionary, bias_minutes: int) -> String:
	var saved_at: int = saved.saved_at
	var play_ms: int = saved.player.play_ms
	var at := Time.get_datetime_dict_from_unix_time(saved_at + bias_minutes * 60)
	var date := "%04d-%02d-%02d %02d:%02d" % [at.year, at.month, at.day, at.hour, at.minute]
	return "  ·  ".join([title, date, play_time(play_ms)])


## The pause menu's Status sheet: [heading] or [label, value] rows with the
## original's labels; only what the port tracks.
static func status_rows(here: GridWorld, entered: Fighter, setting: int, items: ItemRuleData) -> Array:
	var strings := here.level.menu_strings
	var text := func(row: int, fallback: String) -> String:
		return GameText.menu(strings, row, fallback)
	var p := here.player
	var tier := OeItemRules.armour_tier(items, p.armour_tier)
	return [
		[text.call(150, "PLAYER")],
		[text.call(151, "Health:"), "%d/%d" % [p.health, p.max_health]],
		[
			text.call(153, "Armor:"),
			"%d/%d" % [p.armour, tier.capacity] if tier != null and tier.capacity > 0 else str(p.armour),
		],
		[text.call(155, "Gold:"), str(p.gold)],
		[text.call(157, "Level:"), str(p.level)],
		[text.call(159, "Current XP:"), str(p.experience)],
		[text.call(161, "Next Level XP:"), str(OeCombatRules.threshold(p.level))],
		[text.call(163, "Defense:"), str(p.defense_now())],
		[text.call(165, "Strength:"), str(p.strength_now())],
		[text.call(167, "Accuracy:"), str(p.accuracy_now())],
	] + ([] if here.level.id == "hub" else completion_rows(here, entered)) + [
		[text.call(170, "OVERALL")],
		[text.call(308, "Difficulty:"), text.call(28 + setting, ["Normal", "Difficult", "Nightmare"][setting])],
		[text.call(141, "Your Score:"), grouped(OeCombatRules.score(p, setting))],
		[text.call(181, "Time:"), play_time(p.play_ms)],
		[text.call(177, "Turns:"), str(p.turns)],
		[text.call(185, "Deaths:"), str(p.deaths)],
		[text.call(187, "Total Gold:"), str(p.gold_found)],
		[text.call(189, "Gold Spent:"), str(p.gold_spent)],
		[text.call(191, "Heaviest Blow:"), str(p.heaviest_blow)],
		[text.call(193, "Total Damage:"), str(p.total_damage)],
		[text.call(195, "Corpses Gibbed:"), str(p.corpses_gibbed)],
		[text.call(197, "Turns Drunk:"), str(p.turns_drunk)],
		[text.call(172, "FAVORITES")],
		[text.call(199, "Weapon:"), _favourite(here, OeCombatRules.WEAPON_ITEM, p.weapon_uses, 0)],
		[text.call(201, "Potion:"), _favourite(here, OeCombatRules.POTION_ITEM, p.potion_uses, 2)],
		[text.call(203, "Ring:"), _favourite(here, OeCombatRules.RING_ITEM, p.ring_turns, 1)],
	] + _cleared_rows(here, str(text.call(206, "100% KILLS")), p.kills_cleared) + _cleared_rows(
		here,
		str(text.call(207, "100% SECRETS")),
		p.secrets_cleared,
	)


## The most used item of `kind` from index `first` on (the first of a tie), or "None".
static func _favourite(here: GridWorld, kind: int, uses: PackedInt32Array, first: int) -> String:
	var best := -1
	for index in range(first, uses.size()):
		if uses[index] > 0 and (best < 0 or uses[index] > uses[best]):
			best = index
	var none := GameText.menu(here.level.menu_strings, 75, "None")
	if best < 0:
		return none
	var item_name: String = here.level.item_names.get(LevelData.item_key(kind, best), none)
	return GameText.display(item_name)


## A heading, then the name of each map whose bit is set (map n's name is menu row
## n + 1), or "None".
static func _cleared_rows(here: GridWorld, heading: String, mask: int) -> Array:
	var strings := here.level.menu_strings
	var rows := [[heading]]
	for map in OeLevels.IDS.size():
		if mask & (1 << map) != 0:
			rows.append([GameText.menu(strings, map + 1, OeLevels.IDS[map]), ""])
	if rows.size() == 1:
		rows.append([GameText.menu(strings, 75, "None"), ""])
	return rows


## `n` with commas between thousands, as Status shows the score.
static func grouped(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(-3)
	return ("-" if n < 0 else "") + digits + out


static func _level_stat_rows(here: GridWorld, entered: Fighter) -> Array:
	var strings := here.level.menu_strings
	var text := func(row: int, fallback: String) -> String:
		return GameText.menu(strings, row, fallback)
	var p := here.player
	var monsters := OeScriptHandler.monster_counts(here)
	var total := here.level_totals + visit_share(p, entered)
	return [
		[text.call(169, "THIS LEVEL")],
		[text.call(181, "Time:"), play_time(total.x)],
		[text.call(175, "Monsters:"), "%d/%d" % [monsters.x, monsters.y]],
		[text.call(177, "Turns:"), str(total.y)],
		[text.call(179, "XP Gained:"), str(total.z)],
	]


## Time (ms), turns and experience since `entered`; zero without one.
static func visit_share(p: Fighter, entered: Fighter) -> Vector3i:
	if entered == null:
		return Vector3i.ZERO
	return Vector3i(p.play_ms - entered.play_ms, p.turns - entered.turns, p.experience - entered.experience)


static func completion_rows(here: GridWorld, entered: Fighter) -> Array:
	var rows := _level_stat_rows(here, entered)
	var secrets := OeScriptHandler.secret_counts(here)
	rows.insert(2, [GameText.menu(here.level.menu_strings, 173, "Secrets:"), "%d/%d" % [secrets.x, secrets.y]])
	return rows


## Play time as h:mm:ss.
static func play_time(ms: int) -> String:
	var seconds := maxi(ms, 0) / 1000
	return "%d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60]
