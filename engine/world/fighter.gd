class_name Fighter
extends RefCounted
## A fighter's numbers during play.

var health: int
var max_health: int
var armour: int
var armour_tier := 0
## Ring worn (item parameter of kind 2), 0 for none; player only.
var ring := 0
var defense: int
var strength: int
var accuracy: int
## Attack record numbers it can use, in order.
var attacks: PackedInt32Array = []
## Player progress: the weapon in hand (weapon item parameter), level and
## experience; unused for monsters.
var weapon := 0
var level := 1
var experience := 0
## Coins carried; player only.
var gold := 0
## Bit n: map n was left by its portal; player only.
var portals_used := 0
## The highest map number reached; player only.
var furthest_map := 0
## Values of `turns`: when the wand last recharged, and the last attack between
## the player and a monster while a fight is on (-1: none).
var recharged_turn := 0
var fought_turn := -1
## Bit n: the run has shown the completion summary for map n.
var levels_completed := 0
## Bit n: the player was given map n's secrets bonus.
var secrets_cleared := 0
## Bit n: the player was given map n's monsters bonus.
var kills_cleared := 0
## Game-wide script flags; player only.
var story_flags := 0
## Bit n: gallery image n is unlocked; player only.
var gallery := 0
## The gallery image the pause menu opens on, or -1 for the first unlocked one.
## Not saved: a loaded game opens on the first.
var gallery_page := -1
## The dragon's mood, 0 (angry) to 255 (pleased); scripts set and test it.
var dragon_mood := 128
## Quest-log notes; player only. Each note's string number and its text; bit n
## of notes_done marks note n done.
var note_ids: PackedInt32Array = []
var notes: PackedStringArray = []
var notes_done := 0
## Stable IDs of tutorials the player has dismissed.
var seen_tutorials: Array[StringName] = []
## Tutorials earned during play that are waiting for a chance to open.
var pending_tutorials: Array[StringName] = []
## Timed effects: per kind, turns left, amount and doses, three numbers each;
## and the bonuses they add to the stats now.
var effects: PackedInt32Array = []
var accuracy_bonus := 0
var strength_bonus := 0
var defense_bonus := 0
## How drunk the player is: ales add to it; it clears when the ales' effect
## ends. Scripts test it.
var drink_level := 0
## Running totals for the pause menu's Status: turns taken, defeats, gold
## acquired and time played (ms); they carry through restarts.
var turns := 0
var deaths := 0
var gold_found := 0
var play_ms := 0
## More totals for Status: monsters killed, gold lost, the largest and
## summed damage of the player's hits, and turns spent drunk.
var kills := 0
var gold_spent := 0
var heaviest_blow := 0
var total_damage := 0
var turns_drunk := 0
## Corpses destroyed, by the player's blows or eaten (Status's Corpses Gibbed).
var corpses_gibbed := 0
## Uses by kind for Status's favourites and the score: attacks by weapon, potions
## drunk by index, turns worn by ring (index 0: none).
var weapon_uses: PackedInt32Array = []
var potion_uses: PackedInt32Array = []
var ring_turns: PackedInt32Array = []
## The family table's third byte.
var attack_value: int
## The attack a monster readied last turn, to strike with this turn; 0 for none.
var readied := 0

const NUMBER_FIELDS := [
	&"health",
	&"max_health",
	&"armour",
	&"armour_tier",
	&"defense",
	&"strength",
	&"accuracy",
	&"ring",
	&"weapon",
	&"level",
	&"experience",
	&"gold",
	&"portals_used",
	&"dragon_mood",
	&"attack_value",
	&"notes_done",
	&"accuracy_bonus",
	&"strength_bonus",
	&"defense_bonus",
	&"turns",
	&"deaths",
	&"gold_found",
	&"play_ms",
	&"secrets_cleared",
	&"kills_cleared",
	&"gallery",
	&"story_flags",
	&"drink_level",
	&"kills",
	&"gold_spent",
	&"heaviest_blow",
	&"total_damage",
	&"turns_drunk",
	&"corpses_gibbed",
	&"levels_completed",
	&"readied",
	&"furthest_map",
	&"recharged_turn",
	&"fought_turn",
]
const TOTALS := [
	&"turns",
	&"deaths",
	&"gold_found",
	&"play_ms",
	&"kills",
	&"gold_spent",
	&"heaviest_blow",
	&"total_damage",
	&"turns_drunk",
	&"corpses_gibbed",
	&"weapon_uses",
	&"potion_uses",
	&"ring_turns",
]
const LIST_FIELDS := [
	&"attacks",
	&"note_ids",
	&"notes",
	&"seen_tutorials",
	&"pending_tutorials",
	&"effects",
	&"weapon_uses",
	&"potion_uses",
	&"ring_turns",
]


static func from_stats(stats: CombatStats) -> Fighter:
	var fighter := Fighter.new()
	fighter.health = stats.health
	fighter.max_health = stats.health
	fighter.defense = stats.defense
	fighter.strength = stats.strength
	fighter.accuracy = stats.accuracy
	fighter.attacks = stats.attacks.duplicate()
	fighter.attack_value = stats.attack_value
	return fighter


func copy() -> Fighter:
	var other := from_save(save_state())
	other.gallery_page = gallery_page
	return other


func save_state() -> Dictionary:
	var state := { }
	for property: StringName in NUMBER_FIELDS:
		state[property] = get(property)
	for property: StringName in LIST_FIELDS:
		@warning_ignore("unsafe_method_access") # every list field is an Array or packed array
		state[property] = get(property).duplicate()
	return state


## A missing field keeps its default (saves from before it existed); a wrong type fails.
static func from_save(state: Dictionary) -> Fighter:
	var other := Fighter.new()
	for property: StringName in NUMBER_FIELDS + LIST_FIELDS:
		var current: Variant = other.get(property)
		var value: Variant = state.get(property, current)
		if typeof(value) != typeof(current):
			return null
		if value is Array:
			var list: Array = value
			var current_list: Array = current
			if not list.is_same_typed(current_list):
				return null
		other.set(property, value)
	return other


## Takes `other`'s running totals (a restart keeps them).
func take_totals(other: Fighter) -> void:
	for property: StringName in TOTALS:
		var value: Variant = other.get(property)
		if value is PackedInt32Array:
			var list: PackedInt32Array = value
			value = list.duplicate()
		set(property, value)


## Adds one at `index` of the use list `property`, growing it as needed.
func count_use(property: StringName, index: int) -> void:
	if index < 0:
		return
	var counts: PackedInt32Array = get(property)
	if counts.size() <= index:
		counts.resize(index + 1)
	counts[index] += 1
	set(property, counts)


## Stats as fights use them: the base plus the bonuses (a worn ring's and timed effects').
func accuracy_now() -> int:
	return clampi(accuracy + accuracy_bonus, 0, 255)


func strength_now() -> int:
	return clampi(strength + strength_bonus, 0, 255)


func defense_now() -> int:
	return clampi(defense + defense_bonus, 0, 255)


func is_alive() -> bool:
	return health > 0


## Value by CombatStats.Stat number, or -1.
func stat(number: int) -> int:
	match number:
		CombatStats.Stat.HEALTH:
			return health
		CombatStats.Stat.DEFENSE:
			return defense
		CombatStats.Stat.STRENGTH:
			return strength
		CombatStats.Stat.ACCURACY:
			return accuracy
	return -1


## Sets a stat by number; health sets the maximum and current together.
func set_stat(number: int, value: int) -> void:
	match number:
		CombatStats.Stat.HEALTH:
			health = value
			max_health = value
		CombatStats.Stat.DEFENSE:
			defense = clampi(value, 0, 255)
		CombatStats.Stat.STRENGTH:
			strength = clampi(value, 0, 255)
		CombatStats.Stat.ACCURACY:
			accuracy = clampi(value, 0, 255)
