# DS entity definitions (`entities.bin.lz`)

**Status:** review (layout) · hypothesis (type meanings)
**Applies to:** ds-eur-r0, ds-usa-r0
**Implemented in:** `game/importers/orcs_elves/ds_entity_reader.gd` · **Tests:** `game/test/unit/importers/orcs_elves/test_ds_entity_reader.gd`

## Summary
A table describing every kind of thing that can appear in a level, keyed by
sprite number. Level things refer to it by sprite number
(see oe-map-bsp.md, thing table). LZ10-compressed in the ROM.

## Layout
All integers little-endian.

| Offset | Size | Meaning | Confidence |
|---|---|---|---|
| 0 | u16 | Number of definitions *N* | (confirmed) |
| 2 | 16 × *N* | Definitions | (confirmed) |

Definition (16 bytes):

| Offset | Size | Meaning |
|---|---|---|
| 0 | u16 | Sprite number (0 for some inventory-only entries); unique when non-zero |
| 2 | u16 | Alternative sprite number |
| 4 | u16 | Alternative sprite number |
| 6 | u16 | Name: index into the entity string file |
| 8 | u16 | Second name index (often equal to the first) |
| 10 | u16 | Description index |
| 12 | u8 | Type |
| 13 | u8 | Subtype (for monsters, the family) |
| 14 | u16 | Index within the type/subtype (for monsters, the rank within the family) |

String indices count NUL-separated strings in
`strings/<lang>/EntityStrings.bin.lz`, where index 0 is the empty string
before the file's first NUL byte. (confirmed — all indices in range)


## Types
Labels inferred from the names in each group (hypothesis).

| Type | Our label | Typical placement |
|---|---|---|
| 2 | monster | tile centre |
| 3 | character (named, non-hostile) | tile centre |
| 4 | seal | tile centre |
| 5 | door | — |
| 6 | item (inventory: weapons, keys, …) | mostly tile centre |
| 7 | furniture / statue | centre or edge |
| 8 | fire / lava | mostly centre |
| 9 | unnamed (unknown) | mostly centre |
| 10 | breakable / container | centre or edge |
| 11 | food / drink | tile centre |
| 14 | lever | tile edge |
| 15 | portal | tile centre |
| 0, 1, 12, 13 | unnamed special (one entry each) | — |

## Breakables

For type 10 the subtype is the kind of breakable (chest, barricade, rubble and so on). (observed)

## Monsters
For entities of type 2 the subtype is the monster's **family** (0–21) and the
parameter its **tier** (0–2).
