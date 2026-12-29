class_name ArmConstantCalls
extends RefCounted
## Finds calls to one routine and the constant values passed to it, by walking
## ARM code and tracking registers and stack slots that hold known constants.

const _ALWAYS := 0xE
const _OP_ADD := 0x4
const _LOAD_LITERAL := 0xE59F0000
const _OP_MOV := 0xD
const _SCRATCH: Array[int] = [0, 1, 2, 3, 12, 14]


## One call found by walk(): its address, r0–r3 and the stack slots
## (byte offset -> value). A missing key means the value is not a known constant.
class Call:
	var address: int
	var registers: Dictionary[int, int] = { }
	var stack: Dictionary[int, int] = { }


	## r0–r3 then the given stack slots, or empty if any is unknown.
	func values(slots: Array[int]) -> Array[int]:
		var out: Array[int] = []
		for r in 4:
			if not registers.has(r):
				return []
			out.append(registers[r])
		for slot in slots:
			if not stack.has(slot):
				return []
			out.append(stack[slot])
		return out


## Calls to `target` in [start, end) of `code` (loaded at `load_address`).
## r0 is treated as 0 at `start`. Returns DecodeResult with Array[Call].
static func walk(code: PackedByteArray, load_address: int, start: int, end: int, target: int) -> DecodeResult:
	if start < load_address or end - load_address > code.size() or start >= end:
		return DecodeResult.failure("ARM walk: range outside the code")
	var registers: Dictionary[int, int] = { 0: 0 }
	var stack: Dictionary[int, int] = { }
	var calls: Array[Call] = []
	var address := start
	while address < end:
		var word := code.decode_u32(address - load_address)
		var called := _step(word, address, registers, stack)
		# A register loaded from a constant placed after the code.
		var literal := address + 8 + (word & 0xFFF) - load_address
		if word & 0xFFFF0000 == _LOAD_LITERAL and literal + 4 <= code.size():
			registers[(word >> 12) & 0xF] = code.decode_u32(literal)
		if called == target:
			var found := Call.new()
			found.address = address
			found.registers = registers.duplicate()
			found.stack = stack.duplicate()
			calls.append(found)
		if called >= 0:
			for r in _SCRATCH:
				registers.erase(r)
		address += 4
	return DecodeResult.success_value(calls)


## Applies one instruction to the tables. Returns the call target for a branch
## with link, otherwise -1.
static func _step(word: int, address: int, registers: Dictionary[int, int], stack: Dictionary[int, int]) -> int:
	var condition := word >> 28
	var rd := (word >> 12) & 0xF
	var rn := (word >> 16) & 0xF
	var kind := (word >> 25) & 0x7
	if condition == _ALWAYS and kind == 0x5 and (word >> 24) & 1:
		var offset := word & 0xFFFFFF
		if offset & 0x800000:
			offset -= 0x1000000
		return address + 8 + offset * 4
	if kind == 0x0 and (word & 0x1000F0) == 0xB0 and (word >> 24) & 1 and not (word >> 21) & 1:
		return -1 # a halfword store changes no register
	var is_data := kind == 0x0 or kind == 0x1
	var is_multiply := kind == 0x0 and (word & 0xF0) == 0x90
	if condition == _ALWAYS and is_data and not is_multiply:
		var opcode := (word >> 21) & 0xF
		var immediate := kind == 0x1
		if opcode == _OP_MOV and immediate:
			registers[rd] = _rotated_immediate(word)
			return -1
		if opcode == _OP_MOV and not immediate and (word & 0xFF0) == 0:
			_copy(registers, rd, registers, word & 0xF)
			return -1
		if opcode == _OP_ADD and immediate:
			if registers.has(rn):
				registers[rd] = registers[rn] + _rotated_immediate(word)
			else:
				registers.erase(rd)
			return -1
	if condition == _ALWAYS and (word & 0xFFFF0000) == 0xE58D0000:
		_copy(stack, word & 0xFFF, registers, rd)
		return -1
	if condition == _ALWAYS and (word & 0xFFFF0000) == 0xE98D0000:
		var slot := 4
		for r in 16:
			if word & (1 << r):
				_copy(stack, slot, registers, r)
				slot += 4
		return -1
	_forget_written(word, kind, is_data, is_multiply, registers)
	return -1


static func _forget_written(
	word: int,
	kind: int,
	is_data: bool,
	is_multiply: bool,
	registers: Dictionary[int, int],
) -> void:
	if is_multiply:
		registers.erase((word >> 16) & 0xF)
		registers.erase((word >> 12) & 0xF)
	elif is_data:
		var opcode := (word >> 21) & 0xF
		var is_compare := opcode >= 0x8 and opcode <= 0xB and (word >> 20) & 1
		if not is_compare:
			registers.erase((word >> 12) & 0xF)
	elif kind == 0x2 or kind == 0x3:
		if (word >> 20) & 1:
			registers.erase((word >> 12) & 0xF)
		if (word >> 21) & 1 or not (word >> 24) & 1:
			registers.erase((word >> 16) & 0xF)
	elif kind == 0x4:
		if (word >> 21) & 1:
			registers.erase((word >> 16) & 0xF)
		if (word >> 20) & 1:
			for r in 16:
				if word & (1 << r):
					registers.erase(r)


static func _rotated_immediate(word: int) -> int:
	var value := word & 0xFF
	var rotate := ((word >> 8) & 0xF) * 2
	if rotate == 0:
		return value
	return ((value >> rotate) | (value << (32 - rotate))) & 0xFFFFFFFF


## target[to] = source[from]; erases target[to] when source[from] is unknown.
static func _copy(target: Dictionary[int, int], to: int, source: Dictionary[int, int], from: int) -> void:
	if source.has(from):
		target[to] = source[from]
	else:
		target.erase(to)
