extends "res://systems/world/atelier_mesh.gd"
## Shared forms for the five landscape studies. All distances in metres.
## A single opaque mesh contains rock, branches, leaves and flowers.
const BARK := Color("583948")
const PINE := Color("307058")
const JADE := Color("62a260")
const AMBER := Color("ffac41")
const ROSE := Color("eb7793")
const BLUSH := Color("ffbcc1")
const MILK := Color("ffe6cc")
var rng := RandomNumberGenerator.new()


func jitter(a: float, b: float) -> float:
	return rng.randf_range(a, b)


var bed := preload("res://systems/world/atelier_mesh.gd").new()
var simple := false
var scatter := RandomNumberGenerator.new()
var footings := PackedVector3Array()
var ribs := PackedVector3Array()


## Passable, flat fractured caps. Contact faces come directly from
## the visible stones, independent of decorative scattering and LOD.
func step_stone(p: Vector3, flow: Vector3, radius: float, phase: float) -> void:
	var start := bed._p.size()
	var across := U.cross(flow)
	var foot := PackedVector3Array()
	var rim := PackedVector3Array()
	for i in 8:
		var t := TAU*i/8.0 + phase
		var d := (across*sin(t)*0.82 + flow*cos(t)) * radius * (1.0 + 0.097*cos(3.0*t+phase))
		foot.append(p + d*1.24 - U*0.91)
		rim.append(p + d - U*(0.058+0.026*sin(3.0*t)))
	for i in 8:
		var k := (i+1) % 8
		_facet(foot[i],rim[i],foot[k],0.29)
		_facet(foot[k],rim[i],rim[k],0.43)
		_facet(rim[i],p,rim[k],0.52+0.11*cos(phase))
	footings.append_array(bed._p.slice(start))


## A lean rib running down the face. The four edges of the grid are
## buried. The top tier breaks back to form a shallow shelf for snow.
func buttress(grid: PackedVector3Array) -> void:
	var start := bed._p.size()
	for i in 5:
		for j in 5:
			var a := i*6+j
			var tint := 0.26+0.12*j if i < 4 else 0.84
			_facet(grid[a],grid[a+6],grid[a+1],tint)
			_facet(grid[a+1],grid[a+6],grid[a+7],tint)
	ribs.append_array(bed._p.slice(start))


## A broken, buried wedge. Faceted split plane, sloping crown and
## downhill toe, 15 triangles rather than a stack of rounded shelves.
func shard(p: Vector3, out: Vector3, radius: float, height: float, depth: float, value: float) -> void:
	var right := U.cross(out)
	var foot := PackedVector3Array()
	var rim := PackedVector3Array()
	var seed_angle := scatter.randf_range(-0.54,0.54)
	var apex := p + height * U - depth * 0.26 * out
	for k in 5:
		var t := k*TAU/5.0 + seed_angle + scatter.randf_range(-0.16,0.16)
		var d := right * sin(t) * radius + out * cos(t) * depth
		foot.append(p + d - U * (height*0.52 + depth*0.36))
		rim.append(p + d * scatter.randf_range(0.57,0.95) + U * height * (0.59 - 0.29*cos(t)) - out*depth*0.16)
	for k in 5:
		var i := (k+1)%5
		_facet(foot[k],rim[k],foot[i],value)
		_facet(foot[i],rim[k],rim[i],value)
		_facet(rim[k],apex,rim[i],value+0.12)


func _facet(a: Vector3,b: Vector3,c: Vector3,value: float) -> void:
	var n := (c-a).cross(b-a).normalized()
	var color := Color(1.0,1.0,0.0,clampf(value,0.0,1.0))
	var k := bed._p.size()
	bed.point(a,n,color,BASE,0.0)
	bed.point(b,n,color,BASE,0.0)
	bed.point(c,n,color,BASE,0.0)
	bed._tri.append_array([k,k+1,k+2])


## Rock shares the terrain material. A slanted shelf pinches out at
## both ends and is embedded in the parent wall along its rear edge.
func _stratum(p: Vector3, r: float, h: float, out: Vector3, depth: float, col: Color) -> void:
	var along := U.cross(out)
	var n := 5 if simple else (8 if r > 2.0 else 6)
	var phase := scatter.randf_range(-0.2,0.2)
	var tall := h > r
	var shear := scatter.randf_range(-0.11,0.11)
	var start := bed._p.size()
	# Blue is reserved for attached outcrops. Red and green retain
	# the landform material's root and weathering meanings.
	var tint := Color(1.0,1.0,0.0,clampf(col.v,0.0,1.0))
	var axes := PackedVector3Array()
	for i in n:
		var ray := radial(TAU * i / n + phase)
		var d := along * ray.x + out * depth * ray.z
		axes.append(d * scatter.randf_range(0.82,1.15))
	# Broken hard layers pinch out at both ends. The rear and the base
	# are buried to avoid rectangular shelves projecting from the wall.
	for j in 5:
		var y: float = [-0.88,-0.51,0.18,0.52,0.74][j]
		var scale: float = [0.24,0.79,1.0,0.87,0.41][j]
		if tall and (j == 0 or j == 4):
			scale = 0.3
		var shift := along * shear * y - out * depth * (0.25 if tall else 0.21)
		for i in n:
			var d := axes[i]
			var va := y + scatter.randf_range(-0.109,0.109) + d.dot(along) * shear
			var at := p + (d * scale + shift) * r + U * h * va
			var normal := (along * d.dot(along) * depth + out * d.dot(out) / depth).normalized()
			if j == 4 or j == 0:
				normal = (normal + U * signf(y) * (0.85 if tall else 2.4)).normalized()
			elif j == 3:
				normal = (normal + U * 0.29).normalized()
			bed.point(at,normal,tint,BASE,0.0)
			if j:
				var k := start + j * n + i
				var c := start + j * n + (i + 1) % n
				bed._tri.append_array(PackedInt32Array([k-n,k,c-n,c-n,k,c]))
	# Fan caps face up and down respectively.
	var center := bed._p.size()
	bed.point(p + U * h * 0.86,U,tint,BASE,0.0)
	bed.point(p - U * h,-U,tint,BASE,0.0)
	for i in n:
		var a := start + i
		var b := start + (i+1) % n
		bed._tri.append_array(PackedInt32Array([a+4*n,center,b+4*n,a,b,center+1]))


## Layered skirts of foliage. The silhouette is made of projecting
## shoots and their folded tips. Vary their size independently of the
## site's placement generator, including when switching detail tiers.
func mass(p: Vector3, r: float, h: float, col: Color, foliage := true, facing := F, depth := 0.79, n := 6) -> void:
	if not foliage:
		_stratum(p, r, h, facing, depth, col)
		return
	var along := U.cross(facing)
	var small := r < 0.56
	var count := 5 if simple else (n if small or h < r*0.5 else n+2)
	var dark := col.darkened(0.22)
	var wind := minf(1.0, r * 1.94)
	var rot := scatter.randf_range(0.0, 3.2)
	var start := _p.size()
	point(p + U * h * 0.84, U, col.lightened(0.08), GREEN, wind * 0.16)
	point(p - U * h * 0.65, -U, dark, GREEN, 0.0)
	for k in count:
		var ray := radial(rot + k * TAU / count)
		var d := along * ray.x + facing * ray.z * depth
		var b := d * r * scatter.randf_range(0.7,1.19)
		var tint := col.darkened(scatter.randf_range(0.0,0.15))
		var low := p + b - U * h * scatter.randf_range(0.0,0.63)
		var high := p + b * 0.71 + U * h * scatter.randf_range(0.36,0.92)
		point(low, (d - U * 0.04).normalized(), dark, GREEN, wind)
		point(high,(d + U * 0.83).normalized(), tint, GREEN, wind * 0.67)
		if small:
			# Additional height variation turns small distant pads into
			# staggered shoots without increasing the simple hull count.
			_p[_p.size()-1] += U * (h * 0.27 * sin(k * 2.4 + rot))
		var a := start + 2 + k * 2
		var c := start + 2 + ((k + 1) % count) * 2
		_tri.append_array(PackedInt32Array([a,a+1,c, c,a+1,c+1, a+1,start,c+1, a,c,start+1]))
	if simple:
		return
	for k in range(0, count, 3 if small or h < r*0.5 else 2):
		var edge := start + 2 + k * 2
		var q := _p[edge].lerp(_p[edge+1],scatter.randf_range(0.12,0.95))
		var d := ((q-p) * Vector3(1,0,1)).normalized()
		var tangent := U.cross(d)
		var length := minf(h,r) * scatter.randf_range(0.38,0.72)
		var normal := (d + U * scatter.randf_range(0.24,1.37)).normalized()
		var tint := col.lerp(Color("ffeda2"),scatter.randf_range(0.0,0.18))
		var j := _p.size()
		point(q - d * length * 0.49, normal, dark, GREEN, wind * 0.26)
		for i in (4 if small else 6):
			var spread := (float(i) / (3.0 if small else 5.0) - 0.5) * 1.85
			var delta := tangent * spread + d * (0.32 if i % 2 else scatter.randf_range(0.63,1.01))
			delta.y = scatter.randf_range(-0.39,0.32)
			point(q + delta * length, normal, tint if i % 2 == 0 else col, GREEN, wind)
			if i:
				_tri.append_array(PackedInt32Array([j,j+i+1,j+i]))


## A bent, tapering woody shoot. Continuous normals around the crook.
func limb(a: Vector3, knee: Vector3, b: Vector3, r: float, tip: float, sides := 5, col := BARK) -> void:
	var x := axis_basis((knee - a).normalized()).x
	for j in 3:
		var p := a if j == 0 else (knee if j == 1 else b)
		var tangent := ((b if j else knee) - (knee if j == 2 else a)).normalized()
		x = x.slide(tangent).normalized()
		var z := x.cross(tangent)
		var start := _p.size()
		for i in sides:
			var n := x * cos(TAU * i / sides) + z * sin(TAU * i / sides)
			point(p + n * lerpf(r, tip, j * 0.5), n, col.lightened(0.05 * n.y), BASE, 0)
			if j:
				var k := start + i
				var c := start + (i + 1) % sides
				_tri.append_array(PackedInt32Array([k-sides,c,k, k-sides,c-sides,c]))


## A pine which grows out into the light, then turns up. Stagger its
## branch pads to keep open sky between the crown and the lower boughs.
func pine(p: Vector3, out: Vector3, s: float, tint: Color, simple: bool) -> void:
	var x := U.cross(out)
	var root := p - out * (s * 0.13) - U * (s * 0.09)
	var knee := p + out * (s * 0.39) + U * s * 0.25
	var top := knee + (U * 0.67 + x * jitter(-0.22,0.22) + out * 0.17) * s
	limb(root, knee, top, s * 0.056, s * 0.021)
	for i in (2 if simple else 4):
		var f := 0.16 + i * 0.19
		var b := knee.lerp(top, f)
		var d := (x * (1 if i % 2 else -1) + out * jitter(-0.18, 0.72)).normalized()
		var t := b + d * (0.48 - f * 0.27) * s + U * 0.14 * s
		limb(b, t - U * 0.13 * s, t, 0.023 * s, 0.008 * s, 4)
		mass(t, (0.42 - 0.17 * f) * s, 0.102 * s, tint.darkened(0.19 - 0.2 * f), true, out)
		if not simple:
			for j in 2:
				var off := radial(j * PI + i * 2.39996) * s
				leaf(t + off * 0.19, off * 0.21 - U * s * 0.068, s * 0.044, tint, U)
	mass(top, s * 0.35, s * 0.146, tint.lightened(0.09), true, out)


## Small spots of colour with individual folded petals, not cutout cards.
func tuft(p: Vector3, s: float, col: Color) -> void:
	var ph := jitter(0, TAU)
	for j in 6:
		var d := radial(j * 2.4 + ph)
		leaf(p, (d * 0.45 + U * jitter(0.38,0.92)) * s, s * 0.145, LEAF if j % 2 else LIME, d)
	for j in 3:
		var d := radial(j * 2.4 + ph)
		var c := p + (d * 0.22 + U * jitter(0.55,0.95)) * s
		var axis := (U + d).normalized()
		var frame := axis_basis(axis)
		for k in 5:
			var l := frame * radial(k * TAU / 5.0)
			leaf(c, (l + axis * 0.5) * 0.23 * s, s * 0.099, col if j else MILK, axis)
		leaf(c, axis * s * 0.117, s * 0.065, AMBER, d)


func compose(foliage: Material, rock: Material) -> ArrayMesh:
	var mesh := build()
	if mesh:
		mesh.surface_set_material(0, foliage)
	else:
		mesh = ArrayMesh.new()
	if not bed._tri.is_empty():
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = bed._p
		a[Mesh.ARRAY_NORMAL] = bed._n
		a[Mesh.ARRAY_COLOR] = bed._colors
		a[Mesh.ARRAY_INDEX] = bed._tri
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count()-1, rock)
	return mesh
