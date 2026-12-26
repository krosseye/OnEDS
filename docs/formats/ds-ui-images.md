# DS UI images (`images/UI_Shapes.bin`, `UI_Palettes.bin` and their offset files)

**Status:** review
**Applies to:** ds-eur-r0, ds-usa-r0

## Summary
The 2D interface art (logos, menus, buttons, icons) is a set of span-coded
indexed images ("shapes") and a separate set of palettes. The game draws an
image by an id that names both a shape and a palette. (confirmed)

## Offset files
`UI_Shape_Offset.bin` and `UI_Palette_Offset.bin`: little-endian u32s, one
per entry, each the end of that entry in its data file (the next entry's
start); entry 0 starts at 0. 333 shapes, 312 palettes. (confirmed)

## Shape
All integers little-endian.

| Offset | Size | Meaning |
|---|---|---|
| 0 | u8 | Bits per pixel: 4 or 8 |
| 1 | u16 | Width (0 = 256) |
| 3 | u16 | Height |
| 5 | u16 | Size of the row table in bytes |
| 7 | — | Row table, one record per row |
| 7 + table | — | Pixel data |

Row record: u8 span count; when non-zero, a u16 pixel offset into the pixel
data, then for each span u8 x and u8 length (0 = 256). The row's spans take
their pixels one after another from that offset. Pixels outside spans are
not drawn (transparent). Pixel data: palette indexes, one byte each at 8 bits
per pixel, or two per byte at 4 bits, the lower nibble first.
(confirmed, every shape's size matches)

## Palette
u8 colour count (0 = 256), then that many u16 DS colours: red bits 0–4,
green 5–9, blue 10–14. (confirmed)

## Image ids
An image id is palette number × 65536 + shape number, both from 0. A shape has
no palette of its own: the id decides. (confirmed)

| Image | Shape | Palette |
|---|---|---|
| Licensing notice | 266 | 251 |
| Publisher logo | 180 | 167 |
| Developer logo | 181 | 168 |
| Third studio logo | 182 | 169 |
| Title page (bottom screen during the logos) | 269 | 254 |
| Title menu background (bottom screen) | 37 | 36 |
| Portal destination map | 70 | 58 |

The title's top-screen logo is not a UI image: it is texture tile 610
(ds-textures.md). (confirmed)

## Open questions
- The ids of the menu buttons and other interface parts.
