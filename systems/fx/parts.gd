extends RefCounted
## fx particle layers: one pool of GPUParticles3D per spec (systems/fx/specs.gd). Every node has its own copy of the
## spec's process material (fx_particles.gdshader) so a fire can set its colour; the draw material and quad
## (fx_sprite.gdshader) are shared per spec. Bursts take an idle one-shot node (or the oldest), place and scale it
## (the node transform aims and scales the effect), set count and colour, restart it. Emitters hold continuous nodes
## until they stop. Idle nodes are hidden. Lifetimes are tracked here (game time), not by the `finished` signal, so
## the bookkeeping is the same in headless tests.

const FX_LAYER := 1 << 19      # render layer 20: every fx mesh (decals skip it)

const Specs := preload("res://systems/fx/specs.gd")
const PROC := preload("res://systems/fx/fx_particles.gdshader")
const DRAW := preload("res://systems/fx/fx_sprite.gdshader")

const BURST_POOL := 6        # one-shot nodes per spec (the oldest is reused past this)
const EMIT_POOL := 24        # continuous nodes per spec


class Slot:
	extends RefCounted
	var node: GPUParticles3D
	var mat: ShaderMaterial
	var spec: String
	var until := 0.0          # game time the node may be hidden / reused
	var held := false         # owned by an emitter
	var live := false         # in the visible list


var root: Node3D
var now := 0.0
var q := 1.0                  # quality particle factor
var _base := {}               # spec -> {s: Dictionary, proc: ShaderMaterial, mesh: QuadMesh, life: float}
var _pools := {}              # spec -> Array[Slot]
var _vis: Array = []          # visible slots that are not held (hidden when their time is up)
var nodes := 0
var fires := 0


func setup(parent: Node3D, quality: float) -> void:
	root = parent
	q = quality


static func lin(hex: int) -> Color:
	return Color.hex((hex << 8) | 0xff).srgb_to_linear()


static func v4(c: Color, a: float) -> Vector4:
	return Vector4(c.r, c.g, c.b, a)


func base(spec: String) -> Dictionary:
	if _base.has(spec):
		return _base[spec]
	var s := Specs.get_spec(spec)
	if s.is_empty():
		return {}
	var m := ShaderMaterial.new()
	m.shader = PROC
	var c1 := lin(int(s.col))
	m.set_shader_parameter("col_a", v4(c1, 1.0))
	m.set_shader_parameter("col_b", v4(lin(int(s.col2)) if int(s.col2) >= 0 else c1, 1.0))
	m.set_shader_parameter("col_end", v4(lin(int(s.end)), float(s.end_k)) if int(s.end) >= 0 else Vector4.ZERO)
	m.set_shader_parameter("tint", Vector4.ZERO)
	m.set_shader_parameter("life", Vector2(s.life[0], s.life[1]))
	m.set_shader_parameter("size", Vector2(s.size[0], s.size[1]))
	m.set_shader_parameter("grow", float(s.grow))
	m.set_shader_parameter("speed", Vector2(s.speed[0], s.speed[1]))
	m.set_shader_parameter("cone", deg_to_rad(float(s.cone)))
	m.set_shader_parameter("up", Vector2(s.up[0], s.up[1]))
	m.set_shader_parameter("outward", float(s.out))
	m.set_shader_parameter("gravity", float(s.g))
	m.set_shader_parameter("drag", float(s.drag))
	m.set_shader_parameter("spin", Vector2(s.spin[0], s.spin[1]))
	m.set_shader_parameter("radius", float(s.r))
	m.set_shader_parameter("height", float(s.h))
	m.set_shader_parameter("shape", int(s.shape))
	m.set_shader_parameter("intensity", Vector2(s.I[0], s.I[1]))
	m.set_shader_parameter("fade", Vector2(s.fade[0], s.fade[1]))
	m.set_shader_parameter("addv", Vector2(s.add[0], s.add[1]))
	m.set_shader_parameter("turb", Vector2(s.turb[0], s.turb[1]))
	m.set_shader_parameter("wind", float(s.wind))
	m.set_shader_parameter("swirl", float(s.swirl))
	m.set_shader_parameter("pull", float(s.pull))
	m.set_shader_parameter("flicker", float(s.flicker))
	m.set_shader_parameter("funnel", float(s.funnel))
	m.set_shader_parameter("cc", float(s.cc))
	var d := ShaderMaterial.new()
	d.shader = DRAW
	d.set_shader_parameter("sprite", int(s.sprite))
	d.set_shader_parameter("mode", int(s.mode))
	d.set_shader_parameter("lit", float(s.lit))
	d.set_shader_parameter("intensity", Vector2(s.I[0], s.I[1]))
	var mesh := QuadMesh.new()
	if int(s.mode) == 1:
		mesh.size = Vector2(0.5, float(s.stretch))
	elif int(s.mode) == 2:
		mesh.orientation = PlaneMesh.FACE_Y
	mesh.material = d
	var b := {"s": s, "proc": m, "mesh": mesh, "life": float(s.life[1]) + float(s.delay)}
	_base[spec] = b
	return b


func _make(spec: String, b: Dictionary) -> Slot:
	var s: Dictionary = b.s
	var sl := Slot.new()
	sl.spec = spec
	var n := GPUParticles3D.new()
	n.layers = FX_LAYER
	sl.mat = b.proc.duplicate()
	n.process_material = sl.mat
	n.draw_pass_1 = b.mesh
	var cont: bool = s.cont
	n.one_shot = not cont
	n.lifetime = maxf(0.05, float(b.life))
	n.amount = maxi(1, ceili(float(s.n) * 1.6 * maxf(q, 1.0))) if not cont else maxi(1, ceili(float(s.n) * float(s.life[1]) * 2.0))
	n.explosiveness = 0.0 if cont else clampf(1.0 - float(s.delay) / n.lifetime, 0.05, 1.0)
	n.randomness = 0.0
	n.local_coords = false
	n.fixed_fps = 0
	n.interpolate = false
	n.emitting = false
	n.visible = false
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if int(s.mode) == 1:
		n.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	if float(s.add[1]) < 0.99:
		n.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var reach := float(s.r) + absf(float(s.h)) + maxf(float(s.speed[1]), absf(float(s.up[1]))) * float(s.life[1]) * 0.8 + float(s.size[1]) * float(s.grow) + 1.5
	reach = maxf(reach, 2.0)
	n.visibility_aabb = AABB(Vector3(-reach, -reach, -reach), Vector3(reach, reach, reach) * 2.0)
	sl.node = n
	root.add_child(n)
	nodes += 1
	return sl


func _pool(spec: String) -> Array:
	if not _pools.has(spec):
		_pools[spec] = []
	return _pools[spec]


## One-shot fire of a spec. basis aims (+Y) and scales; n = particles wanted; tint.a > 0 recolours. Returns the end time
## (game s), or 0 when nothing fired.
func fire(spec: String, pos: Vector3, basis: Basis, n: float, tint: Vector4) -> float:
	var b := base(spec)
	if b.is_empty():
		return 0.0
	var want := int(n)
	if randf() < n - float(want):
		want += 1
	if want <= 0:
		return 0.0
	var pool := _pool(spec)
	var sl: Slot = null
	var oldest: Slot = null
	for x in pool:
		var s: Slot = x
		if s.held:
			continue
		if s.until <= now:
			sl = s
			break
		if oldest == null or s.until < oldest.until:
			oldest = s
	if sl == null:
		if pool.size() < BURST_POOL or oldest == null:
			sl = _make(spec, b)
			pool.append(sl)
		else:
			sl = oldest
	var nd := sl.node
	nd.global_transform = Transform3D(basis, pos)
	sl.mat.set_shader_parameter("tint", tint)
	nd.amount_ratio = clampf(float(want) / float(nd.amount), 0.0, 1.0)
	nd.visible = true
	nd.restart()
	sl.until = now + nd.lifetime + 0.15
	fires += 1
	_show(sl)
	return sl.until


## A continuous node for an emitter layer. area = particle-rate multiplier for a bigger disc (amount grows with it).
func hold(spec: String, area: float) -> Slot:
	var b := base(spec)
	if b.is_empty():
		return null
	var pool := _pool(spec)
	var sl: Slot = null
	for x in pool:
		var s: Slot = x
		if not s.held and s.until <= now:
			sl = s
			break
	if sl == null:
		if pool.size() >= EMIT_POOL:
			return null
		sl = _make(spec, b)
		pool.append(sl)
	var s: Dictionary = b.s
	var amount := maxi(1, ceili(float(s.n) * float(s.life[1]) * 2.0 * clampf(area, 0.05, 12.0) * clampf(q, 0.4, 1.3)))
	if sl.node.amount != amount:
		sl.node.amount = amount
	# back to the spec's own shape (a previous owner may have changed it)
	var m: ShaderMaterial = b.proc
	for k in ["radius", "height", "life", "tint", "size"]:
		sl.mat.set_shader_parameter(k, m.get_shader_parameter(k))
	sl.held = true
	sl.until = INF
	sl.node.visible = true
	sl.node.restart()
	sl.node.emitting = true
	return sl


## Stop an emitter layer: no new particles, the live ones finish (kill = hide now).
func drop(sl: Slot, kill: bool) -> void:
	if sl == null or not sl.held:
		return
	sl.held = false
	sl.node.emitting = false
	if kill:
		sl.until = now
		sl.node.visible = false
	else:
		sl.until = now + sl.node.lifetime + 0.15
		_show(sl)


func _show(sl: Slot) -> void:
	if not sl.live:
		sl.live = true
		_vis.append(sl)


func update(t: float) -> void:
	now = t
	var i := _vis.size() - 1
	while i >= 0:
		var s: Slot = _vis[i]
		if s.held or s.until <= now:
			if not s.held:
				s.node.visible = false
				s.node.emitting = false
			s.live = false
			_vis[i] = _vis[_vis.size() - 1]
			_vis.pop_back()
		i -= 1


## Busy nodes and an estimate of live particles (O(pool), not per frame).
func counts() -> Dictionary:
	var busy := 0
	var held := 0
	var est := 0.0
	for spec in _pools:
		for x in _pools[spec]:
			var s: Slot = x
			if s.held:
				held += 1
				est += s.node.amount * s.node.amount_ratio * 0.5
			elif s.until > now:
				busy += 1
				est += s.node.amount * s.node.amount_ratio
	return {"busy": busy, "held": held, "particles": int(est), "nodes": nodes, "fires": fires}


func clear() -> void:
	for spec in _pools:
		for x in _pools[spec]:
			var s: Slot = x
			s.held = false
			s.until = now
			s.node.emitting = false
			s.node.visible = false
			s.live = false
	_vis.clear()
