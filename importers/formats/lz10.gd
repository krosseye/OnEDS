class_name Lz10
extends RefCounted
## LZ10 ("LZ77 type 0x10") decompression.
##
## Implements docs/formats/lz10.md. Written from that document only.

const TYPE_BYTE := 0x10
const HEADER_SIZE := 4
const MIN_MATCH := 3
const MAX_DISTANCE := 4096


## Returns the decompressed bytes, or a failure describing what was wrong.
static func decompress(input: PackedByteArray) -> DecodeResult:
	if input.size() < HEADER_SIZE:
		return DecodeResult.failure("LZ10: input shorter than the 4-byte header")
	if input[0] != TYPE_BYTE:
		return DecodeResult.failure("LZ10: type byte is 0x%02X, expected 0x10" % input[0])

	var out_size := input.decode_u32(0) >> 8
	var output := PackedByteArray()
	output.resize(out_size)
	var written := 0
	var pos := HEADER_SIZE

	while written < out_size:
		if pos >= input.size():
			return DecodeResult.failure(
				"LZ10: input ended before a flag byte (%d of %d bytes written)" % [written, out_size]
			)
		var flags := input[pos]
		pos += 1

		for bit in range(7, -1, -1):
			if written >= out_size:
				break
			if flags & (1 << bit) == 0:
				if pos >= input.size():
					return DecodeResult.failure("LZ10: input ended inside a literal")
				output[written] = input[pos]
				written += 1
				pos += 1
				continue

			if pos + 1 >= input.size():
				return DecodeResult.failure("LZ10: input ended inside a back-reference")
			var b0 := input[pos]
			var b1 := input[pos + 1]
			pos += 2
			var length := (b0 >> 4) + MIN_MATCH
			var distance := (((b0 & 0x0F) << 8) | b1) + 1
			if distance > written:
				return DecodeResult.failure(
					"LZ10: back-reference distance %d reaches before the start (only %d bytes written)"
					% [distance, written]
				)
			for i in mini(length, out_size - written):
				output[written] = output[written - distance]
				written += 1

	return DecodeResult.success(output)
