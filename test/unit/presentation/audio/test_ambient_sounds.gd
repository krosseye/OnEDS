extends GutTest
## SoundPlayer's ambient players against the level's sound list.

const SoundPlayer := preload("res://presentation/audio/sound_player.gd")


func _clip(number: int) -> SoundClip:
	var clip := SoundClip.new()
	clip.rate = 8000
	clip.samples.resize(1600)
	if number == 44: # a cage: quiet, four variants, a gap
		clip.volume = 0.0625
		clip.gap_min = 0.5
		clip.gap_max = 0.5
		clip.variants = PackedInt32Array([44, 45])
	elif number == 87:
		clip.volume = 0.125
	return clip


func _player() -> SoundPlayer:
	var player := SoundPlayer.new()
	player.source = _clip
	add_child_autofree(player)
	return player


func test_entries_loop_until_switched_off_and_positional_ones_sit_on_their_tile() -> void:
	var level := LevelData.new()
	level.ambient_sounds.assign([AmbientSound.make(5, Vector2i(-1, -1), 31), AmbientSound.make(6, Vector2i(2, 9), 2)])
	var world := GridWorld.new(level)
	world.set_ambient(1, false, Vector2i.ZERO)
	var player := _player()
	player.start_ambient(world)
	assert_true(player.is_ambient_playing(0))
	assert_false(player.is_ambient_playing(1), "switched off before the level was shown")
	var spatial := player._ambient[1] as AudioStreamPlayer3D
	assert_eq([spatial.position, spatial.max_distance], [Vector3(2.5, 0.5, 9.5), 2.0])
	var wav: AudioStreamWAV = player._ambient[0].get(&"stream")
	assert_eq(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	player.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.AMBIENT_SWITCHED, Vector2i.ZERO, 0, 0), world)
	assert_false(player.is_ambient_playing(0))


func test_things_own_sounds_are_always_on_at_the_things_place() -> void:
	var level := LevelData.new()
	var torch := AmbientSound.make(87, Vector2i(3, 4), 2)
	torch.position = Vector2(4.0, 4.5)
	level.thing_sounds.assign([torch])
	var player := _player()
	player.start_ambient(GridWorld.new(level))
	assert_true(player.is_ambient_playing(-1))
	assert_eq((player._ambient[-1] as AudioStreamPlayer3D).position, Vector3(4.0, 0.5, 4.5))


## Full within the inner radius, silent from the outer, linear in
## squared distance between.
func test_falloff_follows_the_originals_rule() -> void:
	var gains := [[0.0, 0, 2], [1.0, 0, 2], [2.0, 0, 2], [4.0, 0, 2], [1.0, 1, 3], [5.0, 1, 3]].map(
		func(c: Array) -> float:
			var distance: float = c[0]
			var inner: float = c[1]
			var outer: float = c[2]
			return SoundPlayer.falloff(distance, inner, outer),
	)
	assert_eq(gains, [1.0, 0.75, 0.5, 0.0, 1.0, 0.5])


func test_positional_volume_is_the_sounds_own_times_the_falloff() -> void:
	var level := LevelData.new()
	var torch := AmbientSound.make(87, Vector2i(3, 4), 2)
	level.thing_sounds.assign([torch])
	var player := _player()
	player.start_ambient(GridWorld.new(level))
	player.update_ambient(0.0, Vector2(4.5, 4.5))
	assert_almost_eq((player._ambient[-1] as AudioStreamPlayer3D).volume_db, linear_to_db(0.125 * 0.75), 0.01)


func test_a_sound_with_a_gap_waits_before_each_play_and_alternates_variants() -> void:
	var level := LevelData.new()
	level.thing_sounds.assign([AmbientSound.make(44, Vector2i(1, 1), 2)])
	var player := _player()
	player.start_ambient(GridWorld.new(level))
	var voice := player._ambient[-1] as AudioStreamPlayer3D
	assert_true(player.is_ambient_playing(-1), "on, waiting")
	assert_false(voice.playing, "the first play waits for the gap too")
	player.update_ambient(0.4, Vector2(1.5, 1.5))
	assert_false(voice.playing)
	player.update_ambient(0.2, Vector2(1.5, 1.5))
	assert_true(voice.playing)
	var first := voice.stream
	assert_eq((first as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_DISABLED, "played once per gap")
	voice.stop()
	player.update_ambient(0.6, Vector2(1.5, 1.5))
	assert_ne(voice.stream, first, "the other variant")
	player.handle_world_event(
		WorldEvent.scripted(WorldEvent.Kind.AMBIENT_SWITCHED, Vector2i.ZERO, -1, 0),
		GridWorld.new(level),
	)
	assert_false(player.is_ambient_playing(-1))


func test_effects_play_at_their_own_volume() -> void:
	var player := _player()
	player.play(87)
	assert_almost_eq(player._players[0].volume_db, linear_to_db(0.125), 0.01)


func test_a_scripted_track_plays_once_on_the_music_voice() -> void:
	var player := _player()
	player.source = func(number: int) -> SoundClip:
		var clip := _clip(number)
		if number == 141:
			clip.samples.resize(8000 * 2 * 19) # 19 s, like m01's track
		return clip
	player.handle_world_event(WorldEvent.scripted(WorldEvent.Kind.SOUND, Vector2i.ZERO, 141), null)
	assert_true(player._music.playing)
	assert_eq(player._music.bus, SoundPlayer.MUSIC_BUS)
	assert_eq((player._music.stream as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_DISABLED)
	assert_false(
		player._players.any(
			func(voice: AudioStreamPlayer) -> bool:
				return voice.playing,
		)
	)
