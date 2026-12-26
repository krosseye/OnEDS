extends GutTest
## DsAttackRecords against hand-assembled instructions and a made-up table,
## laid out as the DS code holds them.

const B := preload("res://test/fixtures/ds_builders.gd")
const LOAD := 0x02000000
const INIT := 0x02000800
const TABLE := 0xC8


## Record `number` with values r1..r3 then slots 0x00..0x1C.
func _call(code: Array[int], number: int, values: Array[int]) -> void:
	for i in 8:
		code.append(B.mov(0, values[3 + i]))
		code.append(B.str_sp(0, i * 4))
	code.append(B.mov(0, TABLE))
	code.append(B.add(0, 0, number * 36))
	code.append(B.mov(1, values[0]))
	code.append(B.mov(2, values[1]))
	code.append(B.mov(3, values[2]))
	code.append(B.bl(LOAD + code.size() * 4, INIT))


func _read(code: Array[int]) -> DecodeResult:
	return DsAttackRecords.read_range(B.words(code, INIT - LOAD + 4), LOAD, LOAD, LOAD + code.size() * 4, INIT, TABLE)


func test_reads_fields_by_position() -> void:
	var code: Array[int] = []
	_call(code, 4, [11, 12, 0, 3, 200, 2, 1, 0, 5, 1, 30])
	var result := _read(code)
	assert_true(result.ok, result.error)
	var record: AttackRecord = result.value[4]
	assert_eq([record.min_damage, record.max_damage], [11, 12])
	assert_eq([record.min_range, record.max_range], [0, 3])
	assert_eq(record.hit_value, 200)
	assert_eq([record.ammo_kind, record.ammo_per_attack], [2, 1])
	assert_eq([record.protection_scale, record.attack_class, record.strikes, record.unknown_1e], [0, 5, 1, 30])


func test_rejects_an_address_between_records() -> void:
	var code: Array[int] = []
	_call(code, 1, [1, 1, 0, 1, 1, 0, 0, 0, 0, 1, 1])
	code[code.size() - 4] = B.add(0, 0, 40)
	assert_false(_read(code).ok)


func test_family_attacks_and_attach() -> void:
	var bytes := PackedByteArray()
	bytes.resize(8 + 22 * 9)
	bytes[8 + 0] = 11
	bytes[8 + 1] = 0
	bytes[8 + 2] = 0
	bytes[8 + 3] = 11
	bytes[8 + 4] = 12
	bytes[8 + 5] = 128
	var result := DsAttackRecords.family_attacks_at(bytes, 8)
	assert_true(result.ok, result.error)
	var stats: Dictionary[int, CombatStats] = { 0: CombatStats.make(1, 1, 1, 1), 1: CombatStats.make(1, 1, 1, 1) }
	var family_attacks: Dictionary[int, PackedInt32Array] = result.value
	DsAttackRecords.attach(stats, family_attacks)
	assert_eq(stats[0].attacks, PackedInt32Array([11]), "0 means no second attack")
	assert_eq(stats[1].attacks, PackedInt32Array([11, 12]))
	assert_eq(stats[1].attack_value, 128)


func test_family_table_outside_payload_fails() -> void:
	assert_false(DsAttackRecords.family_attacks_at(PackedByteArray([1, 2]), 0).ok)
