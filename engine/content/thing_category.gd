class_name ThingCategory
extends RefCounted
## What a level thing is, in our terms. Labels are provisional; see
## docs/formats/ds-entities.md ("Types").

enum Kind {
	UNDEFINED, ## no definition in the source (probably decoration)
	MONSTER,
	CHARACTER,
	ITEM,
	FOOD,
	FURNITURE,
	BREAKABLE,
	HAZARD,
	DOOR,
	LEVER,
	PORTAL,
	SEAL,
	OTHER,
}


static func label(kind: Kind) -> String:
	var kind_name: String = Kind.keys()[kind]
	return kind_name.to_lower()


## Categories that occupy their tile.
static func blocks_movement(kind: Kind) -> bool:
	return kind in [Kind.MONSTER, Kind.FURNITURE, Kind.BREAKABLE, Kind.DOOR]
