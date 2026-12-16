@tool
extends RefCounted
## Deterministic, quality-independent fitting. There is one recipe for editor
## play, command-line runs and packages. The Low sleeve cut is selected later.
const Portrait := preload("res://actors/portrait_mesh.gd")
const Clothes := preload("res://actors/garment_fit.gd")
const RIGS := ["elaina", "elaina_apprentice", "elaina_swim_a", "elaina_swim_b", "fran", "saya", "elaina_father", "elaina_mother"]
const STAMP := &"tailored"


static func apply(m: Node3D, id: String) -> void:
	if m.get_meta(STAMP, "") == id or not id.begins_with("char_") or not RIGS.has(id.trim_prefix("char_")):
		return
	Portrait.fit(m, id)
	Clothes.fit(m, id)
	if id == "char_elaina_father" or id == "char_elaina_mother":
		preload("res://actors/household_tailor.gd").fit(m)
	m.set_meta(STAMP, id)
