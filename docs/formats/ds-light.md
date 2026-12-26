# DS level light grids (`maps/map_<map>.light`)

**Status:** review
**Applies to:** ds-eur-r0, ds-usa-r0
**Implemented in:** `game/importers/orcs_elves/ds_level_importer.gd`

## Layout
Exactly 3,072 bytes: 32 × 32 tiles in tile-index order (y × 32 + x), 3 bytes
per tile, red, green, blue. (observed)

## Meaning
- The light colour of each tile, used to light 3D models.
- Black (0, 0, 0) tiles appear to be outside the level: the non-black tiles
  form the level footprint and always include the start tile. (hypothesis)
