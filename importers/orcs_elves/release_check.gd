class_name ReleaseCheck
extends RefCounted
## Recognises the player's DS image by its contents.
## Implements docs/formats/release-identity.md.

enum Status {
	KNOWN,
	PARTIAL,
	UNKNOWN,
}

const KNOWN_RELEASES := "res://importers/orcs_elves/known_releases.json"
const REGIONS := { "P": "Europe", "E": "USA", "J": "Japan" }
## ARM9 hashes whose payload matches another's outside the secure area and calls into it:
## every table address is the same, so the readers key on the listed hash.
const ARM9_SAME_LAYOUT: Dictionary[String, String] = {
	# ds-usa-r0 -> ds-eur-r0
	# gdlint-ignore-next-line max-line-length
	"b0a8f746aee95838416511f36d0a5d90e464cc03bc4c2303e6d217966ed2c6a0": "8e29f3bc68f1a8c002e2b5d767bbf626b71a20520057cf30f9477ad75feceea7",
}


## The result of identify().
class Identification:
	var status: Status = Status.UNKNOWN
	## The matching (or closest) known release, as stored in known_releases.json; empty if none.
	var release: Dictionary = { }
	## Manifest entries that differ from, are missing from, or are extra to the closest release.
	var differing: PackedStringArray = []
	var release_id: String
	var facts: Dictionary = { }


## Name -> SHA-256 (hex) for ":arm9", ":arm7" and every filesystem file.
static func manifest(fs: NitroFs) -> Dictionary[String, String]:
	var entries: Dictionary[String, String] = { ":arm9": sha256(fs.arm9()), ":arm7": sha256(fs.arm7()) }
	for path in fs.paths():
		entries[path] = sha256(fs.read(path))
	return entries


## SHA-256 of the manifest text: "<hash>  <name>\n" lines sorted by name.
static func release_id(entries: Dictionary[String, String]) -> String:
	var names := PackedStringArray(entries.keys())
	names.sort()
	var text := ""
	for name in names:
		text += "%s  %s\n" % [entries[name], name]
	return sha256(text.to_utf8_buffer())


## The ARM9 hash the address tables are keyed on: the payload's own, or the release it shares a layout with.
static func arm9_layout(arm9: PackedByteArray) -> String:
	var hash := sha256(arm9)
	return ARM9_SAME_LAYOUT.get(hash, hash)


## Facts from the cartridge header and the filesystem.
static func facts(fs: NitroFs) -> Dictionary:
	var header := fs.header()
	var code := header.slice(0x0C, 0x10).get_string_from_ascii()
	var languages := PackedStringArray()
	for path in fs.paths():
		var parts := path.split("/")
		if parts.size() == 3 and parts[0] == "strings" and not languages.has(parts[1]):
			languages.append(parts[1])
	languages.sort()
	return {
		"title": header.slice(0, 12).get_string_from_ascii(),
		"game_code": code,
		"region": REGIONS.get(code.right(1), code.right(1)),
		"revision": header[0x1E] if header.size() > 0x1E else -1,
		"languages": languages,
	}


static func identify(fs: NitroFs, known: Array) -> Identification:
	var result := Identification.new()
	var entries := manifest(fs)
	result.release_id = release_id(entries)
	result.facts = facts(fs)
	for release: Dictionary in known:
		if release.get("platform") != "nds":
			continue
		if release.get("release_id") == result.release_id:
			result.status = Status.KNOWN
			result.release = release
			return result
		if release.get("game_code") == result.facts["game_code"]:
			result.status = Status.PARTIAL
			result.release = release
			var known_entries: Dictionary = release.get("entries", { })
			result.differing = _differences(entries, known_entries)
	return result


## Known releases from known_releases.json; empty when unreadable.
static func load_known() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(KNOWN_RELEASES))
	if parsed is Dictionary:
		var releases: Dictionary = parsed
		return releases.get("releases", [])
	return []


static func sha256(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		context.update(bytes)
	return context.finish().hex_encode()


static func _differences(mine: Dictionary[String, String], theirs: Dictionary) -> PackedStringArray:
	var names := PackedStringArray()
	for name: String in mine:
		if theirs.get(name, "") != mine[name]:
			names.append(name)
	for name: String in theirs:
		if not mine.has(name):
			names.append(name)
	names.sort()
	return names
