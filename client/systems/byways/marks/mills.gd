extends "res://systems/byways/marks/piece.gd"
## mills — the three sails on the windmill hill (parts of the world's own mills, which nobody turned before): {quest}.
## Before the quest their brakes are on and they only strain at them; while it runs her gusts push them (push, w, state);
## afterwards they turn at their own pace by day or by night (the variant), each arm that passes low says its note, and
## over the hill the air goes up (an updraft that carries a broom).

const KEY := "18_8"
const PARTS := ["animated_lm_windmill_hill_21", "animated_lm_windmill_hill_22", "animated_lm_windmill_hill_23"]
const OWN := [0.6, 0.3, 0.9]                              # each mill's own heading on top of the site's
const BAND := [[0.72, 1.14], [1.30, 1.86], [2.10, 2.86]]  # rad/s that sound right
const TEAR := [1.62, 2.55, 3.85]
const PUSH := [0.46, 0.62, 0.82]
const SLOW := [0.046, 0.042, 0.038]
const NOTE := [0.63, 0.94, 1.26]
const BLUE := Color("#6fb7ff")
const GOLD := Color("#ffd27a")
const RED := Color("#ff6f5a")

var w := [0.0, 0.0, 0.0]
var a := [0.0, 0.7, 1.4]
var free := [false, false, false]      # the brake is off
var held := [false, false, false]      # found its pace: it keeps it
var hubs: Array = []
var _nodes: Array = [null, null, null]
var _base: Array = [null, null, null]
var _rings: Array = [null, null, null]
var _find := 0.0
var _up := false
var _leaf := 0.0
var _creak := 2.0


func build() -> void:
	for i in 3:
		hubs.append(Vector3.INF)
	_seek()
	for i in 3:
		held[i] = done() or _kept(i)
		free[i] = held[i] or B.runs.has(str(d.quest)) and str(B.runs[str(d.quest)].node) != "listen"
		w[i] = _mid(i) if held[i] else 0.0


func done() -> bool:
	return B.marks.rec("mill_song") != null


func _kept(i: int) -> bool:
	return float(B.rec(str(d.quest)).get("vars", {}).get("m%d" % i, 0.0)) > 0.0


static func _mid(i: int) -> float:
	return (BAND[i][0] + BAND[i][1]) * 0.5


## The sails are streamed with their chunk: found again whenever it comes back.
func _seek() -> void:
	var W = G.sys("world")
	var n = W._part_nodes.get(KEY) if W and W.get("_part_nodes") is Dictionary else null
	for i in 3:
		if n == null or not is_instance_valid(n):
			_nodes[i] = null
			continue
		if _nodes[i] == null or not is_instance_valid(_nodes[i]):
			var p := n.get_node_or_null(PARTS[i]) as Node3D
			_nodes[i] = p
			if p:
				hubs[i] = p.global_position
				_base[i] = Basis(Vector3.UP, float(OWN[i])) * p.global_basis if not p.has_meta("bw_turned") else p.get_meta("bw_turned")
				p.set_meta("bw_turned", _base[i])


func hub(i: int) -> Vector3:
	return hubs[i]


## -1 too slow · 0 right · 1 too fast
func state(i: int) -> int:
	return -1 if w[i] < BAND[i][0] else (1 if w[i] > BAND[i][1] else 0)


func push(i: int, k := 1.0) -> void:
	if free[i] and not held[i]:
		w[i] += float(PUSH[i]) * k


func release() -> void:
	for i in 3:
		if not held[i] and not free[i]:
			free[i] = true
			w[i] = float(BAND[i][0]) * 0.3
	B.sfx("wood_break", {"pos": hubs[0], "vol": 0.35, "pitch": 0.6})


func hold(i: int) -> void:
	held[i] = true


func tear(i: int) -> void:
	w[i] = 0.12


func tick(dt: float) -> void:
	_find -= dt
	if _find <= 0.0:
		_find = 1.0
		_seek()
	var fin := done()
	var sing := 1.0
	if fin:
		var n := night()
		sing = n if str(B.marks.rec("mill_song").get("v", "day")).begins_with("night") else 1.0 - n
	for i in 3:
		if held[i]:
			var want: float = _mid(i) * lerpf(0.10, 1.0, sing) * (1.0 + 0.03 * sin(B.time * 0.31 + i))
			w[i] = lerpf(w[i], want, 1.0 - exp(-dt * 0.5))
		elif free[i]:
			w[i] = maxf(float(BAND[i][0]) * 0.22, w[i] * exp(-dt * float(SLOW[i])))
		else:
			w[i] = 0.07 * sin(B.time * 0.9 + i * 2.0) * maxf(0.0, sin(B.time * 0.23 + i))   # straining at the brake
		var before := floori(a[i] / (PI * 0.5))
		a[i] += w[i] * dt
		if _nodes[i] and is_instance_valid(_nodes[i]):
			_nodes[i].global_basis = (_base[i] as Basis) * Basis(Vector3.BACK, a[i])
			if floori(a[i] / (PI * 0.5)) != before and absf(w[i]) > 0.3:
				_say(i, fin)
	if fin and sing > 0.6 and not _up:
		_up = true
		var c := Places.at(d.up)
		wind({"kind": "updraft", "pos": c, "radius": float(d.up.get("r", 11.0)), "height": 48.0, "strength": 11.0, "duration": INF, "swirl": 0.4})
	elif _up and sing < 0.4:
		_up = false
		for f in _winds:
			f["dead"] = true
		_winds.clear()
	if _up:
		_leaf -= dt
		if _leaf <= 0.0:
			_leaf = 2.2
			var t := randf() * TAU
			B.burst("leaves", Places.at(d.up) + Vector3(sin(t) * 5.0, 2.0 + randf() * 9.0, cos(t) * 5.0), {"scale": 1.2})


## One arm passes the lowest point: at the right pace the three make a chord.
func _say(i: int, fin: bool) -> void:
	var P = G.sys("player")
	var gap: float = P.pos.distance_to(hubs[i]) if P else 999.0
	if gap > 90.0:
		return
	var pitch := float(NOTE[i]) if held[i] else float(NOTE[i]) * clampf(w[i] / _mid(i), 0.55, 1.6)
	B.sfx("koto", {"pos": hubs[i] - Vector3(0, 5.0, 0), "vol": (0.26 if fin else 0.55), "pitch": pitch})


## A ring of light round a hub while she tunes it (null hides it).
func ring(i: int, col, k := 1.0) -> void:
	if col == null:
		if _rings[i]:
			_rings[i].queue_free()
		_rings[i] = null
		return
	if _rings[i] == null:
		var mi := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 1.12
		t.outer_radius = 1.28
		t.rings = 40
		t.ring_segments = 8
		mi.mesh = t
		mi.material_override = Props.glow(col, 1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		var b: Basis = (_base[i] as Basis).orthonormalized() if _base[i] else Basis.IDENTITY
		mi.global_transform = Transform3D(b * Basis(Vector3.RIGHT, PI * 0.5), hubs[i] + b.z * 0.9)
		_rings[i] = mi
	var m: ShaderMaterial = _rings[i].material_override
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("k", 0.7 + 0.9 * k)
	_rings[i].scale = Vector3.ONE * (1.0 + 0.35 * k)
