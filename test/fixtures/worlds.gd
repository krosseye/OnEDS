extends RefCounted
## Builders and event filters shared by the world and rules tests.


## A monster thing at `at`; with `stats` it is alive.
static func monster(at: Vector2, stats: CombatStats = null, sprite := 21) -> LevelThing:
	var thing := LevelThing.make(at, sprite, 0)
	thing.category = ThingCategory.Kind.MONSTER
	thing.stats = stats
	return thing


static func kinds(events: Array[WorldEvent]) -> Array[WorldEvent.Kind]:
	var out: Array[WorldEvent.Kind] = []
	for event in events:
		out.append(event.kind)
	return out


static func of_kind(events: Array[WorldEvent], kind: WorldEvent.Kind) -> Array[WorldEvent]:
	var out: Array[WorldEvent] = []
	out.assign(
		events.filter(
			func(e: WorldEvent) -> bool:
				return e.kind == kind,
		)
	)
	return out


## The values of the events of `kind`, in order.
static func values(events: Array[WorldEvent], kind: WorldEvent.Kind) -> Array:
	return of_kind(events, kind).map(
		func(e: WorldEvent) -> int:
			return e.value,
	)
