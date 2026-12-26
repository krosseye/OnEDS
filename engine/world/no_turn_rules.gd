extends TurnRules
## The rules of a world no game registered any for: nothing is attacked, so
## use always runs the tile's script, and monsters never act.


func player_target(_world: GridWorld) -> int:
	return -1


func player_attacks(_world: GridWorld, _target: int) -> bool:
	return false


func monsters_act(_world: GridWorld) -> void:
	pass
