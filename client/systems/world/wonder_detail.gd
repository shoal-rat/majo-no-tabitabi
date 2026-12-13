extends RefCounted
## Dress existing surfaces without changing the far rock mesh or tree
## seeds. The two fords share the main landform body's lifetime.
const Batch := preload("res://systems/world/wonder_mesh.gd")
const U := Vector3.UP
const CHALK := Color("dedaca")
const SHALE := Color("76768c")
const SEAGRASS := Color("91b855")
const FERN := Color("468359")
const FLINT := Color("777b83")
const LILAC := Color("b595ef")
const AZURE := Color("699ff2")
var low := false
var groups := {}


func _batch(site: String, p: Vector3, close := false) -> Batch:
	var key := "%s_%d_%d_%s" % [site, floori(p.x / 185), floori(p.z / 185), "small" if close else "large"]
	if not groups.has(key):
		var g := Batch.new()
		g.rng.seed = hash(key)
		g.scatter.seed = hash(key) + 58037
		g.simple = low
		groups[key] = g
	return groups[key]


func far_range() -> float:
	return 630.0 if low else 930.0


func attach(root: Node3D, body: StaticBody3D, rock: Material, noise: Texture2D, stats: Dictionary) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://render/wonder.gdshader")
	mat.set_shader_parameter("look_noise", noise)
	var tris := {}
	for key: String in groups:
		var g: Batch = groups[key]
		if g._tri.is_empty() and g.bed._tri.is_empty():
			continue
		_solid(body, g.footings, "ford_" + key)
		_solid(body, g.ribs, "rib_" + key)
		var m := MeshInstance3D.new()
		m.name = "wonder_" + key
		m.mesh = g.compose(mat,rock)
		var close := key.ends_with("_small")
		m.visibility_range_end = (152.0 if low else 242.0) if close else far_range()
		m.visibility_range_end_margin = 24.0 if close else 72.0
		m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		m.extra_cull_margin = 0.3
		if close:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
		var site := key.get_slice("_", 0)
		tris[site] = int(tris.get(site, 0)) + (g._tri.size() + g.bed._tri.size()) / 3
	stats["wonder_tris"] = tris
	print("[wonders] ", groups.size(), " batches ", tris)
	groups.clear()


func _solid(body: StaticBody3D, faces: PackedVector3Array, label: String) -> void:
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var solid := CollisionShape3D.new()
	solid.name = label
	solid.shape = shape
	body.add_child(solid)


## Work from the actual near rings, including the splits and projecting
## shelves. Bare rock on most of a face makes the isolated pines legible.
func tower(t: Dictionary, rings: Array, cap: Array) -> void:
	if t.has("spire") or t.has("partner") or float(t.r) < 3.2:
		return
	var marine: bool = t.kind == "stack"
	var center := Vector3(t.x, t.top, t.z)
	var g := _batch("chalk" if marine else "bay", center)
	var rim: PackedVector3Array = cap[0]
	var hot := bool(t.get("autumn",false)) or int(t.seed) % 7 == 0
	var s := clampf(float(t.r) * 0.28, 1.35, 4.2)
	var count := clampi(ceili(float(t.r) * 0.96), 5, 23)
	for j in count:
		var i := int(g.rng.randi() % rim.size())
		var p := rim[i]
		var out := (p - center).normalized()
		var tint := SEAGRASS if marine else (Batch.AMBER if hot and j % 3 else Batch.JADE)
		var r := s * g.jitter(0.39, 1.0)
		g.mass(p.lerp(cap[1][i], 0.48), r, r * (0.25 if marine else 0.49), tint.darkened(g.jitter(0.0,0.28)), true, out)
		if not marine and (j == 0 or (j % 7 == 0 and not low)):
			g.pine(p, out, r * 2.45 + 1.0, tint, low)
	if marine:
		_shingle(g, rings, center)
		return
	for j in (1 if low else clampi(count / 4, 1, 4)):
		var idx := int(g.jitter(0.32, 0.89) * (rings.size() - 1))
		var row: PackedVector3Array = rings[idx]
		var i := int(g.rng.randi() % row.size())
		var p := row[i]
		if p.y < 7.0:
			continue
		var out := ((p - center) * Vector3(1,0,1)).normalized()
		var r := g.jitter(0.47, 0.96) * s
		g.shard(p,out,r*1.35,r*0.68,r*0.55,0.54)
		# A joint tapers away beneath its vegetated ledge.
		if not low:
			g.shard(p-U*r*1.36,out,r*0.81,r*1.78,r*0.46,0.32)
		g.mass(p + U * r * 0.35, r * 0.91, r * 0.24, FERN, true, out)
		if j % 2 == 0:
			g.pine(p, out, r * g.jitter(1.7,2.4), Batch.AMBER if hot else Batch.PINE, low)
		if not low:
			_trail(g, p, out, r * 2.7, false)


## Narrow, tapering, jointed sprays. Each tuft is a small solid crown.
func _trail(g: Batch, p: Vector3, out: Vector3, length: float, flower: bool) -> void:
	var tip := p - U * length + out * 0.18 * length
	var bend := p.lerp(tip, 0.46) + out * 0.1 * length
	g.limb(p, bend, tip, length * 0.019, length * 0.004, 4)
	for k in (3 if low else 6):
		var u := (float(k) + 0.42) / (3.0 if low else 6.0)
		var b := p.lerp(bend, u / 0.46) if u < 0.46 else bend.lerp(tip, (u - 0.46) / 0.54)
		var r := length * g.jitter(0.082, 0.143) * (1.0 - 0.61 * u)
		var col := Batch.ROSE.lerp(Batch.MILK, u * 0.65) if flower else FERN.lerp(SEAGRASS, u * 0.57)
		var d := U.cross(out) * (1 if k % 2 else -1)
		if flower:
			# Racemes overlap the supporting twig at different angles.
			r *= 0.72
			g.mass(b + d*r*0.49, r, r * 1.34, col, true, out, 0.73, 5)
			if not low:
				for i in 3:
					var v := g.radial(2.4 * i + u * 8.6)
					g.leaf(b, (v - U * 1.42) * r * 1.55, r * 0.31, col.lightened(0.2), v)
		else:
			g.mass(b + d * r * 0.29, r, r * 2.22, col, true, out, 0.86, 5)


## Leave a clear runway along the stream. Cap coordinates come from the
## same triangulation as the depression round the spring, not the sea floor.
func island(data: Dictionary, cap: Array, shelves: Array, spring: Vector2, lip: Vector2, width: float) -> void:
	var p := Vector3(data.x, data.y, data.z)
	var g := _batch("isle", p)
	var fine := _batch("isle", p, true)
	var drop := Vector2.from_angle(float(data.fall))
	_spring(fine,Vector3(spring.x,p.y+0.45,spring.y),Vector3(drop.x,0,drop.y))
	var rim: PackedVector3Array = cap[0]
	for k in range(0,rim.size(),3):
		var a := rim[k]
		var out := (a - p).normalized()
		if Vector2(out.x,out.z).dot(drop) > 0.962:
			continue
		var s := g.jitter(1.13, 2.84)
		var amber := out.x > 0.42 or out.z < -0.61
		var tint := Batch.AMBER if amber else Batch.JADE
		g.shard(a - U*0.42,out,s,s*0.53,s*0.83,0.53)
		g.mass(a.lerp(cap[1][k], 0.34), s, s * 0.46, tint.darkened(g.jitter(0.07,0.32)), true, out)
		if k % 18 == 3:
			g.pine(a, out, s * 2.37, tint if amber else Batch.PINE, low)
		if k % (12 if low else 6) == 3:
			_trail(g, a, out, g.jitter(3.0,8.5), amber and k % 3 != 1)
		if low:
			continue
		for j in range(5,20,3):
			var c: Vector3 = cap[j][k]
			var f := Vector2(c.x, c.z) - spring
			if f.length() < 2.7 or (f.dot(drop) > 0.0 and absf(f.cross(drop)) < 3.35):
				continue
			if fine.rng.randf() < 0.61:
				fine.tuft(c - U * 0.04, fine.jitter(0.25, 0.82), LILAC if (j+k/3)%3 else Batch.AMBER)
			else:
				fine.mass(c, fine.jitter(0.43, 0.93), fine.jitter(0.18,0.49), FERN, true, out)
	for row: PackedVector3Array in shelves:
		for k in range(0,row.size(), 24 if low else 12):
			var a := row[k]
			var out := ((a - p) * Vector3(1,0,1)).normalized()
			if Vector2(out.x,out.z).dot(drop) < 0.89:
				g.shard(a, out, g.jitter(1.4,2.6),g.jitter(0.84,2.51),1.26,0.32)

	# At eye level the upper seam is a narrow spray garden. Break the
	# turf line at either side, leaving the full waterway open.
	var flow := spring.direction_to(lip)
	for k in rim.size():
		var a := rim[k]
		var side := Vector2(a.x,a.z)-lip
		if absf(side.dot(flow)) > 4.2 or absf(side.cross(flow)) < width+0.35 or side.length() > width+6.6:
			continue
		var out := (a-p).normalized()
		var s := g.jitter(0.61,1.31)
		g.shard(a-U*0.68*s,out,s*0.84,s*0.82,s*0.96,0.27)
		var root := a + out*s*0.41 - U*0.066
		g.mass(root,s*0.73,s*0.32,FERN.lerp(Batch.JADE,g.rng.randf()),true,out)
		_trail(g,root,out,g.jitter(0.93,3.8),false)
		if not low:
			_fronds(g,root,0.52*s,true)
			if k % 3:
				g.tuft(root + U*s*0.14,0.46*s,Batch.MILK if k%2 else LILAC)


## Leave a clear downstream notch. Nest the source in a broken collar
## of stone and moss, with fine flower stems on its sheltered bank.
func _spring(g: Batch, center: Vector3, flow: Vector3) -> void:
	var n := 17 if low else 39
	for i in n:
		var a := TAU*(i+g.jitter(-0.26,0.26))/n
		var d := g.radial(a)
		if d.dot(flow)>0.84:
			continue
		var sun := d.dot(flow) < -0.5
		var r := g.jitter(0.23,0.67)*(1.43 if sun else 1.0)
		var p := center + d*g.jitter(2.83,3.21)-U*0.17
		g.shard(p,d,r,r*1.01,0.92*r,g.jitter(0.28,0.71))
		if i%2:
			var root := p+d*0.11+U*(r*0.49)
			g.mass(root, r*0.97, r*0.39, FERN.lerp(SEAGRASS,g.jitter(0.14,0.68)),true,d)
			_fronds(g,root,g.jitter(0.45,0.93),true)
			if not low and (i%4 == 1 or sun):
				g.tuft(root+U*0.16,g.jitter(0.44,0.87),LILAC if i%3 else Batch.MILK)
		elif not low:
			for j in 4:
				var b := p-d*g.jitter(0.21,0.73)+U.cross(d)*g.jitter(-0.47,0.47)
				var s := g.jitter(0.08,0.28)
				g.shard(b,d,s,s*g.jitter(0.42,1.04),s*0.7,0.53)


## Fords lead to the two lookouts. Slight differences in height and
## alignment keep the five stones readable from the waterline.
func _ford(site: String, samples: PackedVector4Array) -> void:
	var i := samples.size() - (12 if site=="mesa" else 23)
	var s := samples[i]
	var next := samples[i+1]
	var flow := Vector3(next.x-s.x,0,next.z-s.z).normalized()
	var mid := Vector3(s.x,s.y,s.z)
	var group := _batch(site,mid,true)
	for j in range(-2,3):
		var phase := 2.4*j + (0.45 if site=="mesa" else 1.15)
		var p := mid + U.cross(flow)*j*(0.65*s.w) + flow*(0.29*sin(phase))
		p.y += 0.16 + 0.038*cos(phase)
		group.step_stone(p,flow,0.64 + 0.11*s.w + 0.09*sin(phase),phase)


## Group fractured gravel on low bars and plant fronds just above
## the wet margin. Use the same sampled cross sections as the water.
func banks(w, site: String, samples: PackedVector4Array) -> void:
	if (site == "mesa" and samples[0].x < 1400.0) or (site == "chalk" and samples[-1].z > 580.0):
		_ford(site,samples)
	var island := site == "isle"
	var step := (3 if island else 6) * (2 if low else 1)
	for i in range(2,samples.size()-2,step):
		var s := samples[i]
		var ahead := samples[i+1]
		var side := Vector3(s.z-ahead.z,0,ahead.x-s.x).normalized()
		var mid := Vector3(s.x,s.y,s.z)
		var g := _batch(site,mid,true)
		var out := side if g.rng.randf() > 0.48 else -side
		var forward := U.cross(out)
		for j in (3 if low else 7):
			var q := mid + out*(s.w+g.jitter(-0.6,0.77)) + forward*g.jitter(-0.82,0.82)
			if island:
				q.y -= 0.21
			else:
				q = _ground(w,q)
				if absf(q.y-mid.y) > 1.25:
					continue
			var r := g.jitter(0.26,0.68) * (1.0 if j == 0 else g.jitter(0.16,0.6))
			g.shard(q,-out,r,r*g.jitter(0.42,1.16),r*0.82,g.jitter(0.27,0.88))
		if island or (site == "mesa" and mid.x>1416.0):
			# Short, staggered lines of wet rocks peek out along both banks.
			for sign_x in [-1,1]:
				var side_d := out*float(sign_x)
				var b := mid + side_d * (s.w+g.jitter(-0.46,0.12))
				var r := g.jitter(0.28,0.62) * (1.0 if island else 1.8)
				b.y -= 0.13 if island else 0.36
				if not island:
					b = _ground(w,b)
					if absf(b.y-mid.y)>1.1:
						continue
				g.shard(b,-side_d,r,r*1.08,r*0.83,g.jitter(0.26,0.61))
				if sign_x == 1 or low:
					continue
				var frond := b+U*r*0.5+side_d*0.13
				g.mass(frond,r*0.89,r*0.4,FERN,true,side_d)
				_fronds(g,frond,r*0.93,true)
		var root := mid + out*(s.w + (0.54 if island else 1.39))
		if island:
			root.y -= 0.14
		else:
			root = _ground(w,root)
			if root.y < mid.y-0.18 or absf(root.y-mid.y)>1.65 or w.ground_normal(root.x,root.z).y < 0.68:
				continue
		if i%5 == 2:
			g.tuft(root, g.jitter(0.36,0.68), AZURE if site == "alpine" else Batch.AMBER)
		else:
			_fronds(g,root,g.jitter(0.36,0.77),site=="mesa" or island)


func _fronds(g: Batch, root: Vector3, s: float, broad: bool) -> void:
	var phase := g.jitter(0, TAU)
	for k in (5 if low else 9):
		var d := g.radial(phase + k*2.4)
		var lift := g.jitter(0.42,1.0)
		var tint := FERN.lerp(SEAGRASS,lift*0.7)
		var bend := root + s*(d*0.26+U*lift*0.69)
		g.leaf(root, bend-root, s*0.068, tint.darkened(0.23),d)
		g.leaf(bend, s*(d*0.49+U*(lift-0.65)),s*(0.14 if broad else 0.049),tint,U)


func _shingle(g: Batch, rows: Array, c: Vector3) -> void:
	var shore: PackedVector3Array = rows[0]
	for row: PackedVector3Array in rows:
		if absf(row[0].y) < absf(shore[0].y):
			shore = row
	for i in range(0,shore.size(), 4 if low else 2):
		var p := shore[i]
		var out := ((p - c) * Vector3(1,0,1)).normalized()
		p.y = -0.07
		g.mass(p, g.jitter(0.7,2.1), g.jitter(0.31,1.05), FLINT, false, out)
		if i % 4:
			g.mass(p + out * 0.94, g.jitter(0.35,0.97), 0.43, CHALK, false, out)


## Take the actual cross-sections of the arch, including its open throat.
## Moss follows the crest, discontinuous hard beds project from its sides.
func arch(rows: Array) -> void:
	var g := _batch("chalk", rows[0][0])
	var fine := _batch("chalk", rows[0][0], true)
	for i in range(1, rows.size()):
		var ring: PackedVector3Array = rows[i]
		var n := ring.size()
		var out := (ring[0] - ring[n/2]).normalized()
		for k in [n/4 - 1, n/4, n/4 + 1]:
			var p := ring[k]
			g.mass(p, g.jitter(1.09,2.51), g.jitter(0.34,0.97), SEAGRASS.darkened(g.jitter(0.0,0.22)), true, out, 1.22)
			if not low and (i + k) % 4 == 0:
				fine.tuft(p + U * 0.45, fine.jitter(0.48,1.07), Batch.ROSE)
		for side in 2:
			var dir := out if not side else -out
			var start: int = 0 if not side else n/2
			for j in [-1,0,1,2,3]:
				if sin(i * 0.49 + j * 7.7 + side) < -0.21:
					continue
				var p := ring[posmod(start + (j if not side else -j), n)]
				if p.y < 2:
					continue
				var r := g.jitter(1.08,2.22)
				g.shard(p,dir,r,r*g.jitter(0.16,0.41),r*0.5,0.64 if j%3 else 0.41)
				if j == 3 and i % 3 == 0:
					_trail(g, p, dir, g.jitter(1.2,3.8), false)
				if j == 2 and (i+side) % 5 == 0:
					g.mass(p + U * 0.41, r * 0.82, r * 0.34, FERN, true, dir)
					if not low:
						fine.tuft(p + U * 0.68 + dir * 0.31, 0.8, Batch.ROSE)
			# Only the feet of the arch reach below sea level.
			if ring[n*3/4].y < 0 and i % 2:
				var p := ring[posmod(start + (-2 if not side else 2), n)]
				p.y = -0.21
				g.mass(p, g.jitter(1.0,2.4), g.jitter(0.5,1.7), FLINT, false, dir)


func _ground(w, point: Vector3) -> Vector3:
	return Vector3(point.x, w.height_at(point.x,point.z), point.z)


## Find one exposed point on a scarp. Each sample is tied to the gameplay
## heightfield, including where the rim bends back on itself.
func _edge(w, inside: Vector3, outside: Vector3, height: float) -> Vector3:
	if w.height_at(inside.x,inside.z) < height or w.height_at(outside.x,outside.z) >= height:
		return Vector3.INF
	for k in 10:
		var mid := inside.lerp(outside, 0.5)
		if w.height_at(mid.x,mid.z) >= height:
			inside = mid
		else:
			outside = mid
	return _ground(w, inside)


func _coast(w, path: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31827
	for k in range(1, path.size()):
		var pt: Array = path[k]
		var sea := Vector3(pt[0],0,pt[1])
		if absf(sea.x + 1046.0) < 5.0 or absf(sea.x + 852.0) < 7.0:
			continue
		var land := sea - Vector3.BACK * 31.0
		sea.z += 9.0
		var crest := _edge(w,land,sea,35.0)
		if not crest.is_finite():
			continue
		var out: Vector3 = w.ground_normal(crest.x, crest.z)
		out = Vector3(out.x,0,out.z).normalized()
		if out.z < 0.23:
			continue
		var g := _batch("chalk",crest)
		var s := rng.randf_range(1.4,4.2)
		var cap := _ground(w, crest - out * 3.2)
		if cap.y > 36.0:
			g.mass(cap, s, s * 0.36, SEAGRASS.darkened(rng.randf()*0.22), true, out)
			if k % 5 == 0:
				g.pine(cap, out, s * 1.6, FERN, low)
		for j in (2 if low else 5):
			var p := _edge(w, land, sea, 7.2 + j * 7.4 + sin(k * 0.34) * 2.0)
			if p.is_finite() and sin(k * 0.84 + j * 4.0) > -0.36:
				var normal: Vector3 = w.ground_normal(p.x,p.z)
				if normal.y < 0.37:
					var face := (normal * Vector3(1,0,1)).normalized()
					g.shard(p,face,s*1.34,s*0.39,s*0.41,0.74)
		var foot := _edge(w, land, sea, 0.2)
		if foot.is_finite():
			for j in (2 if low else 6):
				var r := g.jitter(0.49,1.34) * s
				var p := foot + out * g.jitter(0.0,6.1) + U.cross(out) * g.jitter(-4.2,4.2)
				p.y = clampf(w.height_at(p.x,p.z), -0.45, 0.4)
				g.shard(p,out,r,r*0.55,r*0.86,0.35 if j%3 else 0.83)
				if j == 0 and not low:
					_tide_pool(_batch("chalk",foot,true),p,out,r)


## Fans of leathery wrack and clusters of pale, conical limpets.
## Keep them on the sheltered lip, below the high-water mark.
func _tide_pool(g: Batch, foot: Vector3, out: Vector3, r: float) -> void:
	var p := foot - out*r*0.21 + U*(r*0.44)
	if p.y > 1.85:
		return
	for k in 6:
		var q := p+U.cross(out)*g.jitter(-0.19,0.19)*r
		var d := g.radial(2.4*k) + out
		var v := g.jitter(0.09,0.22)
		g.leaf(q-U*0.07,d*v+U*v*0.93,v*0.37,Color("858c41") if k%2 else FERN,out)
		g.shard(q + d*0.13,out,v*0.53,v*0.65,v*0.46,0.91)


## A wet, broken red escarpment beneath an unbroken green summit. The
## overhanging gardens are densest where the lip drains into the fall.
func _table(w, rise: float) -> void:
	var center := Vector3(1296,0,-575)
	var rng := RandomNumberGenerator.new()
	rng.seed = 94451
	var n := 72 if low else 132
	for k in n:
		var d := Vector3(sin(k * TAU / n),0,cos(k * TAU / n))
		var a := center + d * 59.0
		var b := center + d * 184.0
		var p := _edge(w,a,b,108.0 + rise)
		if not p.is_finite() or (p.x > 1400 and absf(p.z + 554) < 17.0):
			continue
		var g := _batch("mesa", p)
		var rim := _ground(w, p - d * 3.1)
		var r := rng.randf_range(2.33,5.86)
		var col := FERN.lerp(SEAGRASS, rng.randf())
		g.mass(rim, r, 0.49 * r, col, true, d)
		if k % 5 == 1 and not (p.x > 1397 and p.z > -560):
			g.pine(rim, d, r * 1.59, Batch.AMBER if k % 4 == 0 else Batch.PINE, low)
		if k % 3:
			_trail(g, rim + d * 1.5, d, r * g.jitter(1.6,3.3), false)
		for j in (1 if low else 3):
			var q := _edge(w,a,b, (90.0 - j * 26 + 8.0 * sin(k * 0.4 + j)) * (1.0 + rise / 114.0))
			if not q.is_finite() or w.ground_normal(q.x,q.z).y > 0.26:
				continue
			var scale := r * g.jitter(0.45,0.78)
			g.shard(q,d,scale*1.09,scale*g.jitter(1.44,2.95),scale*0.53,0.42)
			if (k + j) % 4 == 0:
				g.mass(q, scale * 1.41, scale * 0.57, FERN.darkened(0.19), true, d)
				if not low:
					_trail(g,q,d, r * 1.9,false)
	_apron(w,rng)
	for k in (22 if low else 58):
		var x := rng.randf_range(1375.0,1448.0)
		var sign_x := -1.0 if k % 2 else 1.0
		var z := -561.6 + (x-1374.6) * 0.098 + (rng.randf_range(2.9,6.1) + 10.1 * smoothstep(1439.0,1449.0,x)) * sign_x
		var p := _ground(w,Vector3(x,0,z))
		if p.y < 111.0 + rise:
			continue
		var g := _batch("mesa",p,true)
		g.mass(p, g.jitter(0.41,1.41), g.jitter(0.24,0.88), FERN if k % 2 else Color("865549"), k % 2 == 1)
		if not low:
			g.tuft(_ground(w,p + Vector3.RIGHT),g.jitter(0.41,0.85), Batch.AMBER if k % 3 == 0 else Batch.ROSE)


## Colluvium below the table. Large fallen blocks catch enough soil
## behind them for wooded pockets. Keep open sightlines to the spray.
func _apron(w, rng: RandomNumberGenerator) -> void:
	for i in (38 if low else 92):
		var p := _ground(w,Vector3(rng.randf_range(1434,1508),0,rng.randf_range(-537,-477)))
		if p.y < 9.0 or p.y > 82.0:
			continue
		var n: Vector3 = w.ground_normal(p.x,p.z)
		if n.y<0.44 or n.y>0.975:
			continue
		var out := (n*Vector3(1,0,1)).normalized()
		var g := _batch("mesa",p)
		var r := g.jitter(1.38,4.92)
		var broad := i%4 != 0
		g.shard(p,out,r*1.38,r*1.26,r*0.86,0.43)
		g.shard(_ground(w,p+U.cross(out)*r*1.03),out,r*0.81,r*0.59,r*0.57,0.58)
		if n.y<0.73:
			continue
		var q := _ground(w,p-out*r*0.49)
		if absf(q.y-p.y)>r*1.4:
			continue
		if broad:
			g.mass(q,r*1.17,r*0.85,FERN.darkened(0.21),true,out)
			g.mass(q+U.cross(out)*r*0.71,r*0.75,r*0.68,SEAGRASS,true,out)
		else:
			g.pine(q,out,r*2.15,Batch.JADE,low)
		if not low:
			var fine := _batch("mesa",p,true)
			for k in 3:
				var b := _ground(w,q + out*r*1.62 + U.cross(out)*r*g.jitter(-1.25,1.25))
				if b.y > 1.0:
					_fronds(fine,b-U*0.08,g.jitter(0.53,1.48),true)


## Snow lies on projecting shelves above the tree line. Dark cembra
## clumps give way to ochre larches and little blue flowers by the tarn.
func _frost(w, snow: Dictionary, lake: Dictionary) -> void:
	var center := Vector3(snow.x,0,snow.z)
	var pool := Vector3(lake.x,lake.level,lake.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = 70293
	for j in (740 if low else 1830):
		var p := _ground(w, center + Vector3(rng.randf_range(-189,179),0,rng.randf_range(-114,157)))
		if p.y < 103.0 or p.y > float(snow.line)+86.0 or (absf(p.x-81) < 11.0 and p.z > -732.0):
			continue
		var up: Vector3 = w.ground_normal(p.x,p.z)
		var d := Vector3(up.x,0,up.z).normalized()
		var s := rng.randf_range(1.33,4.52)
		if p.y > float(snow.line) - 13.0 and up.y > 0.19 and up.y < 0.73:
			var g := _batch("alpine",p)
			g.shard(p,d,s,s*1.26,s*0.61,0.39)
			if not low and up.y > 0.29:
				g.shard(p+U*s*0.21+U.cross(d)*s*0.67,d,s*0.63,s*0.61,s*0.54,0.69)
		elif p.y < 155.0 and up.y > 0.53 and d.z > -0.5 and j % 3:
			var g := _batch("alpine",p)
			g.pine(p,d, s * 1.9, Batch.AMBER if sin(p.x*0.05 + p.z*0.08) > 0.15 else Batch.PINE,low)
	_scree(w,center)
	var g := _batch("alpine",pool)
	var fine := _batch("alpine",pool,true)
	for j in (32 if low else 75):
		var out := g.radial(j * 2.4)
		var p := _edge(w,pool + out * 30.0,pool, pool.y + 0.09)
		if not p.is_finite() or absf(out.x) < 0.16 or (out.z > 0.52 and out.x > 0.0):
			continue
		var r := g.jitter(0.33,1.72)
		g.shard(p,out,r,r*0.67,r*0.84,0.51 if j%3 else 0.36)
		if j % 4 == 0:
			g.mass(_ground(w,p + out), 1.61, 0.8, Batch.AMBER if j % 8 else FERN, true, out)
		if low:
			continue
		for k in 3:
			var at := _ground(w,p + out * fine.jitter(0.67,4.2) + U.cross(out) * fine.jitter(-1.6,1.6))
			if at.y > pool.y:
				fine.tuft(at, fine.jitter(0.2,0.66), AZURE if j % 2 else LILAC)


## The upper walls are steep enough that a metre in plan can displace
## a stone several storeys. Find each joint on its own height contour.
## Keep a clear run from the final saddle to the actual high point.
func _buttresses(w, center: Vector3, peak: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 38041
	var crest := Vector3(peak.x,0,peak.z)
	var along := [-1.0,-0.61,-0.17,0.22,0.74,1.0]
	var spine := [-0.53,0.34,0.59,1.0,0.52,-0.64]
	var tiers := [-0.57,-0.44,-0.17,0.29,0.41,0.47]
	var relief := [-0.56,0.22,0.93,1.0,0.92,-0.62]
	for k in 990:
		var offset := Vector3(rng.randf_range(-1,1),0,rng.randf_range(-1,1))
		var p := _ground(w,crest + offset*18.0 if k < 174 else center + offset*125.0)
		if p.y < 172.0 or p.y > float(peak.y)-9.0:
			continue
		var n: Vector3 = w.ground_normal(p.x,p.z)
		if n.y < 0.052 or n.y > 0.46:
			continue
		var out := Vector3(n.x,0,n.z).normalized()
		var right := U.cross(out)
		var radius := rng.randf_range(1.0,2.77)
		var h := radius * rng.randf_range(3.47,6.83)
		var lean := rng.randf_range(-0.74,0.74)
		var depth := radius * rng.randf_range(0.52,0.99)
		var grid := PackedVector3Array()
		for i in 6:
			for j in 6:
				var u := float(along[j])
				var v := float(tiers[i])
				var y := p.y + (v + u*0.047 + rng.randf_range(-0.016,0.016))*h
				var q := p + right*(u+v*lean)*radius - out*(y-p.y)*n.y
				var a := _edge(w,q-out*4.3,q+out*4.3,y)
				if not a.is_finite():
					break
				a.y = y
				var d := float(spine[j])*float(relief[i]) * depth
				if i == 0 or i == 5 or j == 0 or j == 5:
					d = -0.91
				grid.append(a + out*d)
			if grid.size() != (i+1)*6:
				break
		if grid.size() == 36:
			_batch("alpine",p).buttress(grid)


## Freeze-thaw breaks the cliff into angular talus. Each tongue starts
## below exposed rock and broadens downhill, ending in fines and cushions.
func _scree(w,center: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 32311
	for i in (148 if low else 316):
		var p := _ground(w,center+Vector3(rng.randf_range(-139,145),0,rng.randf_range(-76,139)))
		if p.y < 102.0 or p.y > 189.0 or (absf(p.x-86.0)<15.0 and p.z>-739.0):
			continue
		var n: Vector3 = w.ground_normal(p.x,p.z)
		if n.y < 0.32 or n.y > 0.79:
			continue
		var d := (n*Vector3(1,0,1)).normalized()
		var g := _batch("alpine",p)
		var r := rng.randf_range(1.32,3.9)
		g.shard(p,d,r,r*1.33,r*0.85,0.26)
		for j in (3 if low else 12):
			var t := rng.randf()
			var q := _ground(w,p + (d*(0.6+t*3.1)+U.cross(d)*rng.randf_range(-1,1)*(0.35+t))*r)
			if q.y > p.y or q.y < 95.0 or w.ground_normal(q.x,q.z).y < 0.44:
				continue
			var small := _batch("alpine",q,true)
			var s := r*rng.randf_range(0.15,0.54)*(1.0-t*0.68)
			small.shard(q,d,s,s*rng.randf_range(0.42,1.35),s*0.94,rng.randf_range(0.28,0.92))
			if j == 3 and q.y < 151 and not low:
				_fronds(small,q-U*0.06,0.42,false)


## The old trunk still carries the canopy and its collider. A second tier
## of low flowering branches, forked roots and wind-bent racemes reaches
## out over the meadow. Keep the near-ground space clear around the bole.
func _waytree(w, data: Dictionary) -> void:
	var p := _ground(w, Vector3(data.x,0,data.z))
	var g := _batch("blossom",p)
	var fine := _batch("blossom",p,true)
	var sc := float(data.scale)
	for j in 15:
		var out := g.radial(j * 2.4)
		var x := U.cross(out)
		var reach := sc * g.jitter(3.12,5.25)
		var foot := p + U * sc * (2.43 + j * 0.105)
		var crook := foot + out * reach * 0.49 + U * sc * g.jitter(1.42,2.52)
		var tip := crook + out * reach * 0.5 + (U * g.jitter(-0.15,0.63) + x * 0.42) * sc
		g.limb(foot, crook, tip, 0.158 * sc, 0.045 * sc, 8)
		for k in (3 if low else 6):
			var q := crook.lerp(tip,g.jitter(0.23,1.0))
			var d := (out * 0.53 + x * (1 if k % 2 else -1)).normalized()
			var b := q + (d * g.jitter(0.61,1.29) + U * g.jitter(0.03,0.74)) * sc
			g.limb(q,q.lerp(b,0.47) + U * 0.31*sc,b,0.049*sc,0.016*sc)
			var r := sc * g.jitter(0.41,0.93)
			var col := Batch.ROSE.lerp(Batch.BLUSH,g.jitter(0.09,0.92))
			g.mass(b, r, r * 0.52, col, true, d, 0.88, 9)
			for i in (1 if low else 3):
				var ray := g.radial(g.jitter(0,TAU))
				var edge := b + ray * r * 0.73
				g.mass(edge, r * 0.58, r * 0.37, col.lightened(0.12),true,ray)
				_trail(g, edge, ray, g.jitter(0.41,1.66) * sc, true)
				if not low:
					for h in 5:
						var v := fine.radial(h * 2.4)
						fine.leaf(edge + v * r * 0.51, (v - U * 1.6) * 0.23, 0.124, Batch.MILK, v)
		var toe := _ground(w,p + out * g.jitter(1.21,2.4) * sc + x * g.jitter(-1,1))
		var mid := _ground(w,p.lerp(toe,0.39)) + U * g.jitter(0.07,0.46)
		g.limb(p + U * sc * 0.39,mid,toe - U * 0.14,0.78,0.061,7)
		if not low:
			g.limb(mid,_ground(w,mid + x),_ground(w,mid + x * 2.7 + out) - U * 0.1,0.19,0.04)
		for k in (4 if low else 21):
			var bud := _ground(w,toe + x * fine.jitter(-1.6,1.6) + out * fine.jitter(-1,3.8))
			if k % 4 == 0:
				fine.tuft(bud, fine.jitter(0.22,0.59), Batch.BLUSH if j % 2 else LILAC)
			else:
				fine.mass(bud,fine.jitter(0.076,0.29), 0.052,Batch.BLUSH,true,x,0.51,5)


func ground(w, data: Dictionary) -> void:
	for path: Dictionary in data.get("surf", []):
		if path.id == "cliff_surf":
			_coast(w,path.pts)
	for tr: Dictionary in data.get("trees", []):
		if tr.id == "waytree":
			_waytree(w,tr)
	for sn: Dictionary in data.get("snow", []):
		for lake: Dictionary in data.get("pools", []):
			if lake.id == "frost_tarn":
				_frost(w,sn,lake)
				if data.has("summit"):
					_buttresses(w,Vector3(sn.x,0,sn.z),data.summit)
	for s: Dictionary in data.get("streams", []):
		if s.id == "tepui_brook":
			_table(w, float(s.get("rise", 0.0)))
