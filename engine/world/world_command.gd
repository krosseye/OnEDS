class_name WorldCommand
extends RefCounted
## Commands the player (or a replay) can give the world.
## Time passes through GridWorld.advance(ms).

enum Kind {
	MOVE_FORWARD,
	MOVE_BACK,
	TURN_LEFT,
	TURN_RIGHT,
	USE,
	START,
	ACKNOWLEDGE,
	NEXT_WEAPON,
	CANCEL,
	STRAFE_LEFT,
	STRAFE_RIGHT,
	PASS_TURN,
	DRINK,
	NEXT_POTION,
	PREVIOUS_POTION,
	DRINK_SELECTED,
	SHOP_BUY,
	CAST_SPELL, ## detail = the spell
}
