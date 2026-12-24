extends RefCounted
## byways played with real keys, lane h: the choir of the river mouth, the sun on loan (tests/byways/lanes.gd; docs/systems/byways.md).

const Lanes := preload("res://tests/byways/lanes.gd")
const FILE_TIMEOUT := 2400.0


func run(t) -> void:
	t.ok(await Lanes.run(t, "h") == true, "the lane was played to its end")
