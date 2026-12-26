# Text conventions

**Status:** draft
**Applies to:** ds-eur-r0, ds-usa-r0 `strings/<lang>/*.bin`

## Summary
The DS stores text in per-language, per-map string files.

## What we know
- Strings in DS per-map files are NUL-terminated. The first byte of the file is
  0, and the level title is the first string. (observed)
- Words contain `-` at syllable boundaries in display text.
  Hypothesis: these mark optional hyphenation points for the text wrapper;
  they are not shown unless a word is split at the end of a line. (observed)
- `|` appears where a line or paragraph break belongs. Hypothesis: forced line
  break; `||` a blank line. (observed)
- `MenuStrings.bin` and `CodeStrings.bin` (DS) also use a backslash escape:
  backslash + `n` is a line break (doubled: a blank line), and backslash +
  any other character is that character (`%`). (observed)
- Scripts refer to a string by its number: the strings between NUL bytes,
  counting the empty string before the first NUL as number 0, so the title is
  number 1. (confirmed — every message and dialogue number is in range
  and matches its context)
- `--` appears inside words that are hyphenated in plain English, so it is probably a literal hyphen, with a single `-` reserved for
  hyphenation points. (hypothesis)
- Byte 0x7F occurs where a pause or dash fits;
  bytes 0x81–0x84 are the four rune symbols of the rune locks: 0x81 yellow
  (code digit 1, entered with up), 0x82 red (2, down), 0x83 green (3, left),
  0x84 blue (4, right). A lock's code is stored as the digits "1"–"4"; the
  prompt adds 0x50 to each to draw it. (confirmed)
- Bytes 0xB3–0xBE are the twelve status effect icons, drawn as one picture
  each; byte 0xB3 + n is row n of the UI images' effect icon strip. They
  appear only in the Effects Help body. (confirmed)
- **Encoding:** one byte per character, the same in every language folder.
  Bytes 0x20–0x7E and 0xA0–0xFF are Latin-1 (0xA0 is a no-break space, used
  before French punctuation). In 0x80–0x9F, 0x8C is Œ, 0x9C is œ and 0x97 is
  an em dash, as in Windows-1252; 0x81–0x84 are the runes above. The game's
  own symbols (0x7F, 0x81–0x84, 0xB3–0xBE) take precedence. (observed)
- `CodeStrings.bin` (DS) holds the game's own notices and help pages,
  numbered like the map files. Help pages are `TITLE|text`. (confirmed)
- `WandChats.bin` (DS) is not numbered like the map files: NUL-separated
  groups, each `<number>,<remark>,<remark>,…` (14 groups in English). The
  leading number is the chance in percent (0–100) that a remark shows when
  the group is called. Group 1 (100) is the defeat group. (confirmed)
- `MenuStrings.bin` (DS) is numbered like the map files. (observed)

## Rules for a reimplementation (pending confirmation)
- Strip `-` markers when measuring and drawing unbroken words; allow breaks
  only at those points (or spaces).
- Treat `|` as a line break.
- Treat backslash + `n` as a line break; drop a backslash before any other character.
- Decode each byte as Latin-1, then 0x8C, 0x9C and 0x97 as Œ, œ and an em dash;
  never as UTF-8.

## Open questions
- Confirm `--` = literal hyphen, and what 0x7F draws as (needs the font).
- Structure of `CodeStrings`, `EntityStrings`, `MenuStrings` (index tables?).
