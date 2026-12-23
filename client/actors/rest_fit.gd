@tool
extends RefCounted
## Deterministic, quality-independent fitting. There is one recipe for editor
## play, command-line runs and packages. The Low sleeve cut is selected later.
const Portrait := preload("res://actors/portrait_mesh.gd")
const Clothes := preload("res://actors/garment_fit.gd")
const RIGS := [
	"elaina", "elaina_apprentice", "elaina_swim_a", "elaina_swim_b", "elaina_voile", "fran", "saya",
	"elaina_father", "elaina_mother", "innkeeper", "exam_witch",
]
const STAMP := &"tailored"


## `fine` weaves the cast's clothes closer, for the visible actors of every tier but low.
static func apply(m: Node3D, id: String, fine := false) -> void:
	if m.get_meta(STAMP, "") == id or not id.begins_with("char_") or not RIGS.has(id.trim_prefix("char_")):
		return
	Portrait.fit(m, id)
	Clothes.fit(m, id)
	if id == "char_elaina":
		preload("res://actors/hat_fit.gd").fit(m)
	if id in ["char_elaina_father", "char_elaina_mother", "char_innkeeper", "char_fran", "char_exam_witch", "char_saya"]:
		preload("res://actors/household_tailor.gd").fit(m, fine)
	m.set_meta(STAMP, id)
