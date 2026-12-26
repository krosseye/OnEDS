class_name NitroFs
extends RefCounted
## Reads files out of a DS ROM image by path.
## Implements docs/formats/nitrofs.md.

const ROOT_DIR := 0xF000

var _rom: PackedByteArray
## Lower-case path -> Vector2i(start, end).
var _files: Dictionary[String, Vector2i] = { }
var _display_paths: PackedStringArray


## Returns DecodeResult whose value is a NitroFs, or an error.
static func open(rom: PackedByteArray) -> DecodeResult:
	if rom.size() < 0x50:
		return DecodeResult.failure("NitroFS: image too small for a cartridge header")
	var fs := NitroFs.new()
	fs._rom = rom
	var error := fs._read_tables()
	if not error.is_empty():
		return DecodeResult.failure(error)
	return DecodeResult.success_value(fs)


## The cartridge header (first 0x200 bytes, or less for a tiny image).
func header() -> PackedByteArray:
	return _rom.slice(0, mini(0x200, _rom.size()))


## The ARM9 binary as the header places it (offset at 0x20, size at 0x2C).
func arm9() -> PackedByteArray:
	return _binary(0x20, 0x2C)


## The ARM7 binary as the header places it (offset at 0x30, size at 0x3C).
func arm7() -> PackedByteArray:
	return _binary(0x30, 0x3C)


func _binary(offset_at: int, size_at: int) -> PackedByteArray:
	var start := _rom.decode_u32(offset_at)
	var end := start + _rom.decode_u32(size_at)
	if start > _rom.size() or end > _rom.size():
		return PackedByteArray()
	return _rom.slice(start, end)


func paths() -> PackedStringArray:
	return _display_paths


func has_file(path: String) -> bool:
	return _files.has(path.to_lower())


## Returns the file's bytes, or an empty array when absent.
func read(path: String) -> PackedByteArray:
	var span: Vector2i = _files.get(path.to_lower(), Vector2i(-1, -1))
	if span.x < 0:
		return PackedByteArray()
	return _rom.slice(span.x, span.y)


func _read_tables() -> String:
	var fnt := _rom.decode_u32(0x40)
	var fnt_size := _rom.decode_u32(0x44)
	var fat := _rom.decode_u32(0x48)
	var fat_size := _rom.decode_u32(0x4C)
	if fnt + fnt_size > _rom.size() or fat + fat_size > _rom.size() or fnt_size < 8:
		return "NitroFS: name or allocation table lies outside the image"
	var file_count := fat_size / 8
	var dir_count := _rom.decode_u16(fnt + 6)
	var pending: Array[Array] = [[ROOT_DIR, ""]]
	while not pending.is_empty():
		var item: Array = pending.pop_back()
		var dir_id: int = item[0]
		var prefix: String = item[1]
		var entry := fnt + (dir_id - ROOT_DIR) * 8
		if dir_id - ROOT_DIR >= dir_count:
			return "NitroFS: directory id 0x%X out of range" % dir_id
		var pos := fnt + _rom.decode_u32(entry)
		var file_id := _rom.decode_u16(entry + 4)
		while true:
			if pos >= fnt + fnt_size:
				return "NitroFS: entry list runs past the name table"
			var head := _rom[pos]
			pos += 1
			if head == 0:
				break
			var name := _rom.slice(pos, pos + (head & 0x7F)).get_string_from_ascii()
			pos += head & 0x7F
			if head & 0x80:
				pending.append([_rom.decode_u16(pos), prefix + name + "/"])
				pos += 2
				continue
			if file_id >= file_count:
				return "NitroFS: file id %d has no allocation entry" % file_id
			var start := _rom.decode_u32(fat + file_id * 8)
			var end := _rom.decode_u32(fat + file_id * 8 + 4)
			if end < start or end > _rom.size():
				return "NitroFS: file %s lies outside the image" % (prefix + name)
			_files[(prefix + name).to_lower()] = Vector2i(start, end)
			_display_paths.append(prefix + name)
			file_id += 1
	_display_paths.sort()
	return ""
