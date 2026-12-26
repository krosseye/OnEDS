extends RefCounted
## Checks that project scripts respect the layer rules in docs/architecture.md.
##
## Pure functions over (path, source) pairs so the checker itself can be unit
## tested with made-up scripts. `scan_project()` applies it to the real tree.

## Which top-level folders (or sub-folders) each layer may depend on.
## A path is allowed when it starts with one of the prefixes. "*" allows all.
const ALLOWED: Dictionary[String, PackedStringArray] = {
	"app": ["*"],
	"presentation": ["presentation/", "games/", "engine/"],
	"games": ["games/", "engine/"],
	"importers": ["importers/", "engine/content/"],
	"engine": ["engine/"],
}

## Layers that must stay pure: no nodes, no I/O, no global state, no global RNG.
const PURE_LAYERS: PackedStringArray = ["engine", "games"]

## Layers whose scripts are reached by preload, never by class_name.
const PRELOAD_LAYERS: PackedStringArray = ["presentation", "app"]

const FORBIDDEN_IN_PURE: Dictionary[String, String] = {
	"\\bFileAccess\\b": "file I/O",
	"\\bDirAccess\\b": "file I/O",
	"\\bResourceLoader\\b": "resource loading",
	"\\bResourceSaver\\b": "resource saving",
	"\\bOS\\.": "OS access",
	"\\bTime\\.": "wall-clock time",
	"\\bget_tree\\s*\\(": "scene tree access",
	"\\bEngine\\.get_main_loop\\b": "scene tree access",
	# gdlint-ignore-next-line max-line-length
	"(?<![\\.\\w])(randi|randf|randi_range|randf_range|randomize|seed)\\s*\\(": "global RNG (inject a RandomNumberGenerator)",
}

const SCANNED_ROOTS: PackedStringArray = ["app", "presentation", "games", "engine", "importers"]

var _path_ref := RegEx.create_from_string("(?:preload|load|extends)\\s*\\(?\\s*\"(res://[^\"]+)\"")
var _extends_native := RegEx.create_from_string("(?m)^extends\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*$")
var _class_name := RegEx.create_from_string("(?m)^class_name\\s+([A-Za-z_][A-Za-z0-9_]*)")


## Returns "layer" for res://layer/..., or "" for paths outside the layers.
static func layer_of(path: String) -> String:
	var rel := path.trim_prefix("res://")
	var top := rel.get_slice("/", 0)
	return top if top in SCANNED_ROOTS else ""


static func is_allowed(from_layer: String, target_path: String) -> bool:
	var rel := target_path.trim_prefix("res://")
	for prefix: String in ALLOWED.get(from_layer, PackedStringArray()):
		if prefix == "*" or rel.begins_with(prefix):
			return true
	return false


## Removes comments and string literals so identifier checks see code only.
static func strip_code(source: String) -> String:
	var out := PackedStringArray()
	for line in source.split("\n"):
		var kept := ""
		var quote := ""
		var i := 0
		while i < line.length():
			var c := line[i]
			if quote.is_empty():
				if c == "#":
					break
				if c == "\"" or c == "'":
					quote = c
					kept += " "
				else:
					kept += c
			else:
				if c == "\\":
					i += 1
				elif c == quote:
					quote = ""
				kept += " "
			i += 1
		out.append(kept)
	return "\n".join(out)


## Maps class_name -> declaring script path, from (path -> source) pairs.
func class_map(sources: Dictionary[String, String]) -> Dictionary:
	var map := { }
	for path: String in sources:
		var m := _class_name.search(sources[path])
		if m:
			map[m.get_string(1)] = path
	return map


## Returns human-readable violations for one script.
func check(path: String, source: String, classes: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	var layer := layer_of(path)
	if layer.is_empty():
		return problems
	var code := strip_code(source)

	for m in _path_ref.search_all(source):
		var target := m.get_string(1)
		if not is_allowed(layer, target):
			problems.append("%s: %s may not depend on %s" % [path, layer, target])

	var own := _class_name.search(source)
	var own_name := own.get_string(1) if own else ""
	if own and layer in PRELOAD_LAYERS:
		problems.append("%s: %s scripts are preloaded, not named (class_name %s)" % [path, layer, own_name])
	for name: String in classes:
		if name == own_name:
			continue
		var target: String = classes[name]
		if is_allowed(layer, target):
			continue
		if RegEx.create_from_string("\\b%s\\b" % name).search(code):
			problems.append("%s: %s may not use class %s (%s)" % [path, layer, name, target])

	if layer in PURE_LAYERS:
		var base := _extends_native.search(source)
		if base and ClassDB.class_exists(base.get_string(1)) \
				and (base.get_string(1) == "Node" or ClassDB.is_parent_class(base.get_string(1), "Node")):
			problems.append(
				"%s: %s scripts must not extend %s (no nodes in pure layers)" % [path, layer, base.get_string(1)]
			)
		for pattern: String in FORBIDDEN_IN_PURE:
			if RegEx.create_from_string(pattern).search(code):
				problems.append("%s: %s scripts must not use %s" % [path, layer, FORBIDDEN_IN_PURE[pattern]])
		for autoload in _autoload_names():
			if RegEx.create_from_string("\\b%s\\b" % autoload).search(code):
				problems.append("%s: %s scripts must not use autoload %s" % [path, layer, autoload])

	return problems


## Collects every .gd file under the project (path -> source).
func project_sources() -> Dictionary[String, String]:
	var sources: Dictionary[String, String] = { }
	_collect("res://", sources)
	return sources


func scan_project() -> PackedStringArray:
	var sources := project_sources()
	var classes := class_map(sources)
	var problems := PackedStringArray()
	for path: String in sources:
		problems.append_array(check(path, sources[path], classes))
		problems.append_array(check_seams(path, sources[path]))
	return problems


## Seams from docs/goals.md that a pattern can check.
## 1. engine/ and games/ never mention screens, panels, layouts or themes.
## 2. Only the world clock and replays advance world time.
## 3. Only layouts create or load panels.
const PRESENTATION_WORDS := "(?i)\\b\\w*(screen|panel|layout|theme|viewport)\\w*\\b"
const TIME_ADVANCERS: PackedStringArray = [
	"res://engine/world/world_clock.gd",
	"res://engine/world/replay.gd",
	"res://engine/world/grid_world.gd",
]


func check_seams(path: String, source: String) -> PackedStringArray:
	var problems := PackedStringArray()
	var layer := layer_of(path)
	if layer.is_empty():
		return problems
	var code := strip_code(source)
	if layer in PURE_LAYERS:
		var m := RegEx.create_from_string(PRESENTATION_WORDS).search(code)
		if m:
			problems.append("%s: %s code mentions presentation (\"%s\"), goals seam 1" % [path, layer, m.get_string()])
	if path not in TIME_ADVANCERS and RegEx.create_from_string("\\.advance\\s*\\(").search(code):
		problems.append("%s: only the world clock advances world time, goals seam 2" % path)
	if source.contains("res://presentation/panels/") and not path.begins_with("res://presentation/layouts/"):
		problems.append("%s: only layouts may load panels, goals seam 3" % path)
	return problems


func _collect(dir_path: String, sources: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		if sub.begins_with("."):
			continue
		_collect(dir_path.path_join(sub), sources)
	for file in dir.get_files():
		if file.ends_with(".gd"):
			var path := dir_path.path_join(file)
			sources[path] = FileAccess.get_file_as_string(path)


func _autoload_names() -> PackedStringArray:
	var names := PackedStringArray()
	for prop in ProjectSettings.get_property_list():
		var key: String = prop["name"]
		if key.begins_with("autoload/"):
			names.append(key.trim_prefix("autoload/"))
	return names
