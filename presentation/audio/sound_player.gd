extends Node
## Plays world SOUND events. Clips come from `source` (a Callable taking a
## sound number and returning a SoundClip or null), which the app provides,
## so presentation never touches importers. A small pool of players lets
## sounds overlap; effects are not positional. The level's ambient sounds
## loop on players of their own.

const VOICES := 8
## Buses the settings set; each sends to Master.
const MUSIC_BUS := &"Music"
const EFFECTS_BUS := &"Effects"
const AMBIENCE_BUS := &"Ambience"
## The DS plays tracks like any sound; in its bank every clip this long is a track
## (15–59 s), every other one 8.4 s or less.
const MUSIC_SECONDS := 10.0

var source: Callable
var _players: Array[AudioStreamPlayer] = []
var _clips: Dictionary[int, SoundClip] = { }
var _streams: Dictionary[int, AudioStreamWAV] = { }
## Sound number -> the variant it played last, so it does not repeat.
var _last_variant: Dictionary[int, int] = { }
var _music: AudioStreamPlayer
## Entry of the level's sound list -> its looping player (2D or 3D); things'
## own sounds use keys -1, -2, ...
var _ambient: Dictionary[int, Node] = { }
var _entries: Dictionary[int, AmbientSound] = { }
## Switched-on ambient players whose sound loops with a gap -> seconds left
## to wait once the current play ends.
var _waits: Dictionary[int, float] = { }


func _ready() -> void:
	ensure_buses()
	_music = AudioStreamPlayer.new()
	_music.bus = MUSIC_BUS
	add_child(_music)
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = EFFECTS_BUS
		add_child(player)
		_players.append(player)


## Adds the music, effects and ambience buses once, each into Master.
static func ensure_buses() -> void:
	for bus_name: StringName in [MUSIC_BUS, EFFECTS_BUS, AMBIENCE_BUS]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, &"Master")


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		update_ambient(delta, Vector2(camera.global_position.x, camera.global_position.z))


func handle_world_event(event: WorldEvent, _world: GridWorld) -> void:
	if event.kind == WorldEvent.Kind.SOUND:
		play(event.value, event.detail == 0)
	elif event.kind == WorldEvent.Kind.AMBIENT_SWITCHED:
		_switch_ambient(event.value, event.detail == 1)


## One player per entry of the level's sound list. Global entries play
## everywhere; one on a tile is heard within its radius. Entries the
## world has switched off stay silent. Things' own sounds are always on.
func start_ambient(world: GridWorld) -> void:
	for i in world.level.ambient_sounds.size():
		if _add_ambient(i, world.level.ambient_sounds[i]):
			_switch_ambient(i, world.is_ambient_on(i))
	for i in world.level.thing_sounds.size():
		if _add_ambient(-1 - i, world.level.thing_sounds[i]):
			_switch_ambient(-1 - i, true)


func _add_ambient(key: int, entry: AmbientSound) -> bool:
	var clip := clip_for(entry.sound)
	if clip == null:
		return false
	var player: Node
	if entry.position.x < 0:
		player = AudioStreamPlayer.new()
		player.set(&"volume_db", linear_to_db(clip.volume))
	else:
		# Volume is set each frame by our own falloff; Godot only pans.
		var spatial := AudioStreamPlayer3D.new()
		spatial.position = Vector3(entry.position.x, 0.5, entry.position.y)
		spatial.max_distance = maxf(entry.radius, 0.5)
		spatial.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		player = spatial
	if not _gapped(clip):
		player.set(&"stream", _looping(_variant(entry.sound)))
	player.set(&"bus", AMBIENCE_BUS)
	add_child(player)
	_ambient[key] = player
	_entries[key] = entry
	return true


## Whether ambient player `entry` is on: playing, or waiting out its gap.
func is_ambient_playing(entry: int) -> bool:
	return _waits.has(entry) or (_ambient.has(entry) and _ambient[entry].get(&"playing"))


func _switch_ambient(entry: int, on: bool) -> void:
	var player: Node = _ambient.get(entry)
	if player == null or is_ambient_playing(entry) == on:
		return
	if not on:
		_waits.erase(entry)
		player.call(&"stop")
	elif _gapped(clip_for(_entries[entry].sound)):
		_waits[entry] = _gap(_entries[entry].sound) # the first play waits too
	else:
		player.call(&"play")


## Per frame: gapped sounds count down while silent and then play a variant;
## positional ones take their volume from the listener's place (in tiles).
func update_ambient(delta: float, listener: Vector2) -> void:
	for key: int in _waits:
		var player: Node = _ambient[key]
		if player.get(&"playing"):
			continue
		_waits[key] -= delta
		if _waits[key] <= 0.0:
			var sound := _entries[key].sound
			player.set(&"stream", stream_for(_variant(sound)))
			player.call(&"play")
			_waits[key] = _gap(sound)
	for key: int in _ambient:
		var spatial := _ambient[key] as AudioStreamPlayer3D
		if spatial != null:
			var entry := _entries[key]
			var gain := falloff(listener.distance_squared_to(entry.position), entry.inner_radius, entry.radius)
			spatial.volume_db = linear_to_db(clip_for(entry.sound).volume * gain)


## The original's falloff: full within `inner` tiles, silent from
## `outer`, linear in squared distance between.
static func falloff(distance_sq: float, inner: float, outer: float) -> float:
	if distance_sq <= inner * inner:
		return 1.0
	if distance_sq >= outer * outer:
		return 0.0
	return (outer * outer - distance_sq) / (outer * outer - inner * inner)


func play(number: int, allow_overlap: bool = true) -> void:
	var clip := clip_for(number)
	var stream := stream_for(_variant(number))
	if stream == null or _players.is_empty():
		return
	if clip.duration_seconds() >= MUSIC_SECONDS:
		# A level's track, played once, under the music setting.
		_music.stream = stream
		_music.volume_db = linear_to_db(clip.volume)
		_music.play()
		return
	if (
		not allow_overlap
		and _players.any(
			func(voice: AudioStreamPlayer) -> bool:
				return voice.playing and voice.stream == stream,
		)
	):
		return
	var player := _effect_player()
	player.stream = stream
	player.volume_db = linear_to_db(clip.volume)
	player.play()


## Use an idle voice first. Under load, keep the effects with more audio left.
func _effect_player() -> AudioStreamPlayer:
	var closest_to_end := _players[0]
	var least_remaining := INF
	for player in _players:
		if not player.playing:
			return player
		var remaining := player.stream.get_length() - player.get_playback_position()
		if remaining < least_remaining:
			least_remaining = remaining
			closest_to_end = player
	return closest_to_end


## Music has its own voice. The shared sample stays available as a one-shot effect.
func play_music(number: int) -> void:
	var stream := _looping(number)
	if stream == null:
		return
	_music.stream = stream
	_music.volume_db = linear_to_db(clip_for(number).volume)
	_music.play()


func _looping(number: int) -> AudioStreamWAV:
	var sample := stream_for(number)
	if sample == null:
		return null
	var loop := sample.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	return loop


static func _gapped(clip: SoundClip) -> bool:
	return clip.gap_max > 0.0 or clip.gap_min > 0.0


func _gap(number: int) -> float:
	var clip := clip_for(number)
	return randf_range(clip.gap_min, maxf(clip.gap_min, clip.gap_max))


## One of the sound's variants at random, not the one it played last.
func _variant(number: int) -> int:
	var clip := clip_for(number)
	if clip == null or clip.variants.size() < 2:
		return number
	var pick := randi() % clip.variants.size()
	if pick == _last_variant.get(number, -1):
		pick = (pick + 1) % clip.variants.size()
	_last_variant[number] = pick
	return clip.variants[pick]


func clip_for(number: int) -> SoundClip:
	if not _clips.has(number):
		if not source.is_valid():
			return null
		var clip: SoundClip = source.call(number)
		if clip == null:
			return null
		_clips[number] = clip
	return _clips[number]


## The playable stream for a sound number, built once; null when unknown.
func stream_for(number: int) -> AudioStreamWAV:
	if _streams.has(number):
		return _streams[number]
	var clip := clip_for(number)
	if clip == null:
		return null
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = clip.rate
	stream.stereo = false
	stream.data = clip.samples
	_streams[number] = stream
	return stream
