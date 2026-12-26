# presentation/ — what the player sees and hears

Nodes and scenes: 3D world view, HUD and the single-screen layout, menus, audio, and input mapping. Reads engine/game state and the events returned by `World.apply()`, and turns input into commands. Never changes state directly. May use `engine/` and `games/`; never `importers/`.
