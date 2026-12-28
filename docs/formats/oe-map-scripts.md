# Level scripts in DS `.bsp` files

**Status:** review for layout, triggers and the events listed under "Arguments" · draft for everything else
**Applies to:** ds-eur-r0, ds-usa-r0 `maps/map_<map>.bsp` (all 14)
**Implemented in:** `game/importers/orcs_elves/map_script_reader.gd` · **Tests:** `game/test/unit/importers/orcs_elves/test_map_script_reader.gd`, `game/test/integration/test_ds_levels.gd`

## Summary
Each level carries small scripts attached to tiles. A tile's script is a list
of commands; something happening at the tile (the player arriving, leaving,
or using it, or another script) runs it, and each command runs only if its
flags match what happened and the tile's current state. Doors open and close,
messages and dialogue appear, monsters wake, all from these commands.

## Where it is
Directly after the thing table (oe-map-bsp.md), up to 2,560 bytes before the
end of the file. Consumed exactly in all 14 files. (confirmed)

## Layout
All integers little-endian, no padding.

| Part | Size | Meaning |
|---|---|---|
| prelude count *n* | u32 | |
| sound list | *n* × 8 | The level's ambient sounds: formats/ds-sounds.md, "Level sound lists" |
| event count *e* | u16 | |
| event tiles | *e* × u16 | Tile index (y × 32 + x), strictly ascending |
| event words | *e* × u32 | One per tile, same order; see below |
| command count *c* | u16 | |
| commands | *c* × 9 | u8 opcode, u32 argument, u32 flags |
| tile flags | 512 | 4 bits per tile: oe-map-bsp.md, "Tile flags" |

Then the floor and ceiling texture grids (oe-map-bsp.md).

### Event word
| Bits | Meaning |
|---|---|
| 0–8 | The event's own position in the list |
| 9–19 | First command (index into the command list) |
| 20–26 | Number of commands |
| 27–30 | State, 0–9. Starts at 0 in every file; scripts change it |
| 31 | The player cannot start this event (other scripts can) |

Command ranges are contiguous and in order. An event with no commands is
allowed. (confirmed)

### Command flags
| Bits | Meaning |
|---|---|
| 0–3 | Run when the player **enters** this tile moving south (1), west (2), north (4), east (8) |
| 4–7 | Run when the player **leaves** this tile moving north (0x10), east (0x20), south (0x40), west (0x80) |
| 9 | Once: after running, the command is disabled for good |
| 11 | Marks the tile when the level loads (purpose unknown) |
| 12–15 | Run when the tile is **used** (by the player, facing it, or by game systems and other scripts, which pass all four bits): 0x1000 facing south, 0x2000 west, 0x4000 north, 0x8000 east; 0xF000 = any |
| 16–24 | States: the command runs only in state 1 (bit 16) … state 9 (bit 24). None set = state 0 only |
| 26 | Unknown |
| 28–31 | Run when the player comes to **face** north (0x10000000), east (0x20000000), south (0x40000000), west (0x80000000) on this tile: on entering it, whichever way it moved, and on turning there |

(confirmed for 0–7, 9, 16–24 and 28–31; observed for 12–15)

## Camera paths
Built when the level loads, from every event's commands in file order
(confirmed).

- **Per event:** the time starts at 1000 ms and no path is open.
- **62 start cinematic** opens the next path (numbered from 0 in load order) if none is open.
- **63 end cinematic** closes the open path. Its keys are chained in order; a looping path's last key leads to its first.
- **53 camera time:** milliseconds, given to every key made after it.
- **57:** a non-zero argument makes the open path loop.
- **55** (inside a path) adds a key: x bits 0–10, y bits 11–21 (1/64 tile), z bits 22–29 − 128.
- **56** sets the last key's angles in 1/1024 turn: pitch bits 0–9 (up positive), yaw bits 10–19 (0 east, turning towards north: 256 north, 512 west, 768 south), roll bits 20–29.
- **54 inside a path** adds a key at the centre of tile (bits 0–4, 5–9); z bits 10–17, signed; yaw from direction bits 18–22 (0 → 512, 1 → 0, 2 → 256, 3 → 768, 4 → 128, 5 → 384, 6 → 896, 7 → 640); pitch and roll 0. Bits 31, 30, 29, 28 make the key take the player's x, y, z, yaw when the path starts.
- **Rewriting:** each 56 and each in-path 54 becomes a camera key command: bits 0–7 the path, bits 8–15 the key's index in it. A 54 outside a path keeps its argument.

## Map numbers
Used by change map: 0 m01, 1 m02, 2 m03, 3 lava, 4 bug, 5 m04,
6 m05, 7 forge, 8 m06, 9 m07, 10 m08, 11 hub, 12 menu, 13 test.

## Door lines
Wall flags (oe-map-bsp.md) of a door line also carry its state: 0x40 = open,
0x400 = locked. 33 door lines start locked. (confirmed)

## Rules for readers
- Read the counts in order; command ranges come from the event words, not from the tile list.
- Keep opcodes and arguments as numbers; meaning belongs to the game rules.
