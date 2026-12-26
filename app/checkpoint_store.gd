extends RefCounted
## The port's save slots. Files are values only and scoped to the loaded ROM.

const SLOT_COUNT := 3
## The layout's version. A new field needs no bump: loaders keep the fresh
## object's default for a missing key. Bump only when old values would be
## misread (a renamed field, a changed type or meaning, or the importer numbering
## things, tiles or drop templates differently); older files then fail.
const VERSION := 1
const HEADER_SIZE := 36 # version and SHA-256
const MAX_BYTES := 8 * 1024 * 1024

var _directory: String


func _init(directory: String) -> void:
	_directory = directory


static func digest(data: PackedByteArray) -> PackedByteArray:
	var hasher := HashingContext.new()
	hasher.start(HashingContext.HASH_SHA256)
	hasher.update(data)
	return hasher.finish()


func _path(slot: int) -> String:
	return _directory.path_join("slot-%d.save" % (slot + 1))


## Whether the slot holds a file, readable or not.
func has_file(slot: int) -> bool:
	return slot >= 0 and slot < SLOT_COUNT and FileAccess.file_exists(_path(slot))


func read_slot(slot: int) -> Dictionary:
	if slot < 0 or slot >= SLOT_COUNT:
		return { }
	var file := FileAccess.open(_path(slot), FileAccess.READ)
	if file == null or file.get_length() <= HEADER_SIZE or file.get_length() > MAX_BYTES:
		return { }
	if file.get_32() != VERSION:
		return { }
	var checksum := file.get_buffer(HEADER_SIZE - 4)
	var bytes := file.get_buffer(file.get_length() - HEADER_SIZE)
	if bytes.is_empty() or digest(bytes) != checksum:
		return { }
	var data: Variant = bytes_to_var(bytes)
	return data if data is Dictionary else { }


## The slot's checkpoint, or {} when it is missing, damaged or not shaped like one.
func read_checkpoint(slot: int) -> Dictionary:
	var saved := read_slot(slot)
	return saved if is_checkpoint(saved) else { }


## Whether `saved` has a checkpoint's fields with their types and ranges, its
## visits and entry record included. The player, inventory and level progress
## inside are checked when they are rebuilt.
static func is_checkpoint(saved: Dictionary) -> bool:
	if not (
		saved.get("map") is String and saved.get("tile") is Vector2i and saved.get("facing") is int
		and saved.get("seed") is int and saved.get("difficulty") is int
		and saved.get("saved_at") is int and saved.get("player") is Dictionary
		and saved.get("inventory") is Dictionary and saved.get("visits") is Dictionary
	):
		return false
	var tile: Vector2i = saved.tile
	var facing: int = saved.facing
	if not (
		saved.map in DsLevelImporter.LEVELS and LevelData.in_bounds(tile)
		and facing >= 0 and facing < 4 and saved.difficulty in [0, 1, 2]
	):
		return false
	var visits: Dictionary = saved.visits
	for id: Variant in visits:
		if not (id is String and id in DsLevelImporter.LEVELS and visits[id] is Dictionary):
			return false
	if not saved.has("entry"):
		return true # a portal save enters where it resumes
	if not saved.entry is Dictionary:
		return false
	var entry: Dictionary = saved.entry
	return (
		entry.get("tile") is Vector2i and entry.get("facing") is int and entry.get("player") is Dictionary
		and entry.get("inventory") is Dictionary and entry.get("progress") is Dictionary
	)


func write_slot(slot: int, data: Dictionary) -> Error:
	if slot < 0 or slot >= SLOT_COUNT:
		return ERR_INVALID_PARAMETER
	var bytes := var_to_bytes(data)
	if bytes.is_empty() or bytes.size() + HEADER_SIZE > MAX_BYTES:
		return ERR_INVALID_DATA
	var result := DirAccess.make_dir_recursive_absolute(_directory)
	if result != OK:
		return result
	var path := _path(slot)
	var temporary := "%s.%d.tmp" % [path, OS.get_process_id()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_32(VERSION)
	file.store_buffer(digest(bytes))
	file.store_buffer(bytes)
	file.flush()
	result = file.get_error()
	file.close()
	if result == OK:
		result = DirAccess.rename_absolute(temporary, path)
	if result != OK:
		DirAccess.remove_absolute(temporary)
	return result
