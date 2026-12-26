extends GutTest
## DsMonsterStats against hand-assembled instructions laid out as the DS
## code holds them. All values are made up.

const B := preload("res://test/fixtures/ds_builders.gd")
const LOAD := 0x02000000
const INIT := 0x02000400


## One call: block at r4 + `block`, the given family, health and bytes.
func _call(code: Array[int], block: int, family_reg: int, health: int, s2: int, s3: int, s4: int) -> void:
	code.append(B.mov(0, s3))
	code.append(B.str_sp(0, 0))
	code.append(B.mov(0, s4))
	code.append(B.str_sp(0, 4))
	code.append(B.add(0, 4, block))
	code.append(B.mov_reg(1, family_reg))
	code.append(B.mov(2, health))
	code.append(B.mov(3, s2))
	code.append(B.bl(LOAD + code.size() * 4, INIT))


func _read(code: Array[int]) -> DecodeResult:
	return DsMonsterStats.read_range(B.words(code, INIT - LOAD + 4), LOAD, LOAD, LOAD + code.size() * 4, INIT)


func _program() -> Array[int]:
	var code: Array[int] = [B.mov_reg(4, 0), B.mov(5, 0), B.mov(6, 1)]
	_call(code, 0x10, 5, 30, 11, 12, 13)
	_call(code, 0x10 + 24, 5, 40, 14, 15, 16)
	_call(code, 0x10 + 72, 6, 90, 200, 1, 2)
	return code


func test_reads_one_record_per_family_and_tier() -> void:
	var result := _read(_program())
	assert_true(result.ok, result.error)
	var table: Dictionary[int, CombatStats] = result.value
	assert_eq(table.size(), 3)
	var first: CombatStats = table[DsMonsterStats.key(0, 0)]
	assert_eq(first.health, 30)
	assert_eq([first.defense, first.strength, first.accuracy], [11, 12, 13])
	assert_eq(table[DsMonsterStats.key(0, 1)].health, 40, "tier from the block address")
	assert_eq(table[DsMonsterStats.key(1, 0)].stat(2), 200, "family 1, tier 0")


func test_a_load_forgets_a_register() -> void:
	var code: Array[int] = [B.mov(4, 0), B.mov(5, 0)]
	_call(code, 0x10, 5, 30, 1, 2, 3)
	code.insert(code.size() - 2, B.ldr(2, 4))
	code.insert(code.size() - 1, B.ldr(3, 4))
	var result := _read(code)
	assert_false(result.ok, "r3 is unknown at the call")


func test_rejects_a_tier_out_of_range() -> void:
	var code: Array[int] = [B.mov(4, 0), B.mov(5, 0)]
	_call(code, 0x10, 5, 30, 1, 2, 3)
	_call(code, 0x10 + 24 * 3, 5, 30, 1, 2, 3)
	var result := _read(code)
	assert_false(result.ok)


func test_unknown_payload_is_refused() -> void:
	assert_false(DsMonsterStats.read(PackedByteArray([1, 2, 3, 4]), LOAD).ok)


func test_rotated_immediates() -> void:
	# mov r2, #0x190 is encoded as 0x19 rotated right by 28.
	var code: Array[int] = [B.mov(4, 0), B.mov(5, 0)]
	_call(code, 0x10, 5, 0, 1, 2, 3)
	code[code.size() - 3] = 0xE3A02E19
	var result := _read(code)
	assert_eq(result.value[0].health, 0x190)
