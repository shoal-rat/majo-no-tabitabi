extends RefCounted
## ep2_lib — helpers shared by chapter two's client scenes (systems/story/client/ep2_*.gd) and its stage (ep2_stage.gd):
## text and coach cards, waiting on the journey's checkpoint, the chapter's choice ledger, temporary hotspots, simple
## props in the cel look, and her casts. Scripts: docs/story/scripts/ep2-*.md; data: data/story/ep2/*.json.
##
##   const X = preload("res://systems/story/client/ep2_lib.gd")
##   X.text(key, args) · X.coach(key, args, dur) · await X.say(id, opts) · await X.until(ok, cond, max_s) · await X.wait(ok, s)
##   X.lget(k, d) / X.lset(k, v) (K6 vars ep2_<k>) · X.ep1(k, d) · X.vars() · X.hot(at, prompt, fn, opts) · X.unhot(h)
##   X.root() · X.mat(id) · X.box(size, mat, at, parent) · X.cyl(r_top, r_bottom, h, sides, mat, at, parent)
##   X.cast_hits(e, element, p, r) → bool (her cast e from spell:cast passes within r m of p)
##   await X.bark(ok, id) (a script's lines as overheard subtitles; she keeps control) · await X.cut(at, face) (fade,
##   place her, fade back) · await X.draw_up(ok, who, seat, turn) (on her broom: before them, eye to eye) ·
##   await X.seated(ok, seat, play) (she sits on a stool of the stage while play runs) ·
##   X.marker(at, parent) (a glowing ring to fly through)
## Nothing here runs per frame on its own.

const Lens = preload("res://systems/camera/conversation.gd")

const ROOT_NAME := "ep2_props"

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}


static func story():
	return G.sys("story")


## story.ep2.<key> with {args}, and key labels for {cast}, {thread} …
static func text(key: String, args := {}) -> String:
	var s := G.t("story.ep2." + key, args)
	var S = story()
	return S.fill(s) if S else s


## A coach card (the journey's toast).
static func coach(key: String, args := {}, dur := 6.0) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(text(key, args), {"icon": "main", "dur": dur})


## A client dialogue (story.dlg.client.<id>).
static func say(id: String, opts := {}) -> Dictionary:
	var S = story()
	if S == null:
		return {}
	var kit = S.layer.kit if S.layer else null
	if kit and kit.has_method("say"):
		return await kit.say(id, opts)   # {ep2_x} in a line shows the ledger's value
	return await S.dialogue.play(id, opts)


## Wait (frames) until cond() holds: true. False when the journey moved on (ok() false) or after max_s game seconds.
static func until(ok: Callable, cond: Callable, max_s := 1.0e9) -> bool:
	var t := 0.0
	while not cond.call():
		if not ok.call() or t > max_s:
			return false
		await G.frame
		t += G.get_process_delta_time()
	return ok.call()


## A short beat (game seconds), cut when the journey moves on: false then.
static func wait(ok: Callable, sec: float) -> bool:
	var t := 0.0
	while t < sec:
		if not ok.call():
			return false
		await G.frame
		t += G.get_process_delta_time()
	return ok.call()


# ---- the choice ledger (K6 storage: state.story.ledger, vars ep2_<name>, defaults in ledger.json) -----------------

static var _defaults = null


## The defaults (data/story/ep2/ledger.json).
static func defaults() -> Dictionary:
	if _defaults == null:
		var d = preload("res://systems/story/layer.gd")._data("ledger")
		_defaults = d if d is Dictionary else {}
	return _defaults


## The saved vars (state.story.ledger: only vars that were written).
static func ledger() -> Dictionary:
	var S = story()
	if S == null:
		return {}
	var st: Dictionary = S.story_state()
	if not (st.get("ledger") is Dictionary):
		st["ledger"] = {}
	return st.ledger


static func _v(k: String) -> String:
	return k if k.begins_with("ep") and k.contains("_") else "ep2_" + k


## A story var: "fire" → ep2_fire (a name with its chapter prefix is read as it is).
static func lget(k: String, d = null):
	var v := _v(k)
	var K = kit_ledger()
	if K:
		return K.get_var(v) if K.has(v) else d
	var l := ledger()
	if l.has(v):
		return l[v]
	return defaults().get(v, d)


static func lset(k: String, value) -> void:
	var v := _v(k)
	var K = kit_ledger()
	if K:
		K.set_var(v, value)
		return
	ledger()[v] = value
	G.emit("ledger:set", {"var": v, "value": value})


## The story kit's ledger (K6), when the layer has one (the same store, state.story.ledger).
static func kit_ledger():
	var S = story()
	var L = S.get("layer") if S else null
	var kit = L.get("kit") if L else null
	return kit.ledger if kit else null


## A choice chapter one wrote (ep1_<name>): the shared ledger, else chapter one's stand-in (state.story.ep1), else d.
static func ep1(k: String, d = null):
	var v := k if k.begins_with("ep1_") else "ep1_" + k
	var S = story()
	if S == null:
		return d
	var st: Dictionary = S.story_state()
	for bag in ["ledger", "ep1"]:
		var b = st.get(bag)
		if b is Dictionary and b.has(v):
			return b[v]
	return d


## The vars dialogue text reads ({ep2_x} in a line): defaults with the saved values over them.
static func vars() -> Dictionary:
	var K = kit_ledger()
	if K:
		return K.all()
	var out := defaults().duplicate()
	out.merge(ledger(), true)
	return out


# ---- hotspots ---------------------------------------------------------------------------------------------------------

## A temporary "press E" spot: at = Vector3 or Callable(out) -> Vector3; prompt = story.prompt.<key>.
## opts: radius (2.6), priority (9), broom (false), enabled (Callable).
static func hot(at, prompt: String, fn: Callable, opts := {}):
	var I = G.sys("interact")
	if I == null:
		return null
	var o := {"radius": float(opts.get("radius", 2.6)), "priority": int(opts.get("priority", 9)),
		"broom": bool(opts.get("broom", false)), "on_interact": fn,
		"prompt": func(): return G.t("story.prompt." + prompt)}
	if at is Callable:
		o["get_pos"] = at
	else:
		o["pos"] = at
	if opts.get("enabled") is Callable:
		o["enabled"] = opts.enabled
	return I.add(o)


static func unhot(h) -> void:
	if h != null and h.has_method("remove"):
		h.remove()


# ---- props --------------------------------------------------------------------------------------------------------------

## The node chapter two's props hang under (in the world, made once).
static func root() -> Node3D:
	var w: Node3D = G.world_root
	if w == null:
		return null
	var r := w.get_node_or_null(ROOT_NAME) as Node3D
	if r == null:
		r = Node3D.new()
		r.name = ROOT_NAME
		w.add_child(r)
	return r


static func mat(id: String) -> Material:
	if _mats.has(id):
		return _mats[id]
	var m: Material
	match id:
		"wood": m = Look.toon(Color("6e5138"), {"surface": "wood"})
		"darkwood": m = Look.toon(Color("4a3828"), {"surface": "wood"})
		"bark": m = Look.toon(Color("5d4a36"), {"surface": "bark"})
		"stone": m = Look.toon(Color("8f877c"), {"surface": "stone"})
		"soot": m = Look.toon(Color("3a3430"), {"surface": "stone"})
		"ash": m = Look.toon(Color("6a6460"), {"surface": "earth"})
		"rock_a": m = Look.toon(Color("b9875a"), {"surface": "rock"})
		"rock_b": m = Look.toon(Color("a2704a"), {"surface": "rock"})
		"rock_c": m = Look.toon(Color("cf9f70"), {"surface": "rock"})
		"rock_d": m = Look.toon(Color("8c5e3e"), {"surface": "rock"})
		"cloth": m = Look.toon(Color("7a5c4a"), {"surface": "cloth"})
		"cloth_b": m = Look.toon(Color("c9b48c"), {"surface": "cloth"})
		"bread": m = Look.toon(Color("d8a45c"), {"surface": "cloth"})
		"tile": m = Look.toon(Color("9c5a4a"), {"surface": "tile"})
		"brass": m = Look.toon(Color("c9a24a"), {"surface": "metal"})
		"iron": m = Look.toon(Color("3f3b38"), {"surface": "metal"})
		"paper": m = Look.toon(Color("efe6cf"), {"surface": "paper"})
		"plaster": m = Look.toon(Color("e2cfab"), {"surface": "plaster"})
		"moss_clean": m = Look.toon(Color("a9a196"), {"surface": "tile"})
		"cat": m = Look.toon(Color("2a2626"), {"surface": "cloth"})
		"red": m = Look.toon(Color("b4523c"), {"surface": "cloth"})
		"water":
			var w := StandardMaterial3D.new()
			w.albedo_color = Color(0.20, 0.30, 0.34, 0.92)
			w.metallic = 0.6
			w.roughness = 0.04
			w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m = w
		"glow":
			var g := StandardMaterial3D.new()
			g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			g.albedo_color = Color(0.62, 0.78, 1.0, 0.55)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			g.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = g
		"ember":
			var e := StandardMaterial3D.new()
			e.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			e.albedo_color = Color(1.0, 0.55, 0.2)
			m = e
		"coals":   # the bed of a fire under its flames: a deep red glow, darker than the flames' orange
			var e := StandardMaterial3D.new()
			e.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			e.albedo_color = Color(0.42, 0.1, 0.025)
			m = e
		_:
			m = Look.toon(Color("8a8a8a"), {})
	_mats[id] = m
	return m


static func box(sz: Vector3, mat_id: String, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var k := "b%.3f_%.3f_%.3f" % [sz.x, sz.y, sz.z]
	if not _meshes.has(k):
		var bm := BoxMesh.new()
		bm.size = sz
		_meshes[k] = bm
	var o := MeshInstance3D.new()
	o.mesh = _meshes[k]
	o.material_override = mat(mat_id)
	o.position = at
	parent.add_child(o)
	return o


static func cyl(r_top: float, r_bottom: float, h: float, sides: int, mat_id: String, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var k := "c%.3f_%.3f_%.3f_%d" % [r_top, r_bottom, h, sides]
	if not _meshes.has(k):
		var cm := CylinderMesh.new()
		cm.top_radius = r_top
		cm.bottom_radius = r_bottom
		cm.height = h
		cm.radial_segments = sides
		cm.rings = 1
		_meshes[k] = cm
	var o := MeshInstance3D.new()
	o.mesh = _meshes[k]
	o.material_override = mat(mat_id)
	o.position = at
	parent.add_child(o)
	return o


static func sphere(r: float, mat_id: String, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var k := "s%.3f" % r
	if not _meshes.has(k):
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 10
		sm.rings = 6
		_meshes[k] = sm
	var o := MeshInstance3D.new()
	o.mesh = _meshes[k]
	o.material_override = mat(mat_id)
	o.position = at
	parent.add_child(o)
	return o


## A static collider box (layer 1) under parent.
static func solid_box(sz: Vector3, at: Vector3, parent: Node3D, yaw := 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	b.add_child(cs)
	b.position = at
	b.rotation.y = yaw
	parent.add_child(b)
	return b


static func solid_cyl(r: float, h: float, at: Vector3, parent: Node3D) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	b.add_child(cs)
	b.position = at
	parent.add_child(b)
	return b


# ---- her casts ------------------------------------------------------------------------------------------------------

## spell:cast payload e is hers, of `element` ("" = any), and its line from e.pos along e.dir passes within r m of p
## (and p lies ahead of her, within reach m).
static func cast_hits(e, element: String, p: Vector3, r: float, reach := 30.0) -> bool:
	if not (e is Dictionary) or str(e.get("caster", "")) != "player":
		return false
	if element != "" and str(e.get("spell", "")) != element:
		return false
	var o = e.get("pos")
	var d = e.get("dir")
	if not (o is Vector3) or not (d is Vector3) or (d as Vector3).length_squared() < 1e-6:
		return false
	var dir: Vector3 = (d as Vector3).normalized()
	var to: Vector3 = p - (o as Vector3)
	var along := to.dot(dir)
	if along < -1.0 or along > reach:
		# right under her feet still counts when she stands on it
		return to.length() < r
	return (to - dir * along).length() < r


## Her cast was the big form (charged).
static func is_big(e) -> bool:
	return e is Dictionary and str(e.get("form", "")) == "big"


## Horizontal distance.
static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func player():
	return G.sys("player")


## Chapter two's stage (ep2_stage.gd, a child of the story layer), or null.
static func stage():
	var S = story()
	var L = S.get("layer") if S else null
	if L and L.has_method("module"):
		return L.module("ep2")
	var list = L.get("stages") if L else null
	if list is Array:
		for n in list:
			if n is Node and str(n.name) == "ep2_stage":
				return n
	return null


## Wait for her to press E at `at` (a temporary hotspot, prompt story.prompt.<prompt>); false when the journey moved on.
static func press(ok: Callable, at, prompt: String, opts := {}) -> bool:
	var st := {"hit": false}
	var h = hot(at, prompt, func(): st.hit = true, opts)
	var r := await until(ok, func(): return st.hit)
	unhot(h)
	return r


## A save flag (journal notes show by flag).
static func flag(k: String, v = true) -> void:
	var sv = G.sys("save")
	if sv:
		sv.set_flag(k, v)


## The spells system knows the spell.
static func knows(spell: String) -> bool:
	var sp = G.sys("spells")
	return sp != null and sp.knows(spell)


## Listen to a G event for the life of a scene: returns the callable to pass to off().
## A broken thing at `at` that 溯光 takes back (a rewind site `site`, restored as `type`): returns once it is back (true)
## or the journey moved on (false). Fail forward: a rewind that took nothing back counts as a miss (the hint after 3);
## after 5, any rewind within 12 m does it. No 溯光 yet (an old save): a press spot `prompt` sets it back by hand.
static func rewind_site(ok: Callable, site: String, type: String, at: Vector3, hint: String, prompt: String) -> bool:
	var craft = G.sys("craft")
	var rw = craft.get("rewind") if craft else null
	var rec = null
	if rw and rw.has_method("remember"):
		rec = rw.remember({"site": site, "type": type, "x": at.x, "y": at.y + 0.05, "z": at.z})
	var st := {"done": false, "miss": 0, "t": 0.0, "check": -1.0}
	var restored := func(e):
		if e is Dictionary and e.get("rec") is Dictionary and str(e.rec.get("site", "")) == site:
			st.done = true
	var miss := func():
		st.miss += 1
		if st.miss == 3:
			coach(hint)
	var ran := func(e):
		if st.done or not (e is Dictionary) or not (e.get("pos") is Vector3):
			return
		var d := flat(e.pos, at)
		if st.miss >= 5 and d < 12.0:
			st.done = true
		elif d < 2.0:
			st.check = st.t + 2.8   # on the spot: a miss only if nothing came back by then
		else:
			miss.call()
	var on_res := on("craft:restored", restored)
	var on_run := on("craft:rewind", ran)
	var h = null
	if craft == null or not craft.knows("rewind"):
		var by_hand := func(): st.done = true
		h = hot(at, prompt, by_hand, {"radius": 2.8})
	var watch := func() -> bool:
		st.t += G.get_process_delta_time()
		if st.check > 0.0 and st.t > st.check:
			st.check = -1.0
			if not st.done:
				miss.call()
		return st.done
	var back := await until(ok, watch)
	unhot(h)
	off("craft:restored", on_res)
	off("craft:rewind", on_run)
	if rw and rec != null and rw.get("sites") is Array:
		rw.sites.erase(rec)
	if craft:
		for p in craft.parts_near(at, 2.5):
			if p is Object and str(p.get("type")) == type:
				craft.remove_part(p)
	return back


static func on(ev: String, fn: Callable) -> Callable:
	G.on(ev, fn)
	return fn


static func off(ev: String, fn: Callable) -> void:
	G.off(ev, fn)


## A dialogue choice index (0-based) from a say() result, or -1.
static func choice(ctx) -> int:
	if ctx is Dictionary and ctx.get("choice") != null:
		return int(ctx.choice)
	return -1


## A sound at a point (the audio system's id: bell_small, whoosh …).
static func sfx(id: String, at: Vector3, vol := 1.0, pitch := 1.0) -> void:
	var au = G.sys("audio")
	if au and au.has_method("sfx"):
		au.sfx(id, {"pos": at, "vol": vol, "pitch": pitch})

# ---- overheard lines, story cuts, markers -----------------------------------------------------------------------------

## A client script's lines as subtitles (speaker + line, no dialogue box): she keeps flying. `if` works; no choices.
static func bark(ok: Callable, id: String) -> void:
	var S = story()
	var ui = G.sys("ui")
	if S == null or ui == null or not ui.has_method("coach"):
		return
	var L = S.dialogue.lines(id)
	if not (L is Array):
		return
	var ctx := {"vars": vars()}
	for ln in L:
		if not is_instance_valid(S) or not ok.call():
			return
		if not (ln is Dictionary) or not S.dialogue._eval_if(ln.get("if"), ctx):
			continue
		var t: String = S.dialogue.fill(str(ln.get("text", "")), ctx.vars) if S.dialogue.has_method("fill") else str(ln.get("text", ""))
		var who := str(ln.get("who", ""))
		ui.coach({"who": "" if who == "narrator" else who, "line": t, "dur": 0.0})
		if not await wait(ok, 2.4 + 0.12 * t.length()):
			return
	if is_instance_valid(ui):
		ui.coach({})


## A story cut: the picture fades out, she is put at `at` (facing `face`), it fades back. Off the broom first.
static func cut(at: Vector3, face := 0.0, hold := 0.6, dark := Callable()) -> void:
	var ui = G.sys("ui")
	var P = player()
	if ui:
		await ui.fade(1.0, 0.6)
	if P:
		if P.on_broom:
			P.dismount_broom("ground")
		P.put(at, at.y == 0.0)
		P.yaw = face
	if dark.is_valid():
		dark.call()
	var cam = G.sys("camera")
	if cam and cam.has_method("snap"):
		cam.snap()
	await G.get_tree().create_timer(hold, false).timeout
	if ui:
		await ui.fade(0.0, 0.6)


## The canteen's small table from the side, both stools in the picture: for the narrator's words at dinner and breakfast.
const TABLE_VIEW := {"eye": Vector3(-2111.5, 31.55, -508.95), "aim": Vector3(-2113.1, 31.2, -506.4), "fov": 44.0,
	"shoulder": true}


## She sits on a stool of the stage (`seat`: its foot, and where whoever sits there looks) while `play` runs, and gets up beside
## it behind a blink of the picture. The words begin with a cut, which covers the sitting down; from farther off than a step
## the picture blinks for it too. Where she cannot sit the words are said standing.
static func seated(ok: Callable, seat: String, play: Callable) -> void:
	var P = player()
	var ui = G.sys("ui")
	var at: Vector3 = story().anchor(seat)
	var face: float = story().layer.face(seat)
	var blink: bool = P != null and ui != null and flat(P.pos, at) > 1.9
	if blink:
		P.set_control(false)
		await ui.fade(1.0, 0.35)
		if ok.call():
			P.put(at - Vector3(sin(face), 0, cos(face)) * 0.55, at.y == 0.0)
	if P and P.on_broom:
		P.dismount_broom("ground")
	var sits: bool = P != null and ok.call() and P.stage_seat(at + Vector3(0, 0.064, 0), face)
	if blink:
		ui.fade(0.0, 0.35)
	if ok.call():
		await play.call()
	if sits:
		if ui and ok.call():
			P.set_control(false)
			await ui.fade(1.0, 0.25)
		P.stage_seat()
		if ui:
			ui.fade(0.0, 0.35)
	if P and G.mode == "play":
		P.set_control(true)


## On her broom she draws up before somebody on a balcony or a roof, two metres off (`turn` radians to the side of where
## their seat looks) and eye to eye, wherever they took the tray from her: over their heads, under the slab. She takes the
## first free way there, over a parapet if it must be; with none, or on foot, she stays where she is.
static func draw_up(ok: Callable, who: String, seat: String, turn := 0.0) -> void:
	var P = player()
	var S = story()
	var C = G.sys("cast")
	var W = G.sys("world")
	if P == null or not P.on_broom or C == null or W == null or not C.is_present(who):
		return
	var from: Vector3 = P.pos
	var level: float = Lens.eyes(C.actor(who), C.pos_of(who)).y - (Lens.eyes(P.actor, from).y - from.y)
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
		var yaw: float = S.layer.face(seat) + turn + a
		var to: Vector3 = S.anchor(seat) + Vector3(sin(yaw), 0, cos(yaw)) * 2.0
		to.y = level
		for hump: float in [0.0, 0.7, 1.4]:
			var free := true
			for i in range(1, 9):
				free = free and W.fit(_arc(from, to, hump, i / 8.0), 0.45, 1.5)
			if free:
				await _draw_up(ok, P, from, to, hump, yaw + PI)
				return


## Out first, then up or down (round a slab and its railing); `hump` m higher on the way.
static func _arc(from: Vector3, to: Vector3, hump: float, k: float) -> Vector3:
	var at := from.lerp(to, k)
	at.y = lerpf(from.y, to.y, k * k) + hump * 4.0 * k * (1.0 - k)
	return at


static func _draw_up(ok: Callable, P, from: Vector3, to: Vector3, hump: float, yaw: float) -> void:
	var was: float = P.yaw
	var sec := clampf((from.distance_to(to) + hump) / 4.0, 0.35, 0.9)
	var t := 0.0
	P.set_control(false)
	while t < sec and P.on_broom and ok.call():
		await G.frame
		t += G.get_process_delta_time()
		var k := smoothstep(0.0, 1.0, t / sec)
		P.move_to(_arc(from, to, hump, k))
		P.vel = Vector3.ZERO
		P.broom.speed = 0.0
		P.broom.strafe = 0.0
		P.broom.vy = 0.0
		P.broom.heading = lerp_angle(was, yaw, k)
		P.yaw = P.broom.heading
	if not ok.call():
		P.set_control(true)


## A glowing ring to fly through (faces along `dir`), under the chapter's props.
static func marker(at: Vector3, dir: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.3
	tm.outer_radius = 2.6
	tm.rings = 24
	tm.ring_segments = 6
	m.mesh = tm
	m.material_override = mat("glow")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else root()).add_child(m)
	aim_marker(m, at, dir)
	return m


static func aim_marker(m: MeshInstance3D, at: Vector3, dir: Vector3) -> void:
	m.global_position = at
	m.basis = Basis.IDENTITY
	var d := Vector3(dir.x, 0, dir.z)
	if d.length() > 0.01:
		m.look_at(at + d.normalized(), Vector3.UP)
	m.rotate_object_local(Vector3.RIGHT, PI / 2.0)


## A thinking-board card (K3) now, when the kit has the board (a step's `clue` field gives it when the step is done).
static func card(id: String) -> void:
	var S = story()
	var L = S.get("layer") if S else null
	var kit = L.get("kit") if L else null
	var b = kit.get("board") if kit else null
	if b and b.has_method("give"):
		b.give(id)

