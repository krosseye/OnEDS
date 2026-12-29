# OnEDS

An unofficial reimplementation of the **Nintendo DS** release of *Orcs & Elves* (id Software / Fountainhead Entertainment, 2006–2007), built in Godot as a single-screen, gamepad and keyboard friendly version of the game.

![Godot 4.7](https://img.shields.io/badge/Godot-4.7-478cbf?logo=godotengine&logoColor=white)
![License: MPL-2.0](https://img.shields.io/badge/license-MPL--2.0-brightgreen)
![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20Linux-lightgrey)
![Status: early access](https://img.shields.io/badge/status-early%20access-orange)

> **You must supply your own copy of the Nintendo DS ROM.** This project contains no code or assets from the original game. See [LEGAL.md](LEGAL.md) for details.

## Dev Console

Press <kbd>&#96;</kbd> in game to open the developer console. Run `commands` to list available commands, or `help <command>` for details on a specific command. Press <kbd>F3</kbd> during play to toggle the performance HUD.

## Compatibility & Tested Levels

The European and USA releases are supported. Other or modified ROMs may load but not work correctly.

All levels load, though some untested levels have missing script opcodes.

**Confirmed tested and playable:**

- Hub
- `m01`
- `m02`
- `m03`

## Language Support

Every language on the ROM loads and can be selected, but only English is currently tested. Text added by the port, such as the settings screen, is not yet translated and shows in English.

## Known Issues

- **The game cannot be reliably finished yet.** Levels after `m03` load, but some script effects and boss rules are missing, and the ending is not implemented.
- **Combat is close, not exact.** Hit and critical chances are not fully confirmed, and some monsters and bosses lack their special behaviour, so fights can be easier or harder than they should be.
- **Wand spells** hit only their target: Force and Fire do not reach nearby enemies, Fire does not keep burning, and Stun does not stun.
- **The Invisibility potion** cannot be used yet.
- **Some sounds are missing,** mainly creature and timed ambient sounds.
- **Visual differences:** some areas are lit differently, and a few walls in later levels can only be seen from one side.

## Development

You need [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) (the version in `.godot-version`) and your own ROM. Run these from this folder, with `godot` meaning your Godot binary:

```sh
godot --path . -- --rom="<path to .nds>"                 # play from the title screen
godot --path . -- --rom="<path to .nds>" --map=m01       # start in a level, here m01
godot --path . -- --rom="<path to .nds>" --pseudo=1      # port text pseudolocalized: plain text is ROM text or a missed tr()
godot --headless --path . --import                       # after adding or removing a class_name
godot --headless --path . -s addons/gut/gut_cmdln.gd     # unit and architecture tests
OE_ROM="<path to .nds>" godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://test/integration
godot --headless --path . --script res://tools/make_pot.gd   # after changing the port's own text
```

- Every command-line flag (`--seed`, `--difficulty`, `--moves`, `--at`, `--screenshot`, …) is listed at the top of [app/main.gd](app/main.gd). Without `--rom`, the game uses `OE_ROM`, then the last ROM that loaded, then asks for one.
- Integration tests read your ROM and skip without `OE_ROM`. `test_lz10_real_data.gd` also needs `OE_NDS_FS`; its header says what that folder holds.
- GDScript is formatted and linted by [gdscript-formatter](https://github.com/GDQuest/GDScript-formatter) 0.28.0 (CI checks both; the line length is in `.editorconfig`). Put it on your PATH, then `uv sync` and `uv run prek install` to run the same checks on each commit. The addon in `addons/` formats on save in the editor.
- How the code is laid out, and the rules the architecture tests enforce, are in [docs/architecture.md](docs/architecture.md). File formats are in [docs/formats/](docs/formats/).

## AI Usage

AI tools may be used to assist with parts of development, but the project's vision, feature scope, architecture, and side-by-side testing are human-driven. All contributors remain responsible for reviewing, verifying, and owning their own commits.

## License

This project is licensed under the [Mozilla Public License 2.0 (MPL-2.0)](LICENSE).
