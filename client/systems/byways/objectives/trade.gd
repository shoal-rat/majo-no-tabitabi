extends "res://systems/byways/objective.gd"
## trade — something of her own for it: {at, prompt, dlg (its last line asks: no condition on that one), kinds = ["food"], var, put, pocket (lines: what
## becomes of it, and of what lies at the bottom of the pocket when she keeps the rest)}. The answers are what she carries,
## three at the most, the fullest stacks first.

var _busy := false


func enter(_restore: bool) -> void:
	hot(place("at") + Vector3(0, float(d.get("lift", 0.8)), 0), str(d.prompt), _ask, {"radius": num("r", 2.6)})


func _bag() -> Array:
	var sv = G.sys("save")
	var C = G.sys("collect")
	var all: Dictionary = C.ITEMS if C != null else G.data("items", {}).get("ITEMS", {})
	var out: Array = sv.state.get("inventory", {}).keys().filter(func(id): return sv.item_count(id) > 0 and (d.get("kinds", ["food"]) as Array).has(str(all.get(id, {}).get("kind", ""))))
	out.sort_custom(func(a, b): return sv.item_count(a) > sv.item_count(b))
	return out.slice(0, 3)


func _ask() -> void:
	var S = G.sys("story")
	if _busy or over or S == null:
		return
	_busy = true
	var id := "byways.dlg." + str(d.dlg)
	var lines: Array = S.dialogue.lines(id).duplicate(true)
	var ask: Array = []
	for item in _bag():
		ask.append({"text": B.tt("ui.trade", {"item": G.t("gameplay.item.%s.name" % item)}), "do": "result:" + item, "goto": "end"})
	ask.append({"text": B.tt("ui.pocket"), "do": "result:pocket", "goto": "end"})
	lines[-1]["choices"] = ask
	var res: Dictionary = await B.say(lines, "", run, {"id": id})
	_busy = false
	var got := str(res.result) if res.get("result") is String else ""
	if over or run.closed or got == "" or res.get("aborted", false):
		return
	give(got)
	if got == "pocket":
		B.toast(str(d.pocket), run)
	else:
		G.sys("save").add_item(got, -1)
		B.toast_text(B.fill(G.t(str(d.put)), {"item": G.t("gameplay.item.%s.name" % got)}), {"icon": "side", "dur": 5.0})
	B.sfx("splash", {"pos": place("at"), "vol": 0.5, "pitch": 1.4})
	run.settle(self)


func exit(how: String) -> void:
	if _busy and how != "done":
		B.hush()


func targets() -> Array:
	return [place("at")]
