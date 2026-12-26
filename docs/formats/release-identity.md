# Release identity (how inputs are recognised)

**Status:** review
**Applies to:** ds-eur-r0, ds-usa-r0
**Implemented in:** `game/importers/orcs_elves/release_check.gd` · **Tests:** `game/test/unit/importers/orcs_elves/test_release_check.gd`, `game/test/integration/test_ds_levels.gd`

## Rule
A game release is identified by the SHA-256 hashes of its contents, plus
facts read from the game data itself.

## DS cartridge images
**Facts** (from the cartridge header; GBATEK, see third_party.md):

| Fact | Where |
|---|---|
| Internal title | bytes 0x00–0x0B, ASCII, trailing NULs removed |
| Game code | bytes 0x0C–0x0F, ASCII |
| Region | the game code's last letter: `P` Europe, `E` USA, `J` Japan (others recorded as the letter) |
| Revision | byte 0x1E |
| Languages | the folder names under `strings/` |

**Manifest:** one line per entry, `<sha256 hex lower-case>  <name>` and a
newline, sorted by name (byte order). Entries:
- `:arm9` — the ARM9 binary: header offset 0x20 (u32 ROM offset), 0x2C (u32 size);
- `:arm7` — the ARM7 binary: 0x30 (offset), 0x3C (size);
- every file in the NitroFS filesystem, named by its path as stored (case kept), e.g. `maps/map_m01.bsp`.

**Release ID** = SHA-256 of the manifest text (UTF-8). Trimming, padding and
the container (zip, 7z, plain) do not change it; changing any file does. The
header itself is not part of the manifest: an image whose contents match a
known release is that release even if header bytes differ; the header facts
are reported alongside.

## Known releases
`game/importers/orcs_elves/known_releases.json` lists each known release:
facts, release ID, the SHA-256 of every manifest entry, and a readable key
(`ds-eur-r0`: DS, Europe, header revision 0).
`ds-usa-r0` differs from `ds-eur-r0` only in the ARM9 (the encrypted first
2 KiB, calls into it, one constant): every filesystem file and every ARM9
address the importers read are the same.
The importer compares the player's files with it:
- **known** — same release ID;
- **partial** — same game code but some entries differ (listed for the player);
- **unknown** — anything else. Import is still attempted for partial matches.
