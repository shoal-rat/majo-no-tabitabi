extends RefCounted
## The drops a skimming broom tears off the water (web src/world/water/flight-wake.js, FlightWake drops): beads thrown
## under gravity with air drag (exp(-1.05 t) across), carried for their first 0.55 s by the brush's air trail when they
## leave its shoulders (entrained), drawn as low-poly white spheres stretched along their speed (x 1.2 + 0.32 |v|, up to
## 3.6) in one instanced draw. A drop that lands on water rings it (one ring per 0.085 s at most); on dry ground, or
## after 2.35 s, it is gone.
##
## API: setup(root, tier, layer) · add(pos, vel, radius, entrained) · step(dt, time, trail, water) · live · total ·
## landings · rings

const CAPS := [60, 100, 152]     # web capacity by tier
const STRIDE := 12               # floats per instance in the MultiMesh buffer (TRANSFORM_3D)

var cap := 152
var live := 0                    # drawn by the last step
var total := 0
var landings := 0
var rings := 0
var mmi: MultiMeshInstance3D
var _mm: MultiMesh
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _size := PackedFloat32Array()   # radius (m), 0 = free slot
var _age := PackedFloat32Array()
var _ent := PackedByteArray()
var _buf := PackedFloat32Array()
var _next := 0
var _cool := 0.0
var _alive := 0                  # slots in use (the step skips its loop when none)


func setup(root: Node, tier: int, layer: int) -> void:
	cap = CAPS[clampi(tier, 0, 2)]
	_pos.resize(cap)
	_vel.resize(cap)
	_size.resize(cap)
	_age.resize(cap)
	_ent.resize(cap)
	_buf.resize(cap * STRIDE)
	var sm := SphereMesh.new()   # web: SphereGeometry(1, 5, 4)
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 5
	sm.rings = 3
	var m := StandardMaterial3D.new()   # web: MeshBasicMaterial 0xe3f4ff at 0.82, no depth write, fog
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color8(0xe3, 0xf4, 0xff, 209)
	sm.material = m
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = sm
	_mm.instance_count = cap
	_mm.visible_instance_count = 0
	mmi = MultiMeshInstance3D.new()
	mmi.name = "WaterDrops"
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = layer
	mmi.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))   # world-space instances
	mmi.visible = false
	root.add_child(mmi)


## One drop at pos (on the surface) with velocity vel; entrained: the air trail carries it for 0.55 s.
func add(pos: Vector3, vel: Vector3, radius: float, entrained: bool) -> void:
	var i := _next
	_next = (_next + 1) % cap
	if _size[i] <= 0.0:
		_alive += 1
	_pos[i] = pos
	_vel[i] = vel
	_size[i] = radius
	_age[i] = 0.0
	_ent[i] = 1 if entrained else 0
	total += 1


func step(dt: float, time: float, trail, W) -> void:
	_cool = maxf(0.0, _cool - dt)
	if _alive == 0:
		if live > 0:
			live = 0
			_mm.visible_instance_count = 0
			mmi.visible = false
		return
	var lvl: float = W.sea_level
	var drag := exp(-1.05 * dt)
	var n := 0
	for i in cap:
		var sz := _size[i]
		if sz <= 0.0:
			continue
		var age := _age[i] + dt
		_age[i] = age
		var p := _pos[i]
		var v := _vel[i]
		if _ent[i] == 1 and age < 0.55 and trail != null and trail.count > 0:
			v += trail.sample(p, time) * ((1.0 - exp(-1.7 * dt)) * (1.0 - age / 0.55))
		p.x += v.x * dt
		p.z += v.z * dt
		p.y += v.y * dt - 4.905 * dt * dt
		v.y -= 9.81 * dt
		v.x *= drag
		v.z *= drag
		# the surface is looked up only once a falling drop is within reach of the crests
		var near := v.y < 0.0 and p.y < lvl + 1.6
		var surf: float = W.surface_at(p.x, p.z) if near else -INF
		if age > 2.35 or (near and (is_inf(surf) or p.y <= surf)):
			if not is_inf(surf) and p.y <= surf:
				landings += 1
				if _cool <= 0.0 and W.ripple(p.x, p.z, minf(0.39, 0.1 + sz * 3.0)):
					rings += 1
					_cool = 0.085
			_size[i] = 0.0
			_alive -= 1
			continue
		_pos[i] = p
		_vel[i] = v
		# the stamp: y along the flight, stretched with the speed; it grows to full size in its first 0.03 s
		var sp := v.length()
		var u := v / sp if sp > 1e-4 else Vector3.UP
		var b := Basis(Quaternion(Vector3.UP, u)) if u.y > -0.9999 else Basis.FLIP_Y
		var r := sz * minf(1.0, 0.48 + age * 16.0)
		var ry := r * minf(3.6, 1.2 + sp * 0.32)
		var o := n * STRIDE
		_buf[o] = b.x.x * r
		_buf[o + 1] = b.y.x * ry
		_buf[o + 2] = b.z.x * r
		_buf[o + 3] = p.x
		_buf[o + 4] = b.x.y * r
		_buf[o + 5] = b.y.y * ry
		_buf[o + 6] = b.z.y * r
		_buf[o + 7] = p.y
		_buf[o + 8] = b.x.z * r
		_buf[o + 9] = b.y.z * ry
		_buf[o + 10] = b.z.z * r
		_buf[o + 11] = p.z
		n += 1
	live = n
	_mm.visible_instance_count = n
	mmi.visible = n > 0
	if n > 0:
		RenderingServer.multimesh_set_buffer(_mm.get_rid(), _buf)
