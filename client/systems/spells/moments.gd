extends RefCounted
## The short scene in which an art becomes hers (sources.gd): three or four thoughts, each with its own shot, and in the
## middle of them the thing itself: the wings open on her back, two pages fold themselves into birds, a spark comes down
## into her palm, the moon comes up out of the water, three pages meet. It begins as the line with the hook (`do` in
## client.arts.<id>.learn) is turned, so it plays under the next one.

## Shots in her own frame: +z where she looks, +x her left. [eye, aim, fov] for every line.
const SHOTS := {
	"wings": [[Vector3(1.9, 1.5, 2.9), Vector3(0, 1.15, 0), 40.0], [Vector3(-1.9, 1.9, -3.9), Vector3(0, 1.35, 0.2), 47.0], [Vector3(2.9, 1.35, 1.9), Vector3(0, 1.3, -0.3), 46.0]],
	"shikigami": [[Vector3(1.0, 1.35, 1.7), Vector3(0.05, 0.98, 0.05), 36.0], [Vector3(-1.5, 1.7, 2.7), Vector3(0, 1.55, 0.2), 44.0], [Vector3(1.7, 1.75, 2.3), Vector3(0, 1.6, 0), 44.0]],
	"sun": [[Vector3(1.9, 0.95, 2.6), Vector3(0, 1.35, 0), 50.0], [Vector3(0.95, 1.55, 1.75), Vector3(-0.02, 1.12, 0.15), 42.0], [Vector3(-1.0, 1.3, 1.6), Vector3(0.02, 1.16, 0.15), 40.0]],
	"moon": [[Vector3(-1.3, 1.9, -2.6), Vector3(0, 0.4, 1.8), 46.0], [Vector3(-2.6, 2.7, -2.2), Vector3(0.15, 0.1, 2.6), 36.0], [Vector3(0.95, 1.5, 1.7), Vector3(-0.02, 1.12, 0.15), 40.0], [Vector3(-1.3, 0.95, 2.0), Vector3(0, 1.35, 0), 48.0]],
	"stones": [[Vector3(-1.6, 1.0, 2.6), Vector3(0, 1.25, 0), 46.0], [Vector3(0.95, 1.5, 1.7), Vector3(-0.02, 1.12, 0.15), 40.0]],
	"kinkan": [[Vector3(1.5, 1.45, 2.3), Vector3(0, 1.3, 0.3), 42.0], [Vector3(-1.7, 1.3, 2.9), Vector3(0, 1.45, 0), 46.0], [Vector3(1.1, 1.4, 1.9), Vector3(0, 1.22, 0.1), 42.0]],
}
const PALMS := [0.72, 1.10]    # s of the clip "offer" in which both palms lie open: held there by playing it again

static var _paper: ShaderMaterial

var A
var S
var _things: Array[Dictionary] = []      # {node, t, step: Callable(thing, dt), trail, light}
var _hands := -1.0                       # s into the clip while her palms are held out, < 0 = they are not
var _arm := {}                           # the hand that reaches for the water (Actor.reach)
var _reach_t := 0.0
var _inserts := {}
var _lent_birds := false
var _hooked := false


func _init(sources) -> void:
	A = sources
	S = sources.S


func _hooks() -> void:
	var st = G.sys("story")
	if _hooked or st == null or st.dialogue == null:
		return
	_hooked = true
	for k in ["wings", "birds", "sun", "reach", "moon", "look_up", "light"]:
		st.dialogue.hook("art_" + k, func(_a = null, _c = null): _show(k))


## Awaitable: the thoughts, one shot each. Without a story system it is over at once.
func play(id: String, at: String) -> void:
	var st = G.sys("story")
	var P = G.sys("player")
	if st == null or st.dialogue == null or P == null:
		return
	_hooks()
	if id == "moon" and at == "tarn":
		var c: Vector3 = _pond()
		P.yaw = atan2(c.x - P.pos.x, c.z - P.pos.z)
	var f := Transform3D(Basis(Vector3.UP, P.yaw), P.pos)
	_inserts = {}
	var stones := id == "moon" and at == "stones"
	var rows: Array = SHOTS["stones" if stones else id]
	for i in rows.size():
		_inserts[i] = {"eye": f * (rows[i][0] as Vector3), "aim": f * (rows[i][1] as Vector3), "fov": rows[i][2], "portrait": true}
	var key := "client.arts." + id + (".stones" if stones else ".learn")
	await st.dialogue.play(G.raw(key), {"id": "art_" + id, "inserts": _inserts, "quiet_hands": true})


func _pond() -> Vector3:
	for s in A.spots:
		if s.key == "water_moon" and s.root != null:
			return s.pos
	return G.sys("player").pos + Vector3(0, 0, 1)


func _show(k: String) -> void:
	var P = G.sys("player")
	match k:
		"wings":
			P._wings.lent = true
			P.fx("feathers", P.pos + Vector3(0, 1.2, 0), {"color": Color("ffe9a8"), "scale": 1.0})
			S.sfx("wings_open", P.pos)
		"birds":
			P.play_action("cast_summon", {"face_aim": false})
			S.arts.summon({"caster": "player", "team": "player", "power": 1.0})
			_lent_birds = true
		"sun":
			_palms_out(P)
			_light(0, P.pos + Vector3(0, 7.5, 0) + Basis(Vector3.UP, P.yaw) * Vector3(1.2, 0, 1.6), 1.7)
			S.sfx("shrine_bell", P.pos, 0.5)
		"reach":
			var x := Vector3(-0.05, 0.52, -0.85).normalized()      # fingers ahead and down, the back of the hand up
			var y := Vector3.UP.slide(x).normalized()
			_arm = {"w": 0.0, "target": P.pos, "palm": Basis(x, y, x.cross(y)), "grip": Vector3(-0.06, -0.02, 0), "curl": 0.0}
			P.actor.reach.R = _arm
		"moon":
			_arm_home(P)
			_palms_out(P)
			var from: Vector3 = _pond()
			for s in A.spots:
				if s.key == "water_moon":
					s.taken = true
			S.burst("splash", from, {"scale": 0.6})
			S.sfx("splash", from, 0.4, 1.3)
			S.sfx("cast_moon", from, 0.8)
			_light(1, from, 1.4)
		"look_up":
			_two_moons(P)
		"light":
			_palms_out(P)
			_pages(P)
			S.sfx("charge", P.pos, 0.6)


## Her arm goes out towards the moon in the water; the palms take over from there.
func _arm_home(P) -> void:
	if not _arm.is_empty() and P and P.actor and is_same(P.actor.reach.R, _arm):
		P.actor.reach.R = null
	_arm = {}
	_reach_t = 0.0


func _palms_out(P) -> void:
	P.act("offer")
	_hands = 0.0


## Between and a little over her palms, wherever the clip has them.
func _palm() -> Vector3:
	var P = G.sys("player")
	var f := Basis(Vector3.UP, P.yaw)
	var a = P.actor
	if a and a.has_method("bone_pos"):
		var l = a.bone_pos("handL")
		var r = a.bone_pos("handR")
		if l is Vector3 and r is Vector3:
			return ((l as Vector3) + (r as Vector3)) * 0.5 + Vector3(0, 0.19, 0) + f * Vector3(0, 0, 0.08)
	return P.pos + f * Vector3(0, 1.2, 0.42)


## The last line of the tarn's scene has both moons in it: she stands with her back to the one in the sky, and the lens
## looks up past the one in her hands. Without a moon up there at a fair height it stays with the ordinary shot.
func _two_moons(P) -> void:
	var sky = G.sys("sky")
	if sky == null or sky.moon_dir.y < 0.16 or sky.moon_dir.y > 0.80:
		return
	var m: Vector3 = sky.moon_dir
	var away := Vector3(-m.x, 0, -m.z).normalized()
	P.yaw = atan2(away.x, away.z) + 0.80             # three quarters, so that the small moon stands beside her face
	var eye: Vector3 = P.pos + away * 1.95 + Vector3(0, 0.86, 0)
	var palm: Vector3 = P.pos + Vector3(sin(P.yaw), 0, cos(P.yaw)) * 0.40 + Vector3(0, 1.22, 0)
	var up := asin(m.y)
	var down := asin(clampf((palm.y - eye.y) / palm.distance_to(eye), -1.0, 1.0))
	var mid := lerpf(down, up, 0.42)
	var aim := eye - (away * cos(mid) - Vector3(0, sin(mid), 0)) * 2.0
	_inserts[3] = {"eye": eye, "aim": aim, "fov": clampf(rad_to_deg(up - down) * 1.6 + 14.0, 44.0, 74.0), "portrait": true}


# ---- what flies about ------------------------------------------------------------------------------------------------------

## A light that comes to her open palms and stays there: 0 = a spark of sun, 1 = the moon from the water, 2 = the ring of
## the three pages (it opens where it is).
func _light(kind: int, from: Vector3, span: float) -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * [0.66, 0.56, 0.62][kind]
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://systems/spells/tryouts/held_light.gdshader")
	sm.render_priority = 3
	var n := MeshInstance3D.new()
	n.mesh = qm
	n.material_override = sm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(G.world_root if G.world_root else S).add_child(n)
	n.global_position = from
	var fx = G.sys("fx")
	var col: Color = [Color("ffc65a"), Color("cfe0ff"), Color("ffd060")][kind]
	var th := {"node": n, "t": 0.0, "from": from, "span": span,
		"trail": fx.trail({"color": col, "color2": Color.WHITE, "width": 0.07, "life": 0.5, "pos": from}) if fx and kind < 2 else null,
		"light": fx.light(from, col, [0.7, 0.3, 0.6][kind], 4.0) if fx else null, "done": false}
	th["step"] = func(q: Dictionary, _dt: float):
		var hand := _palm() + Vector3(0, 0.02 * sin(q.t * 2.1), 0)
		var u := clampf(q.t / q.span, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		q.node.global_position = (q.from as Vector3).lerp(hand, e) + Vector3(0, sin(u * PI) * (0.5 if kind < 2 else 0.0), 0)
		MvDrawParam.put(q.node, &"held", Vector4(smoothstep(0.0, 0.25 if kind < 2 else 0.9, q.t), kind, 0, 0))
		if q.trail:
			q.trail.push(q.node.global_position)
		if q.light:
			q.light.pos = q.node.global_position + Basis(Vector3.UP, G.sys("player").yaw) * Vector3(0, 0.16, 0.22)
		if u >= 1.0 and not q.done:
			q.done = true
			if q.trail:
				q.trail.stop()
				q.trail = null
			S.burst("charge_done", hand, {"color": col, "scale": 0.45})
			S.sfx("bell_small", hand, 0.7, 1.3)
	_things.append(th)


## Three pages circle her, come together over her palms and close into a ring of light.
func _pages(P) -> void:
	if _paper == null:
		_paper = ShaderMaterial.new()
		_paper.shader = preload("res://systems/spells/tryouts/page.gdshader")
	for i in 3:
		var qm := QuadMesh.new()
		qm.size = Vector2(0.24, 0.33)
		var n := MeshInstance3D.new()
		n.mesh = qm
		n.material_override = _paper
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(G.world_root if G.world_root else S).add_child(n)
		var th := {"node": n, "t": 0.0, "i": i, "trail": null, "light": null, "done": false}
		th["step"] = func(q: Dictionary, _dt: float):
			var u := clampf(q.t / 2.2, 0.0, 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			var a: float = TAU * q.i / 3.0 + q.t * 1.5 + u * u * 5.0
			var c: Vector3 = (P.pos + Vector3(0, 1.25, 0)).lerp(_palm() + Vector3(0, 0.12, 0), e)
			var r := lerpf(0.95, 0.06, u * u)
			q.node.global_position = c + Vector3(sin(a) * r, 0.10 * sin(q.t * 2.0 + q.i * 2.1) * (1.0 - e), cos(a) * r)
			q.node.rotation = Vector3(0.15, a, 0.10 * sin(q.t * 3.0 + q.i))
			q.node.scale = Vector3.ONE * (smoothstep(0.0, 0.3, q.t) * lerpf(1.0, 0.55, e) * (1.0 - smoothstep(0.94, 1.0, u)) + 0.001)
			if u >= 1.0 and not q.done:
				q.done = true
				q.node.visible = false
				if q.i == 0:
					_light.call_deferred(2, c, 0.6)
					S.flash(c, S.Book.color("kinkan"), 50.0, 0.5, 9.0)
					S.sfx("shrine_bell", c, 0.7)
		_things.append(th)


func update(dt: float) -> void:
	if _hands >= 0.0:
		_hands += dt
		if _hands > PALMS[1]:
			_hands = PALMS[0]
			G.sys("player").act("offer", {"from": PALMS[0], "fade": 0.35})
	if not _arm.is_empty():
		var P = G.sys("player")
		_reach_t = minf(1.0, _reach_t + dt * 1.4)
		_arm.w = smoothstep(0.0, 1.0, _reach_t)
		_arm.target = P.pos + Basis(Vector3.UP, P.yaw) * Vector3(-0.13, 0.86, 0.60)
	for q in _things:
		if is_instance_valid(q.node):
			q.t += dt
			q.step.call(q, dt)


## The scene is over: what was lent goes home.
func finish() -> void:
	var P = G.sys("player")
	if P and P.get("_wings") != null:
		P._wings.lent = false
	if _lent_birds:                    # back into the bag: the next time she calls them herself
		_lent_birds = false
		S.arts.dismiss()
	_arm_home(P)
	if _hands >= 0.0 and P and P.get("actor") is Actor:
		P.actor.stop("upper", 0.4, "offer")
	_hands = -1.0
	for q in _things:
		if is_instance_valid(q.node):
			if q.node.visible and q.has("from"):
				S.burst("spark", q.node.global_position, {"scale": 0.7, "color": Color("ffe9b8")})
			q.node.queue_free()
		if q.trail:
			q.trail.stop()
		if q.light:
			q.light.remove()
	_things.clear()
