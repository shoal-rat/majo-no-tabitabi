extends RefCounted
## fx lines: lightning bolts and trail ribbons as capsules in one MultiMesh ring buffer (fx_segment.gdshader, one
## draw for all of them), and straight beams as one quad each (fx_beam.gdshader). Web: src/fx/bolts.js (bolt(),
## ground forks, beams) and ribbons.js (trails).

const FX_LAYER := 1 << 19      # render layer 20: every fx mesh (decals skip it)

const SEG := preload("res://systems/fx/fx_segment.gdshader")
const BEAM := preload("res://systems/fx/fx_beam.gdshader")
const Ground := preload("res://systems/fx/ground.gd")
const CAP := 1536
const MAX_BEAMS := 8


class Trail:
	extends RefCounted
	var _r
	var col := Color.WHITE
	var width := 0.35
	var life := 0.25
	var intensity := 2.2
	var kind := 1.0                     # 1 trail, 3 comet (web style 3)
	var tail := 0.0                     # comet: the tail colour as 0xRRGGBB
	var last := Vector3.INF
	var stopped := false
	var removed := false

	## Add the bolt's current position (call every frame while it flies).
	func push(p: Vector3) -> void:
		if removed or stopped or _r == null:
			return
		if last != Vector3.INF and last.distance_squared_to(p) > 1e-6:
			_r.seg(last, p, width * 0.5, life, intensity, kind, col, 0.45, 0.0, tail if kind > 2.5 else -1.0)
		last = p

	## No more points; what is drawn fades over its life.
	func stop() -> void:
		stopped = true

	## Gone now (segments already drawn still fade, they are a few frames long).
	func remove() -> void:
		removed = true
		stopped = true


class Beam:
	extends RefCounted
	var _r
	var _mi: MeshInstance3D
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var el := ""
	var removed := false
	var _fade := 1.0
	var _dying := false
	var width: float = 1.4:
		set(v):
			width = v
			_apply()
	var color: Color = Color(1.0, 0.82, 0.48):
		set(v):
			color = v
			_apply()
	var intensity: float = 2.0:
		set(v):
			intensity = v
			_apply()

	func set_ends(a: Vector3, b: Vector3) -> void:
		from = a
		to = b
		_apply()

	func remove() -> void:
		if not removed:
			_dying = true

	func _apply() -> void:
		if _mi == null or removed:
			return
		_mi.set_instance_shader_parameter("a", from)
		_mi.set_instance_shader_parameter("b", to)
		var c := color.srgb_to_linear()
		_mi.set_instance_shader_parameter("color", Vector4(c.r, c.g, c.b, _fade))
		_mi.set_instance_shader_parameter("prm", Vector4(width * 0.5, intensity, 1.0 if el in ["wind", "water", "moon"] else 0.0, float(get_instance_id() % 97) / 97.0))
		var lo := Vector3(minf(from.x, to.x), minf(from.y, to.y), minf(from.z, to.z)) - Vector3.ONE * width * 2.0
		var hi := Vector3(maxf(from.x, to.x), maxf(from.y, to.y), maxf(from.z, to.z)) + Vector3.ONE * width * 2.0
		_mi.custom_aabb = AABB(lo, hi - lo)


var root: Node3D
var now := 0.0
var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _seg_mat: ShaderMaterial
var _beam_mat: ShaderMaterial
var _quad: ArrayMesh
var _head := 0
var _ends := PackedFloat32Array()   # end time per slot (stats)
var _beams: Array = []
var _beam_pool: Array = []
var _trails: Array = []
var _seg_until := -1.0              # game time the last live segment ends (the node hides after it)


static func quad() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func setup(parent: Node3D) -> void:
	root = parent
	_quad = quad()
	_seg_mat = ShaderMaterial.new()
	_seg_mat.shader = SEG
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = BEAM
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = _quad
	_mm.instance_count = CAP
	var dead := Transform3D(Basis(Vector3.ZERO, Vector3(0.0, -10.0, 0.001), Vector3.ZERO), Vector3.ZERO)
	for i in CAP:
		_mm.set_instance_transform(i, dead)
		_mm.set_instance_color(i, Color(0, 0, 0, 0))
	_ends.resize(CAP)
	_mmi = MultiMeshInstance3D.new()
	_mmi.layers = FX_LAYER
	_mmi.name = "fx_segments"
	_mmi.multimesh = _mm
	_mmi.material_override = _seg_mat
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	_mmi.visible = false
	root.add_child(_mmi)


## One capsule A→B: half width (m), life (s), intensity, kind (0 bolt, 1 trail, 2 ground fork, 3 comet), colour (sRGB),
## core whiteness 0..1, delay (s), extra (a comet's tail colour as 0xRRGGBB; else a random seed).
func seg(a: Vector3, b: Vector3, hw: float, life: float, intensity: float, kind: float, col: Color, core: float, delay := 0.0, extra := -1.0) -> void:
	var i := _head
	_head = (_head + 1) % CAP
	var birth := now + delay
	_mm.set_instance_transform(i, Transform3D(Basis(b - a, Vector3(hw, birth, life), Vector3(intensity, kind, extra if extra >= 0.0 else randf())), a))
	var c := col.srgb_to_linear()
	_mm.set_instance_color(i, Color(c.r, c.g, c.b, core))
	_ends[i] = birth + life
	_seg_until = maxf(_seg_until, birth + life)
	_mmi.visible = true


## The web's ballistic impact trails (fx/fireVolumes.js impactTrails): `count` hot streaks thrown out of a surface round
## its normal (golden-angle spread, lifted .18-1.66 x the normal), each travelling 1.5-3.3 x radius out, dropping .86 x
## radius, .03-.18 m thick, its tail lagging on the same arc; .28-.49 s.
func impact_trails(pos: Vector3, normal: Vector3, radius: float, col: Color, count: int) -> void:
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var tg := n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized()
	var ac := tg.cross(n).normalized()
	var ph := randf() * TAU
	for i in mini(count, 13):
		var a := ph + 2.39996 * i
		var level := 0.18 + fmod(i * 0.373, 1.0) * 1.48
		var launch := (tg * cos(a) + ac * sin(a) + n * level).normalized()
		var spread := 1.5 + fmod(i * 0.571, 1.0) * 1.8
		var r0 := radius * (0.015 + (i % 3) * 0.006)
		var dur := 0.28 + 0.21 * fmod(i * 0.37, 1.0)
		var extra := floorf(radius * 86.0) + minf(fmod(i * 0.583, 1.0), 0.999)
		seg(pos, pos + launch * radius * spread, r0, dur, 1.0, 4.0, col, 0.0, 0.0, extra)


## A jagged bolt from a to b with side forks (web bolts.js bolt()).
func bolt(a: Vector3, b: Vector3, col: Color, width: float, dur: float, branches: int, intensity: float, ground_r := 0.0) -> void:
	var d := b - a
	var L := d.length()
	if L < 1e-3:
		return
	var dir := d / L
	var u := Vector3(dir.z, 0.0, -dir.x).normalized() if absf(dir.y) < 0.95 else Vector3(1, 0, 0)
	var v := dir.cross(u)
	var n := clampi(roundi(L / 1.15), 4, 22)
	var amp := clampf(L * 0.075, 0.12, 1.5)
	var ou := 0.0
	var ov := 0.0
	var hw := width * 0.5
	var lead := minf(minf(0.052, L * 0.002), dur * 0.19)
	var prev := a
	var pts: Array = [a]
	for i in range(1, n + 1):
		var s := float(i) / n
		var env := pow(sin(PI * s), 0.55)
		ou = ou * 0.45 + (randf() - 0.5) * 2.0 * amp
		ov = ov * 0.45 + (randf() - 0.5) * 2.0 * amp
		var p := a + dir * L * s + u * ou * env + v * ov * env
		if i == n:
			p = b
		seg(prev, p, hw, dur, intensity, 0.0, col, 1.0, lead * i / n)
		pts.append(p)
		prev = p
	for k in branches:
		var idx := 1 + randi() % maxi(1, int(n * 0.7))
		var p: Vector3 = pts[idx]
		var th := randf() * TAU
		var fw := 0.45 + randf() * 0.5
		var sd := 0.55 + randf() * 0.45
		var e := (dir * fw + (u * cos(th) + v * sin(th)) * sd).normalized()
		var m := 3 + randi() % 3
		var bl := L * (0.1 + randf() * 0.2) / m
		var ja := amp * 0.55
		for j in m:
			var q := p + e * bl + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * ja
			var w := 1.0 - float(j) / (m + 1)
			seg(p, q, hw * 0.6 * w, dur * 0.85, intensity * 0.7 * w, 0.0, col, 0.8, lead * idx / n + j * 0.002)
			p = q
	if ground_r > 0.0:
		ground_forks(b, ground_r, col, mini(8, branches + 2))


## Forks crawling out over the floor from a strike (web bolts.js ground()).
func ground_forks(at: Vector3, radius: float, col: Color, count: int) -> void:
	var turn := randf() * TAU
	for i in count:
		var ang := turn + (i + randf() * 0.5) * TAU / count
		var reach := radius * (0.74 + randf() * 0.34)
		var x := at.x
		var z := at.z
		var y: float = Ground.ground_y(x, z, at.y) + 0.09
		for j in range(1, 5):
			var nx := ang + (randf() - 0.5) * 0.52
			var qx := x + cos(nx) * reach * 0.25
			var qz := z + sin(nx) * reach * 0.25
			var qy: float = Ground.ground_y(qx, qz, at.y) + 0.09
			if absf(qy - y) > 0.85:
				break
			seg(Vector3(x, y, z), Vector3(qx, qy, qz), 0.145 - j * 0.022, 0.28, 1.9, 2.0, col, 0.7, j * 0.016)
			x = qx
			y = qy
			z = qz


func trail(o: Dictionary, col: Color) -> Trail:
	var t := Trail.new()
	t._r = self
	t.col = col
	t.width = float(o.get("width", 0.35))
	t.life = float(o.get("life", 0.25))
	t.intensity = float(o.get("intensity", 2.2))
	if str(o.get("style", "")) == "comet":
		t.kind = 3.0
		var c2: Color = o.get("color2") if o.get("color2") is Color else col
		t.tail = float(c2.to_rgba32() >> 8)
	if o.get("pos") is Vector3:
		t.last = o.pos
	return t


func beam(o: Dictionary, col: Color) -> Beam:
	var b := Beam.new()
	b._r = self
	if _beams.size() >= MAX_BEAMS:
		b.removed = true
		return b
	var mi: MeshInstance3D
	if _beam_pool.size() > 0:
		mi = _beam_pool.pop_back()
	else:
		mi = MeshInstance3D.new()
		mi.layers = FX_LAYER
		mi.mesh = _quad
		mi.material_override = _beam_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	mi.visible = true
	b._mi = mi
	b.el = str(o.get("el", ""))
	b.from = o.get("from", Vector3.ZERO)
	b.to = o.get("to", b.from + Vector3.UP)
	b.intensity = float(o.get("intensity", 2.0))
	b.width = float(o.get("width", 1.4))
	b.color = col
	_beams.append(b)
	return b


func update(t: float, dt: float) -> void:
	now = t
	if _mmi.visible:
		if now > _seg_until + 0.05:
			_mmi.visible = false
		else:
			_seg_mat.set_shader_parameter("now", now)
	_beam_mat.set_shader_parameter("now", now)
	var i := _beams.size() - 1
	while i >= 0:
		var b: Beam = _beams[i]
		if b._dying:
			b._fade -= dt / 0.18
			if b._fade <= 0.0:
				b.removed = true
				b._mi.visible = false
				_beam_pool.append(b._mi)
				b._mi = null
				_beams[i] = _beams[_beams.size() - 1]
				_beams.pop_back()
			else:
				b._apply()
		i -= 1


func counts() -> Dictionary:
	var live := 0
	for e in _ends:
		if e > now:
			live += 1
	return {"segments": live, "beams": _beams.size()}


func clear() -> void:
	_seg_until = -1.0
	_mmi.visible = false
	for i in CAP:
		_ends[i] = 0.0
		_mm.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3(0.0, -10.0, 0.001), Vector3.ZERO), Vector3.ZERO))
	for b in _beams:
		b.removed = true
		if b._mi:
			b._mi.visible = false
			_beam_pool.append(b._mi)
			b._mi = null
	_beams.clear()
