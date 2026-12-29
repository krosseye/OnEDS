@abstract
class_name TurnRules
extends RefCounted
## Gives meaning to attacks and monster turns. A game registers one with
## GridWorld.


## The monster (or breakable) the player's use would attack, or -1 (then the
## tile in front is used).
@abstract func player_target(world: GridWorld) -> int


## The player attacks the monster with thing index `target`. False when the
## attack is refused (it then takes no turn).
@abstract func player_attacks(world: GridWorld, target: int) -> bool


## Use on what stands ahead when no script ran there; true when it acted.
func use_ahead(_world: GridWorld, _ahead: Vector2i) -> bool:
	return false


## The player uses their weapon with no attack target or interaction.
## True when the use takes a turn.
func player_attacks_empty(_world: GridWorld) -> bool:
	return true


## The player asked to drink a potion; true when one was drunk (a turn passes).
func drink(_world: GridWorld) -> bool:
	return false


## The potion list: move the selection; drink the selected one (true when drunk).
func cycle_potion(_world: GridWorld, _step: int) -> void:
	pass


func drink_selected(_world: GridWorld) -> bool:
	return false


## Switches the weapon in hand (takes no turn).
func next_weapon(_world: GridWorld) -> void:
	pass


## The player casts `spell`; true when it takes a turn.
func cast_spell(_world: GridWorld, _spell: int) -> bool:
	return false


## `detail` is the SHOP_BUY command's, defined by the game's rules.
func shop_buy(_world: GridWorld, _detail: int) -> void:
	pass


## A monster's health reached 0 (after its death is shown); `fighter` holds
## its numbers at death.
func monster_died(_world: GridWorld, _index: int, _fighter: Fighter) -> void:
	pass


## A sleeping monster woke.
func monster_woke(_world: GridWorld, _index: int) -> void:
	pass


## The level has started (after its set-up script).
func level_started(_world: GridWorld) -> void:
	pass


## The player stepped onto a new tile (after its enter scripts): pickups.
func player_arrived(_world: GridWorld) -> void:
	pass


## A sliding block is about to fill `tile`, moving in `direction`.
func block_entering(_world: GridWorld, _tile: Vector2i, _direction: Vector2i) -> void:
	pass


## After every command (turns included), outside cinematics: what the player now
## sees may wake monsters. After a turn, `turned_from` is the facing it started
## from (else -1).
func player_looked(_world: GridWorld, _turned_from := -1) -> void:
	pass


## Every awake, living monster acts once (after a turn-taking player action).
@abstract func monsters_act(world: GridWorld) -> void
