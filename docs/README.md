# docs/

How the DS game's data files are laid out, in our own words, plus this
project's goals and code structure. See `../LEGAL.md`.

## Status markers

Every format document starts with a status line:

- `draft` — partly understood
- `review` — complete enough to implement; awaiting a second check
- `stable` — implemented and covered by tests

Every claim inside a document carries a confidence tag:

- `(confirmed)` — checked two independent ways
- `(observed)` — seen once
- `(hypothesis)` — inferred, not verified
- `(design)` — this project's own choice, not the original's

## Index

- [goals.md](goals.md) — what we build: faithful rules, current focus, stretch goals
- [architecture.md](architecture.md) — code layers and dependency rules
- [third_party.md](third_party.md) — third-party code, fonts and references

### Formats

| Document | Covers | Status |
| --- | --- | --- |
| [release-identity.md](formats/release-identity.md) | How the player's copy is recognised: payload manifest, release ID | review |
| [nds-rom-layout.md](formats/nds-rom-layout.md) | What is where inside the DS ROM | review |
| [nitrofs.md](formats/nitrofs.md) | DS cartridge filesystem | review |
| [lz10.md](formats/lz10.md) | LZ10 compression used for DS `.lz` files | stable |
| [oe-map-bsp.md](formats/oe-map-bsp.md) | Level files (`*.bsp`) | review |
| [oe-map-scripts.md](formats/oe-map-scripts.md) | The script section of level files: layout | review |
| [oe-text.md](formats/oe-text.md) | String files and text markup | draft |
| [ds-entities.md](formats/ds-entities.md) | Entity definitions | review (layout) |
| [ds-geometry.md](formats/ds-geometry.md) | Level geometry (display lists) | review |
| [ds-light.md](formats/ds-light.md) | Per-tile light grids | review (layout) |
| [ds-textures.md](formats/ds-textures.md) | Textures, palettes and shader entries | review |
| [ds-ui-images.md](formats/ds-ui-images.md) | Interface images: shapes, palettes, image ids | review |
| [ds-sounds.md](formats/ds-sounds.md) | Sound bank (`headers.bin`, `data.bin`) and level sound lists | draft |
| [ds-emitters.md](formats/ds-emitters.md) | Particle emitters (`emitters.bin`) | review |
