extends Node
## errands — the roadside errands (web src/gameplay/errands.js; data data/gen/errands.json ERRANDS / ERRAND_NPCS / HAT /
## FORD / STOVE; words + dialogue scripts gameplay.errands.*). Five small side stories given by travellers met at
## landmarks along the route:
##   er_letter  carry a letter from the moor farm (marta) to the sister at the west farm (greta) and her reply back
##   er_hat     the painter's (otto) hat torn off by the wind rides across the moor: chase it on the broom; a wind spell
##              that passes near it carries it back toward her; uncaught, it settles in the tallest snag (hat.gd)
##   er_stove   light the shepherd's (hanna) rain-soaked stove with fire (a lantern reactor: the element rules)
##   er_ford    freeze the ford below the broken bridge with ice; the carter (tomas) pushes his cart across (ford.gd)
##   er_stars   the stray stars' note read aloud to a witch (ilse) at the city road (6 stars found; after majo_named)
## They need the broom (state.abilities.broom), run only in G.mode "play", and a traveller steps aside while the
## tracked main-quest step needs a spot within ERRAND_CLEAR 220 m (a running errand keeps hers). The travellers are
## travellers.gd (journey-cast bodies, recoloured); props props.gd. Mid-states (the flying hat, the ice, the crossing)
## are physical and not saved.
## State: save.state.errands = {list: {id: {s: "active" | "done", step, v}}, keep: {keepsake: 1}, seen: {npc: 1}}.
## Events: errand:accepted {id}, errand:step {id, step}, errand:done {id}. docs/systems/errands.md.
##
##   var E = G.sys("errands")
##   E.state(id) · E.step_of(id) · E.is_open(id) · E.accept(id) · E.advance(id) · E.complete(id, o) · await E.talk(npc)
##   E.markers() · E.journal() · E.tracker() · E.npc(id) (cast / dialogue) · E.name_of(id) · E.seen(id) · E.target(id)
##   E.hat · E.ford · E.stove · E.travellers

const MARK_GIVER := "#e8c890"
const MARK_ACTIVE := "#ffe2a0"

var D: Dictionary = {}                # data/gen/errands.json
var errands: Array = []               # ERRANDS rows
var by_id: Dictionary = {}
var npcs: Dictionary = {}             # ERRAND_NPCS
var giver_of: Dictionary = {}         # npc id -> errand row
var root: Node3D
const Ferry := preload("res://systems/errands/ferry.gd")
const Guild := preload("res://systems/errands/guild.gd")
const SearchHelp := preload("res://systems/quests/search_help.gd")
var ferry
var guild
var travellers: ErrandTravellers
var hat: ErrandHat
var ford: ErrandFord
var stove: Dictionary = {}            # {st (props), pos, col, reactor, puff_t}
var markers_dirty := true
var ready_ok := false
var time := 0.0
var blocked: Dictionary = {}          # errand id -> true while the main story needs the spot
var talking := false
var _block_t := 0.0
var _mark_t := 0.0
var _last_mk := ""
var _hooked := false
var _handles: Array = []


class Npc:
	extends RefCounted
	## what the story's cast / dialogue asks for an errand traveller (systems/cast actor() / pos_of())
	var id := ""
	var E

	var actor:
		get:
			return E.travellers.actor(id) if E.travellers else null
	var pos:
		get:
			var n = E.travellers.get_npc(id) if E.travellers else null
			return n.pos if n else Vector3.ZERO
	var present: bool:
		get:
			return E.travellers != null and E.travellers.is_present(id)

	func pos_of():
		return E.travellers.pos_of(id) if E.travellers else null


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and ford:
		ford.reactor = null  # the water reactor in turn owns the ford


func setup() -> void:
	D = G.data("errands", {})
	if not (D is Dictionary) or D.is_empty():
		push_warning("[errands] no data/gen/errands.json")
		return
	errands = D.get("ERRANDS", [])
	npcs = D.get("ERRAND_NPCS", {}).duplicate()
	if G.sys("world"):
		npcs[Ferry.NPC] = Ferry.ACTOR
	for e in errands:
		by_id[str(e.id)] = e
		giver_of[str(e.giver)] = e
	root = Node3D.new()
	root.name = "errands"
	(G.world_root if G.world_root else self).add_child(root)
	travellers = ErrandTravellers.new(root, npcs, resolve_at, _present, _place_of)
	travellers.near_r = float(D.get("NPC_NEAR", 140))
	travellers.far_r = float(D.get("NPC_FAR", 165))
	hat = ErrandHat.new(self, D.get("HAT", {}))
	ford = ErrandFord.new(self, D.get("FORD", {}))
	if G.sys("world"):
		ferry = Ferry.new(self)
		guild = Guild.new(self)
		ford.init(root)
		hat.init(root)
		_init_stove()
		_dress()
	# the hat sits on the painter's head whenever his actor is built
	var otto := travellers.get_npc("otto")
	if otto:
		otto.props.append({"on_spawn": func(rig): hat.wear(rig), "on_erase": func(rig): hat.on_erase(rig)})
	var I = G.sys("interact")
	if I:
		for id in npcs:
			_handles.append(I.add({
				"get_pos": _talk_pos.bind(str(id)),
				"radius": 2.8, "priority": 3, "broom": true,
				"enabled": _talk_enabled.bind(str(id)),
				"prompt": func(): return tt("prompt.talk", {"name": tt("name." + str(id))}),
				"on_interact": func(): talk(str(id)),
			}))
	G.on("spell:cast", _on_cast)
	G.on("wilds:star", _on_star)
	ready_ok = true


func _talk_pos(_out, id: String):
	var n = travellers.get_npc(id)
	return n.pos + Vector3(0, 0.9, 0) if n and travellers.is_present(id) else null


func _talk_enabled(id: String) -> bool:
	var n = travellers.get_npc(id)
	return n != null and travellers.is_present(id) and can_talk() and n.walk == null


func _on_cast(ev) -> void:
	if not (ev is Dictionary) or str(ev.get("spell", "")) != "wind" or not _by_player(ev.get("caster")):
		return
	if ev.get("failed", false) or not (ev.get("pos") is Vector3 and ev.get("dir") is Vector3):
		return
	var dir := (ev.dir as Vector3).normalized()
	if hat:
		hat.gust(ev.pos, dir)
	if ferry:
		ferry.gust(ev.pos, dir)


func _on_star(_ev) -> void:
	if step_of("er_stars") == "stars":
		check_now("er_stars")
	dirty()


static func _by_player(c) -> bool:
	if c is String:
		return c == "player"
	return c != null and is_same(c, G.sys("player"))


func start(_loaded = null) -> void:
	if not ready_ok:
		return
	estate()
	# dialogue hook: the gust that takes the painter's hat (gameplay.errands.dlg.er_hat_offer)
	var S = G.sys("story")
	if S and S.get("dialogue") and not _hooked:
		S.dialogue.hook("errand", _dlg_hook)
		_hooked = true
	refresh_blocked()
	if hat:
		hat.restore()
	if ford:
		ford.restore()
	if ferry:
		ferry.restore()
	if guild:
		guild.restore()
	if not stove.is_empty():
		var s = step_of("er_stove")
		ErrandProps.stove_light(stove.st, is_done("er_stove") or s == "warm")
	talking = false
	_last_mk = ""
	markers_dirty = true


func _dlg_hook(arg, _ctx) -> void:
	if str(arg) == "hatOff" and hat:
		hat.launch()


# ---- state ----------------------------------------------------------------------------------------------------------------

## save.state.errands, filled with defaults (old saves).
func estate():
	var sv = G.sys("save")
	if sv == null or not (sv.state is Dictionary):
		return null
	var st: Dictionary = sv.state
	if not (st.get("errands") is Dictionary):
		st["errands"] = {}
	var e: Dictionary = st.errands
	for k in ["list", "keep", "seen"]:
		if not (e.get(k) is Dictionary):
			e[k] = {}
	return e


func rec(id: String):
	var es = estate()
	var r = es.list.get(id) if es else null
	return r if r is Dictionary else null


func step_of(id: String):
	var r = rec(id)
	var e = by_id.get(id)
	if r == null or e == null or str(r.get("s", "")) != "active":
		return null
	var steps: Array = e.steps
	var i := int(r.get("step", 0))
	return str(steps[i]) if i >= 0 and i < steps.size() else null


func is_done(id: String) -> bool:
	var r = rec(id)
	return r != null and str(r.get("s", "")) == "done"


func state(id: String):
	return rec(id)


func _sv_state() -> Dictionary:
	var sv = G.sys("save")
	return sv.state if sv and sv.state is Dictionary else {}


func has_broom() -> bool:
	var ab = _sv_state().get("abilities", {})
	return ab is Dictionary and bool(ab.get("broom", false))


func knows(e: Dictionary) -> bool:
	var sp = _sv_state().get("spells", {})
	for s in e.get("needs", []):
		if not (sp is Dictionary) or int(sp.get(s, 0)) <= 0:
			return false
	return true


func _flag(k: String) -> bool:
	var sv = G.sys("save")
	return sv != null and sv.flag(k)


## Is the errand's traveller out (broom, flag, not in the way of the story)?
func open(e: Dictionary) -> bool:
	if _sv_state().is_empty() or not has_broom():
		return false
	if e.has("flag") and not _flag(str(e.flag)) and rec(str(e.id)) == null:
		return false
	return not blocked.get(str(e.id), false)


func is_open(id: String) -> bool:
	return by_id.has(id) and open(by_id[id])


func save_quiet() -> void:
	var sv = G.sys("save")
	if sv and sv.started and not sv.disabled:
		sv.write(true)


func dirty() -> void:
	markers_dirty = true
	var Q = G.sys("quests")
	if Q:
		Q.markers_dirty = true


func accept(id: String) -> bool:
	var es = estate()
	if es == null or es.list.has(id) or not by_id.has(id):
		return false
	es.list[id] = {"s": "active", "step": 0, "v": {}, "met_at": float(_sv_state().get("playTime", 0.0))}
	toast(tt("toast.accepted", {"title": tt("title." + id)}), {"icon": "side", "dur": 3.2})
	sfx("ui_page", {"vol": 0.6})
	G.emit("errand:accepted", {"id": id})
	dirty()
	save_quiet()
	# a step that is already met (the stars already found, the stove already burning, the ford frozen) moves on by itself
	check_now(id)
	return true


func advance(id: String) -> bool:
	var r = rec(id)
	var e = by_id.get(id)
	if r == null or e == null or str(r.get("s", "")) != "active":
		return false
	r["met_at"] = float(_sv_state().get("playTime", 0.0))
	r.step = int(r.get("step", 0)) + 1
	if r.step >= (e.steps as Array).size():
		return complete(id)
	G.emit("errand:step", {"id": id, "step": str(e.steps[r.step])})
	dirty()
	save_quiet()
	return true


func complete(id: String, o: Dictionary = {}) -> bool:
	var es = estate()
	var e = by_id.get(id)
	if es == null or e == null:
		return false
	if not (es.list.get(id) is Dictionary):
		es.list[id] = {"s": "active", "step": 0, "v": {}}
	var r: Dictionary = es.list[id]
	if str(r.get("s", "")) == "done":
		return false
	r.s = "done"
	r.step = (e.steps as Array).size()
	var at = travellers.pos_of(str(e.giver)) if travellers else null
	if not (at is Vector3):
		var P = G.sys("player")
		at = P.pos if P else Vector3.ZERO
	pay(e.get("reward", {}), at)
	var keep := str(e.get("keep", ""))
	if keep != "":
		es.keep[keep] = 1
	if not o.get("silent", false):
		toast(tt("toast.done", {"title": tt("title." + id)}), {"icon": "side", "dur": 3.5})
		sfx("ui_chime", {"vol": 0.6})
		if keep != "":
			later(1.4, func(): toast(tt("toast.keep", {"name": tt("keep." + keep + ".name")}), {"icon": "journal", "dur": 4}))
	G.emit("errand:done", {"id": id})
	if id == "er_hat" and hat:
		hat.state = "home"
		hat.place()
	dirty()
	save_quiet()
	return true


## Pay loot {dust, items: {id: n}} at pos: the wilds' grant, else pickups (collect), else straight into the inventory.
func pay(loot, pos: Vector3) -> void:
	if not (loot is Dictionary) or loot.is_empty():
		return
	var w = G.sys("wilds")
	if w and w.has_method("grant"):
		w.grant(loot, pos)
		return
	var at := pos + Vector3(0, 0.6, 0)
	var col = G.sys("collect")
	var sv = G.sys("save")
	if int(loot.get("dust", 0)) > 0:
		if col and col.has_method("spawn_pickup"):
			col.spawn_pickup("stardust", at, int(loot.dust))
		elif sv:
			sv.add_item("stardust", int(loot.dust))
	var items = loot.get("items", {})
	if items is Dictionary:
		for k in items:
			if col and col.has_method("spawn_pickup"):
				col.spawn_pickup(str(k), at, int(items[k]))
			elif sv:
				sv.add_item(str(k), int(items[k]))


func check_now(id: String) -> void:
	var s = step_of(id)
	if id == "er_stars" and s == "stars" and stars_read():
		advance(id)
		toast(tt("toast.starsReady"), {"icon": "star", "dur": 4})
	if id == "er_stove" and s == "light" and not stove.is_empty() and stove.st.lit:
		advance(id)
	if id == "er_ford" and s == "freeze" and ford.frozen > 0.0:
		ford.freeze()


## Stray stars found (the wilds' count; without the wilds system the saved wilds.stars records).
func star_count() -> int:
	var w = G.sys("wilds")
	if w and w.has_method("star_count"):
		return int(w.star_count())
	var ws = _sv_state().get("wilds", {})
	var st = ws.get("stars", {}) if ws is Dictionary else {}
	var n := 0
	if st is Dictionary:
		for k in st:
			if st[k]:
				n += 1
	return n


func stars_need() -> int:
	return int((by_id.get("er_stars", {}) as Dictionary).get("need", 6))


func stars_read() -> bool:
	return star_count() >= stars_need()


# ---- placement (web resolveAt; the wilds system's when it exists) --------------------------------------------------------

var _lms: Dictionary = {}


## A placement record {lm, x, z, y: [mode, dy]} local to landmark lm (rotated by its angle) → world position.
func resolve_at(lm: String, r: Dictionary) -> Vector3:
	var w = G.sys("wilds")
	if w and w.has_method("resolve_at"):
		var p = w.resolve_at(lm, r)
		if p is Vector3:
			return p
	if _lms.is_empty():
		var ld = G.data("landmarks", {})
		for l in (ld.get("LANDMARKS", []) if ld is Dictionary else []):
			_lms[str(l.id)] = l
	var l = _lms.get(lm)
	var W = G.sys("world")
	if l == null or W == null:
		return Vector3(0, -999, 0)
	var lx := float(l.x)
	var lz := float(l.z)
	var c := cos(float(l.get("angle", 0.0)))
	var sn := sin(float(l.get("angle", 0.0)))
	var x0 := float(r.get("x", 0.0))
	var z0 := float(r.get("z", 0.0))
	var x := lx + x0 * c + z0 * sn
	var z := lz - x0 * sn + z0 * c
	var ym: Array = r.get("y", ["h", 0]) if r.get("y") is Array else ["h", 0]
	var mode := str(ym[0])
	var dy := float(ym[1]) if ym.size() > 1 else 0.0
	var y: float
	match mode:
		"h0":
			y = W.height_at(lx, lz) + dy
		"abs":
			y = dy
		_:
			y = W.height_at(x, z) + dy
	return Vector3(x, y, z)


# ---- who is out where ------------------------------------------------------------------------------------------------------

func _present(npc: String) -> bool:
	if npc == Ferry.NPC:
		return ferry != null and G.sys("save") != null and G.sys("save").started
	if npc == "greta":
		return by_id.has("er_letter") and open(by_id.er_letter) and rec("er_letter") != null
	var e = giver_of.get(npc)
	return e != null and open(e)


func _place_of(id: String):
	if id == Ferry.NPC and ferry:
		return ferry.home
	return ford.place_at() if id == "tomas" and ford and ford.ok else null


## The main story's current target (null when free roaming / no story).
func story_target():
	var S = G.sys("story")
	if S == null or not S.has_method("current"):
		return null
	var step = S.current()
	if not (step is Dictionary):
		return null
	var p = S.target(step)
	return p if p is Vector3 and (p as Vector3).is_finite() else null


## tg: the story target to clear (tests); false = ask the story.
func refresh_blocked(tg = false) -> void:
	if tg is bool:
		tg = story_target()
	var clear := float(D.get("ERRAND_CLEAR", 220))
	for e in errands:
		var b := false
		if tg is Vector3:
			var who: Array = [str(e.giver)]
			if str(e.id) == "er_letter":
				who.append("greta")
			for id in who:
				var n = travellers.get_npc(id)
				if n == null or not travellers.home(id):
					continue
				if Vector2(n.home.x - tg.x, n.home.z - tg.z).length() < clear:
					b = true
		# an errand under way keeps its traveller (the story never asks for these places; this only guards new offers)
		var r = rec(str(e.id))
		if b and r != null and str(r.get("s", "")) == "active":
			b = false
		blocked[str(e.id)] = b


# ---- talking ----------------------------------------------------------------------------------------------------------------

func can_talk() -> bool:
	if G.mode != "play" or talking:
		return false
	var S = G.sys("story")
	if S:
		if S.get("busy"):
			return false
		var dl = S.get("dialogue")
		if dl and dl.get("active"):
			return false
		var sp = S.get("spar")
		if sp and sp.get("active"):
			return false
		var fi = S.get("finale")
		if fi and fi.get("active"):
			return false
	var T = G.sys("trials")
	if T and "race_running" in T and str(T.race_running) != "":
		return false
	return true


func say(script: String, npc: String, vars = null) -> Dictionary:
	var S = G.sys("story")
	var dl = S.get("dialogue") if S else null
	if dl == null:
		return {"result": "yes"}
	var o := {"npc": npc}
	if vars is Dictionary:
		o["vars"] = vars
	var r = await dl.play("gameplay.errands.dlg." + script, o)
	return r if r is Dictionary else {}


## A talk heard to its end (or skipped). One that is cut off, because she leaves for the title in the middle of it, settles
## nothing: the errand waits where it was.
func _told(script: String, npc: String, vars = null) -> bool:
	var r := await say(script, npc, vars)
	return not r.get("aborted", false)


func talk(npc: String) -> void:
	if not can_talk():
		return
	var B = G.sys("byways")
	if B and B.speaks_for(npc):          # one of ours who has a byway as well
		await B.talk(npc)
		return
	talking = true
	if npc == Ferry.NPC and ferry:
		await ferry.talk()
		talking = false
		return
	var e = by_id.get("er_letter") if npc == "greta" else giver_of.get(npc)
	if e == null:
		talking = false
		return
	var id := str(e.id)
	var r = rec(id)
	var s = step_of(id)
	if npc == "greta":
		if s == "deliver":
			if await _told("er_letter_deliver", npc) and step_of(id) == "deliver":
				advance(id)
		else:
			await say("er_letter_greta", npc)
		talking = false
		return
	if r == null:
		var res := await say(id + "_offer", npc)
		# the hat is already gone: she just goes
		if (id == "er_hat" or (res.get("result") == "yes" and knows(e))) and not res.get("aborted", false):
			accept(id)
			if id == "er_hat":
				hat.launch()
		talking = false
		return
	if str(r.get("s", "")) == "done":
		await say(id + "_after", npc)
		talking = false
		return
	var steps: Array = e.steps
	var last := str(steps[steps.size() - 1])
	if s == last and (id != "er_ford" or ford.across):
		var vars = {"note": G.t("gameplay.wilds.note.1")} if id == "er_stars" else null
		if await _told(id + "_" + str(s), npc, vars) and step_of(id) == s:
			complete(id)
		talking = false
		return
	await say(id + "_wait", npc)
	talking = false


# ---- the shepherd's stove --------------------------------------------------------------------------------------------------

func _init_stove() -> void:
	var sd: Dictionary = D.get("STOVE", {})
	if sd.is_empty():
		return
	var st := ErrandProps.stove()
	var pos := resolve_at(str(sd.get("lm", "")), sd)
	if pos.y < -900.0:
		return
	root.add_child(st.group)
	(st.group as Node3D).global_position = pos
	(st.group as Node3D).rotation.y = float((npcs.get("hanna", {}) as Dictionary).get("face", 0.0)) + 0.4
	var col := StaticBody3D.new()
	col.name = "errand_stove_col"
	col.collision_layer = 1
	col.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42
	cyl.height = 1.45
	cs.shape = cyl
	col.add_child(cs)
	root.add_child(col)
	col.global_position = pos + Vector3(0, 0.225, 0)
	stove = {"st": st, "pos": pos, "col": col, "reactor": null, "puff_t": 0.0}
	var el = G.sys("elements")
	if el:
		stove.reactor = el.register({"owner": self, "kind": "lantern", "material": "metal", "pos": pos, "radius": 0.9,
			"height": 1.2, "on": {"ignite": _stove_lit, "light": _stove_lit, "extinguish": func(): return false}})


func _stove_lit() -> bool:
	var st: Dictionary = stove.st
	if st.lit:
		return true
	ErrandProps.stove_light(st, true)
	burst("lantern_ignite", stove.pos + Vector3(0, 0.5, 0))
	sfx("ignite")
	toast(tt("toast.stoveLit"), {"icon": "fire", "dur": 3})
	if step_of("er_stove") == "light":
		advance("er_stove")
	return true


func _stove_tick(dt: float) -> void:
	if stove.is_empty() or not stove.st.lit:
		return
	var cam := G.camera.global_position if G.camera and G.camera.is_inside_tree() else Vector3.INF
	var p: Vector3 = stove.pos
	if cam == Vector3.INF or absf(cam.x - p.x) > 200.0 or absf(cam.z - p.z) > 200.0:
		return
	ErrandProps.stove_tick(stove.st, time)
	stove.puff_t -= dt
	if stove.puff_t <= 0.0:
		stove.puff_t = 1.1
		var g: Node3D = stove.st.group
		burst("steam", p + (stove.st.pipe as Vector3).rotated(Vector3.UP, g.rotation.y))


# ---- set dressing at the travellers' spots -----------------------------------------------------------------------------

func _dress() -> void:
	var W = G.sys("world")
	# the painter's easel beside him, turned so he looks across the canvas toward the moor
	if travellers.home("otto"):
		var otto := travellers.get_npc("otto")
		var f := float((npcs.get("otto", {}) as Dictionary).get("face", 0.0))
		var e := ErrandProps.easel()
		root.add_child(e)
		var x := otto.home.x + sin(f) * 0.8 + cos(f) * 1.0
		var z := otto.home.z + cos(f) * 0.8 - sin(f) * 1.0
		e.global_position = Vector3(x, W.height_at(x, z), z)
		e.rotation.y = f + PI - 0.6
	# a sitting stone for the witch at the road shrine
	if travellers.home("ilse"):
		var ilse := travellers.get_npc("ilse")
		var s := ErrandProps.seat()
		root.add_child(s)
		var y: float = W.height_at(ilse.home.x, ilse.home.z) - 0.02
		s.global_position = Vector3(ilse.home.x, y, ilse.home.z)
		s.rotation.y = float((npcs.get("ilse", {}) as Dictionary).get("face", 0.0))
		travellers.place("ilse", Vector3(ilse.home.x, y + 0.02, ilse.home.z))


# ---- update ----------------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if not ready_ok:
		return
	var sv = G.sys("save")
	if sv == null or not (sv.state is Dictionary):
		return
	time += dt
	var mode := G.mode
	var P = G.sys("player")
	var playing: bool = sv.started and mode == "play" and P != null and not P.dead
	_block_t -= dt
	if _block_t <= 0.0:
		_block_t = 1.0
		refresh_blocked()
	travellers.update(dt)
	if mode == "play" or mode == "talk":
		hat.update(dt, playing, time)
		if guild and P:
			guild.tick(dt, P.pos)
	if mode == "play":
		ford.update(dt)
		_stove_tick(dt)
		if playing and ferry:
			ferry.update(dt, P.pos)
	# seen travellers (map pins), compass
	if P and playing:
		var es = estate()
		for n in travellers.list:
			if n.on and not es.seen.has(n.id) and absf(n.pos.x - P.pos.x) < 90.0 \
					and Vector2(n.pos.x - P.pos.x, n.pos.z - P.pos.z).length() < 90.0:
				es.seen[n.id] = 1
				dirty()
	_mark_t -= dt
	if _mark_t <= 0.0 and mode == "play":
		_mark_t = 0.5
		_push_compass()


# ---- providers -------------------------------------------------------------------------------------------------------------

## Where the errand wants her next (the traveller to talk to, the hat, the stove, the ford), else null.
func target(id: String):
	var e = by_id.get(id)
	var s = step_of(id)
	if e == null or s == null:
		return null
	if id == "er_hat" and s == "chase":
		return hat.pos
	if id == "er_stove" and s == "light":
		return stove.pos if not stove.is_empty() else null
	if id == "er_ford" and s == "freeze":
		return ford.mid if ford.ok else null
	if id == "er_stars" and s == "stars":
		return null
	var who := "greta" if id == "er_letter" and s == "deliver" else str(e.giver)
	if not travellers.home(who):
		return null
	return travellers.get_npc(who).pos


## Map pins (story's map provider): a traveller with something to ask (seen), the next target of a running errand.
func markers() -> Array:
	var out: Array = []
	if estate() == null or travellers == null:
		return out
	for e in errands:
		var id := str(e.id)
		var r = rec(id)
		if r == null and open(e) and travellers.home(str(e.giver)) and seen(str(e.giver)):
			var h: Vector3 = travellers.get_npc(str(e.giver)).home
			out.append({"x": h.x, "z": h.z, "icon": "side", "label": tt("name." + str(e.giver)), "kind": "quest", "color": MARK_GIVER})
		if r != null and str(r.get("s", "")) == "active":
			var p = target(id)
			if p is Vector3:
				out.append({"x": p.x, "z": p.z, "icon": "side", "label": tt("title." + id), "kind": "quest", "color": MARK_ACTIVE})
	if guild:
		guild.mark_route(out)
	return out


## The tracked errand (nearest active target): {e, d} or {}.
func _tracked() -> Dictionary:
	var P = G.sys("player")
	if P == null or estate() == null:
		return {}
	var best = null
	var bd := INF
	for e in errands:
		var r = rec(str(e.id))
		if r == null or str(r.get("s", "")) != "active":
			continue
		var p = target(str(e.id))
		# an errand without one place (the stray stars) never outranks one she can walk to
		var d := Vector2(p.x - P.pos.x, p.z - P.pos.z).length() if p is Vector3 else INF
		if best == null or d < bd:
			bd = d
			best = e
	return {"e": best, "d": bd} if best != null else {}


## An uncollected star within the search card's reach: the only time "find the stars" speaks over the main quest.
func _star_near() -> bool:
	var w = G.sys("wilds")
	return w != null and not SearchHelp.nearest_star(w.star_list, G.sys("player").pos).is_empty()


func objective(id: String) -> String:
	var s = step_of(id)
	if s == null:
		return ""
	return tt("steps." + id + "." + str(s), {"n": mini(star_count(), stars_need()), "need": stars_need()})


## HUD tracker for quests._sync_ui: an accepted errand near its target (or any once no quest is active), else {}.
func tracker() -> Dictionary:
	var tr := _tracked()
	if tr.is_empty():
		return {}
	var Q = G.sys("quests")
	var free: bool = Q == null or (Q.active() as Array).is_empty()
	var id := str(tr.e.id)
	if not free and float(tr.d) > float(D.get("TRACK_NEAR", 700)) and not (id == "er_hat" and hat.state == "fly") \
			and not (id == "er_stars" and step_of(id) == "stars" and _star_near()):
		return {}
	return {"source_id": id, "title": tt("title." + id), "objective": objective(id)}


func _push_compass() -> void:
	var ui = G.sys("ui")
	if ui == null or not ui.has_method("set_markers"):
		return
	var list: Array = []
	var tr := _tracked()
	if not tr.is_empty():
		var id := str(tr.e.id)
		var p = target(id)
		if p is Vector3:
			list.append({"id": "errand_" + id, "pos": p + Vector3(0, 0.3 if id == "er_hat" else 2.0, 0), "icon": "side",
				"kind": "quest", "label": tt("title." + id), "color": MARK_ACTIVE})
	# a traveller with something to ask, close by
	var P = G.sys("player")
	if P:
		for e in errands:
			if rec(str(e.id)) != null or not open(e) or not travellers.home(str(e.giver)):
				continue
			var h: Vector3 = travellers.get_npc(str(e.giver)).home
			if Vector2(h.x - P.pos.x, h.z - P.pos.z).length() < 120.0:
				list.append({"id": "errand_giver_" + str(e.giver), "pos": h + Vector3(0, 2.2, 0), "icon": "side", "kind": "quest",
					"label": tt("name." + str(e.giver)), "color": MARK_GIVER})
	var key := ""
	for m in list:
		var mp: Vector3 = m.pos
		key += "%s%d,%d,%d;" % [m.id, roundi(mp.x), roundi(mp.y), roundi(mp.z)]
	if key != _last_mk:
		_last_mk = key
		ui.set_markers(list, "errand")


## Journal page entries (the 旅途见闻 page): {list, keeps, done, active, of}.
func journal() -> Dictionary:
	var es = estate()
	if es == null:
		return {}
	var list: Array = []
	var nd := 0
	var na := 0
	for e in errands:
		var id := str(e.id)
		var r = rec(id)
		var known: bool = r != null or seen(str(e.giver))
		var st := str(r.get("s", "")) if r != null else "open"
		if st == "done":
			nd += 1
		elif st == "active":
			na += 1
		list.append({"id": id, "known": known, "state": st, "title": tt("title." + id) if known else tt("page.unknown"),
			"desc": tt("desc." + id) if known else "",
			"objective": objective(id) if st == "active" else (tt("done." + id) if st == "done" else ""),
			"place": tt("name." + str(e.giver)), "region": str(e.get("region", ""))})
	var keeps: Array = []
	for e in errands:
		var k := str(e.get("keep", ""))
		if k != "" and es.keep.get(k):
			keeps.append({"id": k, "name": tt("keep." + k + ".name"), "text": tt("keep." + k + ".text")})
	if guild:
		guild.add_keepsake(keeps)
	return {"list": list, "keeps": keeps, "done": nd, "active": na, "of": list.size()}


## A traveller for the story's dialogue / cast: an object with actor, pos, present, pos_of(); null for unknown ids.
var _npc_objs: Dictionary = {}


func npc(id: String):
	if not npcs.has(id) or travellers == null:
		var B = G.sys("byways")
		return B.npc(id) if B else null   # the byways' people are asked for by the same door
	if not _npc_objs.has(id):
		var x := Npc.new()
		x.id = id
		x.E = self
		_npc_objs[id] = x
	return _npc_objs[id]


func name_of(id: String):
	var B = G.sys("byways")
	return tt("name." + id) if npcs.has(id) else (B.name_of(id) if B else null)


func seen(id: String) -> bool:
	var es = estate()
	return es != null and es.seen.has(id)


# ---- small helpers -----------------------------------------------------------------------------------------------------

func tt(k: String, args: Dictionary = {}) -> String:
	return G.t("gameplay.errands." + k, args)


func toast(text: String, o: Dictionary = {}) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(text, o)


func later(sec: float, fn: Callable) -> void:
	get_tree().create_timer(sec, false).timeout.connect(fn)


func sfx(name: String, o: Dictionary = {}) -> void:
	var a = G.sys("audio")
	if a:
		a.sfx(name, o)


## web burst names the fx system does not have yet play their nearest kin
const FX_KIN := {"lantern_ignite": "ignite"}
const _FxRecipes := preload("res://systems/fx/recipes.gd")


func burst(name: String, at: Vector3, o: Dictionary = {}) -> void:
	var fx = G.sys("fx")
	if fx:
		fx.burst(name if _FxRecipes.BURSTS.has(name) or not FX_KIN.has(name) else FX_KIN[name], at, o)
