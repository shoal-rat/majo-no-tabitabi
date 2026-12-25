class_name CraftSystem
extends Node
## G.sys("craft") — the witch's craft (web src/craft/*, docs/api/craft.md, docs/systems/craft.md):
##   「牵星线」 star thread: catch a loose part with a fine gold thread, carry it along her aim, push it out / pull it in,
##              turn it ({guard} + mouse, or the turn buttons), let it go.
##   「结星」   star knots: let a held part go while it touches other loose parts and gold knots tie them (Jolt fixed
##              joints, contacts between the pair off). {cast} on a held part snips them.
##   sails:     a tied sail feels the wind (magic.wind_at, else the breeze) and her own wind gusts: a raft sails.
##   「溯光」   the rewind (systems/craft/rewind.gd), fellable trees (trees.gd), learning and sites (lessons.gd).
## Parts are CraftPart rigid bodies (part.gd). Nothing here is saved, like all physics state on the web.

const LAYER_WORLD := 1
const LAYER_PART := 16
const UP := Vector3.UP
const RIGHT := Vector3.RIGHT

var mode := "off"                 # off | aim | hold
var aimed: CraftPart = null
var turning := false
var parts: Array = []             # live CraftParts
var sails: Array = []
var ties: Array = []              # {a, b, j: Generic6DOFJoint3D, la: Vector3 (knot in a's frame), t}
var stats := {"grabs": 0, "ties": 0, "snips": 0, "refused": 0, "gusts": 0}
var root: Node3D
var knots: CraftKnots
var trees                          # CraftTrees
var rewind                         # CraftRewind
var lessons                        # CraftLessons
var stand_in                       # CraftStandIn (burns / craters when no magic system has them)
## where she aims: origin (hand), dir, point, body (CraftPart or null). Tests and scripted shots may pin it.
var aim := {"origin": Vector3.ZERO, "dir": Vector3.FORWARD, "point": Vector3.ZERO, "body": null, "dist": 0.0}
var aim_pinned := false
const NO_REEL := {}
var reels: Array = []
var reel := {}
var pulling := {}
var time := 0.0

var _hold: Dictionary = {}        # {body, set: Array, dist, anchor, rel: Quaternion, t}; held only while it has a body
var _ties_of: Dictionary = {}     # part -> Array of ties
var _preview: Array = []          # [{a, b, p, gap}]
var _preview_n := 0
var _kept: Array = []
var _kept_n := 0
var _keep_t := 0.0
var _latched := false
var _last_chime := -10.0
var _filament := 0.0
var _beam: MeshInstance3D
var _beam_mat: ShaderMaterial
var _hand: Node3D
var _hand_actor: Node = null
var _abilities: Dictionary = {}
var _set_aiming := false
var _wheel := 0.0
var _turn_look := Vector2.ZERO
var _freeze_t := 0.0
var _rq := PhysicsRayQueryParameters3D.new()
var _sq := PhysicsShapeQueryParameters3D.new()
var _sphere := SphereShape3D.new()
var _tm := PhysicsTestMotionParameters3D.new()
var _tmr := PhysicsTestMotionResult3D.new()
var _breeze_t := 0.0


func setup() -> void:
	CraftData.load_all(G)
	process_priority = -1          # before the camera: while turning a part the look goes to the part, not the view
	process_physics_priority = -1
	root = Node3D.new()
	root.name = "craft"
	G.world_root.add_child(root)
	knots = CraftKnots.new(int(CraftData.KNOT.MAX_SHOWN) + int(CraftData.KNOT.MAX_PREVIEW))
	root.add_child(knots)
	for i in int(CraftData.KNOT.MAX_PREVIEW):
		_preview.append({"a": null, "b": null, "p": Vector3.ZERO, "gap": Vector3.ZERO})
		_kept.append({"a": null, "b": null, "p": Vector3.ZERO, "gap": Vector3.ZERO})
	_beam = MeshInstance3D.new()
	_beam.name = "thread"
	_beam.mesh = CraftKnots.strands()
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = load("res://systems/craft/beam.gdshader")
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	root.add_child(_beam)
	_rq.collision_mask = LAYER_WORLD | LAYER_PART
	_sq.shape = _sphere
	_sq.collision_mask = LAYER_PART
	trees = load("res://systems/craft/trees.gd").new(self)
	rewind = load("res://systems/craft/rewind.gd").new(self)
	root.add_child(rewind)
	stand_in = load("res://systems/craft/stand_in.gd").new(self)
	root.add_child(stand_in)
	lessons = load("res://systems/craft/lessons.gd").new(self)
	G.on("spell:cast", _on_cast)
	G.on("prop:broken", func(e): if rewind: rewind.on_broken(e))
	if G.params.has("craft-shots"):
		var sh: Node = load("res://systems/craft/shots.gd").new()
		add_child(sh)


# =================================================================================================================
# abilities
# =================================================================================================================

func knows(art: String) -> bool:
	if G.params.has("craft") or _abilities.get(art, false):
		return true
	var s = G.sys("save")
	return s != null and s.has_method("ability") and bool(s.ability(art))


## Teach an art ("thread" | "rewind"); silent: no toast. True when it was new.
func learn(art: String, silent := false) -> bool:
	if knows(art):
		return false
	_abilities[art] = true
	# the save's abilities (web G.state.abilities), through the story's grant when there is one
	var st = G.sys("story")
	var s = G.sys("save")
	if st and st.has_method("grant"):
		st.grant({"abilities": {art: true}})
	elif s and "state" in s and s.state is Dictionary:
		if not (s.state.get("abilities") is Dictionary):
			s.state["abilities"] = {}
		s.state.abilities[art] = true
	if not silent:
		_toast_text(G.t("craft.learned", {"name": G.t("craft.art.%s.name" % art)}), 3.0)
	G.emit("craft:learned", {"id": art})
	return true


## True while the thread or the back-light is out (craft owns attack / cast / guard / the wheel then).
var busy: bool:
	get: return mode != "off" or (rewind != null and rewind.busy)

## On her feet and in control: the thread and the back-light can be used at all (the shared keys ask, spells.key_arts).
var hands_free: bool:
	get: return _can_use()

var holding: CraftPart:
	get: return _hold.get("body") if _hold.has("body") else null

## A release can still take the last good contact for a quarter second.
## Keep the lesson and the magnet on exactly the same side of this edge.
var ready_to_tie: bool:
	get: return mode == "hold" and (_preview_n > 0 or (_keep_t > 0.0 and _kept_n > 0))


## Is this specific pair in the preview the next release will use?
func offers(a: CraftPart, b: CraftPart) -> bool:
	if not ready_to_tie or not is_instance_valid(a) or not is_instance_valid(b):
		return false
	var live := _preview_n > 0
	var rows := _preview if live else _kept
	for i in (_preview_n if live else _kept_n):
		var slot: Dictionary = rows[i]
		if (slot.a == a and slot.b == b) or (slot.b == a and slot.a == b):
			return true
	return false


func caps() -> Dictionary:
	return CraftData.caps(G.quality)


# =================================================================================================================
# parts
# =================================================================================================================

## Spawn a part of a prop type at pos (its body centre). opts: yaw (float), basis (Basis), persistent, sleep, burning.
func spawn(type: String, pos: Vector3, opts: Dictionary = {}) -> CraftPart:
	var p := CraftPart.new()
	p.setup_part(type, str(opts.get("pattern", "")))
	var b: Basis = opts.get("basis", Basis(UP, float(opts.get("yaw", 0.0))))
	p.transform = Transform3D(b, pos)
	p.persistent = bool(opts.get("persistent", false))
	p.burning = bool(opts.get("burning", false))
	if opts.get("fixed", false):
		p.group = "fixed"
		p.freeze = true
		p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	root.add_child(p)
	if opts.get("sleep", false):
		p.sleeping = true
	parts.append(p)
	if p.sail_area > 0.0:
		sails.append(p)
	Look.grass_hold(p, p.half)   # resting on the grass, it keeps the blades down under it (render/grass.gdshader)
	return p


func remove_part(p: CraftPart) -> void:
	if p == null or not is_instance_valid(p):
		return
	for ti in _ties_of.get(p, []).duplicate():
		_untie(ti, true)
	if _hold.has("body") and _hold.set.has(p):
		if _hold.body == p:
			release(false)
		else:
			_hold.set.erase(p)
	if aimed == p:
		aimed = null
	p.alive = false
	parts.erase(p)
	sails.erase(p)
	p.queue_free()


## A part broke (part.damage / an impact): remembered for the rewind, debris, gone.
func on_part_broken(p: CraftPart, info: Dictionary = {}) -> void:
	if not p.alive:
		return
	var e := {"type": p.type, "pos": p.global_position, "quat": p.global_basis.get_rotation_quaternion(), "by": str(info.get("by", ""))}
	# Some handmade props are reclaimed in pairs by the owner. Never
	# leave a second, generic copy of one in the rewind history.
	if p.has_meta("recall_pair"):
		e["recall_pair"] = true
	_burst_debris(p)
	_sfx(str(p.def.get("sfx", "wood_break")), p.global_position, 0.8)
	remove_part(p)
	G.emit("prop:broken", e)


func parts_near(pos: Vector3, r: float) -> Array:
	var out := []
	for p in parts:
		if p.alive and p.global_position.distance_to(pos) <= r + p.part_radius:
			out.append(p)
	return out


## Every part tied to b (b included), breadth first.
func assembly_of(b: CraftPart) -> Array:
	var out := []
	if b == null:
		return out
	out.append(b)
	var i := 0
	while i < out.size():
		var x: CraftPart = out[i]
		i += 1
		for ti in _ties_of.get(x, []):
			var o: CraftPart = ti.b if ti.a == x else ti.a
			if not out.has(o):
				out.append(o)
	return out


# =================================================================================================================
# ties
# =================================================================================================================

## Tie a to b at world point p (tests and scripted scenes; no caps, no mana). A fixed joint keeps the current pose.
func tie(a: CraftPart, b: CraftPart, p = null) -> Dictionary:
	if a == null or b == null or a == b or not a.alive or not b.alive:
		return {}
	var at: Vector3 = p if p is Vector3 else (a.global_position + b.global_position) * 0.5
	var j := Generic6DOFJoint3D.new()
	j.name = "knot_%d_%d" % [a.id, b.id]
	j.exclude_nodes_from_collision = true
	root.add_child(j)
	j.global_position = at
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	var ti := {"a": a, "b": b, "j": j, "la": a.global_transform.affine_inverse() * at, "t": time}
	for x in [a, b]:
		if not _ties_of.has(x):
			_ties_of[x] = []
		_ties_of[x].append(ti)
	ties.append(ti)
	stats.ties += 1
	return ti


func _untie(ti: Dictionary, quiet: bool) -> void:
	var j: Joint3D = ti.get("j")
	if j and is_instance_valid(j):
		if not quiet and ti.a.alive:
			_fx("pickup", knot_point(ti), {"color": Color("ffe2a0"), "scale": 0.4})
		j.queue_free()
	ti.j = null
	for x in [ti.a, ti.b]:
		var s: Array = _ties_of.get(x, [])
		s.erase(ti)
		if s.is_empty():
			_ties_of.erase(x)
	ties.erase(ti)


## Cut every knot on b. Returns how many.
func snip(b: CraftPart) -> int:
	var ts: Array = _ties_of.get(b, []).duplicate()
	if ts.is_empty():
		return 0
	for ti in ts:
		_untie(ti, false)
	stats.snips += 1
	_sfx("paper", b.global_position, 0.8, 1.3)
	G.emit("craft:snip", {"body": b, "n": ts.size()})
	return ts.size()


func knot_point(ti: Dictionary) -> Vector3:
	return ti.a.global_transform * ti.la


func tied_bodies() -> int:
	return _ties_of.size()


# =================================================================================================================
# the thread
# =================================================================================================================

func hand() -> Vector3:
	var P = G.sys("player")
	if P == null:
		return Vector3.ZERO
	var a = P.actor
	if a != null and a != _hand_actor:
		_hand_actor = a
		_hand = null
		if a is Actor and a.skeleton:
			_hand = Node3D.new()
			_hand.name = "craft_hand"
			a.attach(_hand, "handR")
	if _hand and is_instance_valid(_hand) and _hand.is_inside_tree():
		return _hand.global_position
	return P.visual_pos + Vector3(0, 1.3, 0)


## Pin the aim at a point (tests, scripted shots); body: the part under it, if any. clear_aim() lets the camera aim.
func set_aim(point: Vector3, body: CraftPart = null) -> void:
	aim_pinned = true
	aim.point = point
	aim.body = body


## Another end of the same thread, for whoever ties something else with it (systems/knots): one mesh, unit length along y.
func thread_mesh() -> MeshInstance3D:
	var m: MeshInstance3D = _beam.duplicate()
	m.material_override = _beam_mat.duplicate()
	return m


func clear_aim() -> void:
	aim_pinned = false


func _update_aim() -> void:
	var h := hand()
	aim.origin = h
	if not aim_pinned:
		var cam: Camera3D = G.camera
		if cam == null:
			return
		var o := cam.global_position
		var f := -cam.global_basis.z
		_rq.from = o
		_rq.to = o + f * (float(CraftData.REWIND.RANGE) + 30.0)
		var ex: Array[RID] = []
		var P = G.sys("player")
		if P and P.body:
			ex.append(P.body.get_rid())
		if _hold.has("body"):
			for x in _hold.set:
				ex.append(x.get_rid())
		_rq.exclude = ex
		var hit := root.get_world_3d().direct_space_state.intersect_ray(_rq)
		if hit.is_empty():
			aim.point = o + f * 40.0
			aim.body = null
		else:
			aim.point = hit.position
			aim.body = hit.collider if hit.collider is CraftPart else null
	var d: Vector3 = aim.point - h
	aim.dist = d.length()
	aim.dir = d / aim.dist if aim.dist > 1e-4 else Vector3.FORWARD


## Aim along the camera ray, ending at the first blocker. A small object over water
## rarely has a backstop, so proximity to the final point alone misses it completely.
func _miss(p: Vector3, radius: float) -> float:
	var origin: Vector3 = aim.origin if aim_pinned or not G.camera else G.camera.global_position
	var ray: Vector3 = aim.point - origin
	var length := ray.length()
	if length < 0.001:
		return INF
	var along := (p - origin).dot(ray) / length
	if along <= 0.0 or along > length + radius:
		return INF
	var off := p.distance_to(origin + ray * (along / length))
	return maxf(0.0, off - radius) / clampf(along * 0.035, 0.32, 0.85)


func _pick() -> CraftPart:
	var ab = aim.body if is_instance_valid(aim.body) else null
	var reach := float(CraftData.THREAD.RANGE)
	if ab is CraftPart and ab.catchable() and aim.origin.distance_to(ab.global_position) <= reach:
		return ab
	var best := 1.0
	var b: CraftPart
	for p: CraftPart in parts:
		if not p.catchable() or aim.origin.distance_squared_to(p.global_position) > reach * reach:
			continue
		var cost := _miss(p.global_position, minf(p.part_radius * 0.5, 0.8))
		if cost < best:
			best = cost
			b = p
	return b


## Buoyant or tethered scenery follows its own path when pulled. Use the same
## button, knot preview and beam as a loose part, without adding a physics body.
func add_reel(point: Callable, pull: Callable) -> void:
	reels.append({"point": point, "pull": pull})


func _find_reel() -> Dictionary:
	for hook in reels:
		var p = hook.point.call()
		if p is Vector3 and aim.origin.distance_to(p) <= float(CraftData.THREAD.RANGE) and _miss(p, 0.46) < 1.0:
			return hook
	return NO_REEL


func _pull_reel() -> bool:
	if reel.is_empty() or not reel.pull.call():
		return false
	_act("cast_channel")
	_sfx("bell_small", hand(), 0.5, 1.6)
	pulling = reel
	reel = {}
	return true


func _set_aimed(b: CraftPart) -> void:
	if aimed == b:
		return
	if aimed and is_instance_valid(aimed) and aimed != holding:
		aimed.highlight(false)
	aimed = b
	if b:
		b.highlight(true)


func _cam_yaw() -> Quaternion:
	var cam = G.sys("camera")
	return Quaternion(UP, cam.yaw if cam else 0.0)


## Catch b with the thread (and everything tied to it). Tests call it directly.
func grab(b: CraftPart) -> bool:
	if b == null or not b.catchable():
		return false
	if mode == "off":
		mode = "aim"
	var set := assembly_of(b)
	var m := 0.0
	for x in set:
		m += x.mass
	if m > float(CraftData.THREAD.MAX_LIFT):
		_toast("heavy")
		return false
	for x in set:
		x.held = true
		x.highlight(true)
	var h := hand()
	var d := clampf(h.distance_to(b.global_position), float(CraftData.THREAD.DIST_MIN), float(CraftData.THREAD.DIST_MAX))
	# Resolve reach in the moving camera-yaw frame at pickup. The visible thread
	# still leaves the animated hand, but lifting the wrist, breathing or turning
	# to the reticle must not drag a resting knot out of reach.
	var P = G.sys("player")
	var inv := _cam_yaw().inverse()
	var anchor: Vector3 = inv * (h - P.pos) if P else Vector3.ZERO
	var rel := inv * b.global_basis.get_rotation_quaternion()
	_hold = {"body": b, "set": set, "dist": d, "anchor": anchor, "rel": rel, "t": 0.0}
	b.drive = true
	b.drive_pos = b.global_position
	b.drive_basis = b.global_basis
	mode = "hold"
	stats.grabs += 1
	_beam.visible = true
	_fx("pickup", b.global_position, {"color": Color("ffe2a0"), "scale": 0.6})
	_sfx("bell_small", b.global_position, 0.45, 1.8)
	_act("cast_channel")
	G.emit("craft:grab", {"body": b, "parts": set.size()})
	return true


## Let the part go; do_tie: knot it to the parts its knots show (the magnet).
func release(do_tie := true) -> int:
	if not _hold.has("body"):
		return 0
	var H := _hold
	var made := 0
	if do_tie and _preview_n == 0 and ready_to_tie:
		_preview_n = _kept_n
		for i in _kept_n:
			_copy_pv(_kept[i], _preview[i])
	if do_tie and _preview_n > 0:
		made = _tie_all(H)
	var b: CraftPart = H.body
	b.drive = false
	for x in H.set:
		if is_instance_valid(x) and x.alive:
			x.held = false
			x.highlight(false)
	if b.alive:
		b.linear_velocity = Vector3(0, -0.5, 0)
		b.angular_velocity = Vector3.ZERO
	_hold = {}
	_latched = false
	_filament = 0.0
	_keep_t = 0.0
	_kept_n = 0
	_preview_n = 0
	mode = "aim"
	_beam.visible = false
	_lower_hand()
	G.emit("craft:release", {"tied": made})
	return made


func _copy_pv(a: Dictionary, k: Dictionary) -> void:
	k.a = a.a
	k.b = a.b
	k.p = a.p
	k.gap = a.gap


func _tie_all(H: Dictionary) -> int:
	var C := caps()
	var made := 0
	# the magnet: the held parts close the gap to the first part they would tie to, then knot
	var g: Vector3 = _preview[0].gap
	var gl := g.length()
	g = g * ((gl - 0.03) / gl) if gl > 0.03 else Vector3.ZERO
	if g.length_squared() > 1e-6:
		for x in H.set:
			if x.alive:
				x.global_position += g
		for i in range(1, _preview_n):
			_preview[i].p = _preview[i].p + g - _preview[i].gap
	var P = G.sys("player")
	for i in _preview_n:
		var pv: Dictionary = _preview[i]
		if not is_instance_valid(pv.b) or not pv.b.alive or not is_instance_valid(pv.a) or not pv.a.alive:
			continue
		var asm := assembly_of(H.body)
		if asm.has(pv.b):
			continue
		if asm.size() + assembly_of(pv.b).size() > int(C.parts):
			_toast("capParts", {"n": int(C.parts)})
			stats.refused += 1
			break
		var fresh := (0 if _ties_of.has(pv.a) else 1) + (0 if _ties_of.has(pv.b) else 1)
		if tied_bodies() + fresh > int(C.bodies):
			_toast("capWorld")
			stats.refused += 1
			break
		if P and not P.spend_mana(float(CraftData.KNOT.MANA)):
			_toast("noMana")
			break
		if not tie(pv.a, pv.b, pv.p).is_empty():
			made += 1
			_fx("pickup", pv.p, {"color": Color("ffd98a"), "scale": 0.75})
	if made > 0:
		_sfx("bell_small", H.body.global_position, 0.6, 1.5)
		G.emit("craft:tie", {"body": H.body, "n": made, "parts": assembly_of(H.body).size()})
	return made


## The magnet: other loose tieable parts within KNOT.REACH of a held part -> _preview (one per part).
func _scan_contacts(H: Dictionary) -> void:
	if _preview_n > 0:
		_keep_t = 0.25
		_kept_n = _preview_n
		for i in _preview_n:
			_copy_pv(_preview[i], _kept[i])
	_preview_n = 0
	if not H.body.tieable():
		return
	var space := root.get_world_3d().direct_space_state
	var reach := float(CraftData.KNOT.REACH)
	var ex: Array[RID] = []
	for x in H.set:
		ex.append(x.get_rid())
	var checked := 0
	for a: CraftPart in H.set:
		if checked >= 8 or _preview_n >= _preview.size():
			break
		checked += 1
		if not a.alive or a.part.get("tie", true) == false:
			continue
		_sphere.radius = a.part_radius + reach + 0.2
		_sq.transform = Transform3D(Basis(), a.global_position)
		_sq.exclude = ex
		for hit in space.intersect_shape(_sq, 12):
			var o = hit.collider
			if not (o is CraftPart) or not o.tieable() or H.set.has(o):
				continue
			var dup := false
			for i in _preview_n:
				if _preview[i].b == o:
					dup = true
			if dup or _preview_n >= _preview.size():
				continue
			# how far a has to move toward o before it touches it (Jolt motion test against the world and parts)
			var d: Vector3 = o.global_position - a.global_position
			if d.length_squared() < 1e-6:
				continue
			_tm.from = a.global_transform
			_tm.motion = d.normalized() * (reach + 0.04)
			_tm.margin = 0.002
			_tm.exclude_bodies = ex
			if not PhysicsServer3D.body_test_motion(a.get_rid(), _tm, _tmr):
				continue
			if _tmr.get_collider() != o:
				continue
			var pv: Dictionary = _preview[_preview_n]
			_preview_n += 1
			pv.a = a
			pv.b = o
			pv.p = _tmr.get_collision_point()
			pv.gap = _tmr.get_travel()


func _update_hold(dt: float) -> void:
	var H := _hold
	var b: CraftPart = H.body
	var P = G.sys("player")
	if not b.alive or (P and not P.spend_mana(float(CraftData.THREAD.MANA) * dt)):
		if b.alive:
			_toast("noMana")
		release(false)
		return
	H.t += dt
	var T := CraftData.THREAD
	H.dist = clampf(H.dist - signf(_wheel) * float(T.DIST_STEP) * (1.0 if _wheel != 0.0 else 0.0), float(T.DIST_MIN), float(T.DIST_MAX))
	_wheel = 0.0
	var inp = G.sys("input")
	if inp:
		if inp.held("craftNear"):
			H.dist = clampf(H.dist - float(T.DIST_RATE) * dt, float(T.DIST_MIN), float(T.DIST_MAX))
		if inp.held("craftFar"):
			H.dist = clampf(H.dist + float(T.DIST_RATE) * dt, float(T.DIST_MIN), float(T.DIST_MAX))
	var rel: Quaternion = H.rel
	if _turn_look != Vector2.ZERO:
		rel = Quaternion(UP, _turn_look.x * float(T.TURN)) * rel
		rel = Quaternion(RIGHT, _turn_look.y * float(T.TURN)) * rel
		_turn_look = Vector2.ZERO
	H.rel = rel.normalized()
	var orbit := _cam_yaw()
	var h: Vector3 = P.pos + orbit * H.anchor if P else hand()
	var ray: Vector3 = aim.point - h
	var v: Vector3 = h + (ray.normalized() if ray.length_squared() > 0.000001 else aim.dir) * H.dist
	var gy := _ground_y(v.x, v.z, v.y + 1.0) + minf(1.2, b.part_radius * 0.6)
	v.y = maxf(v.y, gy)
	var wl := b.water_level()
	if is_finite(wl) and v.y < wl + 0.2:
		v.y = wl + 0.2
	b.drive_basis = Basis(orbit * H.rel)
	if is_instance_valid(b.mate) and b.mate.alive and not b.mate.held:
		v.y = _above_partner(b, v)
	b.drive_pos = v
	_scan_contacts(H)
	if b.global_position.distance_to(h) > float(T.RANGE) + 6.0:
		release(false)


## At minimum reach a downward aim used to ram a light partner out
## of the way before the knot preview could be read. Lift over its
## actual span on approach. The rigid bodies, sweep and knot reach
## remain authoritative, including when she picks up the other end.
static func _above_partner(body: CraftPart, goal: Vector3) -> float:
	var other := body.mate
	var p := other.global_position
	if absf(p.y - goal.y) > 1.5:
		return goal.y
	var h := body.half
	var m := other.half
	var top := p.y + other.global_basis.transposed().y.abs().dot(m)
	var floor_y := top + body.drive_basis.transposed().y.abs().dot(h) + 0.085
	var toward := Vector2(goal.x - p.x, goal.z - p.z).length() - body.part_radius - other.part_radius
	return lerpf(maxf(floor_y, goal.y), goal.y, smoothstep(0.1, 0.74, toward))


func _ground_y(x: float, z: float, top: float) -> float:
	var w = G.sys("world")
	var gy: float = w.height_at(x, z) if w and w.has_method("height_at") else -INF
	_rq.from = Vector3(x, top, z)
	_rq.to = Vector3(x, top - 40.0, z)
	_rq.collision_mask = LAYER_WORLD
	var ex: Array[RID] = []
	var P = G.sys("player")
	if P and P.body:
		ex.append(P.body.get_rid())
	for p in parts:
		ex.append(p.get_rid())
	_rq.exclude = ex
	var hit := root.get_world_3d().direct_space_state.intersect_ray(_rq)
	_rq.collision_mask = LAYER_WORLD | LAYER_PART
	if not hit.is_empty():
		gy = maxf(gy, hit.position.y)
	return gy if is_finite(gy) else top - 40.0


# =================================================================================================================
# sails and her gusts
# =================================================================================================================

## The wind a body feels: magic's field (breeze, gusts, fire updraft) or, without magic, the web's wandering breeze.
func wind_at(pos: Vector3) -> Vector3:
	var m = G.sys("magic")
	if m and m.has_method("wind_at"):
		return m.wind_at(pos)
	return breeze()


var _breeze := Vector3.ZERO
var _breeze_at := -1.0

## Web weather.js breeze: slowly wandering direction and strength (2.4 ± 2.2 m/s) × the weather's wind.
func breeze() -> Vector3:
	if _breeze_at == time:
		return _breeze
	_breeze_at = time
	var t := time + 1000.0
	var ang := 0.6 + 2.4 * _nz(t * 0.004, 3.7) + 0.35 * _nz(t * 0.03, 9.1)
	var sp := 2.4 + 1.6 * _nz(t * 0.02, 1.3) + 0.6 * _nz(t * 0.2, 7.7)
	var sky = G.sys("sky")
	var k: float = float(sky.weather.get("wind", 1.0)) if sky and "weather" in sky else 1.0
	_breeze = Vector3(cos(ang) * sp, 0.0, sin(ang) * sp) * k
	return _breeze


static func _nz(x: float, s: float) -> float:
	return sin(x * 1.7 + s) * 0.6 + sin(x * 3.1 + s * 2.3) * 0.4


## Wind on the sails (web updateSails): impulse per second = wind × area × SAIL.K × (0.25 + 0.75 × how square the
## cloth faces it), capped at SAIL.MAX, at the cloth's centre of effort.
func _update_sails(dt: float) -> void:
	var P = G.sys("player")
	var pp: Vector3 = P.pos if P else Vector3.ZERO
	for i in range(sails.size() - 1, -1, -1):
		var b: CraftPart = sails[i]
		if not is_instance_valid(b) or not b.alive:
			sails.remove_at(i)
			continue
		if b.held or b.freeze or b.global_position.distance_squared_to(pp) > 120.0 * 120.0:
			continue
		var bs := b.global_basis
		var ce := b.global_transform * Vector3(0, 0.28, 0.08)   # the middle of the cloth (yard at +1.05)
		var w := wind_at(ce)
		var sp := Vector2(w.x, w.z).length()
		if sp < 0.3:
			continue
		var n := bs.z
		n.y = 0.0
		var face := absf((n.x * w.x + n.z * w.z) / (Vector2(n.x, n.z).length() * sp + 1e-6))
		var f := minf(float(CraftData.SAIL.MAX), sp * b.sail_area * float(CraftData.SAIL.K) * (0.25 + 0.75 * face))
		b.apply_force(Vector3(w.x / sp * f, 0.0, w.z / sp * f), ce - b.global_position)


## Her own wind cast shoves every sail in front of her (web onGust): each part of the sail's assembly gets
## SAIL.GUST m/s (× 1.8 big, less with distance) along her aim, by its own mass, so the knots hold.
func gust(origin: Vector3, dir: Vector3, big := false) -> int:
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length_squared() < 1e-6:
		return 0
	d = d.normalized()
	var rng := float(CraftData.SAIL.GUST_RANGE)
	var n := 0
	for b: CraftPart in sails.duplicate():
		if not b.alive or b.held:
			continue
		var v := b.global_position - origin
		v.y = 0.0
		var dist := v.length()
		if dist > rng * (1.6 if big else 1.0) or dist < 0.1:
			continue
		if v.dot(d) / dist < 0.6:
			continue
		var k := float(CraftData.SAIL.GUST) * (1.8 if big else 1.0) * (1.0 - 0.5 * dist / rng)
		for x: CraftPart in assembly_of(b):
			if x.alive:
				x.apply_central_impulse(d * x.mass * k)
		n += 1
		stats.gusts += 1
		_fx("feathers", b.global_position + Vector3(0, 1.0, 0), {"color": Color("f3ead2"), "scale": 0.6})
		G.emit("craft:sail", {"body": b, "push": snappedf(k, 0.01)})
	return n


func _on_cast(e) -> void:
	if not (e is Dictionary) or str(e.get("spell", "")) != "wind":
		return
	var c = e.get("caster")
	var P = G.sys("player")
	if e.get("failed", false) or not (str(c) == "player" or (P and is_same(c, P))):
		return
	var o: Vector3 = e.get("pos", P.pos if P else Vector3.ZERO)
	var d: Vector3 = e.get("dir", aim.dir)
	gust(o, d, str(e.get("form", "")) == "big")


## A raft (web readme raft.js / trailer c04): n logs side by side across the way it sails (local +z), a sail on the
## middle logs facing that way, every neighbour tied. Returns {logs: [], sail: part or null}.
func build_raft(centre: Vector3, n := 6, yaw := 0.0, with_sail := true) -> Dictionary:
	var bas := Basis(UP, yaw)
	var fwd := bas.z
	var sp := 0.53
	var logs := []
	var probe := CraftModels.spec("log")
	var r: float = probe.half.y
	for k in n:
		var at := centre + fwd * ((k - (n - 1) * 0.5) * sp)
		# the log lies along local x (its model length is along z: turn it a quarter)
		logs.append(spawn("log", at, {"basis": bas * Basis(UP, PI / 2), "persistent": true}))
	for k in n - 1:
		# the knot sits where the two logs meet on top (as a magnet knot would), not inside them
		tie(logs[k], logs[k + 1], (logs[k].global_position + logs[k + 1].global_position) * 0.5 + Vector3(0, r * 0.8, 0))
	var sail: CraftPart = null
	if with_sail:
		var sh: Vector3 = CraftModels.spec("sail").half
		var mid := n / 2
		var base: Vector3 = (logs[mid - 1].global_position + logs[mid].global_position) * 0.5 if n % 2 == 0 else logs[mid].global_position
		sail = spawn("sail", base + Vector3(0, r + sh.y + 0.01, 0), {"basis": bas, "persistent": true})
		for k in range(maxi(0, mid - 1), mini(n, mid + 1)):
			tie(logs[k], sail, logs[k].global_position + Vector3(0, r, 0))
	return {"logs": logs, "sail": sail}


# =================================================================================================================
# per frame
# =================================================================================================================

func _can_use() -> bool:
	var P = G.sys("player")
	return G.mode == "play" and P != null and not P.dead and P.control and not P.on_broom and P.state != "climb" and P.state != "swim"


## Put the thread away and the back-light out (mounting, climbing, swimming, a conversation, losing control).
func drop() -> void:
	if _hold.has("body"):
		release(false)
	_set_aimed(null)
	reel = {}
	_finish_reel()
	mode = "off"
	turning = false
	if rewind and rewind.mode != "off":
		rewind.toggle(false)


func scroll_held(direction: int) -> void:
	if mode == "hold":
		_wheel -= direction


func _unhandled_input(ev: InputEvent) -> void:
	if mode == "hold" and ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll_held(-1)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll_held(1)


func _process(dt: float) -> void:
	time += dt
	if _keep_t > 0.0:
		_keep_t -= dt
	var inp = G.sys("input")
	var P = G.sys("player")
	if (mode != "off" or (rewind and rewind.mode != "off")) and not _can_use():
		drop()
	# 溯光: {rewind} toggles its aim (it puts the thread away)
	if inp and inp.pressed("rewind") and G.mode == "play" and rewind:
		if rewind.mode == "off":
			if _can_use() or not knows("rewind"):
				if mode != "off" and knows("rewind"):
					drop()
				rewind.toggle(true)
		else:
			rewind.toggle(false)
	if inp and inp.pressed("thread") and G.mode == "play":
		var cords = G.sys("knots")
		if not knows("thread"):
			_toast("unknown")
		elif mode == "off" and _can_use() and cords and cords.stitch():
			pass                         # it ties one foe to the next (knot "stitch")
		elif mode == "off":
			if rewind and rewind.mode != "off":
				rewind.toggle(false)
			if _can_use():
				mode = "aim"
				G.emit("craft:mode", {"mode": "aim"})
		else:
			drop()
			G.emit("craft:mode", {"mode": "off"})
	var out: bool = mode != "off" or (rewind != null and rewind.mode != "off")
	if P:
		if out:
			P.aiming = true
			_set_aiming = true
			# she faces her aim
			var d: Vector3 = aim.point - P.pos
			if d.x * d.x + d.z * d.z > 0.04:
				P.face_yaw = atan2(d.x, d.z)
				P.face_aim_t = maxf(P.face_aim_t, 0.2)
			if "move_mul" in P:
				P.move_mul = float(CraftData.THREAD.WALK) if mode == "hold" else 1.0
		elif _set_aiming:
			_set_aiming = false
			P.aiming = false
			if "move_mul" in P:
				P.move_mul = 1.0
	if mode == "aim":
		if not pulling.is_empty() and pulling.point.call() == null:
			_finish_reel()
		_set_aimed(_pick() if pulling.is_empty() else null)
		reel = _find_reel() if not aimed and pulling.is_empty() else NO_REEL
		if inp and inp.pressed("attack"):
			inp.consume("attack")
			if aimed:
				grab(aimed)
			elif pulling.is_empty() and not _pull_reel():
				_toast("nothing", {}, 1.6)
				_fx("pickup", aim.point, {"color": Color("ffe2a0"), "scale": 0.3})
	elif mode == "hold":
		_set_aimed(null)
		turning = inp != null and inp.held("guard")
		if turning and inp:
			_turn_look += inp.take_look()   # the camera holds still while she turns the part
		if inp and inp.pressed("craftTurn"):
			_hold.rel = Quaternion(UP, float(CraftData.THREAD.STEP)) * _hold.rel
		if inp and inp.pressed("craftTilt"):
			_hold.rel = Quaternion(RIGHT, float(CraftData.THREAD.STEP)) * _hold.rel
		if inp and inp.pressed("cast"):
			inp.consume("cast")
			var n := snip(_hold.body)
			if n > 0:
				_toast("snipped", {"n": n})
				var asm := assembly_of(_hold.body)
				for x in _hold.set.duplicate():
					if not asm.has(x):
						x.held = false
						x.highlight(false)
						_hold.set.erase(x)
		elif inp and inp.pressed("attack"):
			inp.consume("attack")
			release(true)
	if not _hold.has("body"):
		turning = false
	if rewind:
		rewind.update(dt, inp)
	if trees:
		trees.update(dt)
	if lessons:
		lessons.update(dt)
	if busy and inp:
		inp.consume("attack")
		inp.consume("cast")
	_draw(dt)


func _physics_process(dt: float) -> void:
	if mode != "off" or (rewind and rewind.mode != "off"):
		_update_aim()
	if mode == "hold" and _hold.has("body"):
		_update_hold(dt)
	# ties whose part broke, burnt or went away
	for i in range(ties.size() - 1, -1, -1):
		var ti: Dictionary = ties[i]
		if not is_instance_valid(ti.a) or not is_instance_valid(ti.b) or not ti.a.alive or not ti.b.alive:
			_untie(ti, true)
	_update_sails(dt)
	_freeze_t -= dt
	if _freeze_t <= 0.0:
		_freeze_t = 1.0
		_freeze_far()


## Parts far from her stop simulating (the world's colliders only exist within ~190 m) and wake when she comes back.
func _freeze_far() -> void:
	var P = G.sys("player")
	if P == null:
		return
	var pp: Vector3 = P.pos
	for p: CraftPart in parts.duplicate():
		if not is_instance_valid(p):
			parts.erase(p)
			continue
		if p.group == "fixed":
			continue
		var d := p.global_position.distance_to(pp)
		if d > 170.0 and not p.freeze:
			p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			p.freeze = true
		elif d < 150.0 and p.freeze:
			p.freeze = false
		if p.global_position.y < -60.0:
			remove_part(p)


## A preview at the exact contact can disappear inside both surfaces.
## Read the top of each oriented physical box, not the loose mesh origin.
## The marker is transient: its height never enters the joint or the grab.
static func _clasp(p: Vector3, a: CraftPart, b: CraftPart) -> Vector3:
	var h := p.y
	for part: CraftPart in [a, b]:
		var up := part.global_basis.transposed().y.abs()
		h = maxf(h, part.global_position.y + up.dot(part.half))
	return p + UP * clampf(h - p.y + 0.12, 0.13, 0.78)


func _draw(dt: float) -> void:
	var contact := ready_to_tie
	_filament = move_toward(_filament, 1.0 if contact else 0.0, dt * 10.0)
	# the thread
	var target = null
	if mode == "hold" and _hold.has("body") and _hold.body.alive:
		target = _hold.body.global_position
	elif not pulling.is_empty():
		target = pulling.point.call()
	_beam.visible = false
	if target is Vector3:
		var a := hand()
		var b: Vector3 = target
		var d := b - a
		var l := d.length()
		if l > 0.05:
			var y := d / l
			var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else RIGHT).normalized()
			var z := x.cross(y)
			_beam.global_transform = Transform3D(Basis(x, y * l, z), (a + b) * 0.5)
			_beam_mat.set_shader_parameter("len", l)
			_beam_mat.set_shader_parameter("phase", fmod(time, 50.0))
			_beam_mat.set_shader_parameter("latch", _filament)
			_beam.visible = true
	# knots: the tied ones near her glow softly, the would-be ones pulse
	knots.begin()
	if not reel.is_empty():
		var p = reel.point.call()
		if p is Vector3:
			knots.add(p, 1.1 + 0.28 * sin(time * 7.0))
	var P = G.sys("player")
	var pp: Vector3 = P.pos if P else Vector3.ZERO
	for i in ties.size():
		if knots.count >= int(CraftData.KNOT.MAX_SHOWN):
			break
		var ti: Dictionary = ties[i]
		if not is_instance_valid(ti.a) or not is_instance_valid(ti.b):
			continue
		var kp := knot_point(ti)
		if kp.distance_squared_to(pp) > 90.0 * 90.0:
			continue
		var age := time - float(ti.t)
		var fresh := 1.0 - smoothstep(0.13, 0.62, age)
		if fresh > 0.0:
			kp = kp.lerp(_clasp(kp, ti.a, ti.b), fresh)
		knots.add(kp, 0.55 + 0.18 * sin(time * 2.1 + i * 1.7) + fresh, false, age)
	if contact:
		# Use the same quarter-second allowance as the actual magnet.
		var live := _preview_n > 0
		for i in (_preview_n if live else _kept_n):
			var pv: Dictionary = _preview[i] if live else _kept[i]
			if not is_instance_valid(pv.a) or not is_instance_valid(pv.b):
				continue
			var point := _clasp(pv.p, pv.a, pv.b)
			var glow := 1.15 + 0.4 * sin(time * 9.0)
			knots.add(point, glow if live else glow * 0.81, true)
			if not _latched and time - _last_chime > 0.58:
				_last_chime = time
				_sfx("bell_small", point, 0.32, 1.12)
	_latched = contact
	knots.finish()


# =================================================================================================================
# helpers and hooks for magic (systems/craft/trees.gd does the trees)
# =================================================================================================================

func tree_hit(pos: Vector3, element: String, power: float, info: Dictionary = {}) -> bool:
	return trees.hit(pos, element, power, info) if trees else false


func fell_tree(pos: Vector3, dir := Vector3.ZERO, opts: Dictionary = {}) -> bool:
	return trees.fell_at(pos, dir, opts) if trees else false


func trees_near(pos: Vector3, r: float) -> Array:
	return trees.near(pos, r) if trees else []


func char_tree(pos: Vector3) -> bool:
	return trees.char_at(pos) if trees else false


func unchar_trees(pos: Vector3, r: float, dur: float) -> int:
	return trees.unchar(pos, r, dur) if trees else 0


func _toast(k: String, vars: Dictionary = {}, dur := 2.2) -> void:
	_toast_text(G.t("craft.toast." + k, vars), dur)


func _toast_text(s: String, dur := 2.2) -> void:
	var ui = G.sys("ui")
	if ui and ui.has_method("toast"):
		ui.toast(s, {"dur": dur})


func _sfx(id: String, at: Vector3, vol := 1.0, pitch := 1.0) -> void:
	var au = G.sys("audio")
	if au and au.has_method("sfx"):
		au.sfx(id, {"pos": at, "vol": vol, "pitch": pitch})


func _fx(kind: String, at: Vector3, opts: Dictionary = {}) -> void:
	var f = G.sys("fx")
	if f and f.has_method("burst"):
		f.burst(kind, at, opts)
	elif rewind:
		rewind.sparkle(at, opts.get("color", Color("ffe2a0")), float(opts.get("scale", 0.5)))


## Unlike a one-shot gesture, the upper-body channel has no clocked end.
## Only let go of our own pose. A hit or dodge can already own this arm.
func _lower_hand() -> void:
	var p = G.sys("player")
	if p and p.actor:
		p.actor.stop("upper", 0.14, "cast_channel")


func _finish_reel() -> void:
	if not pulling.is_empty():
		pulling = {}
		_lower_hand()


func _act(n: String) -> void:
	var P = G.sys("player")
	if P and not P.play_action(n, {"face_aim": true}):
		P.play_action("cast_fire", {"face_aim": true})


func _burst_debris(p: CraftPart) -> void:
	var cols = p.def.get("debrisColor", [])
	var c: Color = CraftData.col(cols[0]) if cols is Array and cols.size() > 0 else Color("8b5a3c")
	# splinters as Jolt bodies (systems/physics) that land and lie; the rewind's own drawn ones only without it
	var ph = G.sys("physics")
	if ph and ph.has_method("splinters"):
		var n := roundi(clampf(4.0 + p.part_radius * 8.0, 4.0, 12.0) * clampf(float(G.quality.get("particles", 1.0)), 0.4, 1.0))
		var mat := "stone" if str(p.def.get("phys", "wood")) == "stone" else "wood"
		if ph.splinters(p.global_position, n, p.part_radius, c, mat) > 0:
			return
	if rewind:
		rewind.debris(p.global_position, c, p.part_radius)


func stats_row() -> Dictionary:
	var s := stats.duplicate()
	s.mode = mode
	s.ties = ties.size()
	s.tied = _ties_of.size()
	s.sails = sails.size()
	s.preview = _preview_n
	s.parts = parts.size()
	return s
