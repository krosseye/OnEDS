# importers/ — from the player's files to our schema

`formats/` holds generic readers (LZ10, NitroFS, IMA-ADPCM, ARM constant calls). `orcs_elves/` converts DS data into `engine/content/` types and manages the cache in `user://`. The only code that knows the original formats. May use `engine/content/` only.

Each reader names the `docs/formats/` document it implements.
