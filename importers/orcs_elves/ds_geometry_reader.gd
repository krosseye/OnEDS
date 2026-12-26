class_name DsGeometryReader
extends RefCounted
## Converts a decompressed DS level geometry file into LevelSurface resources.
## Implements docs/formats/ds-geometry.md.

const TRANSPARENT_ZERO_BIT := 1 << 29


## Returns DecodeResult whose value is Array[LevelSurface], one per tile number
## (merged across chunks). `block_faces` are movable blocks' walls (x1, y1,
## x2, y2 in tiles): quads lying on one go to a separate front-only surface of
## their tile, so they are hidden behind the block until it moves.
static func read(bytes: PackedByteArray, bank: DsTextureBank, block_faces := PackedVector4Array()) -> DecodeResult:
	var by_tile: Dictionary[int, LevelSurface] = { } # key: tile, or -1 - tile for front-only
	var pos := 0
	while pos + 12 <= bytes.size():
		var header := bytes.decode_u32(pos)
		var size := bytes.decode_u32(pos + 4)
		var count := bytes.decode_u32(pos + 8)
		if header != 12 + 12 * count or pos + header + size > bytes.size():
			return DecodeResult.failure("geometry: bad chunk header at %d" % pos)
		var list_start := pos + header
		var slots: Dictionary[int, int] = { }
		var tiles: Array[int] = []
		var transparent: Array[bool] = []
		for i in count:
			var at := pos + 12 + 12 * i
			var image_word := list_start + bytes.decode_u32(at)
			slots[image_word] = i
			tiles.append(bytes.decode_u32(at + 8))
			transparent.append((bytes.decode_u32(image_word) & TRANSPARENT_ZERO_BIT) != 0)
		var decoded := GxDisplayList.decode(bytes, list_start, list_start + size, slots)
		if not decoded.ok:
			return decoded
		var batches: Dictionary = decoded.value
		for slot: int in batches:
			if slot < 0:
				continue
			var batch: GxDisplayList.Batch = batches[slot]
			_append(by_tile, tiles[slot], transparent[slot], batch, bank, block_faces)
		pos += header + size
	var surfaces: Array[LevelSurface] = []
	for surface: LevelSurface in by_tile.values():
		if not surface.positions.is_empty():
			surfaces.append(surface)
	return DecodeResult.success_value(surfaces)


static func _append(
	by_tile: Dictionary[int, LevelSurface],
	tile: int,
	transparent_zero: bool,
	batch: GxDisplayList.Batch,
	bank: DsTextureBank,
	block_faces: PackedVector4Array,
) -> void:
	var size := Vector2(bank.allocated_size(tile))
	for k in range(0, batch.positions.size(), 6): # one quad: corners 0, 1, 2, 0, 2, 3
		var front_only := _on_block_face(batch.positions, k, block_faces)
		var key := -1 - tile if front_only else tile
		if not by_tile.has(key):
			var surface := LevelSurface.new()
			surface.tile = tile
			surface.image = bank.image_for_tile(tile, 0, transparent_zero)
			surface.front_only = front_only
			by_tile[key] = surface
		var target: LevelSurface = by_tile[key]
		for i in range(k, k + 6):
			target.positions.append(batch.positions[i])
			target.colors.append(batch.colors[i])
			target.uvs.append(batch.texels[i] / size)
		target.opacity = minf(target.opacity, batch.min_alpha)


## Whether the quad at `k` lies on a block face's segment.
static func _on_block_face(positions: PackedVector3Array, k: int, block_faces: PackedVector4Array) -> bool:
	var corners := [positions[k], positions[k + 1], positions[k + 2], positions[k + 5]]
	for face in block_faces:
		var a := Vector2(face.x, face.y)
		var b := Vector2(face.z, face.w)
		var on := true
		for c: Vector3 in corners:
			var p := Vector2(c.x, c.y)
			if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) > 0.02:
				on = false
				break
		if on:
			return true
	return false
