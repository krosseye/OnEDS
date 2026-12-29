class_name AttackRecord
extends Resource
## One weapon, wand level or monster attack.

@export var number: int
@export var min_damage: int
@export var max_damage: int
## Nearest and farthest range, in tiles.
@export var min_range: int
@export var max_range: int
## Base hit value on a 256 scale.
@export var hit_value: int
## Ammunition kind (0 = none) and how much one attack spends.
@export var ammo_kind: int
@export var ammo_per_attack: int
@export var strikes: int = 1
## Fraction of defense and armour protection applied, on a scale of 256.
@export var protection_scale: int
@export var attack_class: int
@export var unknown_1e: int
## A wand spell's runes in casting order: 0 up, 1 down, 2 left, 3 right.
@export var runes: PackedByteArray
