extends RefCounted
## The layer's scene script for chapter three's talk / object steps (data/story/ep3/steps.json `scene: "ep3_scene"`):
## hands the step to the chapter stage (systems/story/client/ep3_stage.gd, S.layer.module("ep3")).

static func play(S, step: Dictionary, ok: Callable) -> void:
	var X = S.layer.module("ep3") if S and S.get("layer") else null
	if X:
		await X.play(step, ok)
	elif S:
		await S.dialogue.play(str(step.get("dlg", step.get("id", ""))), {"npc": str(step.get("npc", ""))})
