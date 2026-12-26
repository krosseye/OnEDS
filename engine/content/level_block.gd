class_name LevelBlock
extends Resource
## A movable block: a tile-sized box made of four walls that scripts slide
## from tile to tile.

## Tile the block starts in.
@export var tile: Vector2i
## Indexes into LevelData.walls / wall_textures of the block's walls.
@export var walls: PackedInt32Array
## Face image per wall (parallel to `walls`), from the player's own game
## files; null for faces that are not drawn.
@export var face_images: Array[Image]


static func make(at: Vector2i, wall_indexes: PackedInt32Array) -> LevelBlock:
	var block := LevelBlock.new()
	block.tile = at
	block.walls = wall_indexes
	block.face_images.resize(wall_indexes.size())
	return block
