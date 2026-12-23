extends "res://systems/spells/tryouts/spot.gd"
## Moon magic: an old well with a lid as heavy as a millstone, by the reed tarn and by the standing stones. Pushing does
## nothing. Lifted off and carried a step away it lets the board under it come up on its screw, with a basket. The lid
## is a real body: she may set it down, throw it, or put it back.

const Props := preload("res://systems/spells/tryouts/stone_props.gd")
const MASS := 240.0
const AWAY := 1.25             # m from its seat: the mouth is free

var yaw := 0.0
var lid: RigidBody3D
var _basket: MeshInstance3D
var _up := 0.0
var _prompt = null
var _busy := false


func _setup(row: Dictionary) -> void:
	art = "moon"
	key = "well_" + str(row.id)
	icon = "moon"
	gift = "moon_mochi"
	yaw = float(row.yaw)
	at = Vector3(row.x, INF, row.z)


func wanted() -> bool:
	if not is_finite(at.y):
		var W = G.sys("world")
		if W == null:
			return false
		at.y = W.height_at(at.x, at.z)
	return true


func step(dt: float, P) -> void:
	if not is_finite(at.y) and Vector2(P.pos.x - at.x, P.pos.z - at.z).length() < NEAR:
		wanted()
	super(dt, P)


func marker():
	return at if A.knows(art) and not A.spot_done(key) and is_finite(at.y) else null


func seat() -> Vector3:
	return at + Vector3(0, Props.LIP + Props.LID.y * 0.5, 0)


func build() -> void:
	root.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	var W = G.sys("world")
	var mat: Material = W.details.material() if W and "details" in W else null
	piece(Props.new().well(), mat, Vector3.ZERO, true)
	_basket = piece(Props.new().basket(), mat)
	_basket.visible = false
	_up = 1.0 if A.spot_done(key) else 0.0
	var b := StaticBody3D.new()
	b.name = "WellBody"
	b.set_meta("climb", false)
	b.set_meta("surface", "stone")
	root.add_child(b)
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.90
	cyl.height = Props.LIP + 0.8
	var cs := CollisionShape3D.new()
	cs.shape = cyl
	cs.position.y = (Props.LIP - 0.8) * 0.5
	b.add_child(cs)
	_make_lid(mat)
	if W and W.has_method("set_grass_zone"):
		W.set_grass_zone(key, {"x": at.x, "z": at.z, "r": 1.55})
	var I = G.sys("interact")
	if I:
		_prompt = I.add({"get_pos": func(_o): return seat() if not A.knows(art) else null, "radius": 2.4, "priority": 1,
			"enabled": func(): return not A.knows(art) and not _busy, "prompt": func(): return G.t("client.arts.moon.lid"), "on_interact": _push})


func _make_lid(mat: Material) -> void:
	lid = RigidBody3D.new()
	lid.name = "WellLid"
	lid.mass = MASS
	lid.set_meta("moon", true)
	lid.set_meta("climb", false)
	lid.set_meta("surface", "stone")
	lid.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	lid.freeze = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.05
	lid.physics_material_override = pm
	var cyl := CylinderShape3D.new()
	cyl.radius = Props.LID.x
	cyl.height = Props.LID.y
	var cs := CollisionShape3D.new()
	cs.shape = cyl
	lid.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = Props.new().lid()
	mi.material_override = mat
	lid.add_child(mi)
	root.add_child(lid)
	if A.spot_done(key):             # it lies where such a lid is put down: leaning on the kerb
		lid.transform = Transform3D(Basis(Vector3.BACK, -1.02), Vector3(1.34, 0.36, 0.1))
	else:
		lid.position = Vector3(0, Props.LIP + Props.LID.y * 0.5, 0)


func clear() -> void:
	if S.arts.hold != null and lid != null and is_same(S.arts.hold.body, lid):
		S.arts.drop()
	var I = G.sys("interact")
	if I and _prompt:
		I.remove(_prompt)
	_prompt = null
	var W = G.sys("world")
	if W and root != null and W.has_method("set_grass_zone"):
		W.set_grass_zone(key, null)
	lid = null
	super()


func _push() -> void:
	var st = G.sys("story")
	if st == null or _busy:
		return
	_busy = true
	S.sfx("hit_stone", seat(), 0.35)
	await st.dialogue.play([{"who": "elaina", "text": G.t("client.arts.moon.lidStuck")}], {"id": "art_lid"})
	_busy = false


func tick(dt: float, _P) -> void:
	var done: bool = A.spot_done(key)
	if not done and lid != null and A.knows(art) and lid.global_position.distance_to(seat()) > AWAY:
		done = true
		S.sfx("squeak", at, 0.7)
		S.burst("moon_motes", at + Vector3(0, 0.8, 0), {"scale": 0.9})
		A.finish(self, at + Vector3(0, 1.0, 0))
	if done:
		_up = minf(1.0, _up + dt / 1.6)
	_basket.visible = _up > 0.0
	if _basket.visible:
		var e := 1.0 - pow(1.0 - _up, 3.0)
		_basket.position.y = lerpf(-0.35, Props.LIP - 0.05, e)
		_basket.rotation.y = 0.4 - 5.0 * (1.0 - e)
