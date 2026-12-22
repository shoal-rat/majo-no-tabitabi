extends "res://systems/byways/objective.gd"
## visit — be somewhere: {at, r = 4, dy = 10 (as far above or below as still counts), press? (a key, with its prompt)}.

func enter(_restore: bool) -> void:
	if d.has("press"):
		hot(place("at") + Vector3(0, 0.8, 0), str(d.press), func(): run.settle(self), {"radius": num("r", 2.6)})


func tick(_dt: float, _near: bool) -> int:
	if d.has("press"):
		return 0
	var p := place("at")
	return 1 if p != Vector3.INF and flat_to(p) < num("r", 4.0) and absf(here().y - p.y) < num("dy", 10.0) else 0


func targets() -> Array:
	var p := place("at")
	return [p] if p != Vector3.INF and not d.get("quiet", false) else []


func area() -> Dictionary:
	return {"p": place("at"), "r": num("area", 40.0)} if d.get("quiet", false) else {}
