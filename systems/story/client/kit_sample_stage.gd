extends Node
## kit_sample_stage — the chapter-module sample (systems/story/layer.gd "Chapter modules") for data/story/kit_sample/:
## the smallest module a chapter writes. The layer builds it once (new(S)), sets `driven`, resets it at a start and at
## every step change, ticks it, asks it for a step's places and lets it play the sample's last step. It does nothing
## while the kit sample is off (--kit_sample, or layer.force.kit_sample in tests). tests/test_story_kit.gd.

const Layer = preload("res://systems/story/layer.gd")

var S
var driven := false       # the layer ticks it (set by the layer when it loads the module)
var resets: Array = []    # [[step id, restore]] (tests)
var ticks := 0            # layer ticks while the sample is on (tests)
var self_ticks := 0       # frames it would have ticked itself (stays 0 once driven)
var played: Array = []    # steps it played (tests)


func _init(story) -> void:
	S = story


func _on() -> bool:
	return Layer.enabled({"requires": "param:kit_sample"})


func _process(dt: float) -> void:
	if not driven:
		self_ticks += 1
		tick(dt)


func reset(step_id: String, restore: bool) -> void:
	if _on():
		resets.append([step_id, restore])


func tick(_dt: float) -> void:
	if _on():
		ticks += 1


## The sample's last step: the stone, 1 m to the east of it (a place the step itself does not give).
func targets(c):
	var st = c.get("step") if c is Dictionary else null
	if not _on() or not (st is Dictionary) or str(st.get("id", "")) != "c_kitEnd":
		return null
	var a: Vector3 = S.anchor("c_kitStone")
	return [a + Vector3(1, 0, 0)] if a != Vector3.INF else null


func handles(id: String) -> bool:
	return _on() and id == "c_kitEnd"


func play(step: Dictionary, _ok: Callable) -> void:
	played.append(str(step.get("id", "")))
	var L = S.layer
	await S.dialogue.play(str(step.get("dlg", step.id)), {"vars": L.kit.ledger.all() if L and L.kit else {}})
