# Level logic files (`*.bsp`)

**Status:** review
**Applies to:** ds-eur-r0, ds-usa-r0 (`maps/map_<map>.bsp`)
**Implemented in:** `game/importers/orcs_elves/map_bsp_reader.gd` · **Tests:** `game/test/unit/importers/orcs_elves/test_map_bsp_reader.gd`, `game/test/integration/test_ds_levels.gd`

## Summary
One file per level. It holds the 2D level: a 32 × 32 tile grid in which walls
are line segments, a BSP tree over those walls, the things placed in the
level (monsters, items, decorations, doors…), level scripts
(oe-map-scripts.md), and per-tile floor and ceiling texture numbers. The 3D geometry (`.lz`) and
lighting (`.light`) are separate files.

## Coordinates
- The map is 32 × 32 tiles. One tile spans 8 **map units**, so coordinates run
  0–255 and fit in a byte. (observed)
- Tile index = y × 32 + x. x grows east, y grows south. (observed)
- A tile's centre is at (x × 8 + 4, y × 8 + 4).

## Layout
All integers little-endian. Sections follow each other with no padding.

### Header
| Field | Size | Meaning | Confidence |
|---|---|---|---|
| stamp | 4 | Differs per file; meaning unknown | (observed) |
| revision | 1 | 0x46 | (observed) |
| title ref | 2 | 1 for levels, 0 for menu/test maps; probably the title's index in the map's string file | (observed); meaning is a hypothesis |
| colour A | 3 | RGB. Probably floor colour | (observed); meaning is a hypothesis |
| colour B | 3 | RGB. Probably ceiling colour | (observed); meaning is a hypothesis |
| reserved | 4 | Zero in every file | (observed) |
| start tile | 2 | Tile index where the player starts | (observed) |
| start direction | 1 | 0 = west, 1 = east, 2 = north, 3 = south | (hypothesis) |
| unknown | 2 | Differs per level | |
| water start | 1 | Starting value of flat channel 0: the water's height above the floor in 1/64 tile (18 in m02, 0 elsewhere) | (confirmed) |
| flat channel 1 start | 1 | Starting value of flat channel 1 (64 or 128); its use is unknown | (observed) |
| unknown | 1 | 0, or 1 in the hub | |

### Node table
u16 count, then *count* records of 10 bytes. (confirmed)

| Offset | Size | Meaning |
|---|---|---|
| 0 | 4 × u8 | Bounding box: min x, min y, max x, max y (map units) |
| 4 | u8 | Kind: 0 = leaf, 1 = split on x, 2 = split on y |
| 5 | u8 | Split coordinate (map units); 0 for leaves |
| 6 | u16 | Split: first child index. Leaf: first wall index |
| 8 | u16 | Split: second child index. Leaf: number of walls |

Node 0 is the root. Leaves together reference every wall exactly once.
For a split, the **first child lies on the high side** (coordinates ≥ the split
value) and the second on the low side, in every node checked. (confirmed)

**Finding whether a point is inside the tree:** start at the root. If the point
is outside the current node's bounding box (inclusive), it is outside the
tree. If the node is a leaf, it is inside. Otherwise compare the point's x
(kind 1) or y (kind 2) with the split value: go to the first child when it is
greater than or equal, else to the second child, and repeat.
A tile whose centre is outside the tree is solid. (design)

### Wall table
u16 count, then records of 10 bytes. (confirmed)

| Field | Size | Meaning |
|---|---|---|
| x1, y1, x2, y2 | 4 × u8 | Segment end points (map units) |
| texture | u8 | Wall texture number (0 = none/invisible); shader tile − 257 |
| texture 2 | u8 | Second texture number (equal to the first in most walls) |
| flags | u32 | Mostly undecoded. 0x40 = door open, 0x400 = door locked. 0x800 / 0x1000 / 0x2000 / 0x4000 probably give the side the wall faces: south / north / west / east (hypothesis). When `flags & 7 == 5` the line runs through a tile centre: a door (see below) |

### Door lines
Walls with `flags & 7 == 5` lie exactly on a line through a tile centre, splitting that tile in two (observed). They are doors (confirmed); readers should keep them apart from ordinary walls. Scripts open, close, lock and unlock them by wall number (oe-map-scripts.md). A door line's texture number + 257 is the sprite number of its door entity, which is drawn as a 3D door model (observed).

### Thing table
Two u16 counts, *P* then *E*. Then *P* plain records, then *E* extended
records. (confirmed)

Plain record — 6 bytes:

| Field | Size | Meaning |
|---|---|---|
| x, y | 2 × u8 | Position (map units) |
| kind | u8 | Thing type number |
| extra | u8 | Unknown |
| flags | u16 | Unknown |

Extended record — 7 bytes: x, y, z (u8 each), kind (u16), flags (u16).
z is the height of the surface the thing stands on plus 64, in 1/64
tile: z = 64 is floor level (observed). Positions are not limited to
the 4-unit grid below.

**Blocks:** walls whose flags include 0x80000 belong to movable blocks.
Each block is four such walls on the four edges of one tile, running so the
tile is on their left (start → end), with facing bits 0x800, 0x1000, 0x2000
and 0x4000 once each. The block's faces use the walls' textures. On the DS, a wall texture number + 257 is a shader tile. Blocks are drawn from their walls. The level geometry also has quads on many block walls, drawn front faces only: the walls seen once the block moves (ds-geometry.md).
Scripts slide them (oe-map-scripts.md). (confirmed)
Texture 0 on a block face means shader tile 257 by the same rule.

**Facing (DS):** take the kind field (plain: the kind byte, with the
following "extra" byte as bits 8–15; extended: the 16-bit kind) and the flags
as bits 16–31 of one word. Bits 15–18 are one-hot: 1 = north, 2 = south,
4 = east, 8 = west; 0 = no facing. Values with two bits (3, 12) are rare and
unexplained. (confirmed)

**Starts hidden (DS):** bit 0x1000 of the same 16-bit kind (plain: bit 4 of
the byte after the kind; extended: bit 12 of the kind field) marks a thing
that is not there when the level starts; a script shows it later. (confirmed)

Things lie on a 4-unit grid: tile centres, or the midpoints of tile edges (for
wall-mounted things). (observed)

**Sprite number (DS):** take the 16-bit kind field as for facing. The sprite
number is its low byte, plus 257 when bit 0x4000 is set (the tile of a wall
texture, including tile 257 for kind byte 0). Wall sprites use their
texture's own transparency settings (observed). Bits 8–11
are the frame the thing starts on. (confirmed) The sprite number selects an entity definition
(ds-entities.md) for 82% of plain things; the rest have no definition and look
like decoration. (observed)

**Sprite elevation (DS):** Bit 0x0400 in the 16-bit flags field raises a
sprite quad one tile above its usual draw position. This is a draw offset
and leaves the thing's world position unchanged. (confirmed)

### Between the things and the tile grids
Level scripts (oe-map-scripts.md), then the tile flags.

### Tile flags
512 bytes just before the texture grids: 4 bits per tile in tile-index
order, the even tile in the low nibble. (confirmed)

| Bit | Value | Meaning |
|---|---|---|
| 0 | 1 | Solid: the player cannot step in, though walls do not close the tile off. Rock inside rooms, for example. On a movable block's starting tile it holds only while the block is there (confirmed) |
| 1 | 2 | Unknown. Set over secret rooms, movable-block tiles and pens (observed) |
| 2 | 4 | Outside the level: always with bit 0 (observed) |

### Tile texture grids
The last 2,048 bytes of the file: 1,024 bytes of floor texture numbers then
1,024 bytes of ceiling texture numbers, one per tile in tile-index order.
(observed)

## Rules for readers
- Read sections in order; counts give sizes. The revision byte is 0x46.
- Find the tile grids from the end of the file.
