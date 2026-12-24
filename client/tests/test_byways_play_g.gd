extends RefCounted
## byways played with real keys, lane g: the soup at the crossroads, the dog nobody sees (tests/byways/lanes.gd; docs/systems/byways.md).

const Lanes := preload("res://tests/byways/lanes.gd")
const FILE_TIMEOUT := 2400.0


func run(t) -> void:
	t.ok(await Lanes.run(t, "g") == true, "the lane was played to its end")
