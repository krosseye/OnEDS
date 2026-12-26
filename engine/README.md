# engine/ — the reusable core

A grid-based, turn-based RPG engine: grid world, turn loop, entities, script interpreter, combat framework. Knows nothing about any specific game.

`engine/content/` is our own content schema (levels, entity definitions, string tables) — the hand-off point from importers.

Pure layer: depends on nothing outside `engine/`. No nodes (Resources are fine for the schema), no file I/O, no autoloads, no global RNG, no wall-clock time. State changes go through commands; results come back as events.
