extends RefCounted
## byways played with real keys, lane e: the boat with eyes, the white crown, the ledger of the hives (tests/byways/lanes.gd; docs/systems/byways.md).

const Lanes := preload("res://tests/byways/lanes.gd")
const FILE_TIMEOUT := 2400.0


func run(t) -> void:
	await Lanes.run(t, "e")
