class_name DecodeResult
extends RefCounted
## Outcome of reading a file: decoded bytes or a value, or an error message.

var ok: bool:
	get:
		return error.is_empty()

var data: PackedByteArray
var value: Variant
var error: String


static func success(bytes: PackedByteArray) -> DecodeResult:
	var result := DecodeResult.new()
	result.data = bytes
	return result


static func success_value(decoded: Variant) -> DecodeResult:
	var result := DecodeResult.new()
	result.value = decoded
	return result


static func failure(message: String) -> DecodeResult:
	var result := DecodeResult.new()
	result.error = message
	return result
