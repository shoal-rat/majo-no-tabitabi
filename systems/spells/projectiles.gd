extends RefCounted
## Spell projectiles (web src/spells/projectiles.js): a pool of 120; homing (turn), gravity, time bubbles (S.bubble_scale);
## each step sweeps the segment against hostile reactors (capsule test), the world (physics ray + terrain height) and
## open water; the first hit calls p.on_impact(p, hit) ("pierce" keeps a piercing shot going). Opposed shots that pass
## within r_a + r_b + .35 m clash (S.clash); foe bolts in combat.shots clash through S.clash_shot.
## A projectile is a Proj object: id pos vel el team alive radius power damage owner spell form (combat reads these).

const MAX := 120
const Book := preload("res://systems/spells/book.gd")


class Proj extends RefCounted:
	var alive := false
	var id := 0
	var pos := Vector3.ZERO
	var prev := Vector3.ZERO
	var vel := Vector3.ZERO
	var el := "fire"
	var shape := "orb"                  # orb | lance | charm
	var color := Color.WHITE
	var size := 0.4
	var radius := 0.4
	var power := 1.0
	var team := "player"
	var owner = null                    # "player" | a foe | null
	var life := 3.0
	var age := 0.0
	var gravity := 0.0
	var target = null                   # a reactor / foe / Vector3 it homes on
	var turn := 0.0
	var speed := 0.0
	var pierce := 0
	var hits := {}
	var damage := 10.0
	var spell := ""
	var form := "small"
	var big := false
	var spin := 0.0
	var k := 1.0
	var data := {}
	var deflected := 0
	var reflected := false
	var on_impact := Callable()         # (p, hit) -> "pierce" | ""
	var on_expire := Callable()         # (p)
	var trail = null
	var emitter = null
	var node: Node3D = null
	var core: MeshInstance3D = null
	var halo: MeshInstance3D = null


var S                                  # spells system
var list: Array = []
var _pool: Array = []
var _next_id := 1
var _root: Node3D = null
var _q: Array = []                     # reused reactor query
var _hit := {"reactor": null, "body": null, "point": Vector3.ZERO, "normal": Vector3.UP, "water": false, "ground": false, "reason": ""}
var _ray := PhysicsRayQueryParameters3D.new()
var _orb_mesh: SphereMesh
var _halo_mesh: QuadMesh
var _lance_mesh: CylinderMesh
var _charm_mesh: QuadMesh
var _core_mats := {}
var _halo_mats := {}
var _halo_tex: GradientTexture2D
var _charm_mat: StandardMaterial3D


func _init(spells) -> void:
	S = spells
	for i in MAX:
		_pool.append(Proj.new())
	_ray.collision_mask = 1
	_ray.hit_back_faces = false


var count: int:
	get:
		return list.size()


# web fx/magic.js CPAL: every magic bullet streams a comet trail, this head colour into the bullet's own colour
const COMET := {"fire": [0xffe2a0, 0xff6a1e], "water": [0xeefaff, 0x2f9cf0], "ice": [0xffffff, 0x6fd0ff],
	"wind": [0xf4fff8, 0x46d69a], "thunder": [0xffffff, 0x8f5cff], "earth": [0xfff0d0, 0xc98a40], "sun": [0xfff8e0, 0xffb648],
	"moon": [0xffffff, 0x9a8cff], "dark": [0xf0d8ff, 0x8a3cff]}


## spawn({el, shape, pos, vel, color, size, radius, power, team, owner, life, gravity, target, turn, pierce, impact
## (Callable p, hit), expire (Callable p), trail {...}|null, emitter name|null, damage, spell, form, data})
func spawn(o: Dictionary) -> Proj:
	var p: Proj = _pool.pop_back() if not _pool.is_empty() else null
	if p == null:
		if list.is_empty():
			return null
		release(list[0], "recycle")
		p = _pool.pop_back()
	p.alive = true
	p.id = _next_id
	_next_id += 1
	p.el = o.get("el", "fire")
	p.shape = o.get("shape", "orb")
	p.color = o.get("color", Book.color(p.el))
	p.size = float(o.get("size", 0.4))
	p.radius = float(o.get("radius", p.size))
	p.power = float(o.get("power", 1.0))
	p.team = o.get("team", "player")
	p.owner = o.get("owner", null)
	p.life = float(o.get("life", 3.0))
	p.age = 0.0
	p.gravity = float(o.get("gravity", 0.0))
	p.target = o.get("target", null)
	p.turn = float(o.get("turn", 0.0))
	p.pierce = int(o.get("pierce", 0))
	p.hits.clear()
	p.damage = float(o.get("damage", 10.0))
	p.spell = o.get("spell", p.el)
	p.form = o.get("form", "small")
	p.big = p.form == "big"
	p.spin = randf() * 6.0
	p.k = 1.0
	p.data = o.get("data", {})
	p.deflected = 0
	p.reflected = false
	p.on_impact = o.get("impact", Callable())
	p.on_expire = o.get("expire", Callable())
	p.pos = o.pos
	p.prev = o.pos
	p.vel = o.vel
	p.speed = p.vel.length()
	p.trail = null
	p.emitter = null
	var fx = G.sys("fx")
	if fx:
		var tr = o.get("trail")
		var pal = COMET.get(p.el)
		var comet: bool = pal != null and not (p.el == "fire" and p.shape == "orb")   # the fireball keeps its streaks
		if tr is Dictionary and fx.has_method("trail"):
			var to: Dictionary = tr.duplicate()
			to.pos = p.pos
			if not to.has("color"):
				to.color = p.color
			if comet:   # web fx/magic.js comet(): the trail restyled, hot head colour into the bullet's own colour
				to.style = "comet"
				to.color = pal[0]
				to.color2 = p.color
				to.width = maxf(float(to.get("width", 0.2)), p.size * 1.05)
				to.life = minf(0.75, maxf(0.36, float(to.get("life", 0.25)) * 2.6))
				to.intensity = 1.7
			p.trail = fx.trail(to)
		elif comet and fx.has_method("trail"):
			p.trail = fx.trail({"style": "comet", "color": pal[0], "color2": p.color, "width": p.size * 1.05, "life": 0.45,
				"intensity": 1.6, "pos": p.pos})
		var em = o.get("emitter")
		if em is String and em != "" and fx.has_method("emitter"):
			p.emitter = fx.emitter(em, {"pos": p.pos, "color": o.get("emitter_color", p.color), "scale": o.get("emitter_scale", 1.0),
				"rate": o.get("emitter_rate", 1.0)})
	_show(p)
	list.append(p)
	return p


func release(p: Proj, _reason := "hit") -> void:
	if p == null or not p.alive:
		return
	p.alive = false
	list.erase(p)
	if p.trail != null:
		if p.trail.has_method("stop"):
			p.trail.stop()
		p.trail = null
	if p.emitter != null:
		if p.emitter.has_method("remove"):
			p.emitter.remove()
		p.emitter = null
	if p.node:
		p.node.visible = false
	p.target = null
	p.owner = null
	p.on_impact = Callable()
	p.on_expire = Callable()
	p.data = {}
	p.hits.clear()
	_pool.append(p)


func clear() -> void:
	while not list.is_empty():
		release(list[list.size() - 1], "clear")


func update(dt: float) -> void:
	if dt <= 0.0:
		return
	for i in range(list.size() - 1, -1, -1):
		if i >= list.size():
			continue
		var p: Proj = list[i]
		if p.alive:
			_step(p, dt)
	_clashes()
	_draw()


static func hostile(r, team: String) -> bool:
	return r != null and not r.dead and r.team != "" and r.team != "neutral" and r.team != team


## the centre of anything targetable (reactor, foe, player, Vector3); null when it has no position
static func target_point(t):
	if t == null:
		return null
	if t is Vector3:
		return t
	if t is Object and not is_instance_valid(t):
		return null
	if t is String and t == "player":
		var P = G.sys("player")
		return P.pos + Vector3(0, 0.9, 0) if P else null
	if t is RefCounted and t.get("material") != null and t.has_method("cy"):
		return Vector3(t.pos.x, t.cy(), t.pos.z)
	if t is Object and t.has_method("center"):
		return t.center()
	var p = t.get("pos") if t is Object else (t.get("pos") if t is Dictionary else null)
	if not (p is Vector3):
		return null
	var h = t.get("height")
	return p + Vector3(0, (float(h) if h != null else 1.6) * 0.55, 0)


func _step(p: Proj, dt: float) -> void:
	var k: float = S.bubble_scale(p.pos, p.team)
	p.k = k
	var h := dt * k
	p.age += h
	if p.age > p.life:
		if p.on_expire.is_valid():
			p.on_expire.call(p)
		release(p, "expire")
		return
	if p.target != null and p.turn > 0.0:
		if (p.target is Object and not is_instance_valid(p.target)) or (p.target is Object and p.target.get("dead") == true):
			p.target = null
		else:
			var tp = target_point(p.target)
			if tp != null:
				var d: Vector3 = tp - p.pos
				var dist := d.length()
				if dist > 0.05:
					d *= p.speed / dist
					p.vel = p.vel.lerp(d, clampf(p.turn * h * (1.0 + 3.0 / maxf(1.0, dist)), 0.0, 1.0))
					var l := p.vel.length()
					if l > 0.01:
						p.vel *= p.speed / l
	if p.gravity != 0.0:
		p.vel.y -= p.gravity * h
	p.prev = p.pos
	var a := p.vel * h
	var seg := a.length()
	var b := p.pos + a
	if S.guard_check(p, p.pos, b):
		return
	# reactors along the segment
	var best := 2.0
	var best_r = null
	var E = G.sys("elements")
	if E:
		E.query_all(p.pos + a * 0.5, seg * 0.5 + p.radius + 1.8, _q)
		for r in _q:
			if not hostile(r, p.team) or p.hits.has(r):
				continue
			# owners are "player" or a node: compare only like with like (a String == Object comparison is a script error)
			if p.owner != null and ((typeof(r.owner) == typeof(p.owner) and r.owner == p.owner) or (p.owner is String and p.owner == "player" and r == E.player_r)):
				continue
			var tt := _seg_reactor(p.pos, a, seg, r, p.radius)
			if tt >= 0.0 and tt < best:
				best = tt
				best_r = r
	# the story's stand-in spar (no combat bout): her bolts meet Fran at the point of the segment nearest her
	if S.spar_on and p.team == "player":
		var tq := clampf((S.spar_fran - p.pos).dot(a) / (seg * seg), 0.0, 1.0) if seg > 1e-5 else 0.0
		var q := p.pos + a * tq
		if S.spar_hit(q, p.radius, p.el, p.power, p.damage, p.reflected):
			p.pos = q
			S.burst("hit_" + p.el, q, {"dir": p.vel, "scale": 0.8})
			release(p, "hit")
			return
	# the world: physics ray, then the terrain under the end point
	var tw := 2.0
	var body = null
	var n := Vector3.UP
	if seg > 1e-5:
		var space := _space()
		if space:
			_ray.from = p.pos
			_ray.to = p.pos + a / seg * (seg + p.radius * 0.5)
			_ray.exclude = _exclude(p)
			var rc := space.intersect_ray(_ray)
			if not rc.is_empty():
				var dd: float = p.pos.distance_to(rc.position)
				if not (p.age < 0.1 and dd < 0.02):
					tw = clampf(dd / seg, 0.0, 1.0)
					body = rc.collider
					n = rc.normal
		var W = G.sys("world")
		if W and tw > 1.0:
			var g: float = W.height_at(b.x, b.z)
			if b.y < g:
				var g0: float = W.height_at(p.pos.x, p.pos.z)
				var above := p.pos.y - g0
				tw = clampf(above / maxf(1e-4, above - (b.y - g)), 0.0, 1.0)
				n = W.ground_normal(b.x, b.z)
				body = null
	# open water
	var t_water := 2.0
	var W2 = G.sys("world")
	if W2:
		var wy: float = W2.water_level_at(b.x, b.z)
		if wy > -INF and b.y < wy + 0.05 and p.pos.y >= wy + 0.05:
			t_water = clampf((p.pos.y - wy - 0.05) / maxf(1e-4, p.pos.y - b.y), 0.0, 1.0)
	var t_min := minf(best, minf(tw, t_water))
	if t_min <= 1.0:
		var point := p.pos + a * t_min
		_hit.reactor = null
		_hit.body = null
		_hit.water = false
		_hit.ground = false
		_hit.point = point
		if t_min == best and best_r != null:
			_hit.reactor = best_r
			_hit.reason = "reactor"
			_hit.normal = -a.normalized()
			p.hits[best_r] = true
			p.pos = point
			var keep := false
			if p.on_impact.is_valid():
				keep = str(p.on_impact.call(p, _hit)) == "pierce" and p.pierce > 0
				if keep:
					p.pierce -= 1
			if not keep or not p.alive:
				release(p, "hit")
				return
			p.pos = b
		elif t_min == t_water:
			_hit.water = true
			_hit.reason = "water"
			_hit.normal = Vector3.UP
			point.y = W2.water_level_at(b.x, b.z)
			_hit.point = point
			p.pos = point
			if p.on_impact.is_valid():
				p.on_impact.call(p, _hit)
			release(p, "water")
			return
		else:
			_hit.body = body
			_hit.ground = body == null or _is_terrain(body)
			_hit.reason = "ground" if _hit.ground else "body"
			_hit.normal = n
			p.pos = point + n * 0.05
			_hit.point = p.pos
			if p.on_impact.is_valid():
				p.on_impact.call(p, _hit)
			release(p, "world")
			return
	else:
		p.pos = b
	if p.trail != null and p.trail.has_method("push"):
		p.trail.push(p.pos)
	if p.emitter != null:
		p.emitter.pos = p.pos


func _space() -> PhysicsDirectSpaceState3D:
	var vp = G.world_root if G.world_root else S
	if vp == null or not vp.is_inside_tree():
		return null
	var w: World3D = vp.get_world_3d()
	return w.direct_space_state if w else null


var _excl: Array[RID] = []


func _exclude(p: Proj) -> Array[RID]:
	_excl.clear()
	var P = G.sys("player")
	if P and p.team == "player":
		var bd = P.get("body")
		if bd is CollisionObject3D:
			_excl.append(bd.get_rid())
	var ex = p.data.get("exclude_body") if p.data else null
	if ex is CollisionObject3D and is_instance_valid(ex):
		_excl.append(ex.get_rid())
	return _excl


func _is_terrain(body) -> bool:
	if body == null or not is_instance_valid(body):
		return true
	if body is StaticBody3D:
		var nm := String(body.name).to_lower()
		return nm.contains("terrain") or nm.contains("ground") or nm.contains("chunk")
	return false


## the segment p0 → p0 + a against reactor r's upright capsule: the fraction t, or -1
func _seg_reactor(p0: Vector3, a: Vector3, l: float, r, rad: float) -> float:
	var cx: float = r.pos.x
	var cz: float = r.pos.z
	var y0: float = r.y0()
	var y1: float = y0 + maxf(0.1, r.height)
	var ax := cx - p0.x
	var ay := (y0 + y1) * 0.5 - p0.y
	var az := cz - p0.z
	var l2 := maxf(1e-6, l * l)
	var t := clampf((ax * a.x + ay * a.y + az * a.z) / l2, 0.0, 1.0)
	var qx := p0.x + a.x * t
	var qy := p0.y + a.y * t
	var qz := p0.z + a.z * t
	var dh := maxf(0.0, Vector2(qx - cx, qz - cz).length() - maxf(0.1, r.radius))
	var dv := (y0 - qy) if qy < y0 else ((qy - y1) if qy > y1 else 0.0)
	return t if Vector2(dh, dv).length() <= rad else -1.0


func _clashes() -> void:
	for i in list.size():
		if i >= list.size():
			break
		var a: Proj = list[i]
		if not a.alive:
			continue
		for j in range(i + 1, list.size()):
			var b: Proj = list[j]
			if not b.alive or b.team == a.team:
				continue
			var rr := a.radius + b.radius + 0.35
			if seg_seg(a.prev, a.pos, b.prev, b.pos) > rr * rr:
				continue
			S.clash(a, b)
			if not a.alive:
				break
	# her shots against foe bolts (combat owns those)
	var cb = G.sys("combat")
	if cb == null:
		return
	var shots = cb.get("shots")
	if not (shots is Array) or shots.is_empty():
		return
	for i in range(list.size() - 1, -1, -1):
		if i >= list.size():
			continue
		var a: Proj = list[i]
		if not a.alive:
			continue
		for s in shots:
			if s == null or not bool(_g(s, "alive", true)) or str(_g(s, "team", "enemy")) == a.team:
				continue
			var sp = _g(s, "pos", null)
			if not (sp is Vector3):
				continue
			var sv: Vector3 = _g(s, "vel", Vector3.ZERO)
			var rr: float = a.radius + float(_g(s, "radius", 0.4)) + 0.35
			if seg_seg(a.prev, a.pos, sp - sv * 0.016, sp) > rr * rr:
				continue
			S.clash_shot(a, s)
			if not a.alive:
				break


static func _g(o, key: String, def):
	if o is Dictionary:
		return o.get(key, def)
	if o is Object:
		var v = o.get(key)
		return def if v == null else v
	return def


## squared distance between segments p1q1 and p2q2
static func seg_seg(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 1e-8 and e <= 1e-8:
		return r.length_squared()
	if a <= 1e-8:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 1e-8:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var bb := d1.dot(d2)
			var den := a * e - bb * bb
			s = clampf((bb * f - c * e) / den, 0.0, 1.0) if den != 0.0 else 0.0
			t = (bb * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((bb - c) / a, 0.0, 1.0)
	return (p1 + d1 * s).distance_squared_to(p2 + d2 * t)


# ---------------------------------------------------------------------------------------------------------------------
# look: a bright core + a soft additive halo per shot; lances are stretched along their flight, charms are paper cards
# ---------------------------------------------------------------------------------------------------------------------
func _ensure_look() -> void:
	if _root != null and is_instance_valid(_root):
		return
	_root = Node3D.new()
	_root.name = "spell_projectiles"
	var parent: Node = G.world_root if G.world_root else S
	parent.add_child(_root)
	_orb_mesh = SphereMesh.new()
	_orb_mesh.radius = 1.0
	_orb_mesh.height = 2.0
	_orb_mesh.radial_segments = 16
	_orb_mesh.rings = 8
	_halo_mesh = QuadMesh.new()
	_halo_mesh.size = Vector2(2, 2)
	_lance_mesh = CylinderMesh.new()
	_lance_mesh.top_radius = 0.0
	_lance_mesh.bottom_radius = 1.0
	_lance_mesh.height = 2.0
	_lance_mesh.radial_segments = 6
	_lance_mesh.rings = 1
	_charm_mesh = QuadMesh.new()
	_charm_mesh.size = Vector2(0.26, 0.46)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.55))
	_halo_tex = GradientTexture2D.new()
	_halo_tex.gradient = g
	_halo_tex.fill = GradientTexture2D.FILL_RADIAL
	_halo_tex.fill_from = Vector2(0.5, 0.5)
	_halo_tex.fill_to = Vector2(1.0, 0.5)
	_halo_tex.width = 64
	_halo_tex.height = 64


func _core_mat(c: Color, energy: float) -> StandardMaterial3D:
	var key := c.to_html() + str(energy)
	var m: StandardMaterial3D = _core_mats.get(key)
	if m == null:
		m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c.lerp(Color.WHITE, 0.45)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		_core_mats[key] = m
	return m


func _halo_mat(c: Color, alpha: float) -> StandardMaterial3D:
	var key := c.to_html() + str(alpha)
	var m: StandardMaterial3D = _halo_mats.get(key)
	if m == null:
		m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.no_depth_test = false
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.albedo_texture = _halo_tex
		m.albedo_color = Color(c.r, c.g, c.b, alpha)
		_halo_mats[key] = m
	return m


func _show(p: Proj) -> void:
	_ensure_look()
	if p.node == null or not is_instance_valid(p.node):
		p.node = Node3D.new()
		p.core = MeshInstance3D.new()
		p.core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.halo = MeshInstance3D.new()
		p.halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.halo.mesh = _halo_mesh
		p.node.add_child(p.core)
		p.node.add_child(p.halo)
		_root.add_child(p.node)
	p.node.visible = true
	p.node.position = p.pos
	match p.shape:
		"charm":
			if _charm_mat == null:
				_charm_mat = StandardMaterial3D.new()
				_charm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_charm_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				_charm_mat.albedo_color = Color("fff8e8")
				_charm_mat.emission_enabled = true
				_charm_mat.emission = Color("ffe9b8")
				_charm_mat.emission_energy_multiplier = 0.6
			p.core.mesh = _charm_mesh
			p.core.material_override = _charm_mat
			p.halo.material_override = _halo_mat(p.color, 0.8)
		"lance":
			p.core.mesh = _lance_mesh
			p.core.material_override = _core_mat(p.color, 1.8)
			p.halo.material_override = _halo_mat(p.color, 0.45)
		_:
			p.core.mesh = _orb_mesh
			var soft := p.el == "fire" or p.el == "water"
			p.core.material_override = _core_mat(p.color, 1.4 if soft else 1.9)
			p.halo.material_override = _halo_mat(p.color, 0.3 if soft else 0.75)
	_place(p)


func _place(p: Proj) -> void:
	var fl := 1.0 + sin(p.age * 40.0 + p.id) * 0.08
	p.node.position = p.pos
	var dir := p.vel.normalized() if p.vel.length_squared() > 1e-6 else Vector3.FORWARD
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	match p.shape:
		"charm":
			var bs := Basis.looking_at(dir, up)
			bs = bs * Basis(Vector3(0, 0, 1), p.spin + p.age * 14.0) * Basis(Vector3(1, 0, 0), PI * 0.5)
			p.core.basis = bs
			p.halo.scale = Vector3.ONE * 0.32 * fl
		"lance":
			# the cone's tip (+y) points along the flight
			var bs := Basis.looking_at(dir, up) * Basis(Vector3(1, 0, 0), -PI * 0.5)
			p.core.basis = bs * Basis.from_scale(Vector3(p.size * 0.3, p.size * 0.55, p.size * 0.3))
			p.halo.scale = Vector3.ONE * p.size * 1.1
		_:
			var soft := p.el == "fire" or p.el == "water"
			p.core.basis = Basis.from_scale(Vector3.ONE * p.size * (0.42 if soft else 1.0) * fl)
			p.halo.scale = Vector3.ONE * p.size * (1.2 if soft else 1.65) * fl


func _draw() -> void:
	for p in list:
		if p.node:
			_place(p)
