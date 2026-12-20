extends RefCounted
## Coach text and hotspot verbs follow the current binding just like spoken prompts.
const Stage := preload("res://systems/story/client/ep1_stage.gd")


func run(t) -> void:
	await t.boot()
	var b = Stage.of(G.sys("story"))
	var ui = G.sys("ui")
	var card = ui.scr("coach")
	var inp = G.sys("input")
	var saved: Dictionary = inp._pad_hints.duplicate()
	inp.set_pad_hints({"interact":"A8", "cast":"RT9"})
	for key in ["ice", "wave", "sky_head", "sky_watch", "sky_lamp", "wind", "eave"]:
		b.task_card("story.ep1.task." + key)
		var action := "RT9" if key in ["wind", "eave"] else "A8"
		t.ok(action in card.tk.text and not "{" in card.tk.text, key + " uses its current button")
	inp.set_pad_hints(saved)
	b.task_card("story.ep1.task.ice")
	t.ok(str(inp.key_label("interact")) in card.tk.text and not "{" in card.tk.text, "coach follows a device change")
	b.coach({})
