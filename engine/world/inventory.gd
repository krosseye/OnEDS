class_name Inventory
extends RefCounted
## What the player carries: item -> count. Items are keyed by their kind
## (subtype) and parameter.

var _counts: Dictionary[int, int] = { }


static func key(kind: int, parameter: int) -> int:
	return LevelData.item_key(kind, parameter)


func count(kind: int, parameter: int) -> int:
	return _counts.get(key(kind, parameter), 0)


func add(kind: int, parameter: int, amount: int) -> void:
	if amount > 0:
		_counts[key(kind, parameter)] = count(kind, parameter) + amount


## Removes up to `amount`; returns how many were removed.
func take(kind: int, parameter: int, amount: int) -> int:
	var removed := mini(count(kind, parameter), maxi(amount, 0))
	if removed > 0:
		var left := count(kind, parameter) - removed
		if left == 0:
			_counts.erase(key(kind, parameter))
		else:
			_counts[key(kind, parameter)] = left
	return removed


func copy() -> Inventory:
	return from_save(save_state())


func save_state() -> Dictionary[int, int]:
	return _counts.duplicate()


static func from_save(state: Dictionary) -> Inventory:
	var other := Inventory.new()
	for item: Variant in state:
		if not item is int or not state[item] is int or state[item] <= 0:
			return null
		other._counts[item] = state[item]
	return other


## Item keys carried, sorted.
func keys() -> Array[int]:
	var out: Array[int] = []
	out.assign(_counts.keys())
	out.sort()
	return out
