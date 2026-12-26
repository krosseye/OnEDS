extends GutTest
## Every blow's message and the struck health bar change together, one short
## delay after the blow.

const MessagePanel := preload("res://presentation/panels/message_panel.gd")
const StatusPanel := preload("res://presentation/panels/status_panel.gd")


func _attacked(target: int) -> WorldEvent:
	return WorldEvent.scripted(WorldEvent.Kind.ATTACKED, Vector2i.ZERO, target, 7)


func test_blows_either_way_are_held_with_their_message() -> void:
	assert_true(MessagePanel.is_blow(_attacked(-1)), "a monster's blow on the player")
	assert_true(MessagePanel.is_blow(_attacked(0)), "the player's blow on a monster")
	assert_false(MessagePanel.is_blow(WorldEvent.scripted(WorldEvent.Kind.NO_EFFECT, Vector2i.ZERO, 0)))


func test_the_players_health_waits_for_the_blow_like_a_monsters() -> void:
	var world := GridWorld.new(LevelData.new())
	world.player.max_health = 100
	world.player.health = 100
	var status := StatusPanel.new()
	status.blow_delay_s = MessagePanel.BLOW_DELAY_S
	add_child_autofree(status)
	status.refresh(world)
	world.player.health = 93
	status.handle_world_event(_attacked(-1), world)
	status.refresh(world)
	assert_eq(status._health_bar.value, 100.0, "held")
	await wait_seconds(MessagePanel.BLOW_DELAY_S + 0.1)
	assert_eq(status._health_bar.value, 93.0)
	assert_eq(status._health_value.text, "93")
