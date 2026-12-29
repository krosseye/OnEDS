# Goals and scope

Read with `../LEGAL.md` and `architecture.md`.

## What this project is

A **reimplementation** of Orcs & Elves (DS) in Godot that runs on
the player's own copy of the game. No original code is carried over, only
behaviour we have written down in our own specifications.

## Current focus

The story path, level by level: get each level playing like the original,
then move on to the next. Rules come first; presentation polish follows the
rules it presents. The README lists which levels are tested.

## Rules: faithful

Everything that decides what happens — movement, scripts, combat, items,
monsters, numbers, timing — matches the DS original as closely as the evidence
allows. Rules live in `engine/` and `games/`.

- Being faithful is the default. A deliberate change to the rules, including a
  fix for a bug in the original, is a named, optional setting that is off by
  default.
- Rules are deterministic: same level, seed and inputs (commands and clock
  ticks) give the same events. This allows replays and side-by-side comparison.
- Where the original's behaviour is unknown, the code takes the simplest
  choice that is easy to change.

## Presentation: one good default

How the game looks and is controlled is ours to design. The target is a
single-screen game on a modern display, played with a gamepad or keyboard,
that feels like the DS original. It uses our own UI art (the *modern* theme).

- **Panels.** The DS bottom-screen content (map, inventory, wand chat, tools)
  and the top-screen overlays (dialogue, messages, status) are separate
  panels. A panel reacts to world events and never positions itself.
- **Layouts** place panels. The single-screen layout is the only one built.
- **Themes** style panels. The modern theme is the only one built.
- **Input.** Every action has a gamepad and keyboard binding, and every screen
  can be used, and scrolled, with a gamepad alone or with keyboard and mouse.

## Stretch goals

Not being worked on, but the code is structured so they can be added without
touching the rules. Contributions are welcome.

- **Dual-screen layout:** two stacked 4:3 views, or a second display on
  dual-screen handhelds. A new layout over the existing panels.
- **Authentic theme:** the original UI artwork and font, loaded from the
  player's ROM. A new theme over the same panels.
- **Touch and mouse controls**, as extras alongside gamepad and keyboard.
- **Quality-of-life options:** rule changes behind off-by-default settings.

## Seams

These keep the stretch goals possible. Seams 1–3 are enforced by
`test/architecture/test_layering.gd`.

1. `engine/` and `games/` never mention screens, panels, layouts or themes.
2. Game time comes only from the fixed-step world clock; presentation time is for animation only.
3. UI is built as panels hosted by a layout. Nothing outside a layout positions a panel.
4. Original assets are loaded from the player's files at run time; only our own assets ship.
