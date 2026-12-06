class_name ErrandProps
extends RefCounted
## The errands' small props (web src/gameplay/errands-props.js): the painter's felt hat and easel, the shepherd's iron
## stove, the carter's handcart, a sitting stone, and the ice sheet over the ford. The first five are the sculpted GLBs
## (assets/web/models/sculpt/{hat_felt,easel_painter,stove_iron,cart_hand,seat_stone}.glb via TrialSculpt); the ice
## sheet is built here because its length follows the ford. Nothing here has words.
##
##   ErrandProps.hat() / easel() / seat() / cart() -> Node3D
##   ErrandProps.stove() -> {group, door, flame, outer, inner, pipe}; ErrandProps.stove_light(st, on) / stove_tick(st, t)
##   ErrandProps.ice_sheet(len, wid) -> Node3D (length along local z, width along x; origin = centre at the water line)

## the old stone's warm grey over the GLB's neutral paint (web NEUTRAL = 0x9b9b9b red channel)
const SEAT_TINT := Color("#9a958a")
const NEUTRAL := 155.0 / 255.0


static func _prop(file: String, k: float, opts: Dictionary = {}) -> Node3D:
	var o := {"k": k, "name": "errand_" + file}
	o.merge(opts)
	var n := TrialSculpt.make(file, o)
	if n == null:
		n = Node3D.new()   # the GLB is missing (stripped asset set): an empty spot rather than a crash
		n.name = "errand_" + file
	return n


## The painter's felt hat (origin = the brim's centre).
static func hat() -> Node3D:
	var h := _prop("hat_felt", 0.3, {"name": "errand_hat"})
	for mi in TrialSculpt._meshes(h):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return h


## The painter's field easel with a painted canvas and his paint box (faces +z; origin on the ground).
static func easel() -> Node3D:
	return _prop("easel_painter", 0.6, {"name": "errand_easel"})


## A low field stone to sit on (top at 0.44 m; origin under the sitter's hips).
static func seat() -> Node3D:
	var s := _prop("seat_stone", 0.4, {"name": "errand_seat"})
	tint(s, "SeatStone", SEAT_TINT * (1.0 / NEUTRAL))
	return s


## The carter's handcart with pumpkins on straw (faces +z; origin on the ground between the wheels).
static func cart() -> Node3D:
	return _prop("cart_hand", 0.8, {"name": "errand_cart"})


## The shepherd's stove: the sculpted iron stove + a barred door that glows and a flame behind it while it burns.
static func stove() -> Dictionary:
	var g := Node3D.new()
	g.name = "errand_stove"
	g.add_child(_prop("stove_iron", 0.8, {"name": "errand_stove_iron"}))
	var door_mat := TrialSculpt.glow_material(Color("#ff8a3a"), 0.05)
	var door := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.26, 0.2, 0.02)
	door.mesh = bm
	door.material_override = door_mat
	door.position = Vector3(0, 0.42, 0.265)
	door.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(door)
	var flame := Node3D.new()
	flame.position = Vector3(0, 0.36, 0.27)
	flame.visible = false
	var outer := _cone(0.12, 0.32, TrialSculpt.glow_material(Color("#ff7a2a"), 1.6, {"alpha": 0.85}), 0.16)
	var inner := _cone(0.07, 0.22, TrialSculpt.glow_material(Color("#ffd27a"), 2.0, {"alpha": 0.9}), 0.11)
	flame.add_child(outer)
	flame.add_child(inner)
	g.add_child(flame)
	return {"group": g, "door": door_mat, "flame": flame, "outer": outer, "inner": inner, "lit": false,
		"pipe": Vector3(-0.18, 2.1, -0.12)}


static func stove_light(st: Dictionary, on: bool) -> void:
	st.lit = on
	(st.flame as Node3D).visible = on
	TrialSculpt.set_glow(st.door, 1.8 if on else 0.05)


static func stove_tick(st: Dictionary, t: float) -> void:
	if not st.lit:
		return
	(st.outer as Node3D).scale = Vector3(1.0 + 0.1 * sin(t * 13.0), 1.0 + 0.2 * sin(t * 9.3), 1.0)
	(st.inner as Node3D).scale = Vector3(1.0, 1.0 + 0.25 * sin(t * 15.7), 1.0)
	TrialSculpt.set_glow(st.door, 1.6 + 0.3 * sin(t * 7.1) * sin(t * 3.3))


static func _cone(r: float, h: float, mat: Material, y: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 8
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = Vector3(0, y, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Recolour the surfaces whose material name begins with `prefix` (own copies: Look caches converted materials).
static func tint(root: Node, prefix: String, color: Color) -> void:
	var done := {}
	for mi: MeshInstance3D in TrialSculpt._meshes(root):
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			if src == null or not src.resource_name.begins_with(prefix):
				continue
			var cur := mi.get_active_material(i)
			if not (cur is ShaderMaterial):
				continue
			var own: ShaderMaterial = done.get(cur)
			if own == null:
				own = (cur as ShaderMaterial).duplicate() as ShaderMaterial
				own.set_shader_parameter("albedo", color)
				done[cur] = own
			mi.set_surface_override_material(i, own)


# ---- the ice sheet over the ford (web makeIceSheet, sculpted branch) ------------------------------------------------------

## mulberry32, as the web seeds it (same floes for the same ford)
class Rnd:
	extends RefCounted
	var a: int

	func _init(seed: int) -> void:
		a = seed & 0xffffffff

	func next() -> float:
		a = (a + 0x6D2B79F5) & 0xffffffff
		var t := a
		t = _imul(t ^ (t >> 15), t | 1)
		t ^= (t + _imul(t ^ (t >> 7), t | 61)) & 0xffffffff
		t &= 0xffffffff
		return float((t ^ (t >> 14)) & 0xffffffff) / 4294967296.0

	static func _imul(x: int, y: int) -> int:
		return ((x & 0xffffffff) * (y & 0xffffffff)) & 0xffffffff


static var _ice_mat: ShaderMaterial


static func ice_sheet(len: float, wid: float) -> Node3D:
	var q: Dictionary = G.quality if G.quality is Dictionary else {}
	var fine: bool = not bool(q.get("mobile", false)) and str(q.get("name", "high")) != "low"
	var rnd := Rnd.new(int(round(len * 1000.0 + wid * 37.0)))
	const TOP := 0.34
	const BOT := -0.12
	const BEV := 0.04
	const GAP := 0.035
	var c_top := Color("#d6eefc")
	var c_mid := Color("#a9d6f2")
	var c_rim := Color("#f4fbff")
	var c_side := Color("#9fd0ee")
	var c_crack := Color("#7fb3d6")
	var c_bub := Color("#ffffff")
	var pos: Array = []   # plain Arrays (shared with the lambda), packed at the end
	var nrm: Array = []
	var col: Array = []
	var idx: Array = []
	var v := func(p: Vector3, n: Vector3, c: Color) -> int:
		pos.append(p)
		nrm.append(n)
		col.append(c)
		return pos.size() - 1
	# seams across the strip (jagged polylines left -> right), floes between them; some floes split along the strip
	var step := wid / 5.0
	var seams: Array = []
	var edge_row := func(z0: float) -> Array:
		var pts: Array = []
		for i in 6:
			pts.append(Vector2(-wid / 2.0 + i * step, z0))
		return pts
	seams.append(edge_row.call(-len / 2.0))
	var z := -len / 2.0 + 1.4 + rnd.next()
	while z < len / 2.0 - 1.0:
		var pts: Array = []
		var x := -wid / 2.0
		while x <= wid / 2.0 + 1e-6:
			pts.append(Vector2(x, z + (rnd.next() - 0.5) * 0.5))
			x += step
		seams.append(pts)
		z += 1.3 + rnd.next() * 1.4
	seams.append(edge_row.call(len / 2.0))
	var floes: Array = []
	for k in seams.size() - 1:
		var a: Array = seams[k]
		var b: Array = seams[k + 1]
		if rnd.next() < 0.45:
			var sx := (rnd.next() - 0.5) * wid * 0.3
			var ji := clampi(int(round((sx + wid / 2.0) / step)), 1, 4)
			var p1: Array = a.slice(0, ji + 1)
			var b1: Array = b.slice(0, ji + 1)
			b1.reverse()
			p1.append_array(b1)
			floes.append(p1)
			var p2: Array = a.slice(ji)
			var b2: Array = b.slice(ji)
			b2.reverse()
			p2.append_array(b2)
			floes.append(p2)
		else:
			var p: Array = a.duplicate()
			var br: Array = b.duplicate()
			br.reverse()
			p.append_array(br)
			floes.append(p)
	for poly: Array in floes:
		var n := poly.size()
		var cc := Vector2.ZERO
		for p: Vector2 in poly:
			cc += p
		cc /= float(n)
		var outer: Array = []
		var inner: Array = []
		for p: Vector2 in poly:
			outer.append(_inset(p, cc, GAP))
			inner.append(_inset(p, cc, GAP + BEV))
		var top := TOP + (rnd.next() - 0.5) * 0.04
		# top: a fan, clear blue in the middle, frosting toward the rim
		var c0: int = v.call(Vector3(cc.x, top, cc.y), Vector3.UP, c_mid)
		var ring: Array = []
		for p: Vector2 in inner:
			ring.append(v.call(Vector3(p.x, top, p.y), Vector3.UP, c_top))
		for i in n:
			idx.append_array([c0, ring[(i + 1) % n], ring[i]])
		# bevelled rim and sides
		var rim_t: Array = []
		var rim_b: Array = []
		var s_t: Array = []
		var s_b: Array = []
		for i in n:
			var o: Vector2 = (outer[i] - cc).normalized()
			var ip: Vector2 = inner[i]
			var op: Vector2 = outer[i]
			rim_t.append(v.call(Vector3(ip.x, top, ip.y), Vector3(o.x * 0.6, 0.8, o.y * 0.6), c_rim))
			rim_b.append(v.call(Vector3(op.x, top - BEV, op.y), Vector3(o.x * 0.6, 0.8, o.y * 0.6), c_rim))
			s_t.append(v.call(Vector3(op.x, top - BEV, op.y), Vector3(o.x, 0, o.y), c_side))
			s_b.append(v.call(Vector3(op.x, BOT, op.y), Vector3(o.x, 0, o.y), c_side))
		for i in n:
			var j := (i + 1) % n
			idx.append_array([rim_t[i], rim_t[j], rim_b[j], rim_t[i], rim_b[j], rim_b[i]])
			idx.append_array([s_t[i], s_t[j], s_b[j], s_t[i], s_b[j], s_b[i]])
		if not fine:
			continue
		# hairline cracks: a thin zig-zag from a rim point toward the middle
		for c in 2:
			var s0: Vector2 = inner[int(rnd.next() * n)]
			var px := s0.x
			var pz := s0.y
			for k in 4:
				var tx := px + (cc.x - px) * (0.25 + rnd.next() * 0.15) + (rnd.next() - 0.5) * 0.3
				var tz := pz + (cc.y - pz) * (0.25 + rnd.next() * 0.15) + (rnd.next() - 0.5) * 0.3
				var dx := tx - px
				var dz := tz - pz
				var l := maxf(sqrt(dx * dx + dz * dz), 1e-6)
				var w := 0.009 * (1.0 - k * 0.2)
				var ox := -dz / l * w
				var oz := dx / l * w
				var y := top + 0.003
				var ia: int = v.call(Vector3(px + ox, y, pz + oz), Vector3.UP, c_crack)
				var ib: int = v.call(Vector3(px - ox, y, pz - oz), Vector3.UP, c_crack)
				var ic: int = v.call(Vector3(tx - ox, y, tz - oz), Vector3.UP, c_crack)
				var id: int = v.call(Vector3(tx + ox, y, tz + oz), Vector3.UP, c_crack)
				idx.append_array([ia, ic, ib, ia, id, ic])
				px = tx
				pz = tz
		# air bubbles caught under the surface: small white discs seen through the clear top
		for bb in 5:
			var t := rnd.next() * 0.6
			var an := rnd.next() * TAU
			var pi: Vector2 = inner[int(rnd.next() * n)]
			var bx := cc.x + (pi.x - cc.x) * t + cos(an) * 0.05
			var bz := cc.y + (pi.y - cc.y) * t + sin(an) * 0.05
			var r := 0.025 + rnd.next() * 0.045
			var y := top - 0.05 - rnd.next() * 0.08
			var m0: int = v.call(Vector3(bx, y, bz), Vector3.UP, c_bub)
			var rr: Array = []
			for k in 6:
				var aa := k / 6.0 * TAU
				rr.append(v.call(Vector3(bx + cos(aa) * r, y, bz + sin(aa) * r * 0.8), Vector3.UP, c_top))
			for k in 6:
				idx.append_array([m0, rr[(k + 1) % 6], rr[k]])
	# three's winding is counter-clockwise front faces; Godot's front faces are clockwise
	for i in range(0, idx.size(), 3):
		var tmp = idx[i + 1]
		idx[i + 1] = idx[i + 2]
		idx[i + 2] = tmp
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array(pos)
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array(nrm)
	arr[Mesh.ARRAY_COLOR] = PackedColorArray(col)
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array(idx)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if _ice_mat == null:
		_ice_mat = TrialSculpt.toon(Color.WHITE, {"vertex_color": true, "surface": "none",
			"look": {"spec": 1.0, "specPower": 80.0, "rim": 0.6}}) as ShaderMaterial
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = _ice_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Node3D.new()
	g.name = "errand_ice"
	g.add_child(mi)
	return g


static func _inset(p: Vector2, c: Vector2, d: float) -> Vector2:
	var dv := p - c
	var l := dv.length()
	if l < 1e-6:
		l = 1.0
	var k := maxf(0.0, (l - d) / l)
	return c + dv * k
