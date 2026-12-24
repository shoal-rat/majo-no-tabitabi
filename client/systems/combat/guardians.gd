class_name CombatGuardians
extends RefCounted
## Page guardians (web src/gameplay/wilds-pages.js wake / spawnGuardian / recede / the arena loop, and the guardian's
## own moves from src/gameplay/page-lessons.js guardianMoves). The seals, mechanisms, the page, the site state and the
## journal belong to the gameplay/wilds system; it calls:
##   wake(site, at, delay = 0) -> Foe   site = a PAGE_SITES id or entry (G.data("wilds")). delay 0: it rises now and is
##                                      returned; delay > 0: the circle blooms and the motes gather for delay s first
##                                      (web: 1.7 s when the seal breaks, 1.0 s on return), returns null, the foe comes
##                                      with the event. at: where it rises (web: local (-6.5, -3.5) of the site, turned
##                                      by its face; Vector3.INF = that point). The arena centre is the site's, or, when
##                                      `at` is farther than arena + 14 m from it, `at` minus that offset.
##   recede(e, quiet = false)           it sinks back into its seal: no death, no drop, nothing counted
## out: wilds:guardian {id, el, enemy} (risen) · guardian:won {id, el, pos, enemy} (fallen: the page is the caller's)
##      guardian:recede {id, el, quiet}
## Arena (update): she is > PAGE_LEAVE (60 m) from the centre → it recedes (toast); it strays > arena + 14 m → it blinks
## back to where it rose; she falls → it recedes quietly. Moves: the beam 2.5 s after it rises and again at phase 2, a
## slow volley of three bolts in its element every 10–13 s (the first at 6 s), both meant for her guard, and from the
## ninth second on one move that only this guardian has (guardian_moves.gd).
## The guardian: an elite (affixes) on combat type `base`, hp = base hp × hpMul (no elite hp factor), the ward of `ward`
## (a type with a ward of its own keeps it), persistent, named = site id (phase 2), its own camp (r = arena × 0.7: its
## splits recede with it), body ×1.15 over the elite ×1.18. Entrance: summon burst, starburst, flash, heavy shake,
## impact tint, a slow beat (time ×0.35, 0.25 s hold, 0.4 s back, real time), the foe banner with its epithet, the trick
## toast 2.6 s later. Arena ring: 18 glyph posts (octahedra 0.22 m, ×2.2 tall) on the arena circle, 0.9 m up, lit
## while it is awake (one MultiMeshInstance3D per site, the cfx beam look).

const Own := preload("res://systems/combat/guardian_moves.gd")
const PAGE_COLOR := {
	"fire": Color("#ff8a2a"), "water": Color("#58c6ff"), "ice": Color("#aee9ff"), "wind": Color("#b6f5d0"),
	"thunder": Color("#b98cff"), "earth": Color("#d6a96a"),
}
const WAKE_OFF := Vector2(-6.5, -3.5)     # where it rises, local (x, z) of the site centre
const LEAVE := 60.0                      # PAGE_LEAVE (data wins)
const STRAY := 14.0                      # blink back past arena + this
const RING_N := 18
const RING_R := 0.22
const RING_TALL := 2.2
const MOTES := 8
const SLOW := [0.35, 0.25, 0.4]          # web duel.slowmo(scale, hold, out)

var C
var active := false
var entrances := 0                       # risen guardians (tests)
var clash_foe: Foe = null                # page-lessons: while its clash beat is open, the beam returns every 12 s

var _sites: Dictionary = {}              # id -> site state
var _live: Array = []                    # sites waking or fighting
var _root: Node3D                        # ring posts
var _leave := -1.0
var _impact_t := -9.0
var _sl := {"phase": 0, "scale": 1.0, "hold": 0.0, "out": 0.3, "t": 0.0, "from": 1.0, "k": 1.0, "wrote": false}
static var _octa: ArrayMesh
static var _ring_mat: ShaderMaterial


func _init(c) -> void:
	C = c
	G.on("enemy:killed", _on_killed)
	G.on("player:died", _on_died)
	if G.has_signal("mode_changed"):
		G.mode_changed.connect(_mode)      # (a method, not a lambda: the hub outlives the journey, a lambda would keep this alive)


## A menu over a slow beat: time back to 1 at once.
func _mode(m: String) -> void:
	if m != "play":
		_end_slow()


func is_active() -> bool:
	return active


# ---- queries -------------------------------------------------------------------------------------------------------

func foe_of(id: String) -> Foe:
	var s: Dictionary = _sites.get(id, {})
	return s.guardian if not s.is_empty() and s.guardian is Foe else null


## idle | waking | fight
func phase_of(id: String) -> String:
	var s: Dictionary = _sites.get(id, {})
	return "idle" if s.is_empty() else str(s.phase)


## The guardian's plate name (web guardianName): epithet + name.
func name_of(id: String) -> String:
	return G.t("combat.elite." + id) + G.t("combat.enemy." + id)


func ring_count() -> int:
	return _root.get_child_count() if _root and is_instance_valid(_root) else 0


func ring_lit(id: String) -> bool:
	var s: Dictionary = _sites.get(id, {})
	return not s.is_empty() and s.ring is MultiMeshInstance3D and is_instance_valid(s.ring) and s.ring.visible


func center_of(id: String) -> Vector3:
	var s: Dictionary = _sites.get(id, {})
	return s.center if not s.is_empty() else Vector3.INF


# ---- wake / rise ---------------------------------------------------------------------------------------------------

func wake(site, at: Vector3, delay := 0.0) -> Foe:
	var d := _site_def(site)
	var id := str(d.get("id", ""))
	if id == "" or not (d.get("guardian") is Dictionary):
		push_error("[guardians] unknown page site " + str(site))
		return null
	var s: Dictionary = _sites.get(id, {})
	if s.is_empty():
		s = {"id": id, "phase": "idle", "guardian": null, "ring": null, "circle": null, "motes": [], "camp": null,
			"t": 0.0, "delay": 0.0, "dead_t": 0.0, "moves": {}, "ring_at": Vector3.INF}
		_sites[id] = s
	if s.phase != "idle":
		return s.guardian
	s.def = d
	_place(s, d, at)
	s.phase = "waking"
	s.delay = maxf(0.0, delay)
	s.t = -s.delay
	s.dead_t = 0.0
	s.circle = C.fx.warn(s.wake_at, 3.4, s.delay + 0.6, s.color, s.wake_at.y)
	C.sfx("charge", {"vol": 0.7})
	_ring_show(s, 0.6)
	_live.append(s)
	active = true
	if s.delay > 0.0:
		_motes_on(s)
		return null
	return _rise(s)


func _site_def(site) -> Dictionary:
	if site is Dictionary:
		return site
	var id := str(site)
	var w = G.data("wilds", {})
	if w is Dictionary:
		for d in w.get("PAGE_SITES", []):
			if d is Dictionary and str(d.get("id", "")) == id:
				return d
	return {}


func _leave_m() -> float:
	if _leave < 0.0:
		var w = G.data("wilds", {})
		_leave = float(w.get("PAGE_LEAVE", LEAVE)) if w is Dictionary else LEAVE
	return _leave


func _place(s: Dictionary, d: Dictionary, at: Vector3) -> void:
	var el := str(d.get("el", "wind"))
	s.el = el
	s.color = PAGE_COLOR.get(el, Color.WHITE)
	s.beam_o = {"color": CombatShots.EL_COL.get(el, Color("#ffe9b0"))}
	s.arena = float(d.get("arena", 20.0))
	var face := float(d.get("face", 0.0))
	var c := cos(face)
	var sn := sin(face)
	var off := Vector2(WAKE_OFF.x * c + WAKE_OFF.y * sn, -WAKE_OFF.x * sn + WAKE_OFF.y * c)
	var home := Vector2(float(d.get("x", 0.0)), float(d.get("z", 0.0)))
	var w := home + off
	var cen := home
	var given := is_finite(at.x) and is_finite(at.z)
	if given:
		w = Vector2(at.x, at.z)
		if w.distance_to(home) > float(s.arena) + STRAY:
			cen = w - off
	var top: float = at.y + 1.0 if given and is_finite(at.y) else float(C.land_at(w.x, w.y)) + 1.0
	s.wake_at = Vector3(w.x, C.ground_at(w.x, w.y, top), w.y)
	s.center = Vector3(cen.x, C.land_at(cen.x, cen.y), cen.y)


## The guardian rises (web spawnGuardian).
func _rise(s: Dictionary) -> Foe:
	_motes_off(s)
	var g: Dictionary = s.def.guardian
	var base := str(g.get("base", ""))
	var def: Dictionary = C.TYPES.get(base, {})
	if def.is_empty():
		push_error("[guardians] no combat type " + base)
		_to_idle(s)
		return null
	var yaw := atan2(s.center.x - s.wake_at.x, s.center.z - s.wake_at.z)
	# its own camp (like the named elites'): whatever it spawns carries it, so the seal takes it all back
	s.camp = {"id": s.id, "x": s.wake_at.x, "z": s.wake_at.z, "r": float(s.arena) * 0.7, "alive": [], "page_site": s.id}
	var o := {"def": def, "aggro": true, "persistent": true, "hp_mul": float(g.get("hpMul", g.get("hp_mul", 1.0))),
		"yaw": yaw, "camp": s.camp}
	if g.get("element") != null:
		o["element"] = str(g.element)
	if g.get("ward") != null:
		o["ward_el"] = str(g.ward)
	var e: Foe = C.spawn(s.id, s.wake_at, o)
	if e == null:
		_to_idle(s)
		return null
	e.named = s.id
	e.data["page_site"] = s.id
	C.make_elite(e, g.get("affixes", []))
	if e.actor == null:
		e.data["scale_k"] = float(e.data.get("scale_k", 1.0)) * 1.15
	s.guardian = e
	s.dead_t = 0.0
	s.moves = {"t": 0.0, "volley_t": 6.0, "beamed": false, "beamed2": false, "beam_t": 0.0}
	entrances += 1
	G.emit("wilds:guardian", {"id": s.id, "el": s.el, "enemy": e})
	_entrance(s, e)
	_ring_show(s, 1.3)
	_tread(s, true)
	s.phase = "fight"
	return e


## Inside the ring the grass lies down, so that what is drawn on the ground can be read.
func _tread(s: Dictionary, on: bool) -> void:
	var W = G.sys("world")
	if W and W.has_method("set_grass_zone"):
		W.set_grass_zone("arena_" + str(s.id), {"x": s.center.x, "z": s.center.z, "r": float(s.arena), "band": [-7.0, 1.5], "inside": 0.32} if on else null)


## A burst of the element, a flash, a slow beat, a camera angle and the guardian's name.
func _entrance(s: Dictionary, e: Foe) -> void:
	var at := e.center()
	var col: Color = s.color
	C.fx.burst("summon", at, {"color": col, "scale": 1.8})
	C.fx.starburst(at, {"radius": 3.2, "color": col})
	C.fx.flash(at, col, 8.0, 0.35, sqrt(80.0) * 2.2)      # web flash(at, col, 80, 0.35): reach max(6, √80 × 2.2)
	C.fx.ring(s.wake_at, 3.4, 0.5, col)                    # the circle flares out
	_shake_heavy(at)
	_impact(col, 0.8)
	_slowmo(SLOW[0], SLOW[1], SLOW[2])
	var cam = G.sys("camera")
	if cam and cam.has_method("angle"):
		cam.angle(at, {"dur": 1.1})
	C.sfx("roar", {"vol": 0.6})
	C.sfx("taiko", {"vol": 0.7})
	var u = G.sys("ui")
	if u and u.has_method("banner"):
		u.banner(G.t("combat.enemy." + s.id), G.t("gameplay.wilds.pages." + s.id + ".guardian"),
			{"foe": true, "epithet": G.t("combat.elite." + s.id)})
	var trick := func():
		if s.guardian == e and not e.dead:
			C.toast(G.t("gameplay.wilds.pages." + s.id + ".trick"), {"icon": s.el, "dur": 7.0})
	C.after(2.6, trick, e)


# ---- recede / won --------------------------------------------------------------------------------------------------

## She left the arena, fell or the game reset: it sinks back into its seal (no death, no drop, not counted).
func recede(e: Foe, quiet := false) -> void:
	if e == null:
		return
	var s: Dictionary = _sites.get(str(e.data.get("page_site", "")), {})
	if s.is_empty() or s.guardian != e:
		return
	_recede(s, quiet)


func _recede(s: Dictionary, quiet: bool) -> void:
	var e = s.guardian
	s.guardian = null
	_motes_off(s)
	if e != null and not e.dead and C.enemies.has(e):
		if not quiet:
			C.fx.burst("summon", e.center(), {"color": s.color, "scale": 1.2})
		C.despawn(e)
	_clear_camp(s, quiet)
	_to_idle(s)
	if not quiet and G.mode == "play" and C.player and not C.player.dead:
		C.toast(G.t("gameplay.wilds.pages.toast.recede"), {"icon": s.el, "dur": 4.0})
	G.emit("guardian:recede", {"id": s.id, "el": s.el, "quiet": quiet})


## Whatever the guardian left behind (splits, summons) goes back into the seal with it.
func _clear_camp(s: Dictionary, quiet: bool) -> void:
	var camp = s.camp
	s.camp = null
	if camp == null:
		return
	for o in C.enemies.duplicate():
		if o.dead or not is_same(o.camp, camp):
			continue
		if not quiet:
			C.fx.burst("summon", o.center(), {"color": s.color, "scale": 0.7})
		C.despawn(o)


func _won(s: Dictionary, pos: Vector3) -> void:
	var e = s.guardian
	s.guardian = null
	s.dead_t = 0.0
	_clear_camp(s, false)
	_to_idle(s)
	G.emit("guardian:won", {"id": s.id, "el": s.el, "pos": pos, "enemy": e})


func _to_idle(s: Dictionary) -> void:
	s.phase = "idle"
	_motes_off(s)
	if s.circle != null:
		C.fx.kill(s.circle)
		s.circle = null
	_ring_hide(s)
	_tread(s, false)
	for i in range(_live.size() - 1, -1, -1):
		if is_same(_live[i], s):
			_live.remove_at(i)
	active = not _live.is_empty()


func _on_killed(ev) -> void:
	if not (ev is Dictionary) or not (ev.get("enemy") is Foe):
		return
	var e: Foe = ev.enemy
	var s: Dictionary = _sites.get(str(e.data.get("page_site", "")), {})
	if s.is_empty() or s.guardian != e:
		return
	var p = ev.get("pos")
	_won(s, p if p is Vector3 else e.pos)


func _on_died(_ev) -> void:
	for i in range(_live.size() - 1, -1, -1):
		if i < _live.size():
			_recede(_live[i], true)


func clear() -> void:
	for i in range(_live.size() - 1, -1, -1):
		if i < _live.size():
			_recede(_live[i], true)
	_live.clear()
	_sites.clear()
	if _root and is_instance_valid(_root):
		if _root.get_parent():
			_root.get_parent().remove_child(_root)
		_root.queue_free()
	_root = null
	clash_foe = null
	active = false
	_end_slow()


# ---- per frame -----------------------------------------------------------------------------------------------------

func update(dt: float) -> void:
	if _live.is_empty():
		return
	var P = C.player
	var leave := _leave_m()
	for i in range(_live.size() - 1, -1, -1):
		if i >= _live.size():
			continue
		var s: Dictionary = _live[i]
		if s.phase == "waking":
			s.t += dt
			_motes_step(s)
			if s.t >= 0.0:
				_rise(s)
			continue
		var e = s.guardian
		if e != null and e.dead:
			# killed without the event (a silent kill)
			s.dead_t += dt
			if s.dead_t > 1.5:
				_won(s, e.pos)
		elif e == null or not C.enemies.has(e):
			_recede(s, true)
		elif P != null and Vector2(P.pos.x - s.center.x, P.pos.z - s.center.z).length() > leave:
			_recede(s, false)
		else:
			if Vector2(e.pos.x - s.center.x, e.pos.z - s.center.z).length() > float(s.arena) + STRAY:
				# a guardian never strays from its seal: it blinks back to where it rose
				C.fx.burst("summon", e.center(), {"color": s.color, "scale": 0.9})
				var w: Vector3 = s.wake_at
				e.pos = Vector3(w.x, C.ground_at(w.x, w.z, w.y + 3.0) + (e.hover if e.fly else 0.0), w.z)
				e.vel = Vector3.ZERO
			_moves(s, e, dt)


## The guardian's own moves (page-lessons guardianMoves): the beam, and the slow volley.
func _moves(s: Dictionary, e: Foe, dt: float) -> void:
	var P = C.player
	if P == null or P.dead or e.stun_t > 0.0 or e.frozen:
		return
	var m: Dictionary = s.moves
	m.t += dt
	if Own.tick(s, e, dt):
		return
	if not m.beamed and m.t > 2.5 and CombatAttacks.beam_attack(C, e, s.beam_o):
		m.beamed = true
		m.beam_t = m.t
	if clash_foe == e and m.beamed and m.t - m.beam_t > 12.0 and CombatAttacks.beam_attack(C, e, s.beam_o):
		m.beam_t = m.t
	if e.phase2 and not m.beamed2 and CombatAttacks.beam_attack(C, e, s.beam_o):
		m.beamed2 = true
	m.volley_t -= dt
	if m.volley_t <= 0.0 and e.atk == null:
		m.volley_t = 10.0 + randf() * 3.0
		_volley(e, str(s.el))


func _volley(e: Foe, el: String) -> void:
	var col: Color = CombatShots.EL_COL.get(el, Color("#ffe9b0"))
	var P = C.player
	e.attack("page_volley", 0.8, 0.5, func(en, _a):
		var hand := func(): return Vector3(en.pos.x, en.pos.y + en.height * 0.8, en.pos.z)
		C._shots.volley(CombatTypes.ctx(en, hand, {"dmg_k": 1.0}), P, {"n": 3, "fan": 0.5, "gap": 0.3, "el": el,
			"color": col, "speed": 10.0, "size": 0.42, "damage": 8.0, "turn": 0.35, "life": 4.0}), {
		"tell": func(en):
			C.fx.burst("charge_done", Vector3(en.pos.x, en.pos.y + en.height * 0.8, en.pos.z), {"color": col, "scale": 0.9})
			C.sfx("charge", {"pos": en.pos, "vol": 0.6}),
		"during": func(en, _a, _dt): en.face(P.pos.x, P.pos.z, 0.016, 8.0),
	})


# ---- the motes (web aura_sun emitter): glow orbs that spiral in while it wakes --------------------------------------

func _motes_on(s: Dictionary) -> void:
	_motes_off(s)
	var p: Vector3 = s.wake_at + Vector3(0, 1.2, 0)
	for i in MOTES:
		s.motes.append(C.fx.orb(p, 0.16, s.color))


func _motes_step(s: Dictionary) -> void:
	var ms: Array = s.motes
	if ms.is_empty():
		return
	var t: float = s.t
	var k := clampf(1.0 - (-t) / maxf(0.01, float(s.delay)), 0.0, 1.0)
	var sc := (1.6 + 1.2 * maxf(0.0, 1.0 + t)) / 1.6          # web motes.scale 1.6 → 2.8 over the last second
	var r := lerpf(2.4, 0.35, k * k)
	var w: Vector3 = s.wake_at
	var n := ms.size()
	var ct: float = C.time
	for i in n:
		var h: Dictionary = ms[i]
		if not h.get("alive", false):
			continue
		var a := float(i) / float(n) * TAU + ct * 2.4
		var mi: MeshInstance3D = h.mi
		mi.global_position = Vector3(w.x + cos(a) * r, w.y + 1.2 + sin(a * 2.0 + ct * 3.0) * 0.25 * (1.0 - k), w.z + sin(a) * r)
		mi.scale = Vector3.ONE * 0.16 * sc


func _motes_off(s: Dictionary) -> void:
	var ms: Array = s.get("motes", [])
	for h in ms:
		C.fx.release(h)
	ms.clear()


# ---- the arena ring (web buildRing) --------------------------------------------------------------------------------

func _ring_show(s: Dictionary, glow: float) -> void:
	var mi = s.ring
	if not (mi is MultiMeshInstance3D) or not is_instance_valid(mi):
		mi = _ring_build(s)
	if (s.ring_at as Vector3).distance_to(s.center) > 0.5 or not mi.is_inside_tree():
		_ring_place(s, mi)
	mi.visible = true
	MvDrawParam.put(mi, "alpha", 0.85 * glow / 1.3)


func _ring_hide(s: Dictionary) -> void:
	var mi = s.get("ring")
	if mi is MultiMeshInstance3D and is_instance_valid(mi):
		mi.visible = false


func _ring_build(s: Dictionary) -> MultiMeshInstance3D:
	if _root == null or not is_instance_valid(_root):
		_root = Node3D.new()
		_root.name = "guardian_rings"
		C.world.add_child(_root)
	if _ring_mat == null:
		_ring_mat = ShaderMaterial.new()
		_ring_mat.shader = CombatFx.SHADER
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _octa_mesh()
	mm.instance_count = RING_N
	var mi := MultiMeshInstance3D.new()
	mi.name = "ring_" + str(s.id)
	mi.multimesh = mm
	mi.material_override = _ring_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	MvDrawParam.put(mi, "kind", 4.0)
	MvDrawParam.put(mi, "col", s.color)
	MvDrawParam.put(mi, "life", 0.0)
	mi.visible = false
	_root.add_child(mi)
	s.ring = mi
	s.ring_at = Vector3.INF
	return mi


func _ring_place(s: Dictionary, mi: MultiMeshInstance3D) -> void:
	var c: Vector3 = s.center
	var R: float = s.arena
	mi.global_transform = Transform3D(Basis.IDENTITY, c)
	var b := Basis.from_scale(Vector3(1.0, RING_TALL, 1.0))
	for k in RING_N:
		var a := float(k) / float(RING_N) * TAU
		var x := c.x + sin(a) * R
		var z := c.z + cos(a) * R
		mi.multimesh.set_instance_transform(k, Transform3D(b, Vector3(x, C.land_at(x, z) + 0.9, z) - c))
	s.ring_at = c


static func _octa_mesh() -> ArrayMesh:
	if _octa:
		return _octa
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var nn := Vector3(sx, sy, sz).normalized()
				v.append(Vector3(sx * RING_R, 0, 0))
				v.append(Vector3(0, sy * RING_R, 0))
				v.append(Vector3(0, 0, sz * RING_R))
				for j in 3:
					n.append(nn)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	_octa = ArrayMesh.new()
	_octa.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _octa


# ---- the entrance's camera beats (web fx.duel shake / impact / slowmo) ---------------------------------------------

func _setting(k: String, d):
	var u = G.sys("ui")
	if u and u.get("settings") != null and u.settings.has_method("get_value"):
		return u.settings.get_value(k, d)
	return d


func _shake_heavy(at: Vector3) -> void:
	var k := 1.0
	if G.camera and is_instance_valid(G.camera) and G.camera.is_inside_tree():
		k = 1.0 - smoothstep(12.0, 60.0, G.camera.global_position.distance_to(at))
	if k <= 0.01:
		return
	C.fx.shake(0.48 * k, 0.45)
	if _setting("shake", true) and _setting("cinematic", true):
		var cam = G.sys("camera")
		if cam and cam.has_method("fov_kick"):
			cam.fov_kick(0.3 * k)


func _impact(col: Color, k: float) -> void:
	if not _setting("cinematic", true):
		return
	var sky = G.sys("sky")
	if sky == null or not sky.has_method("flash"):
		return
	var now: float = C.rt
	if now - _impact_t < 0.3:
		return
	_impact_t = now
	var c := col.lerp(Color.WHITE, 0.25)
	var f := 0.5 * clampf(k, 0.0, 1.5) * (1.0 if _setting("shake", true) else 0.5)
	sky.flash(Color(c.r * f, c.g * f, c.b * f), 0.12)


## A near miss shares the existing cinematic clock and accessibility
## preference. Never stretch an entrance, menu or elemental wheel.
## deep: a blow at arm's length read in time, a longer breath than for a bolt.
func dodge_beat(deep := false) -> bool:
	if _sl.phase != 0 or C._stopped or absf(Engine.time_scale - 1.0) >= 0.001:
		return false
	return _slowmo(0.34, 0.11, 0.22) if deep else _slowmo(0.52, 0.064, 0.155)


## A slow beat: time eases to `scale` in 50 ms, holds `hold` s, eases back over `out` (Engine.time_scale, the way
## combat.hitstop uses it; seconds of combat's frame clock `rt`, so a take at a fixed step shows it whole). It lets go when something else (the wheel) takes time_scale, and never runs off play.
func _slowmo(scale: float, hold: float, out: float) -> bool:
	if not _setting("cinematic", true) or G.mode != "play" or not (scale < 1.0):
		return false
	scale = clampf(scale, 0.06, 1.0)
	if _sl.phase == 1:
		_sl.scale = minf(_sl.scale, scale)
		_sl.hold = maxf(_sl.hold, _sl.t + hold)
		_sl.out = maxf(_sl.out, out)
		return true
	if Engine.time_scale < 0.99 and not C.get("_stopped") and not _sl.wrote:
		return false
	_sl.phase = 1
	_sl.scale = scale
	_sl.hold = hold
	_sl.out = maxf(0.05, out)
	_sl.t = 0.0
	_sl.from = _sl.k
	return true


## Every frame from combat._process with the frame clock's step.
func update_slow(rdt: float) -> void:
	if _sl.phase == 0:
		return
	if G.mode != "play" or (_sl.wrote and absf(Engine.time_scale - _sl.k) > 0.002):
		_end_slow()
		return
	_sl.t += minf(0.1, rdt)
	if _sl.phase == 1:
		var e := minf(1.0, _sl.t / 0.05)
		_sl.k = _sl.from + (_sl.scale - _sl.from) * e * e * (3.0 - 2.0 * e)
		if _sl.t >= _sl.hold + 0.05:
			_sl.phase = 2
			_sl.t = 0.0
			_sl.from = _sl.k
	else:
		var e := minf(1.0, _sl.t / _sl.out)
		_sl.k = _sl.from + (1.0 - _sl.from) * e * e * (3.0 - 2.0 * e)
		if e >= 1.0:
			_sl.phase = 0
			_sl.k = 1.0
	Engine.time_scale = _sl.k
	_sl.wrote = _sl.phase != 0


func _end_slow() -> void:
	if _sl.phase != 0 and _sl.wrote and absf(Engine.time_scale - _sl.k) <= 0.002:
		Engine.time_scale = 1.0
	_sl.phase = 0
	_sl.k = 1.0
	_sl.wrote = false
