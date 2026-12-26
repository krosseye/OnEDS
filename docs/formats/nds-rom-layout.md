# DS ROM layout (Orcs & Elves)

**Status:** review
**Applies to:** ds-eur-r0, ds-usa-r0

## Summary
A standard DS cartridge image (header, ARM9 and ARM7 binaries, NitroFS
filesystem; see GBATEK). This game uses no code overlays and keeps all its
content in plainly named files in id's own formats. Files ending `.lz` are
LZ10-compressed (see [lz10.md](lz10.md)).

## Filesystem
`<lang>` is one of Dutch, English, French, German, Italian, Spanish.
`<map>` is one of `m01`–`m08`, `hub`, `bug`, `forge`, `lava`, `menu`, `test`.

| Path | Compressed | Role (hypothesis unless evidenced) | Confidence |
|---|---|---|---|
| `emitters.bin` | no | particle emitter definitions | name only |
| `entities.bin.lz` | LZ10 | entity definitions | (observed) |
| `shaders.bin.lz` | LZ10 | unknown; possibly material/render settings | name only |
| `sintable.bin.lz` | LZ10 | trig lookup table (4,096 bytes decompressed) | (observed) |
| `uifont.bin` | no | UI font | name only |
| `images/UI_*.bin` | no | UI shapes and palettes, with separate offset tables | name only |
| `maps/map_<map>.bsp` | no | level logic | (observed) |
| `maps/map_<map>.lz` | LZ10 | level 3D geometry (8 KB–830 KB decompressed) | (observed) |
| `maps/map_<map>.light` | no | per-level lighting | name only |
| `sounds/headers.bin`, `sounds/data.bin` | no | sound bank; see [ds-sounds.md](ds-sounds.md) | (observed) |
| `strings/<lang>/*.bin.lz` | LZ10 | text: `CodeStrings`, `EntityStrings`, `MenuStrings`, `MiscLoot`, `WandChats`, and one file per map | (observed) |
| `textures/models.bin.lz` | LZ10 | 3D models | name only |
| `textures/palettes.bin.lz` | LZ10 | texture palettes | name only |
| `textures/texels.bin` | no | texture pixel data | name only |

## Oddities
- A complete Dutch string set ships although Dutch is not an advertised language. (observed)
- A loader should match names case-insensitively.
