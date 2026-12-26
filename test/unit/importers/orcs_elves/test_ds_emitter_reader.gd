extends GutTest
## DsEmitterReader against docs/formats/ds-emitters.md.


func _file() -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(128)
	bytes.encode_u32(0, 0x46064101) # cell 0: (1, 65) to (6, 70)
	bytes.append(1) # one emitter
	var emitter := PackedByteArray([7, 1])
	var values := [
		[4, 0, 5, 8],
		[0, 0, 20, 20],
		[4, 0, 10, 18],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[4, 0, 0xC1, 0x40],
		[4, 0, 0xC1, 0x40],
		[4, 0, 0xDE, 0x3C],
		[0, 0, 255, 255],
		[0, 0, 255, 255],
		[0, 0, 255, 255],
		[4, 0, 8, 9],
	]
	for v: Array in values:
		emitter.append_array(PackedByteArray(v))
	bytes.append_array(emitter)
	return bytes


func test_reads_cells_and_emitters() -> void:
	var result := DsEmitterReader.read(_file())
	assert_true(result.ok, result.error)
	var cells: Array[Rect2i] = result.value.cells
	assert_eq(cells[0], Rect2i(1, 65, 5, 5))
	var emitter: ParticleEmitter = result.value.emitters[7]
	assert_true(emitter.falls)
	var V := ParticleEmitter.Value
	assert_eq(emitter.values[V.CELL], Vector3i(4, 5, 8))
	assert_eq(emitter.values[V.INTERVAL], Vector3i(0, 1000, 1000), "50 ms steps")
	assert_eq(emitter.values[V.VELOCITY_X], Vector3i(4, -63, 64), "signed")
	assert_eq(emitter.values[V.LIFE], Vector3i(4, 400, 450), "unsigned, 50 ms steps")


func test_random_values_stay_in_low_to_below_high() -> void:
	var emitter: ParticleEmitter = DsEmitterReader.read(_file()).value.emitters[7]
	var rng := RandomNumberGenerator.new()
	for i in 50:
		var count := emitter.roll(ParticleEmitter.Value.COUNT, rng)
		assert_between(count, 10, 17)
	assert_eq(emitter.roll(ParticleEmitter.Value.INTERVAL, rng), 1000, "mode 0: low")


func test_a_short_file_fails() -> void:
	assert_false(DsEmitterReader.read(PackedByteArray([1, 2, 3])).ok)
