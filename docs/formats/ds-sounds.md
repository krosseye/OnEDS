# DS sound bank (`sounds/headers.bin`, `sounds/data.bin`)

**Status:** review (layout, encoding) · draft (record fields other than offset and rate)
**Applies to:** ds-eur-r0, ds-usa-r0
**Implemented in:** `game/importers/orcs_elves/ds_sound_bank.gd`, `game/importers/formats/ima_adpcm.gd` · **Tests:** `game/test/unit/importers/formats/test_ima_adpcm.gd`, `game/test/unit/importers/orcs_elves/test_ds_sound_bank.gd`

## Summary
The DS version does not use Nintendo's SDAT sound archive. `headers.bin`
lists 292 sound effects; `data.bin` holds them back to back as IMA-ADPCM.
Sounds are numbered by their record, and scripts play them by that number.
(confirmed)

## `headers.bin`
u32 count, then count × 24-byte records. All little-endian.

| Offset | Size | Meaning |
|---|---|---|
| 0 | u32 | Bits 0–4 the full-volume radius and 5–9 the hearing radius, in tiles; 10–19 and 20–29 the loop gap's bounds in tenths of a second (both 0: no gap); 30–31 the variant count less one |
| 4 | u8 | Volume, 128 = full (246 of 292; the torchiere 16, the cage 8) |
| 5 | u8 | Zero in the file; at run time the variant played last |
| 6 | 4 × u16 | The variants' sound numbers (only the first is used when the count is 1; usually the record's own number) |
| 16 | u32 | Sample rate in Hz: 11,025, 8,000 or 16,000 |
| 20 | u32 | End offset of this sound in `data.bin`; it starts where the previous one ends (the first at 0) |

## `data.bin` samples
Each sound is DS-style IMA-ADPCM, mono:
1. A 4-byte header: signed 16-bit first sample value, u8 starting step index (0–88), one zero byte.
2. Then 4-bit codes, **low nibble first**, two samples per byte, decoded with
   the standard IMA-ADPCM step and index tables (public; see
   third_party.md), saturating at the 16-bit limits.

## Level sound lists

The script section's 8-byte records (formats/oe-map-scripts.md) list a
level's ambient sounds: a u32 sound number, then a u32 whose bits 15–19 and
10–14 are a tile x and y (both 0: no position) and bits 5–9 and 0–4 two
5-bit settings: the full-volume radius and the hearing radius in tiles (note
the order, the reverse of the header's). When both settings are 0, a sound's
header gives them: bits 0–4 and 5–9 of its first word. (confirmed; no entry in any level has settings of its own)
