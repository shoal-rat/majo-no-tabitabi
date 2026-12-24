extends "res://systems/byways/objective.gd"
## combo — two elements meet at a place: {ids: ["steam", …], at, r = 12}. Any of the named reactions of hers counts.

func on_event(name: String, e: Dictionary) -> void:
	if name != "element:combo" or not (e.get("pos") is Vector3):
		return
	var p := place("at")
	if Places.flat(e.pos, p) > num("r", 12.0) * slack():
		return
	if (d.ids as Array).has(str(e.get("id", ""))):
		store("at", Places.pack(e.pos))
		run.settle(self)
	else:
		miss()


func targets() -> Array:
	return [place("at")]
