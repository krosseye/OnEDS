extends RefCounted
## The player's settings: what each one is, its category, default and range,
## stored in a ConfigFile and applied to the window and the audio buses. The
## settings screen gets `categories()` and `values()` and reports changes back;
## it never touches this file.

const SoundPlayer := preload("res://presentation/audio/sound_player.gd")

## Each category: a title and its items. An item is a toggle (`on`/`off`), a
## percentage slider (0–100) or a choice (`options`: [[value, shown], ...],
## filled in by categories()); `section`/`key` name it in the file.
const CATEGORIES := [
	# msgid
	# First, so the settings screen opens on it; left out when the ROM has one language.
	{
		"title": "Language",
		# gdlint-ignore-next-line max-line-length
		"items": [{ "section": "text", "key": "language", "label": "Language", "kind": "choice", "default": "English" }],
	},
	{
		"title": "Audio",
		"items": [
			{ "section": "audio", "key": "master", "label": "Master volume", "kind": "percent", "default": 100 },
			{ "section": "audio", "key": "music", "label": "Music", "kind": "percent", "default": 100 },
			{ "section": "audio", "key": "effects", "label": "Sound effects", "kind": "percent", "default": 100 },
			{ "section": "audio", "key": "ambience", "label": "Ambience", "kind": "percent", "default": 100 },
		],
	},
	{
		"title": "Display",
		"items": [
			{ "section": "display", "key": "fullscreen", "label": "Full screen", "kind": "toggle", "default": false },
			{ "section": "display", "key": "vsync", "label": "Vertical sync", "kind": "toggle", "default": true },
			# The original has no corner map; the port's, on by default.
			{ "section": "display", "key": "minimap", "label": "Corner map", "kind": "toggle", "default": true },
			# The original names anything in sight; the port, by default, only monsters far off.
			{
				"section": "display",
				"key": "far_labels",
				"label": "Name distant objects",
				"kind": "toggle",
				"default": false,
			},
		],
	},
	{
		"title": "Accessibility",
		"items": [
			{
				"section": "accessibility",
				"key": "screen_shake",
				"label": "Screen shake",
				"kind": "toggle",
				"default": true,
			},
			# Off: dialogue lines appear whole; on, they print as in the original.
			{
				"section": "accessibility",
				"key": "print_text",
				"label": "Print text gradually",
				"kind": "toggle",
				"default": true,
			},
			# Off: the ghosts' lines stay still; on, they wobble as in the original.
			{
				"section": "accessibility",
				"key": "text_wobble",
				"label": "Ghostly text wobble",
				"kind": "toggle",
				"default": true,
			},
		],
	},
]
## Each DS string folder -> the locale of the port's own text (tr()), in the order offered.
const LANGUAGES := { "English": "en", "French": "fr", "German": "de", "Italian": "it", "Spanish": "es", "Dutch": "nl" }
## Each language as its speakers write it; never translated.
const LANGUAGE_NAMES := {
	"English": "English",
	"French": "Français",
	"German": "Deutsch",
	"Italian": "Italiano",
	"Spanish": "Español",
	"Dutch": "Nederlands",
}
## Audio setting key -> the bus it sets.
const BUSES := {
	"master": &"Master",
	"music": SoundPlayer.MUSIC_BUS,
	"effects": SoundPlayer.EFFECTS_BUS,
	"ambience": SoundPlayer.AMBIENCE_BUS,
}

var path: String
var _file := ConfigFile.new()


func _init(file_path: String) -> void:
	path = file_path
	_file.load(path) # missing on first run: starts empty


## What the settings screen shows; `languages` (from offered()) fill the Language row.
func categories(languages := PackedStringArray()) -> Array:
	var shown: Array = CATEGORIES.duplicate(true)
	if languages.size() < 2:
		shown.remove_at(0) # Language
	else:
		shown[0].items[0]["options"] = language_options(languages)
	return shown


## [[language, its own name], ...] for a choice of `languages`.
static func language_options(languages: PackedStringArray) -> Array:
	return Array(languages).map(
		func(name: String) -> Array:
			return [name, LANGUAGE_NAMES[name]],
	)


## The language to suggest first: the system's when offered, else English, else the first.
static func preferred(languages: PackedStringArray, system_language := OS.get_locale_language()) -> String:
	for name in languages:
		if LANGUAGES[name] == system_language:
			return name
	return "English" if languages.has("English") or languages.is_empty() else languages[0]


## The known languages among a ROM's string folders, in LANGUAGES order.
static func offered(folders: PackedStringArray) -> PackedStringArray:
	return PackedStringArray(
		LANGUAGES.keys().filter(
			func(name: String) -> bool:
				return folders.has(name),
		)
	)


## "section/key" -> current value, for every item.
func values() -> Dictionary:
	var found := { }
	for category: Dictionary in CATEGORIES:
		for item: Dictionary in category.items:
			var section: String = item.section
			var key: String = item.key
			found["%s/%s" % [section, key]] = get_value(section, key)
	return found


func get_value(section: String, key: String) -> Variant:
	return _file.get_value(section, key, _default(section, key))


## Stores a change (clamped to its range) and saves the file.
func set_value(section: String, key: String, value: Variant) -> void:
	var item := _item(section, key)
	if not item.is_empty() and item.kind == "percent":
		var percent: int = value
		value = clampi(percent, 0, 100)
	_file.set_value(section, key, value)
	_file.save(path)


## False until the player has chosen a language (first run).
func has_language() -> bool:
	return _file.has_section_key("text", "language")


## The DS string folder to read game text from; English when unset or unknown.
func language() -> String:
	var name: String = _file.get_value("text", "language", "English")
	return name if LANGUAGES.has(name) else "English"


## Applies what takes effect outside the game screen: the text locale, bus volumes and the window.
func apply() -> void:
	TranslationServer.set_locale(LANGUAGES[language()])
	SoundPlayer.ensure_buses()
	for key: String in BUSES:
		var bus_name: StringName = BUSES[key]
		var bus := AudioServer.get_bus_index(bus_name)
		var percent: int = get_value("audio", key)
		AudioServer.set_bus_volume_db(bus, linear_to_db(percent / 100.0))
		AudioServer.set_bus_mute(bus, percent == 0)
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_WINDOWED
	if get_value("display", "fullscreen"):
		mode = DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if get_value("display", "vsync") else DisplayServer.VSYNC_DISABLED
	)


## The file itself, for its other sections (the ROM path).
func raw() -> ConfigFile:
	return _file


static func _item(section: String, key: String) -> Dictionary:
	for category: Dictionary in CATEGORIES:
		for item: Dictionary in category.items:
			if item.section == section and item.key == key:
				return item
	return { }


static func _default(section: String, key: String) -> Variant:
	var item := _item(section, key)
	return item.get("default")
