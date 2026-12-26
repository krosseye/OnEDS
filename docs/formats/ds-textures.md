# DS textures (`shaders.bin.lz`, `textures/texels.bin`, `textures/palettes.bin.lz`)

**Status:** review
**Applies to:** ds-eur-r0, ds-usa-r0

## Summary
Texture pixels live in `texels.bin` as one LZ10 stream per texture; colours
live in `palettes.bin`. The tables that describe both sit at the start of the
decompressed `shaders.bin`, followed by a "shader" stream that probably binds
textures to palettes and other render settings. (confirmed)

## `shaders.bin` (decompressed) layout
All integers little-endian.

| Section | Size | Meaning |
|---|---|---|
| Header | 4 × u32 | Palette count *P* (384), texture count *T* (431), model count *M* (61), shader count *S* (939) |
| Texture records | *T* × 11 bytes | See below |
| Palette ends | *P* × u32 | End offset of each palette in `palettes.bin`; palette *i* runs from the previous end (0 for the first) |
| Model ends | *M* × u32 | End offset of each model in `models.bin` (same convention) |
| Shader entries | rest | *S* variable-length entries, see below |

Texture record (11 bytes):

| Offset | Size | Meaning |
|---|---|---|
| 0 | u8 | Format in bits 0–2 (see below); bit 7 probably "colour 0 transparent" |
| 1 | u8 | Width size code: allocated width = 8 × 2^code |
| 2 | u8 | Height size code |
| 3 | u8 | Width in pixels (0 means 256) |
| 4 | u8 | Height in pixels (0 means 256) |
| 5 | u32 | End offset of this texture's stream in `texels.bin`; it starts at the previous record's end (0 for the first) |
| 9 | 2 × u8 | Unknown |

## Shader entries
Each entry binds a **tile number** to a palette and a texture. (confirmed)

| Offset | Size | Meaning |
|---|---|---|
| 0 | u8 | Flag (0 or 1; meaning unknown) |
| 1 | u16 | Key = tile number × 16 + frame (frame 0–15) |
| 3 | u16 | Palette index |
| 5 | u16 | Texture index |
| 7 | u8 | Body length *L* |
| 8 | *L* | Body: a sequence of ops (below) |

Keys ascend. Tile numbers are shared by entity sprites (ds-entities.md: the
sprite number is the tile number) and level geometry materials (ds-geometry.md).

## Pixel formats (DS hardware numbering)

| Format | Bits per pixel | Pixel value |
|---|---|---|
| 1 | 8 | low 5 bits: colour index; high 3 bits: alpha (0–7) |
| 3 | 4 | colour index; two pixels per byte, first pixel in the low nibble |
| 4 | 8 | colour index |
| 6 | 8 | low 3 bits: colour index; high 5 bits: alpha (0–31) |

Pixels run left to right, top to bottom, with no padding; decompressed size =
width × height × bits ÷ 8. (confirmed, all 431 textures)

## `texels.bin`
431 LZ10 streams back to back (each starts with type byte 0x10), possibly
followed by zero padding up to the next record's start.

## `palettes.bin` (decompressed)
Colours are 16-bit: red in bits 0–4, green in 5–9, blue in 10–14 (each 0–31).
Palettes have different lengths (16, 32, 256 and others).

## Dialogue image
The wand image comes from tile 603, frame 0. Take the 12 × 24 pixels at
(0, 0), flip the rows vertically and keep colour 0 transparent. The shader
entry selects palette 4. (confirmed)

## Transparency
In formats 3 and 4, colour 0 is transparent when the format byte has bit 7
set (and, in level geometry, when the texture-image word's bit 29 is set).
Formats 1 and 6 carry their own alpha (3 or 5 bits, scaled to 0–31) and draw
colour 0 with it whatever the flags. A palette whose colour 0 is pure magenta
(31, 0, 31) uses it as a transparency key even without the flag. (observed)

## Shader entry bodies (partial)
A body is a sequence of ops, each an op byte followed by operands.
(observed)

| Op | Length incl. op byte | Meaning |
|---|---|---|
| 0x00–0x07 | 5 | a colour value: 0x00–0x02 the emission red, green or blue, 0x03 all three; 0x04–0x07 the same for specular |
| 0x08–0x0A | 5 | scale x, y or z by value / 64 |
| 0x0B | 5 | scale all three by value / 64 |
| 0x0C–0x0E | 5 | move along x, y or z (up) by value − 0x80 units (64 per tile) |
| 0x0F | 5 | move along all three by value − 0x80 |
| 0x10–0x12 | 5 | turn about x, y or z by value − 0x80 in 128ths of a turn |
| 0x13 | 5 | a turn (axis unknown; unused) |
| 0x14 | 5 | scale s and t by value / 64 (texture matrix) |
| 0x15 | 5 | move s and t both by value − 0x80 (texture matrix) |
| 0x16 | 6 | polygon attributes: a byte (bit 4 light 0 on, bits 2–3 polygon mode, bits 0–1 faces drawn: 1 back, 2 front, 3 both), then a value: the alpha, 0x1F opaque |
| 0x17 | 8 | u16 tile number whose texture to use, then five bytes (below) |
| 0x18, 0x19 | 1 | 0x18: later transforms act on the texture matrix; 0x19: back to the geometry |
| 0x1A | 1 | identity matrix |
| 0x1B | 1 | back to the thing's base matrix |
| 0x1C | 2 | u8 model number (0–60 = a model in `models.bin`; 0xFD–0xFF a sprite) |

A **value** is 4 bytes: flags (low nibble 0 = constant, else animated), a
start byte, an end byte, a time; a constant's value is its start byte. The
transforms act on the geometry matrix in order and carry into later parts
until op 0x1B, so a move after a scale is scaled. (confirmed)

**Animated values** (confirmed). Byte 0's low nibble is the curve, its high
nibble a phase in sixteenths of a cycle; byte 3 is the period, one cycle
lasting period × 32 ms of the time since the thing appeared. The position in
the cycle, *f* (0–1, wrapping), is that time over the cycle plus the phase.
With *s* and *e* the start and end bytes:

| Curve | Value |
|---|---|
| 0 | *s* |
| 1 | *s* + (*e* − *s*) *f* (a ramp that starts again each cycle) |
| 2 | (*s* + *e*)/2 + (*e* − *s*)/2 · sin 2π*f* |
| 3 | *s* for the first half of the cycle, *e* for the second |
| 4 | random between *s* and *e*, each time it is drawn |
| 5 | *s* + (*e* − *s*) *p*(*f*), *p* through 16 points: 0, 1, 1, 1, 1, then down by 1/8 to 0 at the 12th, 0 to the end |

A period of 0 holds *s*. Moves and turns then subtract 0x80 as above.

**Parts.** A body is a sequence of parts, each ended by op 0x1C (a model
number, or 0xFD–0xFF for sprites). An entity whose tile's frame-0 body names
a model is drawn as that model, textured with the last tile op 0x17 names
before the op 0x1C that names the model (or its own tile). The others are
billboard sprites. A part's texture is the tile *and frame* op 0x17 names.

The five bytes after op 0x17's tile (observed; byte 4):

| Byte | Meaning |
|---|---|
| 0 | 0 = still, 1 = animated (the value's flags) |
| 1 | Still: the frame shown. Animated: first frame |
| 2 | Still: same as byte 1. Animated: end frame (exclusive) |
| 3 | Animated: rate; 15 = about one frame per 120 ms |
| 4 | texture flags, into the DS texture parameters: bit 0 colour 0 transparent; bits 1–2 texture-coordinate mode; bits 3–4 repeat S/T; bits 5–6 flip S/T |

**Sprite parts** (op 0x1C 0xFD–0xFF). The quad shows the texture's stored
area (record bytes 3 and 4), not its allocation. 0xFF faces the camera
fully: half the stored width either side, the stored height minus one up.
0xFE is the same size but upright in the part's own matrix: across the
matrix's y, up its z. 0xFD is a flat quad of the full stored size.

**Texture matrix** (confirmed). Between op 0x18 and op 0x19 the transform
ops (0x08–0x15) move the texture across its polygons instead of the
polygons; op 0x1A there resets the texture's matrix, and the texture named
last stays in use across op 0x1B. Coordinates are in texels of the stored
image. Ops 0x14 and 0x15 appear only on the texture matrix.

## `models.bin` (decompressed)
61 models back to back; model *i* spans from the previous end offset (0 for
the first) to its entry in the model end-offset table. Each model is a display
list (ds-geometry.md) using scale (always 64), begin (quads), texture
coordinate, normal (0x21, one parameter word: three signed 10-bit components),
vertex and end. Vertices are in tiles, centred on x = y = 0 and standing on
z = 0. (confirmed)

## Sprites and model skins
- Billboard sprites (tiles whose body names no model) are stored upside
  down, with or without the "colour 0 transparent" flag: flip vertically to
  display. (observed)
- Textures used only as model skins are mapped by texture coordinates and
  are not flipped.

## Open questions
- Operand lengths and meaning of the other body ops (animation, effects).
- The entry flag and body (likely animation frames and effects).
- The two trailing bytes in texture records.
