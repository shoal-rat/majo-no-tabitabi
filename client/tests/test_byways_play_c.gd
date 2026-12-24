extends RefCounted
## byways played with real keys, lane c: the post in the fog, the walking stones, the borrowed rain (tests/byways/lanes.gd; docs/systems/byways.md).

const Lanes := preload("res://tests/byways/lanes.gd")
const FILE_TIMEOUT := 2400.0


func run(t) -> void:
	t.ok(await Lanes.run(t, "c") == true, "the lane was played to its end")
