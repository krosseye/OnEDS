class_name LevelSurface
extends Resource
## One textured surface of a level's 3D geometry: triangles sharing a texture.
## Positions in tiles (x east, y south, z up); UVs normalised to the image.

## Tile (material) number the surface was drawn with.
@export var tile: int
@export var image: Image
@export var positions: PackedVector3Array
@export var uvs: PackedVector2Array
## Baked vertex colours (lighting); multiply with the texture.
@export var colors: PackedColorArray
## Model normals (model space) for parts the DS lights (op 0x16 light bit);
## zero for unlit parts. Empty for level geometry.
@export var normals: PackedVector3Array
## Polygon opacity (1 = opaque).
@export var opacity: float = 1.0
## Only front faces are drawn (DS polygon attribute; the ghost's).
@export var front_only := false
## A part that moves: positions are in the part's own space and this gives
## its transform over time; null for still surfaces.
@export var motion: BodyMotion
## Its colour and alpha; null for plain surfaces.
@export var tint: BodyTint
## A texture that moves: its texture coordinates (then in texels) go through
## this transform over time; null for still textures.
@export var texture_motion: BodyMotion
