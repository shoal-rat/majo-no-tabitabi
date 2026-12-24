extends "res://systems/spells/tryouts/spot.gd"
## The gathered light: seven seals of wet ink stand in a ring round the stone of the page that taught it. One struck alone
## is drawn again by the other six; only the pillar strikes all seven at once. Inside the ring her light gathers by itself,
## so nobody has to go and look for a fight first.

const N := 7
const RING := 6.5
const BACK := 1.5              # s until a broken one is drawn again
const GATHER := 0.14           # of the gauge a second, inside the ring

static var _mat: ShaderMaterial

var there: Array[float] = []   # how much of each seal is there, 0..1
var _down: Array[float] = []
var _nodes: Array[MeshInstance3D] = []
var _hear: Array = []
var _shake := 0.0
var _struck := -10.0
var _hits := 0
var _said := 0.0
var _site := ""


func _setup(_row: Dictionary) -> void:
	art = "kinkan"
	key = "seals"
	icon = "sun"


func wanted() -> bool:
	if not A.knows(art) or A.spot_done(key):
		return false
	var a = A.state().get(art)
	var id := str(a.get("at", "")) if a is Dictionary else ""
	if id == "":
		id = A._place_of(art)
	if id != _site:
		var T = G.sys("trials")
		if T == null or T.get("pages") == null:
			return false
		for s in T.pages.sites:
			if str(s.def.id) == id:
				_site = id
				at = s.center
	return at.is_finite()


func marker():
	return at if wanted() else null


func build() -> void:
	there.resize(N)
	there.fill(0.0)
	_down.resize(N)
	_nodes.clear()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * 1.7
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://systems/spells/tryouts/ink_seal.gdshader")
		_mat.render_priority = 1         # over the crowns of the trees, which are drawn as glass too
	var E = G.sys("elements")
	for i in N:
		var a := TAU * i / N
		var p := at + Vector3(sin(a) * RING, 0, cos(a) * RING)
		p.y = ground(p.x, p.z) + 1.75
		_down[i] = 0.25 * i + 0.4
		var mi := piece(qm, _mat, p)
		mi.rotation.y = a
		_nodes.append(mi)
		if E:
			_hear.append(E.register({"owner": self, "kind": "prop", "material": "stone", "pos": p, "center": true, "radius": 0.85, "height": 1.6,
				"flammable": 0.0, "on": {"hit": _hit.bind(i)}}))


func clear() -> void:
	var E = G.sys("elements")
	if E:
		for r in _hear:
			E.unregister(r)
	_hear.clear()
	super()


func _hit(_r, _el, _power, info, i: int) -> void:
	if there[i] < 0.5 or not (info is Dictionary) or str(info.get("team", "")) != "player" or A.spot_done(key):
		return
	var pillar: bool = str(info.get("spell", "")) == "kinkan"
	if S.time - _struck > 0.2:
		_struck = S.time
		_hits = 0
	_hits += 1
	there[i] = 0.0
	_down[i] = BACK
	S.burst("splash", _nodes[i].position, {"color": Color("1c1a30"), "scale": 0.8})
	S.sfx("paper", _nodes[i].position, 0.6, 0.8)
	if pillar and _hits == N:
		_nodes.map(func(m): m.visible = false)
		S.sfx("tear", at, 0.9)
		S.burst("pages", at + Vector3(0, 2.0, 0), {"scale": 1.6})
		A.finish(self, at + Vector3(0, 1.4, 0))
		return
	_shake = 0.7


func tick(dt: float, P) -> void:
	_shake = maxf(0.0, _shake - dt)
	_said = maxf(0.0, _said - dt)
	if _hits > 0 and S.time - _struck > 0.25:
		if _said <= 0.0:
			_said = 5.0
			A._toast(G.t("client.arts.kinkan.weak") if _hits == 1 else G.t("client.arts.kinkan.some", {"n": _hits}), "sun")
		_hits = 0
	for i in N:
		if _down[i] > 0.0:
			_down[i] -= dt
			if _down[i] <= 0.0:
				S.sfx("paper", _nodes[i].position, 0.3, 1.3)
		else:
			there[i] = minf(1.0, there[i] + dt * 1.5)
		var m := _nodes[i]
		var cam := G.camera
		if cam:
			var d: Vector3 = cam.global_position - m.position
			m.rotation = Vector3(0, atan2(d.x, d.z), 0)
		m.visible = there[i] > 0.01
		MvDrawParam.put(m, &"seal", Vector4(there[i], float(i), _shake, 0.0))
	if G.mode == "play" and P.grounded and S.gauge < 1.0 and Vector2(P.pos.x - at.x, P.pos.z - at.z).length() < RING + 1.0:
		S.gauge += dt * GATHER
