extends GutTest
## GameSettings: what each setting is, its storage and how it applies.

const PATH := "user://test_settings.cfg"
const GameSettings := preload("res://app/game_settings.gd")
const ShopPanel := preload("res://presentation/panels/shop_panel.gd")
const GameText := preload("res://presentation/text/game_text.gd")
const PotionPanel := preload("res://presentation/panels/potion_panel.gd")


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_every_setting_has_a_category_and_starts_at_its_default() -> void:
	var settings := GameSettings.new(PATH)
	assert_eq(
		settings.categories().map(
			func(c: Dictionary) -> String:
				return c.title,
		),
		["Audio", "Display", "Accessibility"],
	)
	var values := settings.values()
	assert_eq(
		[
			values["audio/master"],
			values["display/fullscreen"],
			values["accessibility/screen_shake"],
			values["accessibility/text_wobble"],
		],
		[100, false, true, true],
	)


func test_changes_are_clamped_saved_and_read_back() -> void:
	var settings := GameSettings.new(PATH)
	settings.set_value("audio", "music", 140)
	settings.set_value("display", "vsync", false)
	var again := GameSettings.new(PATH)
	assert_eq([again.get_value("audio", "music"), again.get_value("display", "vsync")], [100, false])


func test_the_rom_path_shares_the_file() -> void:
	var settings := GameSettings.new(PATH)
	settings.raw().set_value("rom", "path", "x.nds")
	settings.set_value("audio", "effects", 40)
	assert_eq(GameSettings.new(PATH).raw().get_value("rom", "path", ""), "x.nds")


func test_the_roms_known_languages_are_offered_in_a_fixed_order() -> void:
	var offered := GameSettings.offered(PackedStringArray(["Spanish", "English", "Klingon", "French"]))
	assert_eq(offered, PackedStringArray(["English", "French", "Spanish"]))
	var settings := GameSettings.new(PATH)
	assert_eq(settings.categories(offered)[0].title, "Language", "first")
	assert_eq(
		settings.categories(offered)[0].items[0].options,
		[["English", "English"], ["French", "Français"], ["Spanish", "Español"]],
	)
	assert_eq(settings.categories(PackedStringArray(["English"]))[0].title, "Audio", "no row for one language")


func test_the_systems_language_is_suggested_first() -> void:
	var offered := PackedStringArray(["English", "French", "German"])
	assert_eq(GameSettings.preferred(offered, "de"), "German")
	assert_eq(GameSettings.preferred(offered, "ja"), "English")
	assert_eq(GameSettings.preferred(PackedStringArray(["French", "German"]), "ja"), "French")


func test_the_language_counts_as_chosen_once_stored() -> void:
	var settings := GameSettings.new(PATH)
	assert_false(settings.has_language())
	settings.set_value("text", "language", "German")
	assert_true(GameSettings.new(PATH).has_language())
	assert_eq(GameSettings.new(PATH).language(), "German")


func test_language_picks_the_locale_and_the_ports_own_text_follows() -> void:
	var settings := GameSettings.new(PATH)
	assert_eq(settings.language(), "English", "unset")
	settings.raw().set_value("text", "language", "Klingon")
	assert_eq(settings.language(), "English", "unknown")
	settings.raw().set_value("text", "language", "French")
	settings.apply()
	assert_eq(TranslationServer.get_locale(), "fr")
	var french := Translation.new()
	french.locale = "fr"
	french.add_plural_message("%d gold", PackedStringArray(["%d pièce d'or", "%d pièces d'or"]))
	french.add_message("Help", "Aide")
	french.add_message("Open", "Ouvrir", &"inventory")
	TranslationServer.add_translation(french)
	assert_eq(ShopPanel.price_text(5, OeShop.Status.AVAILABLE), "5 pièces d'or", "static code, plural")
	assert_eq(ShopPanel.price_text(1, OeShop.Status.AVAILABLE), "1 pièce d'or", "singular by the locale's rule")
	assert_eq(GameText.menu(PackedStringArray(), 19, "Help"), "Aide", "a missing ROM row's fallback")
	assert_eq(GameText.menu(PackedStringArray(["Help!"]), 0, "Help"), "Help!", "ROM text is never translated")
	assert_eq(PotionPanel.use_verb(OeCombatRules.QUEST_LOG_ENTRY), "Ouvrir", "with its context")
	assert_eq(TranslationServer.translate("Open"), "Open", "the same word elsewhere is another message")
	TranslationServer.remove_translation(french)
	TranslationServer.set_locale("en")


func test_volumes_set_their_buses() -> void:
	var settings := GameSettings.new(PATH)
	settings.set_value("audio", "ambience", 50)
	settings.set_value("audio", "effects", 0)
	settings.apply()
	var ambience := AudioServer.get_bus_index(&"Ambience")
	var effects := AudioServer.get_bus_index(&"Effects")
	assert_almost_eq(AudioServer.get_bus_volume_db(ambience), linear_to_db(0.5), 0.01)
	assert_true(AudioServer.is_bus_mute(effects), "0% mutes")
	settings.set_value("audio", "ambience", 100)
	settings.set_value("audio", "effects", 100)
	settings.apply()
