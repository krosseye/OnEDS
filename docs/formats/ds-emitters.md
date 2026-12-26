# DS particle emitters (`emitters.bin`)

**Status:** review
**Applies to:** ds-eur-r0, ds-usa-r0
**Implemented in:** `game/importers/orcs_elves/ds_emitter_reader.gd` · **Tests:** `game/test/unit/importers/orcs_elves/test_ds_emitter_reader.gd`

## Summary
Recipes for the particle bursts (blood, dust, splinters, sparks), and the cells
of the particle atlas (texture bank tile 220) they draw from. Uncompressed.
(confirmed)

## Layout
| Offset | Size | Meaning |
|---|---|---|
| 0 | 4 × 32 | Cells: x0, y0, x1, y1 (u8) in the atlas |
| 128 | u8 | Number of emitters *N* (at most 50) |
| 129 | 54 × *N* | Emitters |

Emitter (54 bytes):

| Offset | Size | Meaning |
|---|---|---|
| 0 | u8 | Id (what callers name) |
| 1 | u8 | Motion: 1 falls under gravity, 0 moves straight |
| 2 | 4 × 13 | Values |

Value: byte 0 low nibble the mode, byte 1 a rate, byte 2 low, byte 3 high.
Mode 0 gives low; mode 4 a random value in [low, high). Low and high are
signed except for values 1 and 12.

| Value | Meaning |
|---|---|
| 0 | Cell |
| 1 | Time between bursts, × 50 ms |
| 2 | Particles per burst |
| 3–5 | Start offset x, y, height, 1/64 tile |
| 6–8 | Velocity x, y, height, 1/64 tile a second |
| 9–11 | Colour red, green, blue (callers usually give their own) |
| 12 | Life, × 50 ms |
