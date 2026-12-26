class_name DsSoundBank
extends RefCounted
## The DS sound bank (docs/formats/ds-sounds.md). Clips are decoded on first
## use and kept.

const RECORD_SIZE := 24

var _data: PackedByteArray
var _starts: PackedInt32Array
var _ends: PackedInt32Array
var _rates: PackedInt32Array
var _headers: PackedByteArray
var _clips: Dictionary[int, SoundClip] = { }


static func open(headers: PackedByteArray, data: PackedByteArray) -> DecodeResult:
	if headers.size() < 4:
		return DecodeResult.failure("sounds: header file too small")
	var record_count := headers.decode_u32(0)
	if headers.size() != 4 + record_count * RECORD_SIZE:
		return DecodeResult.failure("sounds: header size %d does not fit %d records" % [headers.size(), record_count])
	var bank := DsSoundBank.new()
	bank._data = data
	bank._headers = headers
	var start := 0
	for i in record_count:
		var at := 4 + i * RECORD_SIZE
		var end := headers.decode_u32(at + 20)
		if end < start or end > data.size():
			return DecodeResult.failure("sounds: record %d ends at %d, outside %d..%d" % [i, end, start, data.size()])
		bank._starts.append(start)
		bank._ends.append(end)
		bank._rates.append(headers.decode_u32(at + 16))
		start = end
	return DecodeResult.success_value(bank)


func count() -> int:
	return _starts.size()


## Sound `number`, decoded; null when out of range or undecodable.
func clip(number: int) -> SoundClip:
	if _clips.has(number):
		return _clips[number]
	if number < 0 or number >= count():
		return null
	var decoded := ImaAdpcm.decode_ds(_data.slice(_starts[number], _ends[number]))
	if not decoded.ok:
		return null
	var result := SoundClip.new()
	result.rate = _rates[number]
	result.samples = decoded.data
	# First word: bits 10–19 and 20–29 the gap in tenths of a second, bits
	# 30–31 the variant count less one, listed as u16 from +6; byte 4 the
	# volume, 128 = full.
	var at := 4 + number * RECORD_SIZE
	var word := _headers.decode_u32(at)
	result.volume = _headers[at + 4] / 128.0
	result.gap_min = ((word >> 10) & 0x3FF) / 10.0
	result.gap_max = ((word >> 20) & 0x3FF) / 10.0
	if word >> 30 > 0:
		for i in (word >> 30) + 1:
			result.variants.append(_headers.decode_u16(at + 6 + 2 * i))
	_clips[number] = result
	return result
