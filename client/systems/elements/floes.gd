extends RefCounted
const Immersion := preload("res://systems/physics/immersion.gd")
## Ice floes on water (web src/elements/floes.js): ice on open water freezes a floe she can stand on (r 1.5–10 m,
## platform r × .86, top .3 m above the water), it bobs ±3.2 cm and tips underfoot, melts 4 × faster near fire, shrinks over the last 30 %
## of its life, ≤ 24 at once.

const MAX := 24
const TOP := 0.3

var E
var floes: Array = []
static var _mat: ShaderMaterial


func _init(elements) -> void:
	E = elements


func _water_y(x: float, z: float) -> float:
	var W = G.sys("world")
	if W == null:
		return -INF
	return Immersion.level(x, z)


## freeze a floe on open water at (x, z); null when (x, z) is not deep enough water. quiet: one of many, no burst, no sound
func freeze(x: float, z: float, r := 4.0, duration := 30.0, quiet := false):
	var W = G.sys("world")
	if W == null:
		return null
	var wy := _water_y(x, z)
	if wy == -INF or not (W.height_at(x, z) < wy - 0.3):
		return null
	r = clampf(r, 1.5, 10.0)
	var root := Node3D.new()
	root.name = "floe"
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(r)
	mi.material_override = _material()
	var body := AnimatableBody3D.new()
	body.add_child(mi)
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r * 0.86 * 0.2
	cyl.height = 0.85
	cs.shape = cyl
	cs.position.y = TOP - 0.425
	body.add_child(cs)
	root.add_child(body)
	root.position = Vector3(x, wy, z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(0.2, 1.0, 0.2)
	var parent: Node = G.world_root if G.world_root else E
	parent.add_child(root)
	var f := {"x": x, "z": z, "r": r, "y": wy, "top": wy + TOP, "duration": duration, "t": 0.0, "node": root, "mesh": mi, "shape": cyl,
		"seed": randf() * 10.0, "dead": false, "k": 1.0, "pr": cyl.radius, "body": body,
		"load": Vector3.ZERO, "velocity": Vector3.ZERO, "check": 0.0}
	floes.append(f)
	if floes.size() > MAX:
		_kill(floes[0], true)
	var at := Vector3(x, wy, z)
	if not quiet:
		E.burst("hit_ice", at)
		var fx = G.sys("fx")
		if fx and fx.has_method("ring"):
			fx.ring(at + Vector3(0, 0.05, 0), {"color": Color("cff4ff"), "radius": r * 1.6, "dur": 0.6})
		E.sfx("freeze", at)
	G.emit("element:reaction", {"type": "freeze", "pos": at, "power": 1.0, "floe": f})
	return f


func at(x: float, z: float) -> Dictionary:
	for f in floes:
		if not f.dead and Vector2(f.x - x, f.z - z).length() < f.pr:
			return f
	return {}


## The floe that will bear a foot at (x, z) once it has grown.
func reach(x: float, z: float) -> Dictionary:
	for f in floes:
		if not f.dead and Vector2(f.x - x, f.z - z).length() < f.r * 0.86 - 0.1:
			return f
	return {}


## Local load (tilt X, heave, tilt Z). With a downward force at (x,z)
## the torque is proportional to (z,0,-x). Small floes give way more.
static func load_at(foot: Vector3, radius: float, top: float) -> Vector3:
	var d := Vector2(foot.x, foot.z)
	if absf(foot.y - top) > 0.21 or d.length_squared() > radius * radius:
		return Vector3.ZERO
	var pressure := clampf(2.4 / maxf(radius, 0.6), 0.24, 1.0)
	var slope := 0.075 * pressure / maxf(radius, 0.6)
	return Vector3(d.y * slope, -0.084 * pressure, -d.x * slope)


## Exact critically damped step. Motion is on a kinematic body so the
## contact shape and displayed top remain together under a standing actor.
static func settle(f: Dictionary, target: Vector3, dt: float) -> void:
	var x: Vector3 = f.load - target
	var v: Vector3 = f.velocity
	var k := v + x * 10.0
	var decay := exp(-10.0 * dt)
	f.load = target + (x + k * dt) * decay
	f.velocity = (v - k * (10.0 * dt)) * decay


func update(dt: float) -> void:
	if floes.is_empty():
		return
	var player = G.sys("player")
	var riding: bool = player != null and player.grounded and player.state == "ground" and not player.dead
	var t: float = E.time
	for i in range(floes.size() - 1, -1, -1):
		var f: Dictionary = floes[i]
		if f.dead:
			continue
		var hot: float = E.fire.heat_at(f.x, f.z)
		f.t += dt * (4.0 if hot > 0.0 else 1.0)
		var left: float = 1.0 - f.t / f.duration
		if left <= 0.0:
			_kill(f, true)
			continue
		var grow := smoothstep(0.0, 0.35, f.t)
		f.k = 0.35 + 0.65 * (left / 0.3) if left < 0.3 else 1.0
		var s: float = (0.2 + 0.8 * grow) * f.k
		f.check -= dt
		if f.check <= 0.0:
			f.check = 0.18
			var level := _water_y(f.x, f.z)
			if not is_finite(level) or absf(level - f.y) > 0.8:
				_kill(f, false)
				continue
			f.y = level
		var m: Node3D = f.mesh
		var body: AnimatableBody3D = f.body
		var pr: float = f.r * 0.86 * s
		if absf(pr - f.pr) > 0.01 * f.r:
			f.pr = pr
			f.shape.radius = pr
		var target := Vector3.ZERO
		if riding:
			target = load_at(player.pos - f.node.global_position, pr, f.top - f.node.global_position.y)
		settle(f, target, dt)
		var dip: float = sin(t * 1.3 + f.seed) * 0.032 - (1.0 - f.k) * 0.12 + f.load.y
		var rot := Vector3(sin(t * 0.9 + f.seed * 2.0) * 0.009 + f.load.x, 0.0, cos(t * 1.1 + f.seed) * 0.009 + f.load.z)
		var depth: float = 0.6 + 0.4 * f.k
		m.scale = Vector3(s, depth, s)
		m.position.y = TOP * (1.0 - depth)
		body.transform = Transform3D(Basis.from_euler(rot), Vector3.UP * (f.y - f.node.position.y + dip))
		f.top = f.y + TOP + dip


## melt every floe within r of (x, z) by sec seconds
func melt_near(x: float, z: float, r: float, sec: float) -> int:
	var n := 0
	for f in floes:
		if not f.dead and Vector2(f.x - x, f.z - z).length() < r + f.r:
			f.t += sec
			n += 1
	return n


func _kill(f: Dictionary, splash: bool) -> void:
	if f.dead:
		return
	f.dead = true
	var p: Vector3 = f.node.position
	if is_instance_valid(f.node):
		f.node.queue_free()
	floes.erase(f)
	if splash:
		E.burst("splash", p)
		E.sfx("splash", p)


func clear() -> void:
	for f in floes.duplicate():
		_kill(f, false)


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://render/floe.gdshader")
	return _mat


## An uneven slab: a rim of fifteen corners, bevelled, its flanks drawn in below the water. UV.x: 0 in the middle, 1 at the
## rim; UV.y: which floe it is.
func _mesh(r: float) -> ArrayMesh:
	var n := 15
	var from := randf() * TAU
	var which := randf()
	var out := PackedFloat32Array()
	for i in n:
		out.append(r * (0.84 + 0.18 * randf()))
	var rings: Array = []
	for q in [[0.0, TOP + 0.02, 0.0], [0.52, TOP + 0.015, 0.6], [0.83, TOP, 0.93], [0.90, TOP - 0.05, 1.0], [0.96, TOP - 0.24, 1.0], [0.66, -0.55, 1.0]]:
		var ring := PackedVector3Array()
		for i in n:
			var a := from + TAU * i / n
			ring.append(Vector3(cos(a) * out[i] * q[0], q[1], sin(a) * out[i] * q[0]))
		rings.append(ring)
	var u := [0.0, 0.6, 0.93, 1.0, 1.0, 1.0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(ring: int, i: int) -> void:
		st.set_uv(Vector2(u[ring], which))
		st.add_vertex(rings[ring][i % n])
	for k in 5:
		st.set_smooth_group(0 if k < 3 else 1)
		for i in n:
			for c in [[k, i], [k + 1, i], [k + 1, i + 1]] + ([[k, i], [k + 1, i + 1], [k, i + 1]] if k else []):
				put.call(c[0], c[1])
	st.generate_normals()
	return st.commit()
