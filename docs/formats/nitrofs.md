# NitroFS (DS cartridge filesystem)

**Status:** review
**Applies to:** ds-eur-r0, ds-usa-r0
**Implemented in:** `game/importers/formats/nitro_fs.gd` · **Tests:** `game/test/unit/importers/formats/test_nitro_fs.gd`, `game/test/integration/test_ds_levels.gd`

## Summary
The standard DS cartridge filesystem, documented publicly (GBATEK): a file
name table (FNT) describing directories and names, and a file allocation
table (FAT) giving each file's byte range in the ROM.

## Layout
All integers little-endian. Offsets are from the start of the ROM image.

### Cartridge header fields used
| Offset | Size | Meaning |
|---|---|---|
| 0x40 | u32 | FNT offset |
| 0x44 | u32 | FNT size |
| 0x48 | u32 | FAT offset |
| 0x4C | u32 | FAT size |

### FAT
FAT size / 8 entries. Entry *i* is two u32 values: start and end offset of
file *i* (end exclusive).

### FNT
1. **Directory table** at the start of the FNT: one 8-byte entry per
   directory. Directory IDs start at 0xF000 for the root, entry *n* belongs to
   directory 0xF000 + *n*.
   - u32: offset of this directory's entry list, relative to the FNT start
   - u16: file ID of the first file in this directory
   - u16: for the root, the total number of directories; otherwise the parent directory ID
2. **Entry list** for each directory, read from its offset until a terminator:
   - one byte *L*: 0 = end of list. Bits 0–6 are the name length; bit 7 set
     means the entry is a sub-directory.
   - *L* & 0x7F bytes: the name (ASCII).
   - for a sub-directory only: u16 directory ID.
   Files in a directory take consecutive file IDs starting at the directory's
   first file ID, in list order.

## Rules for readers
- Build full paths by walking from the root, joining names with `/`.
- Reject offsets that fall outside the ROM.
- Name lookups should be case-insensitive (see nds-rom-layout.md oddities).
