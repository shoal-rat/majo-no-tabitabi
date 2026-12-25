extends "res://systems/spells/tryouts/spot.gd"
## Sun magic: a round hour plate with a pierced ring above it, one beside each of the two beacons. The light that falls
## through the ring is the hand of the clock, and one hour is a star of copper. By day the real sun draws a spot that never
## gets there; her own light does, when she stands across from the star (the spot falls opposite her, 0.6 times as far).
## While she has sun magic in her hand a faint spot shows where the light would fall from here.

const Props := preload("res://systems/spells/tryouts/stone_props.gd")
const HANG := 3.1              # m over her feet: where the light orb hangs (entities.spawn_light_orb)
const HOLD := 0.35             # s the spot must rest on the star

var r := 1.5
var yaw := 0.0
var lit := 0.0                 # s on the star
var on_star := false
var _spot: MeshInstance3D
var _drawer: MeshInstance3D
var _out := 0.0
var _prompt = null
var _busy := false
var _missed: Object = null


func _setup(row: Dictionary) -> void:
	art = "sun"
	key = "dial_" + str(row.id)
	icon = "sun"
	gift = "sun_tea"
	r = float(row.r)
	yaw = float(row.yaw)
	at = Vector3(row.x, row.get("y", INF), row.z)


func wanted() -> bool:
	if not is_finite(at.y):
		var W = G.sys("world")
		if W == null:
			return false
		var top := -INF                # its step shows all the way round, on the uphill side too
		for i in 8:
			top = maxf(top, W.height_at(at.x + sin(i * TAU / 8.0) * (r + 0.3), at.z + cos(i * TAU / 8.0) * (r + 0.3)))
		at.y = top - 0.08
	return true                    # it stands there from the first day


func marker():
	return at if A.knows(art) and not A.spot_done(key) and is_finite(at.y) else null


func step(dt: float, P) -> void:
	if not is_finite(at.y) and Vector2(P.pos.x - at.x, P.pos.z - at.z).length() < NEAR:
		wanted()
	super(dt, P)


func frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), at)


func star() -> Vector3:
	return frame() * Vector3(0, Props.TOP, r * Props.STAR)


func build() -> void:
	root.transform = frame()
	var W = G.sys("world")
	var mat: Material = W.details.material() if W and "details" in W else null
	piece(Props.new().dial(r), mat, Vector3.ZERO, true)
	_drawer = piece(Props.new().drawer(), mat, Vector3(0, 0.155, 0))
	_drawer.rotation.y = PI
	_out = 1.0 if A.spot_done(key) else 0.0
	_drawer.position.z = -(r + 0.01) - 0.26 * _out
	_drawer.visible = _out > 0.0
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	qm.orientation = PlaneMesh.FACE_Y
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://systems/spells/tryouts/light_spot.gdshader")
	_spot = piece(qm, sm)
	_spot.visible = false
	var b := StaticBody3D.new()
	b.name = "DialBody"
	b.set_meta("climb", false)
	b.set_meta("surface", "stone")
	root.add_child(b)
	for c in [[r + 0.32, 1.02, -0.36], [r, 1.0, Props.TOP - 0.5]]:
		var cyl := CylinderShape3D.new()
		cyl.radius = c[0]
		cyl.height = c[1]
		var cs := CollisionShape3D.new()
		cs.shape = cyl
		cs.position.y = c[2]
		b.add_child(cs)
	if W and W.has_method("set_grass_zone") and at.y < 200.0:
		W.set_grass_zone(key, {"x": at.x, "z": at.z, "r": r + 0.7})
	var I = G.sys("interact")
	if I:
		_prompt = I.add({"get_pos": func(_o): return at + Vector3(0, 0.6, 0) if not A.knows(art) else null, "radius": r + 1.7,
			"priority": 1, "enabled": func(): return not A.knows(art) and not _busy, "prompt": func(): return G.t("client.arts.sun.prompt"), "on_interact": _read})


func clear() -> void:
	var I = G.sys("interact")
	if I and _prompt:
		I.remove(_prompt)
	_prompt = null
	var W = G.sys("world")
	if W and root != null and W.has_method("set_grass_zone"):
		W.set_grass_zone(key, null)
	super()


func _read() -> void:
	var st = G.sys("story")
	if st == null or _busy:
		return
	_busy = true
	await st.dialogue.play(G.raw("client.arts.sun.look"), {"id": "art_dial", "insert": {"eye": frame() * Vector3(1.6, 2.3, -2.6), "aim": star(), "fov": 40.0, "portrait": true}})
	_busy = false


## Where a light at p lands on the plate, or INF when it is no higher than the ring or falls outside.
func falls(p: Vector3) -> Vector3:
	var q: Vector3 = frame().affine_inverse() * p
	if q.y < Props.RING_Y + 0.4:
		return Vector3.INF
	var k := (Props.RING_Y - Props.TOP) / (q.y - Props.RING_Y)
	var s := Vector3(-q.x * k, Props.TOP, -q.z * k)
	return s if Vector2(s.x, s.z).length() < r * 0.985 else Vector3.INF


func tick(dt: float, P) -> void:
	if A.spot_done(key):
		_out = minf(1.0, _out + dt * 1.8)
		_drawer.visible = true
		_drawer.position.z = -(r + 0.01) - 0.26 * smoothstep(0.0, 1.0, _out)
	var orb = null
	var where := Vector3.INF
	if P.pos.distance_squared_to(at) < 400.0:
		for e in S.entities.ents:
			if e.kind == "lightorb" and e.t > 0.25 and e.t < 9.6:
				var f := falls(e.pos)
				if f.is_finite():
					orb = e
					where = f
					break
	var k := 1.0
	if orb == null and A.knows(art) and S.selected == "sun" and P.grounded and not A.spot_done(key):
		where = falls(P.pos + Vector3(0, HANG, 0))
		k = 0.30 + 0.06 * sin(time * 3.0)
	_spot.visible = where.is_finite()
	on_star = false
	if where.is_finite():
		var d := Vector2(where.x, where.z - r * Props.STAR).length()
		on_star = d < r * 0.235
		_spot.position = where + Vector3(0, 0.028, 0)
		_spot.scale = Vector3.ONE * r * (0.46 if orb != null else 0.40)
		MvDrawParam.put(_spot, &"spot", Vector4(k * (1.35 if on_star else 1.0), 1.0 if on_star else 0.0, 0, 0))
	if orb == null or A.spot_done(key) or not A.knows(art):
		lit = 0.0
		return
	if on_star:
		lit += dt
		if lit >= HOLD:
			_open(P)
	else:
		lit = 0.0
		if _missed != orb.node and orb.t > 1.2:
			_missed = orb.node
			A._toast(G.t("client.arts.sun.miss"), "sun")


func _open(_P) -> void:
	S.burst("levelup", star(), {"scale": 0.7})
	S.ring(star(), {"color": S.Book.color("sun"), "radius": r, "dur": 0.7, "intensity": 1.6})
	S.sfx("lock_open", at)
	S.sfx("shrine_bell", at, 0.6)
	A.finish(self, frame() * Vector3(0, 0.45, -(r + 0.3)))
