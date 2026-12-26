# games/ — game-specific rules

One folder per game built on the engine. `orcs_elves/` holds rules that only Orcs & Elves has (wand, dragon mood, Gaya's store, O&E-only script events) and registers them with the engine at startup.

Pure layer: may use `engine/` only. No nodes, no file I/O, no autoloads, no global RNG.
