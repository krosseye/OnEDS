class_name DsEntityReader
extends RefCounted
## Reads DS entity definitions (decompressed entities.bin).
## Implements docs/formats/ds-entities.md.

const RECORD_SIZE := 16
## String fields of a record, for item_names().
const NAME := 6
const LONG_NAME := 8
const DESCRIPTION := 10

## Source type number -> our category (labels are provisional, see the doc).
const _CATEGORIES: Dictionary[int, ThingCategory.Kind] = {
	2: ThingCategory.Kind.MONSTER,
	3: ThingCategory.Kind.CHARACTER,
	4: ThingCategory.Kind.SEAL,
	5: ThingCategory.Kind.DOOR,
	6: ThingCategory.Kind.ITEM,
	7: ThingCategory.Kind.FURNITURE,
	8: ThingCategory.Kind.HAZARD,
	10: ThingCategory.Kind.BREAKABLE,
	11: ThingCategory.Kind.FOOD,
	14: ThingCategory.Kind.LEVER,
	15: ThingCategory.Kind.PORTAL,
}


## Entity types the player picks up (item, food/drink).
const ITEM_TYPES: Array[int] = [6, 11]


class Definition:
	var sprite: int
	var category: ThingCategory.Kind
	var name: String
	## Subtype byte; for monsters, the family.
	var subtype: int
	## Index within the subtype; for monsters, the tier.
	var index: int
	## Entity type byte (6 item, 11 food/drink: docs/formats/ds-entities.md).
	var type: int
	## Second name, or the name when it has none (pickups show it).
	var long_name: String


## Returns DecodeResult whose value is Dictionary[int, Definition] keyed by
## sprite number (entries with sprite 0 are skipped).
## `names` is the entity string file split on NUL bytes.
static func read(bytes: PackedByteArray, names: PackedStringArray) -> DecodeResult:
	if bytes.size() < 2:
		return DecodeResult.failure("entities: file too small")
	var count := bytes.decode_u16(0)
	if bytes.size() != 2 + count * RECORD_SIZE:
		return DecodeResult.failure("entities: size %d does not match %d records" % [bytes.size(), count])
	var by_sprite: Dictionary[int, Definition] = { }
	for i in count:
		var at := 2 + i * RECORD_SIZE
		var sprite := bytes.decode_u16(at)
		if sprite == 0:
			continue
		var definition := Definition.new()
		definition.sprite = sprite
		definition.category = _CATEGORIES.get(bytes[at + 12], ThingCategory.Kind.OTHER)
		definition.subtype = bytes[at + 13]
		definition.index = bytes.decode_u16(at + 14)
		var name_index := bytes.decode_u16(at + 6)
		definition.name = names[name_index] if name_index < names.size() else ""
		definition.type = bytes[at + 12]
		var second := bytes.decode_u16(at + 8)
		definition.long_name = names[second] if second > 0 and second < names.size() else definition.name
		by_sprite[sprite] = definition
	return DecodeResult.success_value(by_sprite)


## Names of carried items (type 6) and food and drink (type 11) by LevelData.item_key(subtype, parameter),
## including entries without a sprite. `field`: NAME, LONG_NAME ("Potion of Strength") or
## DESCRIPTION (kept raw: its hyphen marks are for GameText.display).
static func item_names(bytes: PackedByteArray, names: PackedStringArray, field := NAME) -> Dictionary[int, String]:
	var out: Dictionary[int, String] = { }
	if bytes.size() < 2:
		return out
	var count := mini(bytes.decode_u16(0), (bytes.size() - 2) / RECORD_SIZE)
	for i in count:
		var at := 2 + i * RECORD_SIZE
		if bytes[at + 12] not in [6, 11]: # items, and food and drink (the ales)
			continue
		var name_index := bytes.decode_u16(at + field)
		if name_index > 0 and name_index < names.size():
			var text := names[name_index]
			out[LevelData.item_key(bytes[at + 13], bytes.decode_u16(at + 14))] = (
				text
				if field == DESCRIPTION
				else text.replace("-", "")
			)
	return out


## Sets category and name on each thing whose sprite has a definition.
static func apply(things: Array[LevelThing], definitions: Dictionary[int, Definition]) -> void:
	for thing in things:
		var definition: Definition = definitions.get(thing.sprite)
		if definition != null:
			thing.category = definition.category
			thing.entity_subtype = definition.subtype
			thing.name = definition.name.replace("-", "")
			if definition.type in ITEM_TYPES:
				thing.item_key = LevelData.item_key(definition.subtype, definition.index)
				thing.long_name = definition.long_name.replace("-", "")


## Gives each monster the stats for its family and tier, when known.
static func apply_stats(
	things: Array[LevelThing],
	definitions: Dictionary[int, Definition],
	stats: Dictionary[int, CombatStats],
) -> void:
	for thing in things:
		var definition: Definition = definitions.get(thing.sprite)
		if definition != null and definition.category == ThingCategory.Kind.MONSTER:
			thing.stats = stats.get(DsMonsterStats.key(definition.subtype, definition.index))
