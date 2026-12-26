# DS level geometry (`maps/map_<map>.lz`)

**Status:** review
**Applies to:** ds-eur-r0, ds-usa-r0
**Implemented in:** `game/importers/formats/gx_display_list.gd`, `game/importers/orcs_elves/ds_geometry_reader.gd` · **Tests:** `game/test/unit/importers/formats/test_gx_display_list.gd`, `game/test/integration/test_ds_levels.gd`

## Summary
The 3D level the DS draws: LZ10-compressed, then a series of chunks, each a
small display list for the DS geometry engine plus a table saying which tile
(material) each texture slot uses. (confirmed)

## Chunk layout
All integers little-endian. Chunks follow each other to the end of the file.

| Offset | Size | Meaning |
|---|---|---|
| 0 | u32 | Header size = 12 + 12 × *n* |
| 4 | u32 | Display-list size in bytes |
| 8 | u32 | Material count *n* |
| 12 | 12 × *n* | Materials: u32 texture-image word offset, u32 palette word offset, u32 tile number |
| header size | display-list size | Display list |

Material offsets are measured from the start of the display list. They point
at the parameter word of a texture-image command and of a palette-base
command; everything drawn after that texture-image command, until the next
one, uses that material's tile. The tile selects a texture and palette through
the shader entries (ds-textures.md, key = tile × 16).

## Display lists
Packed form (GBATEK): a 32-bit word holds up to four command bytes, lowest
byte first; a zero byte is "no command". Each command's parameter words follow
the packed word, in command order. Only these commands occur:

| Command | Parameter words | Use here |
|---|---|---|
| 0x1B scale | 3 | Always 64 in each axis (fixed point, 12 fraction bits) |
| 0x1C translate | 3 | Chunk position in tiles (fixed point, 12 fraction bits) |
| 0x20 colour | 1 | Vertex colour: red bits 0–4, green 5–9, blue 10–14 (0–31) |
| 0x22 texture coordinate | 1 | s in bits 0–15, t in bits 16–31; signed, 4 fraction bits, in texels |
| 0x24 vertex (10-bit) | 1 | x bits 0–9, y bits 10–19, z bits 20–29; signed, 6 fraction bits |
| 0x29 polygon attributes | 1 | Bit 6 draw back faces, bit 7 draw front faces, bits 16–20 alpha (0–31) |
| 0x2A texture image | 1 | Bits 16/17 repeat s/t, bits 20–22 and 23–25 size codes, 26–28 format, bit 29 colour 0 transparent |
| 0x2B palette base | 1 | Filled in by the game when loading; ignore |
| 0x40 begin | 1 | Primitive type in bits 0–1; always 1 (quads) |
| 0x41 end | 0 | |

A vertex command emits one vertex using the current colour and texture
coordinate. Every four vertices after a begin form one quad.

## Coordinates
Position in tiles = vertex + the chunk's translation (the scale of 64 converts
tiles to the DS's internal units). Vertex x and y are the level grid's x (east)
and y (south); z is height, with the floor at 0 and the ceiling at 1 in
ordinary rooms. Texture coordinates are in texels of the texture's allocated
(power-of-two) size.

## Block walls
1. Some quads lie on the walls of movable blocks (oe-map-bsp.md): all four
   corners on the wall's segment. (confirmed)
2. They are drawn front faces only. A front face's corners run
   counter-clockwise seen from the front (x east, y south, z up). (confirmed)
3. Most face into the block: hidden behind the block's own face while it
   stands, they are the wall seen once it moves. (confirmed)
4. A few face out of the block, onto its own face. (hypothesis: drawn, not
   observed.) In m02 none can be seen in play: the four on (12, 2) face
   (12, 3), which the player cannot reach; on (24, 28) the east one faces
   (25, 28), also out of reach, and the west one faces (23, 28), where the
   block itself slides.
