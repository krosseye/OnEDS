class_name LevelData
extends Resource
## A level in our own terms: grid, walls, things, start. Filled by importers,
## read by the engine. Units: tiles (1.0 = one tile), x east, y south.

const SIZE := 32

@export var id: String
@export var title: String
@export var floor_color: Color
@export var ceiling_color: Color
@export var start_tile: Vector2i
@export var start_facing: int = GridDir.NORTH

## Wall segments as (x1, y1, x2, y2) in tile units.
@export var walls: PackedVector4Array
## Texture number per wall, parallel to `walls` (0 = no visible texture).
@export var wall_textures: PackedInt32Array
## Display names by wall index, populated from the game's entity definitions.
@export var wall_names: Dictionary[int, String] = { }
## Doors; each runs through a tile centre.
@export var doors: Array[LevelDoor]
@export var things: Array[LevelThing]
## Texture number per tile, index y * SIZE + x.
@export var floor_textures: PackedByteArray
@export var ceiling_textures: PackedByteArray
## Textured 3D geometry (DS); empty when the source has none.
@export var surfaces: Array[LevelSurface]
## Whether the importer has added the images and geometry.
@export var has_looks := false
## 1 where a tile is solid (cannot be entered), index y * SIZE + x. Empty = none solid.
@export var solid_tiles: PackedByteArray
## Light colour per tile (index y * SIZE + x); empty when the source has none.
## Black tiles are probably outside the level (docs/formats/ds-light.md).
@export var tile_light: PackedColorArray
## Movable blocks; their walls are part of `walls`.
@export var blocks: Array[LevelBlock]
## Tile scripts, at most one per tile.
@export var scripts: Array[TileScript]
## Scripted camera paths, numbered as camera-key commands name them.
@export var camera_paths: Array[CameraPath] = []
## Tile whose script runs when the level starts; (-1, -1) for none.
@export var start_script_tile := Vector2i(-1, -1)
## The level's text, by string number. Loaded from the player's own game
## files at run time; empty when unavailable.
@export var strings: PackedStringArray
## Optional speaker images, keyed by the dialogue style read from scripts.
@export var dialogue_images: Dictionary[int, Image] = { }
## Item names by item_key() (from the player's own game files).
@export var item_names: Dictionary[int, String] = { }
## The same items' second names, shown when items are given ("Potion of Strength").
@export var item_long_names: Dictionary[int, String] = { }
## The same items' descriptions, raw text, for their first-pickup pages.
@export var item_descriptions: Dictionary[int, String] = { }


## Runtime-only idle held images, by weapon parameter.
var held_weapon_images: Dictionary[int, Image] = { }
## Runtime-only alternate held images, by weapon parameter.
var held_weapon_action_images: Dictionary[int, Image] = { }
## Runtime-only images of the wand's cast: the flying orb and where it lands.
var cast_orb_image: Image
var cast_burst_image: Image
## The same for the wand's spells, by attack class.
var spell_orb_images: Dictionary[int, Image] = { }
var spell_burst_images: Dictionary[int, Image] = { }
## Runtime-only particles: the atlas, its cells, the emitters by id.
var particle_atlas: Image
var particle_cells: Array[Rect2i] = []
var particle_emitters: Dictionary[int, ParticleEmitter] = { }
## Runtime-only: the lightning a script shows before the player's eyes.
var lightning_image: Image
## Runtime-only hit and effect sprites by texture tile.
var hit_images: Dictionary[int, Image] = { }
## Things a monster can drop, by sprite, ready to place (no position).
@export var drop_templates: Dictionary[int, LevelThing] = { }
## The wand's stock remarks in groups, each its chance in percent and then its
## remarks (docs/formats/oe-text.md); from the player's own game files.
@export var wand_chats: Array[PackedStringArray] = []
## General menu text by string number (same numbering as `strings`).
@export var menu_strings: PackedStringArray
## The game's own notices and help pages by string number.
@export var code_strings: PackedStringArray
## The original's 3D view: vertical field of view in degrees (0 = unknown)
## and its screen's aspect.
@export var view_fov_y := 0.0
## DS BSP leaf tile centres, indexed by the tile they share a leaf with.
@export var bsp_leaf_tiles: Dictionary[Vector2i, PackedVector2Array] = { }
## Starting water height above the floor in 1/64 tile, 0 = dry; and the
## water's texture.
@export var water_height := 0
@export var water_image: Image
## The level's ambient sounds in file order.
@export var ambient_sounds: Array[AmbientSound] = []
## Things' own looping sounds, always on, heard near the thing.
@export var thing_sounds: Array[AmbientSound] = []
@export var view_aspect := 4.0 / 3.0


## Key for an item kind (subtype) and parameter.
static func item_key(kind: int, parameter: int) -> int:
	return (kind << 8) | parameter


func add_wall(from: Vector2, to: Vector2, texture: int = 0) -> void:
	walls.append(Vector4(from.x, from.y, to.x, to.y))
	wall_textures.append(texture)


func is_solid(tile: Vector2i) -> bool:
	var index := tile.y * SIZE + tile.x
	return index < solid_tiles.size() and solid_tiles[index] == 1


func set_solid(tile: Vector2i, solid: bool = true) -> void:
	if solid_tiles.size() != SIZE * SIZE:
		solid_tiles.resize(SIZE * SIZE)
	solid_tiles[tile.y * SIZE + tile.x] = 1 if solid else 0


static func in_bounds(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < SIZE and tile.y < SIZE
