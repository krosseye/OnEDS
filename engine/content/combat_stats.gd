class_name CombatStats
extends Resource
## A fighter's starting combat numbers.
## Scripts number the stats 0 health, 2 defense, 3 strength, 4 accuracy.

enum Stat {
	HEALTH = 0,
	DEFENSE = 2,
	STRENGTH = 3,
	ACCURACY = 4,
}

@export var health: int
@export var defense: int
@export var strength: int
@export var accuracy: int
## Monster family and tier the stats belong to; -1 when not from the table.
@export var family: int = -1
@export var tier: int = -1
## Attack record numbers this fighter uses (monsters: up to two), and the
## value stored beside them.
@export var attacks: PackedInt32Array = []
@export var attack_value: int


static func make(max_health: int, defense_value: int, strength_value: int, accuracy_value: int) -> CombatStats:
	var stats := CombatStats.new()
	stats.health = max_health
	stats.defense = defense_value
	stats.strength = strength_value
	stats.accuracy = accuracy_value
	return stats


func copy() -> CombatStats:
	var other := CombatStats.make(health, defense, strength, accuracy)
	other.family = family
	other.tier = tier
	other.attacks = attacks.duplicate()
	other.attack_value = attack_value
	return other


## Value by script stat number, or -1 for a number that is not a stat.
func stat(number: int) -> int:
	match number:
		Stat.HEALTH:
			return health
		Stat.DEFENSE:
			return defense
		Stat.STRENGTH:
			return strength
		Stat.ACCURACY:
			return accuracy
	return -1
