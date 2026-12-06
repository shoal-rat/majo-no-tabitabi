class_name TrialLessons
extends RefCounted
## 残页之课 — the tier-2 lessons, taught at whichever page trial she reaches first (web src/gameplay/page-lessons.js).
## Same style as the spar's lessons: learn by doing, one short line (the old witch's writing on the marker) and one task
## on the coach card, a soft check, a timeout, {interact} to skip them all.
##   at the guardian   clash  对波   it opens with a beam: raise {guard} into it, mash {attack} to push it back (35 s)
##                     parry  弹反   its slow bolts: raise {guard} the moment one arrives and it flies back (30 s)
##   after the page    charge 二阶   hold {cast} until the circle fills, release: the charged form just learned (45 s)
##                     fusion 合咏   a charged spell meets another element: a fusion (60 s; a thunder page: a 10 s pointer)
## The guardian's own moves (the beam 2.5 s after it rises and at phase 2, the slow volley) are combat's guardians.gd;
## while the clash beat is open this sets guardians.clash_foe, so the beam returns every 12 s.
## Done or skipped: flags.tier2_lessons (no new save field). Events page:lesson {id, how}. `-- --lessons=0` turns them off.

const FIGHT := [{"id": "clash", "max": 35.0}, {"id": "parry", "max": 30.0}]
const PAGE := [{"id": "charge", "max": 45.0}, {"id": "fusion", "max": 60.0}]
## thunder fuses only into another charged form (a tornado, a rain cloud, a pillar): there the fusion lesson is a pointer
const POINTER_ONLY := {"thunder": 10.0}

var T
var L = null      # {list, kind, i, t, shown, el, e, skip}


func _init(trials) -> void:
	T = trials
	G.on("wilds:guardian", func(ev):
		if ev is Dictionary and ev.get("enemy") != null and _wanted() and L == null:
			begin("fight", str(ev.get("el", "")), ev.enemy))
	G.on("wilds:page", func(ev):
		if ev is Dictionary and not ev.get("knew", false) and _wanted():
			begin("page", str(ev.get("el", "")), null))
	G.on("beam:struggle", func(ev):
		if ev is Dictionary and ev.get("state") == "end" and ev.get("winner") == "player":
			complete("clash"))
	G.on("spell:clash", func(ev):
		if ev is Dictionary and ev.get("result") == "reflect":
			var d = ev.get("defender")
			if d == null or (d is String and d == "player") or (d is Object and d == G.sys("player")):
				complete("parry"))
	G.on("enemy:read", func(ev):
		if ev is Dictionary and ev.get("parry", false):
			complete("parry"))
	G.on("spell:cast", func(ev):
		if L != null and ev is Dictionary and _is_her(ev.get("caster")) and ev.get("form") == "big" and str(ev.get("spell", "")) == str(L.el):
			complete("charge"))
	G.on("element:combo", func(ev):
		if ev is Dictionary and ev.get("kind") == "fusion" and str(ev.get("team", "")) != "enemy":
			complete("fusion"))


static func _is_her(c) -> bool:
	return (c is String and c == "player") or (c is Object and c == G.sys("player"))


func _wanted() -> bool:
	return not T.flag("tier2_lessons") and str(G.params.get("lessons", "")) != "0"


func _key(k: String) -> String:
	return "gameplay.wilds.pages.lesson." + k


func begin(kind: String, el: String, e) -> void:
	end()
	L = {"list": FIGHT if kind == "fight" else PAGE, "kind": kind, "i": 0, "t": 0.0, "shown": false, "el": el, "e": e, "skip": null}
	var I = G.sys("interact")
	if I:
		# lowest priority: any real interactable in reach wins E
		L.skip = I.add({"get_pos": func(_o = null): return T.player_pos() + Vector3(0, 1, 0), "radius": 3.0, "priority": -10,
			"broom": true, "enabled": func(): return L != null, "prompt": func(): return G.t(_key("skip")),
			"on_interact": func(): finish("skip")})
	_clash_foe()


func end() -> void:
	if L == null:
		return
	if L.skip != null and L.skip.has_method("remove"):
		L.skip.remove()
	var ui = G.sys("ui")
	if ui:
		ui.coach({})
	L = null
	_clash_foe()


func finish(how: String) -> void:
	if how == "skip" or (L != null and L.kind == "page"):
		T.set_flag("tier2_lessons", true)
		T.save_quiet()
	G.emit("page:lesson", {"id": "all", "how": how})
	end()


func beat():
	return L.list[L.i] if L != null and L.i < L.list.size() else null


func complete(id: String, how := "done") -> void:
	var b = beat()
	if b == null or b.id != id or not L.shown:
		return
	G.emit("page:lesson", {"id": id, "how": how})
	if how == "done":
		var ui = G.sys("ui")
		if ui:
			ui.coach({"done": true})
		T.sfx("ui_confirm", {"vol": 0.55})
	L.i += 1
	L.t = 0.0
	L.shown = false
	if L.i >= L.list.size():
		if L.kind == "page":
			finish("done")
		else:
			end()
	_clash_foe()


## guardians.gd: while the clash beat is open its beam comes again every 12 s (a lost struggle is a chance to retry)
func _clash_foe() -> void:
	var C = G.sys("combat")
	if C == null or C.get("guardians") == null:
		return
	var b = beat()
	C.guardians.clash_foe = L.e if L != null and L.kind == "fight" and b != null and b.id == "clash" else null


func update(dt: float) -> void:
	if L == null or G.mode != "play":
		return
	var b = beat()
	if b == null:
		return
	# the fight's lessons end with the fight (she left, it fell)
	if L.kind == "fight":
		var C = G.sys("combat")
		var e = L.e
		if e == null or not is_instance_valid(e) or e.dead or C == null or not C.enemies.has(e):
			end()
			return
	if not L.shown:
		L.shown = true
		var el := str(L.el)
		var name := G.t("spells.book." + el + ".big")
		var task := _key("fusion." + el) if b.id == "fusion" else _key(b.id + ".task")
		var text := G.t(task, {"name": name})
		var S = G.sys("story")
		if S and S.has_method("fill"):
			text = S.fill(text)
		var ui = G.sys("ui")
		if ui:
			ui.coach({"who": G.t(_key("who")), "line": G.t(_key(b.id + ".line")), "task": text, "n": L.i + 1, "of": L.list.size()})
	L.t += dt
	var mx: float = float(POINTER_ONLY.get(str(L.el), b.max)) if b.id == "fusion" else float(b.max)
	if L.t >= mx:
		complete(b.id, "timeout")


## tests: {list: fight | page, beat, shown, t} or null
func state():
	if L == null:
		return null
	var b = beat()
	return {"list": L.kind, "beat": b.id if b != null else null, "shown": L.shown, "t": snappedf(L.t, 0.1)}
