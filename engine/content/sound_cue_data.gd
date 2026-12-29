class_name SoundCueData
extends RefCounted
## Sample references decoded from the game's audio cue tables.

var title_music := -1
var weapon_attacks: Dictionary[int, int] = { }
var weapon_breaks: Dictionary[int, int] = { }
var monster_attacks: Dictionary[int, int] = { }
var monster_hit: Dictionary[int, int] = { }
var monster_defeated := -1
## A destroyed corpse's sound by family where it is not monster_defeated's.
var corpse_gibbed_by_family: Dictionary[int, int] = { }
var player_hurt := -1
var pickup_default := -1
var pickups_by_kind: Dictionary[int, int] = { }
var pickups_by_key: Dictionary[int, int] = { }
var block_slide := -1
## A player step, one in bobbing water and one while hasted.
var step := -1
var step_in_water := -1
var step_hasted := -1
## A drunk potion: most potions, the armour kit (12), the ales (16–18).
var drink := -1
var drink_kit := -1
var drink_ale := -1
## A ring put on.
var ring_worn := -1
var secret_discovery: PackedInt32Array
## Interface: a menu choice or back, a cursor move in an in-game menu, the map
## opening; a notice or dialogue line, the party's (style 1) or any other
## speaker's.
var menu_select := -1
var menu_cursor := -1
var map_open := -1
var notice_party := -1
var notice := -1
## A help page appearing: a kind-2 notice, the same sound as a pickup's.
var help_page := -1
## The rune prompt: each symbol, then a full right or wrong code, and how long
## the full code stays shown before it is judged.
var rune_symbol := -1
var code_right := -1
var code_wrong := -1
var code_right_ms := -1
var code_wrong_ms := -1
## The spell circle: a spell chosen, the right rune, the last one, a wrong one;
## and each spell's cast.
var spell_chosen := -1
var spell_rune := -1
var spell_ready := -1
var spell_wrong := -1
var spell_casts: Dictionary[int, int] = { }
## A sconce put out.
var sconce_out := -1
