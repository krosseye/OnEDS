extends GutTest
## Enforces docs/architecture.md. The first test checks the real project;
## the rest check the checker, using made-up scripts.

const LayerRules := preload("res://test/architecture/layer_rules.gd")

var rules: LayerRules


func before_each() -> void:
	rules = LayerRules.new()


func test_project_respects_layer_rules() -> void:
	var problems := rules.scan_project()
	assert_eq(problems.size(), 0, "Layer violations:\n" + "\n".join(problems))


func _check(path: String, source: String, classes: Dictionary = { }) -> PackedStringArray:
	return rules.check(path, source, classes)


func test_engine_may_not_preload_presentation() -> void:
	var problems := _check(
		"res://engine/world/world.gd",
		"extends RefCounted\nconst V := preload(\"res://presentation/view.gd\")\n",
	)
	assert_eq(problems.size(), 1)


func test_engine_may_preload_engine() -> void:
	assert_eq(
		_check(
			"res://engine/world/world.gd",
			"extends RefCounted\nconst G := preload(\"res://engine/world/grid.gd\")\n",
		).size(),
		0,
	)


func test_importers_may_use_engine_content_only() -> void:
	assert_eq(
		_check(
			"res://importers/orcs_elves/ds.gd",
			"extends RefCounted\nconst L := preload(\"res://engine/content/level.gd\")\n",
		).size(),
		0,
	)
	assert_eq(
		_check(
			"res://importers/orcs_elves/ds.gd",
			"extends RefCounted\nconst W := preload(\"res://engine/world/world.gd\")\n",
		).size(),
		1,
	)


func test_games_may_not_use_importers_by_class_name() -> void:
	var classes := { "Lz10": "res://importers/formats/lz10.gd" }
	var problems := _check(
		"res://games/orcs_elves/wand.gd",
		"extends RefCounted\nfunc f() -> void:\n\tLz10.decompress(PackedByteArray())\n",
		classes,
	)
	assert_eq(problems.size(), 1)


func test_class_names_in_comments_and_strings_are_ignored() -> void:
	var classes := { "Lz10": "res://importers/formats/lz10.gd" }
	var problems := _check(
		"res://games/orcs_elves/wand.gd",
		"extends RefCounted\n# Lz10 is mentioned here\nvar s := \"Lz10\"\n",
		classes,
	)
	assert_eq(problems.size(), 0)


func test_presentation_and_app_scripts_have_no_class_name() -> void:
	assert_eq(_check("res://presentation/panels/p.gd", "class_name P\nextends Control\n").size(), 1)
	assert_eq(_check("res://app/a.gd", "class_name A\nextends RefCounted\n").size(), 1)
	assert_eq(_check("res://engine/world/w.gd", "class_name W\nextends RefCounted\n").size(), 0)


func test_pure_layers_may_not_extend_nodes() -> void:
	assert_eq(_check("res://engine/world/world.gd", "extends Node3D\n").size(), 1)
	assert_eq(_check("res://games/orcs_elves/x.gd", "extends Node\n").size(), 1)
	assert_eq(_check("res://engine/content/level.gd", "extends Resource\n").size(), 0)


func test_pure_layers_may_not_do_io_or_use_global_rng() -> void:
	assert_gt(
		_check("res://engine/a.gd", "extends RefCounted\nvar f := FileAccess.open(\"x\", FileAccess.READ)\n").size(),
		0,
	)
	assert_eq(_check("res://engine/a.gd", "extends RefCounted\nvar n := randi()\n").size(), 1)
	assert_eq(
		_check(
			"res://engine/a.gd",
			"extends RefCounted\nvar rng := RandomNumberGenerator.new()\nvar n := rng.randi()\n",
		).size(),
		0,
	)


func test_presentation_may_use_engine_and_games_but_not_importers() -> void:
	assert_eq(
		_check(
			"res://presentation/v.gd",
			"extends Node3D\nconst W := preload(\"res://engine/world/world.gd\")\n"
			+ "const G := preload(\"res://games/orcs_elves/rules.gd\")\n",
		).size(),
		0,
	)
	assert_eq(
		_check(
			"res://presentation/v.gd",
			"extends Node3D\n" + "const I := preload(\"res://importers/formats/lz10.gd\")\n",
		).size(),
		1,
	)


func test_app_may_use_anything() -> void:
	assert_eq(
		_check(
			"res://app/main.gd",
			"extends Node\nconst I := preload(\"res://importers/formats/lz10.gd\")\n"
			+ "const A := preload(\"res://addons/x.gd\")\n",
		).size(),
		0,
	)


func test_seam_1_engine_must_not_mention_presentation() -> void:
	assert_eq(rules.check_seams("res://engine/world/w.gd", "extends RefCounted\nvar dialogue_panel := 0\n").size(), 1)
	assert_eq(
		rules
		.check_seams("res://engine/world/w.gd", "extends RefCounted\n# a comment about the screen\n"
		+ "var x := \"layout\"\n")
		.size(),
		0,
		"comments and strings are ignored",
	)
	assert_eq(rules.check_seams("res://presentation/x.gd", "extends Node\nvar panel := 0\n").size(), 0)


func test_seam_2_only_the_clock_advances_time() -> void:
	assert_eq(
		rules.check_seams("res://presentation/session/s.gd", "extends Node\nfunc f(w):\n\tw.advance(16)\n").size(),
		1,
	)
	assert_eq(
		rules
		.check_seams("res://engine/world/world_clock.gd", "extends RefCounted\nfunc f(w):\n\tw.advance(16)\n")
		.size(),
		0,
	)


func test_seam_3_only_layouts_load_panels() -> void:
	var source := "extends Node\nconst P := preload(\"res://presentation/panels/p.gd\")\n"
	assert_eq(rules.check_seams("res://presentation/session/s.gd", source).size(), 1)
	assert_eq(rules.check_seams("res://presentation/layouts/l.gd", source).size(), 0)
