# app/ — composition root

Boots the game, runs the first-time import flow, switches scenes, owns settings and save slots, and wires the other layers together. The only layer that sees importers, games and presentation at once, and the only one that uses an autoload (the dev console's `LimboConsole`).
