extends GutTest


func test_add_take_count() -> void:
	var inventory := Inventory.new()
	inventory.add(3, 2, 20)
	inventory.add(3, 2, 5)
	assert_eq(inventory.count(3, 2), 25)
	assert_eq(inventory.take(3, 2, 10), 10)
	assert_eq(inventory.take(3, 2, 99), 15)
	assert_eq(inventory.keys(), [] as Array[int])
	inventory.add(1, 4, 0)
	assert_eq(inventory.count(1, 4), 0, "adding nothing adds no entry")
