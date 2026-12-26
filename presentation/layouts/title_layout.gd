extends CanvasLayer
## Places the modern title menu over the running level backdrop.

signal new_game_chosen
signal continue_chosen
## A setting changed on the settings screen: the app stores and applies it.
signal setting_changed(section: String, key: String, value: Variant)
signal settings_opened
signal settings_closed

const TitlePanel := preload("res://presentation/panels/title_panel.gd")
const SettingsPanel := preload("res://presentation/panels/settings_panel.gd")
const ModernTheme := preload("res://presentation/themes/modern_theme.gd")

var _root := Control.new()
var _title: TitlePanel
var _settings: SettingsPanel
var _version := Label.new()
## The app's setting categories and current values.
var _categories: Array
var _values: Dictionary


func _init(
	theme: Theme = null,
	strings: PackedStringArray = [],
	has_save := false,
	categories: Array = [],
	values: Dictionary = { },
	logo: Texture2D = null,
) -> void:
	_categories = categories
	_values = values.duplicate()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = theme if theme != null else ModernTheme.build()
	add_child(_root)

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.36, 1.0])
	gradient.colors = PackedColorArray(
		[
			_root.get_theme_color(&"solid", &"TitleBackdrop"),
			_root.get_theme_color(&"edge", &"TitleBackdrop"),
			_root.get_theme_color(&"clear", &"TitleBackdrop"),
		]
	)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 512
	texture.height = 1
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)

	_version.text = "v" + str(ProjectSettings.get_setting("application/config/version")) # NO_TRANSLATE
	_version.theme_type_variation = &"VersionText"
	_root.add_child(_version)
	_version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)

	_title = TitlePanel.new(strings, has_save, logo)
	_root.add_child(_title)
	_title.new_game_chosen.connect(new_game_chosen.emit)
	_title.continue_chosen.connect(continue_chosen.emit)
	_title.settings_chosen.connect(open_settings)
	_root.resized.connect(_place_menu)
	_title.minimum_size_changed.connect(_place_menu)
	_place_menu()


func restore() -> void:
	show()
	_title.focus_continue()


## Swaps the title menu for the settings screen, in the same place.
func open_settings() -> void:
	if _settings != null:
		return
	_settings = SettingsPanel.new(_categories, _values)
	_settings.setting_changed.connect(
		func(section: String, key: String, value: Variant) -> void:
			_values["%s/%s" % [section, key]] = value
			setting_changed.emit(section, key, value),
	)
	_settings.closed.connect(close_settings)
	_title.hide()
	_version.hide()
	_root.add_child(_settings)
	_place_menu()
	settings_opened.emit()


func close_settings() -> void:
	if _settings == null:
		return
	_settings.queue_free()
	_settings = null
	_title.show()
	_version.show()
	_title.focus_settings()
	settings_closed.emit()


func is_settings_open() -> bool:
	return _settings != null


func _place_menu() -> void:
	var margin := clampf(_root.size.x * 0.075, 24.0, 104.0)
	_title.size = Vector2(minf(460.0, maxf(0.0, _root.size.x - margin * 2.0)), 0.0)
	_title.position = Vector2(margin, maxf(24.0, (_root.size.y - _title.size.y) / 2.0))
	if _settings != null:
		# Full height less the margins; its list scrolls when the window is short.
		_settings.size = Vector2(minf(520.0, maxf(0.0, _root.size.x - margin * 2.0)), maxf(0.0, _root.size.y - 48.0))
		_settings.position = Vector2(margin, 24.0)
