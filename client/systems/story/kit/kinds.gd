extends RefCounted
## kinds — the story kit's step logic (EXPANSION §3 K1): the fields every layer step may carry (set, add, clue, card,
## season, lines, fail-forward) and ten step kinds beyond the layer's own (cast_at, combo, carry_to, tie, rewind, choose,
## lead, follow_trail, listen, deduce). layer.attach_step() calls attach() after its own kinds, so a step gets the same
## Callables a web step has in questdefs.gd (enter, done, check, progress, target); the runtime that drives them is the
## kit node (kit.gd). docs/systems/story.md "Story kit".

const KINDS := ["cast_at", "combo", "carry_to", "tie", "rewind", "choose", "lead", "follow_trail", "listen", "deduce"]
## kinds that miss and so carry the fail-forward rule (rule 3)
const PRECISE := ["cast_at", "combo", "carry_to", "tie", "rewind", "lead", "follow_trail", "listen", "deduce"]


static func kit():
	var s = G.sys("story")
	var L = s.get("layer") if s else null
	return L.get("kit") if L else null


static func is_kit(st) -> bool:
	return st is Dictionary and KINDS.has(str(st.get("kind", "")))


static func attach(_qid: String, st: Dictionary) -> void:
	var kind := str(st.get("kind", "object"))
	# The context always contains the current step. Capturing st here
	# would leave a step -> callback -> step cycle on every quest rebuild.
	st["enter"] = func(c):
		var k = kit()
		if k:
			k.enter_step(c.step, c)
	st["exit"] = func(c):
		var k = kit()
		if k:
			k.exit_step(c.step, c)
	st["done"] = func(c):
		var k = kit()
		if k:
			k.done_step(c.step, c)
	if not KINDS.has(kind):
		return
	st["kit"] = true
	match kind:
		"choose":
			st["action"] = "talk" if str(st.get("npc", "")) != "" else "object"
			return   # a talk / object step: the story's hotspot and interact(); layer.play() writes the choice
	st["target"] = func(c):
		var k = kit()
		return k.targets(c.step, c) if k else []
	st["check"] = func(c):
		var k = kit()
		return k != null and k.check(c.step, c)
	st["progress"] = func(c):
		var k = kit()
		return k.progress(c.step, c) if k else null
