class_name LevelThing
extends Resource
## Something placed in a level. Positions are in tile units (1.0 = one tile).

@export var position: Vector2
## Raw kind value from the source file.
@export var kind: int
## Sprite number: selects the entity definition and the artwork.
@export var sprite: int
## Sprite frame the thing rests on (0–15) when the level starts.
@export var start_frame := 0
@export var category: ThingCategory.Kind = ThingCategory.Kind.UNDEFINED
## Subtype from the entity definition, or -1 when no definition is available.
@export var entity_subtype := -1
## Display name from the player's own game files; empty when unknown.
@export var name: String
## Sprite image (first frame) from the player's own game files, if any.
@export var image: Image
## Sprite frames 0–15 that exist, as images (frame 0 = `image`); empty when
## the thing has no sprite image. Index = frame number; missing frames are null.
@export var frames: Array[Image]
## Frames the sprite cycles through, one every `cycle_ms`; empty when still.
@export var cycle: Array[Image]
@export var cycle_ms: int
## Frames drawn on top of the sprite, cycling (a torch's flame); empty when none.
@export var overlay: Array[Image]
@export var overlay_ms: int
## Sprite texels per tile when drawn (monsters have their own size).
@export var texels_per_tile := 64.0
## Size byte (64 = normal) the monster's setup writes after the level-start
## script, overriding a script's resize; 0 when it writes none.
@export var setup_size := 0
## Tiles the sprite's texture bottom, or the model's origin, is raised above where the thing stands.
@export var lift := 0.0
## Vertical offset in tiles applied to the sprite and all of its parts.
@export var sprite_draw_offset := 0.0
## Opacity multiplier for the sprite's texture alpha.
@export var sprite_opacity := 1.0
## The sprite's height scale over its width scale (Sonya's web: 64).
@export var height_scale := 1.0
## The overlay's lift (above where the thing stands) and texels per tile.
@export var overlay_lift := 0.0
@export var overlay_texels_per_tile := 64.0
## Still sprite parts drawn together (Gaya): each image's quad is
## centred on its offset sideways and stands on it. Offsets in tiles: x towards
## the viewer, y to the viewer's left, z up. Empty for one-part sprites.
@export var part_images: Array[Image]
@export var part_offsets: PackedVector3Array
## The figure by body frame (a head-frame command switches it): at each frame
## that has a body, [Array[Image], PackedVector3Array]; else empty.
@export var part_frames: Array
## Its mood is shown while the player faces it (Gaya).
@export var shows_mood := false
## 3D model in tile units centred on the thing, if the original draws one.
@export var model: LevelSurface
## Parts of the model drawn with another tile or frame (a shackle's chains, a lever's handle).
@export var model_frames: Array[LevelSurface] = []
## Sprite quads whose texture moves (insects crawling on a wall), in the
## thing's model space (x out from its facing side, y to its left, z up).
@export var texture_patches: Array[LevelSurface] = []
## The overlay's offset from the thing in tiles: x out from the facing side, y to its left.
@export var overlay_offset := Vector2.ZERO
## Height for things that have one (extended records); -1 when absent.
@export var height: int = -1
@export var flags: int
## A lever's off and on pictures; empty otherwise.
@export var switch_images: Array[Image]
## A model lever's off and on `model_frames` (each an Array[LevelSurface]); empty otherwise.
@export var switch_parts: Array = []
## Hidden until a script shows it.
@export var starts_hidden := false
## GridDir the thing faces, or -1 when the level gives none.
@export var facing: int = -1
## Blocks movement although its category does not (an undefined thing marked
## solid by its level).
@export var solid := false
## Starting combat stats for monsters, when known.
@export var stats: CombatStats
## For items and food: Inventory key (LevelData.item_key of subtype and
## index), else -1. `long_name`: the name a pickup shows ("Health Potion").
@export var item_key := -1
@export var long_name: String
## What a disguised monster passes for until it wakes ("Treasure Chest" for
## a mimic); empty for the rest.
@export var disguise_name: String
## Coins carried by a dropped pile (0 = read the tile's loot entries).
@export var amount := 0


static func make(
	at: Vector2,
	thing_kind: int,
	thing_flags: int,
	thing_height: int = -1,
	thing_sprite: int = -1,
) -> LevelThing:
	var thing := LevelThing.new()
	thing.position = at
	thing.kind = thing_kind
	thing.sprite = thing_kind if thing_sprite < 0 else thing_sprite
	thing.flags = thing_flags
	thing.height = thing_height
	return thing


## The tile this thing occupies, or (-1, -1) when it is not at a tile centre
## (wall-mounted or free-standing off the grid).
func occupied_tile() -> Vector2i:
	var fraction := position - position.floor()
	if fraction != Vector2(0.5, 0.5):
		return Vector2i(-1, -1)
	return Vector2i(position.floor())
