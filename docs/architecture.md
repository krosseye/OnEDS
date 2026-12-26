# Architecture

**Status:** review · **Enforced by:** `game/test/architecture/test_layering.gd`

## Layers

```
game/
  app/            composition root: boot, import flow, scene flow, settings, saves
  presentation/   nodes & scenes: 3D view, HUD, menus, audio, input → commands
  games/
    orcs_elves/   rules only O&E has, as implementations of the engine's extension points
  engine/         reusable grid/turn RPG engine; engine/content/ = our content schema
  importers/
    formats/      generic readers: LZ10, NitroFS, IMA-ADPCM, ARM constant calls
    orcs_elves/   DS → engine/content, plus the cache in user://
  test/           unit/ mirrors the source folders, integration/ (needs your files), architecture/
```

## Dependency rules

| Layer | May depend on |
| --- | --- |
| `engine` | `engine/` only |
| `games` | `games/`, `engine/` |
| `importers` | `importers/`, `engine/content/` |
| `presentation` | `presentation/`, `games/`, `engine/` |
| `app` | anything |

`engine` and `games` are **pure**: no Node-derived scripts (Resources and
RefCounted are fine), no file I/O, no autoloads, no scene-tree access, no
wall-clock time, and no global RNG — randomness comes from an injected,
seeded `RandomNumberGenerator`.

Tests may depend on anything.

## Principles

1. **Engine vs game.** The engine provides extension points as `@abstract`
   classes (`ScriptHandler`, `TurnRules`); `app/` gives the world it creates a
   game's implementations (`OeScriptHandler`, `OeCombatRules`). Engine code
   never names a game.
2. **Own schema in the middle.** Importers translate original formats into
   `engine/content/` types and cache them. Nothing outside `importers/` knows
   an original file layout.
3. **Commands in, events out.** The world is a plain object:
   `var events := world.apply(command)`. Presentation animates the returned
   events. Deterministic given the same seed and commands, which gives replays,
   saves and comparison testing against the original game.
4. **Naming scripts.** `engine/`, `games/` and `importers/` give every script a
   `class_name`, except a helper only its owner preloads (`automap.gd`).
   `presentation/` and `app/` use no `class_name`: their scripts are reached
   with `const X := preload("res://...")`, so nothing outside them names one.
5. **No autoloads of our own.** Pass dependencies in. The only autoload is the
   dev console addon's `LimboConsole`, used only by `app/dev_console.gd`.

## Presentation structure (docs/goals.md)

```
presentation/
  session/game_screen.gd   drives a GridWorld the app composed; owns WorldClock + Replay; input actions → commands; events → view and layout
  input/game_actions.gd    our input actions and default keyboard + gamepad bindings (registered by the app)
  input/input_prompts.gd   prompt templates ("Press {interact}") filled for the device last used, from the InputMap
  themes/                  Theme builders; panels only name type variations (modern_theme.gd is the default)
  world_view/              3D renderer: builds the level, shows door/thing events, follows the player
  layouts/                 place panels on screen(s); single_screen_layout.gd is the default
  panels/                  dialogue, message, status, map … each reacts to world events, never positions itself
  widgets/                 controls panels share (the tabbed menus' scrolling list); not panels themselves
  text/                    display rules for game text
```

- Every world event goes to the view and to the layout; the layout hands it to every panel (`handle_world_event(event, world)`).
- Panels talk back only through signals (the dialogue panel's `closed` becomes an ACKNOWLEDGE command in the session).
- Game time comes from `WorldClock` (fixed ticks); Godot time is used only for animation.
- A new layout (e.g. dual screen) or theme replaces `layouts/` or panel styling without touching the session, view, engine or games.
- `app/` is the composition root: it creates the GridWorld with a game's rules (`OeScriptHandler`) and a seed, then hands it to the session.
- Text: game text comes from the ROM's string folder for the language setting and is never translated. The port's own text is English in the code, passed through `tr()` (`TranslationServer.translate()` in static functions) before it is shown, as a whole sentence or template, before `%s` or `{action}` is filled. Never join sentence pieces. A short label that could mean two things gets a context naming where it shows (`tr("Open", &"inventory")`). Text with a count goes through `tr_n()` (`TranslationServer.translate_plural()`) with the count, even when the English plural is the same (`tr_n("%d gold", "%d gold", n)`). Translations will be one `.po` file per locale in `translations/`; a missing message shows the English. `tools/make_pot.gd` writes the template `translations/messages.pot` (run it after changing the port's text; how it finds messages is in its header). A literal that reaches `tr()` later, through a constant or variable, is marked where it is written: `# msgid` (or `# msgid: <context>`) at the end of its statement's first line, or alone on the line after it. Shown text that is not translated (names, developer readouts) is marked `# NO_TRANSLATE`. `test/architecture/test_text.gd` fails on a literal shown without either, and on a new `tr()` of a value with no marked source. The root has auto-translate off, so text set on a Control is never looked up. `--pseudo=1` shows the port's own text accented, 30% longer and bracketed: anything plain is ROM text or a missed `tr()`.
- The goals' seams 1–3 are checked by `test/architecture` (`check_seams`): no presentation words in engine/games code, only the clock and replays advance time, only layouts load panels.

## Changing the rules

Edit `ALLOWED` / `PURE_LAYERS` in `game/test/architecture/layer_rules.gd` and
this document together, in the same commit, with the reason in the message.
