extends RichTextEffect
## Glyph movement for DS dialogue styles 6 and 7 (docs/formats/oe-text.md).

var _rows: Array[Vector2i] = []
var _glyphs := PackedInt32Array()
var _offsets := PackedVector2Array()


func set_rows(text: String, label: RichTextLabel) -> void:
	_rows.clear()
	for line in label.get_line_count():
		_rows.append(label.get_line_range(line))
	_glyphs.resize(text.length())
	_offsets.resize(text.length())
	_offsets.fill(Vector2.ZERO)
	for i in text.length():
		var code := text.unicode_at(i)
		# GameText uses these Unicode glyphs to display the original bytes.
		if code == 0x2014:
			code = 0x7F
		elif code >= 0x2460 and code <= 0x2463:
			code = 0x81 + code - 0x2460
		_glyphs[i] = code


func update_offsets(time_ms: int) -> void:
	for row in _rows:
		var word_sum := 0
		var moving := false
		for i in range(row.x, mini(row.y, _glyphs.size())):
			var code := _glyphs[i]
			_offsets[i] = Vector2.ZERO
			if code == 0x20 or code == 0xA0:
				moving = moving or ((time_ms + 512 * word_sum) >> 11) % 10 == 0
				word_sum = 0
			elif code >= 0x21:
				var glyph := (code - 0x21) & 0xFF
				word_sum += glyph
				if moving:
					var phase := 4 * (glyph + i)
					_offsets[i] = Vector2(_axis(time_ms, 1000 + phase), _axis(time_ms, 700 + phase))


static func _axis(time_ms: int, interval_ms: int) -> int:
	@warning_ignore("integer_division")
	var interval := time_ms / interval_ms
	return interval % 2 - 1


func _process_custom_fx(glyph: CharFXTransform) -> bool:
	var index := glyph.range.x
	if index >= 0 and index < _offsets.size():
		glyph.offset += _offsets[index]
	return true
