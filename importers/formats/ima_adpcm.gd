class_name ImaAdpcm
extends RefCounted
## IMA-ADPCM as the DS stores it (docs/formats/ds-sounds.md): a 4-byte header
## (s16 first sample, u8 step index, one zero byte) then 4-bit codes, low nibble
## first. Tables: the public IMA-ADPCM recommendation (docs/third_party.md).

const INDEX_CHANGE: Array[int] = [-1, -1, -1, -1, 2, 4, 6, 8]
const STEPS: Array[int] = [
	7,
	8,
	9,
	10,
	11,
	12,
	13,
	14,
	16,
	17,
	19,
	21,
	23,
	25,
	28,
	31,
	34,
	37,
	41,
	45,
	50,
	55,
	60,
	66,
	73,
	80,
	88,
	97,
	107,
	118,
	130,
	143,
	157,
	173,
	190,
	209,
	230,
	253,
	279,
	307,
	337,
	371,
	408,
	449,
	494,
	544,
	598,
	658,
	724,
	796,
	876,
	963,
	1060,
	1166,
	1282,
	1411,
	1552,
	1707,
	1878,
	2066,
	2272,
	2499,
	2749,
	3024,
	3327,
	3660,
	4026,
	4428,
	4871,
	5358,
	5894,
	6484,
	7132,
	7845,
	8630,
	9493,
	10442,
	11487,
	12635,
	13899,
	15289,
	16818,
	18500,
	20350,
	22385,
	24623,
	27086,
	29794,
	32767,
]


## Decodes one DS ADPCM block into signed 16-bit little-endian samples.
static func decode_ds(bytes: PackedByteArray) -> DecodeResult:
	if bytes.size() < 4:
		return DecodeResult.failure("adpcm: shorter than its header")
	var sample := bytes.decode_s16(0)
	var index := bytes[2]
	if index > 88:
		return DecodeResult.failure("adpcm: step index %d out of range" % index)
	var out := PackedByteArray()
	out.resize((bytes.size() - 4) * 4)
	var at := 0
	for i in range(4, bytes.size()):
		var byte := bytes[i]
		for code: int in [byte & 0xF, byte >> 4]:
			var step := STEPS[index]
			var diff := step >> 3
			if code & 1:
				diff += step >> 2
			if code & 2:
				diff += step >> 1
			if code & 4:
				diff += step
			sample = clampi(sample - diff if code & 8 else sample + diff, -32768, 32767)
			index = clampi(index + INDEX_CHANGE[code & 7], 0, 88)
			out.encode_s16(at, sample)
			at += 2
	return DecodeResult.success(out)
