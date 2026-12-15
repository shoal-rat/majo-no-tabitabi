extends RefCounted
const Immersion := preload("res://systems/physics/immersion.gd")
## Spell entities (web src/spells/entities.js): the sky bolt (strike), 岩柱 earth pillar (≤ 4, R 2.4 H 6.6, 25 s, a
## conductive stone reactor: thunder of her own team turns it into a lightning rod, other thunder or a heavy hit ≥ 2
## crumbles it), debris, 冰台 ice dais (≤ 3, R 3.3 H 1.7, 22 s, melts over the last 4 s; her fire on it = steamblast),
## 风卷 tornado (R 5 H 40, 14 s, ≤ 22 s with fusions; updraft 17 swirl 1; wind R .55 dmg 6 every .8 s), 陨石 meteor
## (1.2 s fall, earth r 9 2p + fire r 7, crater 9 m −4 m rim .28, lava or tidal, ground fires), 光球 light orb (10 s,
## light r 13) and the 月 time bubble (R 10, 8 s, ×.25 time for the other team inside).
## Each entity is a Dictionary {kind, t, …}; update() ticks them by kind and frees them when done.

const Book := preload("res://systems/spells/book.gd")
const MAX_PILLARS := 4
const MAX_DAIS := 3
const DEBRIS_LAYER := 4

var S
var ents: Array = []
var pillars: Array = []
var daises: Array = []
# Registry owns the binding. A reactor callback must not retain its own
# structure through a bound dictionary if the world closes mid-spell.
var _structures := {}
const Surface := preload("res://systems/spells/rising_surface.gd")
var _carrier := Surface.new()
var _supports := 0
var _rock_mat: StandardMaterial3D
var _stone_mat: ShaderMaterial
var _ice_mat: StandardMaterial3D
var _meteor_mat: StandardMaterial3D
var _debris_mesh: SphereMesh
var _fresnel: Shader
var _funnel: Shader
var _compass: ArrayMesh
var _compass_mat: ShaderMaterial


func _init(spells) -> void:
	S = spells
	S.add_child(_carrier)


func _E():
	return G.sys("elements")


func _W():
	return G.sys("world")


func _gy(x: float, z: float) -> float:
	var W = _W()
	return W.height_at(x, z) if W else 0.0


func _water(x: float, z: float) -> bool:
	var W = _W()
	if W == null:
		return false
	var wy: float = Immersion.level(x, z)
	return wy > -INF and W.height_at(x, z) < wy - 0.3


func _parent() -> Node:
	return G.world_root if G.world_root else S


func _add(e: Dictionary) -> Dictionary:
	if not e.has("t"):
		e.t = 0.0
	if e.get("reactor") != null:
		_structures[e.reactor.id] = e
	if e.kind == "pillar" or e.kind == "dais":
		e.draw_delta = 0.0
		_supports += 1
		_carrier.set_physics_process(true)
	ents.append(e)
	return e


func update(dt: float, platforms := false) -> void:
	for i in range(ents.size() - 1, -1, -1):
		if i >= ents.size():
			continue
		var e: Dictionary = ents[i]
		if e.kind == "pillar" or e.kind == "dais":
			if not platforms:
				Surface.draw(e)
				continue
		elif platforms:
			continue
		var keep := true
		match e.kind:
			"pillar":
				keep = _tick_pillar(e, dt)
			"debris":
				e.t += dt
				keep = e.t < e.life + 1.2 and is_instance_valid(e.node)
			"dais":
				keep = _tick_dais(e, dt)
			"tornado":
				keep = _tick_tornado(e, dt)
			"meteor":
				keep = _tick_meteor(e, dt)
			"lightorb":
				keep = _tick_orb(e, dt)
			"bubble":
				keep = _tick_bubble(e, dt)
		if not keep:
			ents.erase(e)
			_dispose(e)


func clear() -> void:
	for e in ents.duplicate():
		_dispose(e)
	ents.clear()
	pillars.clear()
	daises.clear()


func _dispose(e: Dictionary) -> void:
	if e.get("disposed", false):
		return
	e.disposed = true
	if e.kind == "pillar" or e.kind == "dais":
		_supports -= 1
		if _supports <= 0:
			_carrier.set_physics_process(false)
	var E = _E()
	if e.get("reactor") != null:
		_structures.erase(e.reactor.id)
		if E:
			E.unregister(e.reactor)
		e.erase("reactor")
	for k in ["em", "em2", "trail"]:
		var h = e.get(k)
		if h != null:
			if h.has_method("remove"):
				h.remove()
			elif h.has_method("stop"):
				h.stop()
	for h in e.get("shapes", []):
		if h != null and h.has_method("remove"):
			h.remove(0.3)
	if e.get("light") != null and E:
		E.remove_light(e.light)
	if e.get("wind") != null:
		e.wind.dead = true
	match e.kind:
		"pillar":
			pillars.erase(e)
		"dais":
			daises.erase(e)
			S.burst("splash", Vector3(e.at.x, e.gy + 0.4, e.at.z), {"scale": 1.6})
		"tornado":
			if e.get("tw") != null and S.fusions:
				S.fusions.remove_tornado(e.tw)
				# Both dictionaries own each other while the funnel is live.
				e.tw = null
		"bubble":
			S.time_bubbles.erase(e.bubble)
	var n = e.get("node")
	if n is Node and is_instance_valid(n):
		n.queue_free()


# ---------------------------------------------------------------------------------------------------------------------
# the sky bolt
# ---------------------------------------------------------------------------------------------------------------------
## one bolt from the sky onto `at`: lightning, apply("thunder"), a small blast, flash, shake
func strike(at: Vector3, radius: float, power: float, info: Dictionary, size := 1.0) -> void:
	var from := Vector3(at.x + (randf() - 0.5) * 6.0, at.y + 46.0, at.z + (randf() - 0.5) * 6.0)
	var fx = G.sys("fx")
	if fx and fx.has_method("bolt"):
		fx.bolt(from, at, {"color": Color("9753ff"), "ground_radius": radius * 1.1, "dur": 0.34, "branches": int(round(3 + size * 2)),
			"width": 0.44 * sqrt(size) + 0.16, "intensity": 1.4 + size * 0.5})
	var E = _E()
	if E:
		E.apply("thunder", at, radius, power, info)
		E.push(at, radius, 5.0 * power, 0.6, str(info.get("team", "neutral")))
	var v := at + Vector3(0, 0.6, 0)
	S.flourish("bolt", at, Vector3.UP, radius * 1.2, 0.46)
	S.burst("hit_thunder", v, {"scale": 1.0 + size * 0.4, "power": power})
	S.ring(at, {"color": Book.color("thunder"), "radius": radius * 1.2, "dur": 0.4})
	S.flash(v, Book.color("thunder"), 90.0 * size, 0.18, 30.0)
	S.sky_flash(Color("b9a0ff"), 0.08 + 0.05 * size)
	S.sfx("hit_thunder", at, 0.7 + 0.3 * size)
	S.shake(0.2 + 0.18 * size, at)


# ---------------------------------------------------------------------------------------------------------------------
# 岩柱 the earth pillar
# ---------------------------------------------------------------------------------------------------------------------
func spawn_pillar(at: Vector3, c: Dictionary) -> Dictionary:
	while pillars.size() >= MAX_PILLARS:
		crumble(pillars[0])
	var R := 2.4
	var H := 6.6
	var gy := _gy(at.x, at.z)
	var rise := Surface.limit(Vector3(at.x,gy,at.z), R * 0.9, H - 0.6)
	var root := Node3D.new()
	root.name = "spell_pillar"
	var mi := MeshInstance3D.new()
	mi.mesh = _column_mesh()
	if _stone_mat == null:
		_stone_mat = ShaderMaterial.new()
		_stone_mat.shader = preload("res://systems/spells/spellstone.gdshader")
	mi.material_override = _stone_mat
	mi.scale = Vector3(R, H, R)
	mi.rotation.y = randf() * TAU
	root.add_child(mi)
	var body := AnimatableBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = R * 0.9
	cyl.height = H
	cs.shape = cyl
	cs.position.y = H * 0.5
	body.add_child(cs)
	root.add_child(body)
	root.position = Vector3(at.x, gy - H, at.z)
	_parent().add_child(root)
	var e := {"kind": "pillar", "t": 0.0, "at": Vector3(at.x, gy, at.z), "gy": gy, "R": R, "H": H, "node": root, "body": body,
		"y": gy - H, "rise": rise, "contact_r": cyl.radius, "life": 25.0, "dying": -1.0, "hit_done": false, "sink_from": 0.0, "team": c.team, "caster": c.caster,
		"power": c.power, "stone": mi, "vis": mi, "rod": 0.0, "rod_tick": 0.0, "rod_team": "", "rod_src": null}
	var E = _E()
	if E:
		e.reactor = E.register({"owner": null, "kind": "structure", "material": "stone", "conductive": true, "node": root,
			"radius": R, "height": H, "team": "neutral", "center": false,
			"on": {"shatter": _pillar_shatter, "hit": _pillar_hit}})
	var v := Vector3(at.x, gy + 0.3, at.z)
	S.flourish("basalt", at, Vector3.UP, 3.15, 0.88)
	S.burst("dust", v, {"scale": 1.6})
	S.burst("shatter_rock", v, {"scale": 0.8})
	S.ring(v, {"color": Book.color("earth"), "radius": 3.5, "dur": 0.5})
	S.sfx("cast_earth", at)
	S.sfx("rock_fall", at, 0.8)
	S.shake(0.3, at)
	_add(e)
	pillars.append(e)
	return {"pillar": e, "stop": crumble.bind(e)}


func pillar_top(e: Dictionary) -> float:
	return e.y + e.H


func _pillar_shatter(r, _info) -> void:
	if _structures.has(r.id):
		crumble(_structures[r.id])


func _pillar_hit(r, el, pw, h) -> void:
	if not _structures.has(r.id):
		return
	var e: Dictionary = _structures[r.id]
	var hd: Dictionary = h if h is Dictionary else {}
	var team := str(hd.get("team", ""))
	if el == "thunder" and not hd.get("fusion", false) and team != "" and team != "neutral" and team == e.team and S.fusions:
		S.fusions.charge_pillar(e, hd)
	elif el == "thunder" and not (e.rod > 0.0):
		crumble(e)
	elif hd.get("heavy", false) and float(pw) >= 2.0:
		crumble(e)


func _tick_pillar(e: Dictionary, dt: float) -> bool:
	e.t += dt
	var H: float = e.H
	var gy: float = e.gy
	var at: Vector3 = e.at
	if e.dying < 0.0:
		var k := Surface.ease(e.t / 0.45)
		var requested: float = gy + e.rise * k
		var actual := _carrier.carry(at, e.contact_r, pillar_top(e), requested)
		if actual < requested - 0.001:
			e.rise = maxf(0.0, actual - gy)
		e.y = minf(requested, actual) - H
		if not e.hit_done and e.t > 0.05:
			e.hit_done = true
			var E = _E()
			if E:
				var v := Vector3(at.x, gy + 1.0, at.z)
				var info := {"source": e.caster, "team": e.team, "damage": Book.damage_of("earth", "small"), "heavy": true,
					"no_ground": true, "no_heave": e.rise < H - 0.61}
				E.apply("earth", v, e.R + 0.4, e.power, info)
				E.touch_ground("earth", Vector3(at.x, gy + 0.3, at.z), e.R + 0.6, e.power, {"source": e.caster, "team": e.team})
				E.push(Vector3(at.x, gy - 0.5, at.z), e.R + 1.2, 10.0, 1.6, e.team)
		if e.rod > 0.0 and S.fusions and S.fusions.pillar_tick(e, dt):
			crumble(e)
		if e.t > e.life and not (e.rod > 0.0):
			crumble(e)
	else:
		e.dying += dt
		e.y = e.sink_from - H * _ease_in_out_cubic(clampf(e.dying / 0.9, 0.0, 1.0))
		if e.dying > 0.9:
			return false
	var root: Node3D = e.node
	if not is_instance_valid(root):
		return false
	e.draw_delta = root.position.y - e.y
	if absf(e.draw_delta) > 0.00001:
		root.position.y = e.y
	if e.t < 1.5 or e.rod > 0.0 or e.dying >= 0.0:
		MvDrawParam.put(e.stone, "life", Vector2(e.t, clampf(e.rod * 2.0,0.0,1.0)))
	if e.dying >= 0.0:
		# Preserve support through the initial fracture. Once the summit
		# reaches the soil its hidden body cannot catch a landing.
		if e.y + H <= gy + 0.01:
			e.body.collision_layer = 0
	return true


func crumble(e: Dictionary) -> void:
	if e.dying >= 0.0:
		return
	e.dying = 0.0
	e.sink_from = e.y
	pillars.erase(e)
	var at: Vector3 = e.at
	var v := Vector3(at.x, pillar_top(e) - 0.5, at.z)
	S.burst("shatter_rock", v, {"scale": 1.4})
	S.burst("dust", Vector3(at.x, e.gy + 0.5, at.z), {"scale": 2.0})
	S.sfx("rock_crumble", at)
	debris(v, 5, 0.55)


## n small rock chunks flung from p (physics debris on their own layer: they never block her). With the physics system
## they come from its pool (convex Jolt bodies that settle, lie and sink away); without it, one body each.
func debris(p: Vector3, n: int, size: float, mat: Material = null) -> void:
	var ph = G.sys("physics")
	if ph and ph.has_method("rocks"):
		var col: Color = Color("3a2a22") if mat != null and mat == _meteor_mat else Color(0.55, 0.52, 0.48)
		if ph.rocks(p, n, size, {"color": col}) > 0:
			return
	if _debris_mesh == null:
		_debris_mesh = SphereMesh.new()
		_debris_mesh.radius = 1.0
		_debris_mesh.height = 2.0
		_debris_mesh.radial_segments = 6
		_debris_mesh.rings = 3
	for i in n:
		var s := size * (0.6 + randf() * 0.7)
		var b := RigidBody3D.new()
		b.collision_layer = DEBRIS_LAYER
		b.collision_mask = 1
		b.mass = 20.0 * s
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = s * 0.9
		cs.shape = sp
		b.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = _debris_mesh
		mi.material_override = mat if mat else _rock()
		mi.scale = Vector3(s, s * 0.8, s * 1.1)
		b.add_child(mi)
		b.position = Vector3(p.x + (randf() - 0.5) * 2.0, p.y + randf(), p.z + (randf() - 0.5) * 2.0)
		b.linear_velocity = Vector3((randf() - 0.5) * 8.0, 4.0 + randf() * 6.0, (randf() - 0.5) * 8.0)
		b.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 8.0
		_parent().add_child(b)
		_add({"kind": "debris", "t": 0.0, "life": 2.5 + randf(), "node": b})


# ---------------------------------------------------------------------------------------------------------------------
# 冰台 the ice dais
# ---------------------------------------------------------------------------------------------------------------------
func spawn_dais(at: Vector3, caster, team := "") -> Dictionary:
	if team == "":
		team = "player" if (caster is String and caster == "player") else str(caster.get("team")) if caster is Object and caster.get("team") != null else "neutral"
	while daises.size() >= MAX_DAIS:
		melt_dais(daises[0], 0.6)
	var R := 3.3
	var H := 1.7
	var gy := _gy(at.x, at.z)
	var rise := Surface.limit(Vector3(at.x,gy,at.z), R, H - 0.25)
	var root := Node3D.new()
	root.name = "spell_dais"
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 8
	cm.rings = 1
	mi.mesh = cm
	var mat: StandardMaterial3D = _ice().duplicate()
	mi.material_override = mat
	mi.position.y = 0.5
	var vis := Node3D.new()
	vis.add_child(mi)
	vis.scale = Vector3(R,H,R)
	vis.rotation.y = randf() * TAU
	root.add_child(vis)
	var body := AnimatableBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = R
	cyl.height = H
	cs.shape = cyl
	cs.position.y = H * 0.5
	body.add_child(cs)
	root.add_child(body)
	root.position = Vector3(at.x, gy - H, at.z)
	_parent().add_child(root)
	var e := {"kind": "dais", "t": 0.0, "at": Vector3(at.x, gy, at.z), "gy": gy, "R": R, "H": H, "node": root, "vis": vis, "mat": mat,
		"shape": cyl, "cs": cs, "life": 22.0, "rise": rise, "top": gy, "thaw": 4.0, "team": team, "caster": caster, "blasted": false}
	var E = _E()
	if E:
		e.reactor = E.register({"owner": null, "kind": "structure", "material": "ice", "node": root, "radius": R,
			"height": H, "team": "neutral", "center": false, "on": {"hit": _dais_hit}})
	_add(e)
	daises.append(e)
	return e


func _dais_hit(r, el, _pw, h) -> void:
	if el != "fire" or not _structures.has(r.id):
		return
	var e: Dictionary = _structures[r.id]
	var hd: Dictionary = h if h is Dictionary else {}
	if not e.blasted and e.t > 0.3 and not hd.get("fusion", false) and str(hd.get("team", "")) == e.team and e.team != "neutral" and S.fusions:
		e.blasted = true
		var src = hd.get("source")
		S.fusions.steamblast(e.at, e.team, src if src != null else e.caster)
		_shorten_dais(e, 1.2)
		return
	_shorten_dais(e, 3.0)
	S.burst("steam", Vector3(e.at.x, e.gy + e.H, e.at.z), {"scale": 1.5})


func _shorten_dais(e: Dictionary, sec: float) -> void:
	var remain: float = e.life - e.t
	if sec < remain:
		var state := clampf(remain / e.thaw, 0.001, 1.0)
		e.life = e.t + sec
		e.thaw = maxf(0.001, sec / state)


func melt_dais(e: Dictionary, sec: float) -> void:
	_shorten_dais(e, sec)
	daises.erase(e)


func _tick_dais(e: Dictionary, dt: float) -> bool:
	e.t += dt
	var R: float = e.R
	var H: float = e.H
	var k := Surface.ease(e.t / 0.4)
	var melt := clampf((e.life - e.t) / e.thaw, 0.0, 1.0)
	var sc := 0.55 + 0.45 * melt
	var hy: float = 0.25 + minf(H - 0.25, e.rise) * melt
	var root: Node3D = e.node
	if not is_instance_valid(root):
		return false
	var requested: float = e.gy + (hy - 0.25) * k
	var top := _carrier.carry(e.at, R * sc, e.top, requested)
	if top < requested - 0.001:
		e.rise = maxf(0.0, top - e.gy)
	e.draw_delta = e.top - top
	e.top = top
	if e.t < 0.5 or melt < 1.0 or not is_equal_approx(root.position.y, top - hy):
		root.position.y = top - hy
		e.vis.scale = Vector3(R * sc, hy, R * sc)
		e.mat.albedo_color.a = 0.86 * clampf(melt * 1.5, 0.0, 1.0)
		if not is_equal_approx(e.shape.radius, R * sc):
			e.shape.radius = R * sc
		if not is_equal_approx(e.shape.height, hy):
			e.shape.height = hy
			e.cs.position.y = hy * 0.5
		if e.get("reactor") != null:
			e.reactor.height = hy
			e.reactor.radius = R * sc
	if melt < 1.0 and randf() < dt * 4.0:
		S.burst("splash", Vector3(e.at.x + (randf() - 0.5) * 4.0, top, e.at.z + (randf() - 0.5) * 4.0), {"scale": 0.4})
	return e.t < e.life


# ---------------------------------------------------------------------------------------------------------------------
# 风卷 the tornado
# ---------------------------------------------------------------------------------------------------------------------
const AIR_LOOK := [Color("5fae8e"), Color("e6fff2"), Color("baf2d6"), Color("ffffff"), Color("9a8c72"), Color("cabda2")]


func spawn_tornado(at: Vector3, c: Dictionary) -> Dictionary:
	var R := 5.0
	var H := 40.0
	var DUR := 14.0
	var E = _E()
	var wind = E.add_wind({"kind": "updraft", "pos": at, "radius": R, "height": H, "strength": 17.0, "duration": DUR, "swirl": 1.0}) if E else null
	var root := Node3D.new()
	root.name = "spell_tornado"
	root.position = at
	# the funnel: two counter-scrolling streaked cones (soft, additive) — the fx shapes carry the body when fx has them
	var outer := MeshInstance3D.new()
	outer.mesh = _funnel_mesh()
	outer.material_override = _funnel_mat(AIR_LOOK[0], 0.55, Vector2(0.2, -0.9), Vector2(3, 2))
	outer.scale = Vector3(R * 1.15, H, R * 1.15)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inner := MeshInstance3D.new()
	inner.mesh = outer.mesh
	inner.material_override = _funnel_mat(Color("e8fff4"), 0.42, Vector2(0.0, -1.6), Vector2(2, 1))
	inner.scale = Vector3(R * 0.7, H * 0.92, R * 0.7)
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spin := Node3D.new()
	spin.add_child(outer)
	var spin2 := Node3D.new()
	spin2.add_child(inner)
	root.add_child(spin)
	root.add_child(spin2)
	_parent().add_child(root)
	var shapes: Array = []
	var fx = G.sys("fx")
	if fx and fx.has_method("shape"):
		var base := Vector3(at.x, _gy(at.x, at.z) + 0.15, at.z)
		shapes.append(fx.shape({"kind": "ring", "pos": base, "radius": R * 1.6, "height": 1.0, "color": AIR_LOOK[4], "alpha": 0.45, "life": 0.0}))
	var em = fx.emitter("tornado", {"pos": at, "color": Book.color("wind"), "radius": R, "height": H}) if fx and fx.has_method("emitter") else null
	S.flourish("vortex", at, Vector3.UP, R * 1.21, 2.2)
	S.ring(at, {"color": Book.color("wind"), "radius": R * 1.4, "dur": 0.8})
	S.sfx("cast_wind", at, 1.2)
	var e := {"kind": "tornado", "t": 0.0, "at": at, "R": R, "H": H, "dur": DUR, "tick": 0.0, "team": c.team, "caster": c.caster,
		"node": root, "spin": spin, "spin2": spin2, "outer": outer, "inner": inner, "shapes": shapes, "em": em, "wind": wind, "tw": null}
	if S.fusions:
		e.tw = S.fusions.add_tornado({"at": at, "R": R, "H": H, "team": c.team, "caster": c.caster, "ent": e})
	_add(e)
	return {"tornado": e, "stop": stop_tornado.bind(e)}


func stop_tornado(e: Dictionary) -> void:
	e.t = maxf(e.t, e.dur - 1.0)


## live a few seconds longer (capped at 22 s in all)
func extend_tornado(e: Dictionary, sec: float) -> void:
	e.dur = minf(22.0, maxf(e.dur, e.t + 1.5) + sec)
	if e.wind != null:
		e.wind.duration = e.dur


## tint the funnel (fusions): body, body rim
func recolor_tornado(e: Dictionary, a: Color, b: Color, alpha := 1.0) -> void:
	var m1: ShaderMaterial = e.outer.material_override
	var m2: ShaderMaterial = e.inner.material_override
	m1.set_shader_parameter("tint", a)
	m2.set_shader_parameter("tint", b)
	m1.set_shader_parameter("boost", alpha)
	m2.set_shader_parameter("boost", alpha)


func _tick_tornado(e: Dictionary, dt: float) -> bool:
	e.t += dt
	var t: float = e.t
	var k := clampf(t / 0.6, 0.0, 1.0) * clampf((e.dur - t) / 1.2, 0.0, 1.0)
	if e.tw != null and S.fusions:
		S.fusions.tornado_tick(e.tw, dt, k)
	if not is_instance_valid(e.node):
		return false
	e.spin.rotation.y -= dt * 3.2
	e.spin2.rotation.y -= dt * 5.5
	var sw := 0.6 + 0.4 * k
	var sh := 0.3 + 0.7 * clampf(t / 0.5, 0.0, 1.0)
	e.node.scale = Vector3(sw, sh, sw)
	e.node.rotation = Vector3(0.05 * sin(t * 0.9), 0.0, 0.05 * cos(t * 0.7))
	(e.outer.material_override as ShaderMaterial).set_shader_parameter("alpha", 0.55 * k)
	(e.inner.material_override as ShaderMaterial).set_shader_parameter("alpha", 0.42 * k)
	for h in e.shapes:
		if h != null:
			h.alpha = 0.45 * k
	if e.em != null:
		e.em.rate = k
	e.tick -= dt
	if e.tick <= 0.0 and t < e.dur - 0.5:
		e.tick = 0.8
		var at: Vector3 = e.at
		var v := at + Vector3(0, 1.5, 0)
		var E = _E()
		if E:
			E.apply("wind", v, e.R, 0.55, {"source": e.caster, "team": e.team, "damage": 6, "impulse": 0.01})
		if randf() < 0.5:
			S.sfx("whoosh", at, 0.5, 0.7)
		S.burst("leaves", Vector3(at.x + (randf() - 0.5) * e.R, at.y + 1.0, at.z + (randf() - 0.5) * e.R), {"dir": Vector3.UP, "scale": 1.2})
		S.burst("dust", at + Vector3(0, 0.3, 0), {"scale": 1.4})
	return t < e.dur


# ---------------------------------------------------------------------------------------------------------------------
# 陨石 the meteor
# ---------------------------------------------------------------------------------------------------------------------
func spawn_meteor(at: Vector3, c: Dictionary) -> Dictionary:
	var FALL := 1.2
	var d: Vector3 = c.dir
	d.y = 0.0
	if d.length_squared() < 1e-4:
		d = Vector3(0, 0, 1)
	d = d.normalized()
	var from := Vector3(at.x - d.x * 34.0, at.y + 82.0, at.z - d.z * 34.0)
	var root := Node3D.new()
	root.name = "spell_meteor"
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 9
	sm.rings = 5
	mi.mesh = sm
	mi.material_override = _meteor()
	mi.scale = Vector3.ONE * 1.8
	root.add_child(mi)
	var halo := MeshInstance3D.new()
	halo.mesh = sm
	halo.material_override = _fresnel_mat(Color("ff7a2a"), 0.55, 1.6)
	halo.scale = Vector3.ONE * 5.5
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	root.position = from
	_parent().add_child(root)
	var fx = G.sys("fx")
	var trail = fx.trail({"color": Color("ffd080"), "color2": Color("ff3a10"), "width": 3.2, "life": 0.8, "intensity": 2.6, "pos": from}) if fx and fx.has_method("trail") else null
	var em = fx.emitter("smoke", {"pos": from, "scale": 2.2}) if fx and fx.has_method("emitter") else null
	var em2 = fx.emitter("meteor_trail", {"pos": from, "scale": 1.8}) if fx and fx.has_method("emitter") else null
	S.sigil(at, {"color": Color("ff6a2a"), "radius": 9.0, "dur": FALL + 0.2, "spin": 2.5})
	S.ring(at, {"color": Color("ff6a2a"), "radius": 9.0, "dur": FALL, "intensity": 1.5})
	S.sfx("cast_earth", c.origin)
	S.sfx("cast_fire_2", at, 0.7, 0.6)
	var e := {"kind": "meteor", "t": 0.0, "fall": FALL, "from": from, "at": at, "node": root, "rock": mi, "trail": trail, "em": em,
		"em2": em2, "puff": 0.0, "team": c.team, "caster": c.caster, "power": c.power, "done": false}
	_add(e)
	return {"meteor": e}


func _tick_meteor(e: Dictionary, dt: float) -> bool:
	e.t += dt
	var k := clampf(e.t / e.fall, 0.0, 1.0)
	var p: Vector3 = e.from.lerp(e.at, k * k * (0.4 + 0.6 * k))
	if not is_instance_valid(e.node):
		return false
	e.node.position = p
	e.rock.rotation.x += dt * 3.0
	e.rock.rotation.z += dt * 2.0
	if e.trail != null and e.trail.has_method("push"):
		e.trail.push(p)
	if e.em != null:
		e.em.pos = p
	if e.em2 != null:
		e.em2.pos = p
	e.puff -= dt
	if e.puff <= 0.0:
		e.puff = 0.06
		S.burst("embers", p, {"scale": 1.4})
	if k >= 1.0 and not e.done:
		e.done = true
		_meteor_impact(e)
		return false
	return true


func _meteor_impact(e: Dictionary) -> void:
	var at: Vector3 = e.at
	var x := at.x
	var z := at.z
	var v := at + Vector3(0, 1, 0)
	var team: String = e.team
	var caster = e.caster
	var power: float = e.power
	var E = _E()
	if E:
		E.apply("earth", v, 9.0, 2.0 * power, {"source": caster, "team": team, "damage": Book.damage_of("earth", "big"), "heavy": true})
		E.apply("fire", v, 7.0, 1.2 * power, {"source": caster, "team": team, "damage": 0})
		for r in E.query_all(at, 7.0):
			if (r.material == "stone" or r.material == "crystal") and r.kind != "creature" and r.has_on("shatter"):
				r.call_on("shatter", {"source": caster, "team": team})
		E.push(at, 12.0, 24.0 * power, 0.75, team)
	var res = E.deform(x, z, 9.0, -4.0, {"rim": 0.28}) if E else {}
	S.burst("explosion_big", v, {"color": Book.color("fire"), "scale": 1.35, "power": 3.0})
	S.flourish("fall", at, Vector3.UP, 10.2, 1.14)
	S.burst("crater", at, {"scale": 1.0})
	S.burst("shatter_rock", v, {"scale": 2.0})
	S.ring(at, {"color": Color("ffa040"), "radius": 16.0, "dur": 1.1, "intensity": 2.6})
	S.flash(v, Color("ff7a2a"), 420.0, 0.6, 60.0)
	S.sky_flash(Color("ffa060"), 0.25)
	S.sfx("explosion_large", at, 1.3)
	S.sfx("rock_crumble", at)
	S.shake(1.0, at)
	S.hitstop(0.09)
	debris(Vector3(x, _gy(x, z) + 1.0, z), 8, 0.7, _meteor())
	if _water(x, z):
		if S.fusions:
			S.fusions.tidal(at, team, caster, power)
	else:
		S.after(0.35, _meteor_lava.bind(x, z, team, caster, power))
	S.after(0.25, _meteor_fires.bind(x, z))
	G.emit("spell:meteor", {"pos": at, "crater": res is Dictionary and not res.is_empty(), "team": team})


func _meteor_lava(x: float, z: float, team: String, caster, power: float) -> void:
	var E = _E()
	if E and not _water(x, z):
		E.add_field("lava", Vector3(x, _gy(x, z), z), 4.2, {"team": team, "source": caster, "life": 12.0, "power": power})


func _meteor_fires(x: float, z: float) -> void:
	var E = _E()
	if E == null:
		return
	for i in 10:
		var a := randf() * TAU
		var d := 6.0 + randf() * 4.0
		var px := x + cos(a) * d
		var pz := z + sin(a) * d
		E.ignite_ground(Vector3(px, _gy(px, pz), pz), 1.6, 1.1)


# ---------------------------------------------------------------------------------------------------------------------
# 光球 the light orb (天照 small)
# ---------------------------------------------------------------------------------------------------------------------
func spawn_light_orb(at: Vector3, _c: Dictionary) -> Dictionary:
	var pos := Vector3(at.x, at.y + 2.1, at.z)
	var root := Node3D.new()
	root.name = "spell_light_orb"
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	var orb := MeshInstance3D.new()
	sm.radial_segments = 16
	sm.rings = 10
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ffe2a0")
	mat.emission_enabled = true
	mat.emission = Color("ffc04a")
	mat.emission_energy_multiplier = 1.5
	orb.material_override = mat
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo := MeshInstance3D.new()
	halo.mesh = sm
	halo.material_override = _fresnel_mat(Color("ffb850"), 0.35, 1.0)
	halo.scale = Vector3.ONE * 2.95
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.add_child(halo)
	# The light persists for ten seconds. Bind the two rings and the cut
	# sunstone to it, so the whole lantern follows the bob and fade.
	if _compass == null:
		_compass = preload("res://systems/fx/spell_lines.gd").new().bake("lantern")
		_compass_mat = ShaderMaterial.new()
		_compass_mat.shader = preload("res://systems/fx/spellwork.gdshader")
	var dial := MeshInstance3D.new()
	dial.mesh = _compass
	dial.material_override = _compass_mat
	dial.layers = 1 << 19
	dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MvDrawParam.put(dial, "ink", Color("ff940f").srgb_to_linear())
	MvDrawParam.put(dial, "foil", Color("ffe589").srgb_to_linear())
	MvDrawParam.put(dial, "beat", Vector4(0.2, 0.95, 0, 1))
	orb.add_child(dial)
	root.add_child(orb)
	root.position = pos
	_parent().add_child(root)
	var E = _E()
	var light = E.add_light({"pos": pos, "radius": 13.0, "intensity": 1.0, "duration": 10.0, "show": true, "color": Color("ffc870")}) if E else null
	var fx = G.sys("fx")
	var em = fx.emitter("motes", {"pos": pos, "color": Book.color("sun"), "scale": 0.8}) if fx and fx.has_method("emitter") else null
	var e := {"kind": "lightorb", "t": 0.0, "node": root, "orb": orb, "mat": mat, "base": pos.y, "pos": pos, "light": light, "em": em}
	_add(e)
	return e


func _tick_orb(e: Dictionary, dt: float) -> bool:
	e.t += dt
	var t: float = e.t
	if not is_instance_valid(e.node):
		return false
	var p: Vector3 = e.pos
	p.y = e.base + sin(t * 1.6) * 0.18
	e.pos = p
	e.node.position = p
	var k := clampf(t / 0.3, 0.0, 1.0) * clampf(10.0 - t, 0.0, 1.0)
	e.orb.scale = Vector3.ONE * maxf(0.001, (0.265 + sin(t * 7.0) * 0.015) * k)
	e.orb.rotation = Vector3(0.29, t * 1.24, sin(t*1.52)*0.19)
	e.mat.emission_energy_multiplier = 1.5 * k
	if e.light != null:
		e.light.pos = p
	if e.em != null:
		e.em.pos = p
	return t < 10.0


# ---------------------------------------------------------------------------------------------------------------------
# 月 the time bubble
# ---------------------------------------------------------------------------------------------------------------------
func spawn_bubble(at: Vector3, c: Dictionary) -> Dictionary:
	var R := 10.0
	var DUR := 8.0
	var bubble := {"pos": at, "radius": R, "scale": 0.25, "team": c.team, "caster": c.caster, "t": 0.0}
	S.time_bubbles.append(bubble)
	var root := Node3D.new()
	root.name = "spell_time_bubble"
	root.position = at
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 1.0
	sm.is_hemisphere = true
	sm.radial_segments = 48
	sm.rings = 16
	dome.mesh = sm
	var dmat := _fresnel_mat(Color("b9a8ff"), 0.6, 1.0, true)
	dome.material_override = dmat
	dome.scale = Vector3.ONE * 0.01
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dome)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.albedo_color = Color(0.85, 0.8, 1.0, 1.0)
	var rings := Node3D.new()
	var r1 := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.985
	tm.outer_radius = 1.0
	tm.rings = 64
	tm.ring_segments = 4
	r1.mesh = tm
	r1.material_override = ring_mat
	r1.scale = Vector3(R, 4.0, R)
	r1.position.y = 0.15
	var r2 := MeshInstance3D.new()
	r2.mesh = tm
	r2.material_override = ring_mat
	r2.scale = Vector3(R * 0.62, 3.0, R * 0.62)
	r2.position.y = 4.5
	rings.add_child(r1)
	rings.add_child(r2)
	root.add_child(rings)
	_parent().add_child(root)
	S.sigil(at, {"color": Book.color("moon"), "radius": R, "dur": DUR, "spin": 0.3})
	S.flourish("orrery", at, Vector3.UP, R, 2.6)
	S.burst("magic_circle", at, {"color": Book.color("moon"), "scale": 1.5})
	S.sfx("cast_moon", at)
	S.sfx("bell_small", at, 0.6, 0.6)
	var e := {"kind": "bubble", "t": 0.0, "dur": DUR, "R": R, "bubble": bubble, "node": root, "dome": dome, "dmat": dmat, "rings": rings,
		"r2": r2, "ring_mat": ring_mat, "mote_t": 0.0, "at": at}
	_add(e)
	return {"bubble": e, "stop": func(): e.t = maxf(e.t, e.dur - 0.6)}


func _tick_bubble(e: Dictionary, dt: float) -> bool:
	e.t += dt
	var t: float = e.t
	e.bubble.t = t
	if not is_instance_valid(e.node):
		return false
	var fade := clampf((e.dur - t) / 0.6, 0.0, 1.0)
	var k := _ease_out_back(clampf(t / 0.5, 0.0, 1.0)) * fade
	e.dome.scale = Vector3.ONE * maxf(0.01, e.R * k)
	(e.dmat as ShaderMaterial).set_shader_parameter("alpha", 0.5 * fade)
	e.rings.rotation.y += dt * 0.25
	e.r2.rotation.y -= dt * 0.8
	e.r2.position.y = 4.5 + sin(t * 0.8) * 0.5
	e.ring_mat.albedo_color.a = 0.9 * fade
	e.mote_t -= dt
	if e.mote_t <= 0.0 and t < e.dur - 0.6:
		e.mote_t = 0.45
		var a := randf() * TAU
		var rr: float = sqrt(randf()) * e.R * 0.8
		S.burst("purify", Vector3(e.at.x + cos(a) * rr, e.at.y + 0.6 + randf() * e.R * 0.45, e.at.z + sin(a) * rr),
			{"color": Book.color("moon"), "scale": 0.6})
	return t < e.dur


# ---------------------------------------------------------------------------------------------------------------------
# looks
# ---------------------------------------------------------------------------------------------------------------------
func _rock() -> StandardMaterial3D:
	if _rock_mat == null:
		_rock_mat = StandardMaterial3D.new()
		_rock_mat.vertex_color_use_as_albedo = true
		_rock_mat.roughness = 0.95
	return _rock_mat


func _ice() -> StandardMaterial3D:
	if _ice_mat == null:
		_ice_mat = StandardMaterial3D.new()
		_ice_mat.albedo_color = Color(0.86, 0.95, 1.0, 0.86)
		_ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ice_mat.emission_enabled = true
		_ice_mat.emission = Color("3c7fa6")
		_ice_mat.emission_energy_multiplier = 0.35
		_ice_mat.roughness = 0.25
		_ice_mat.rim_enabled = true
		_ice_mat.rim = 0.6
	return _ice_mat


func _meteor() -> StandardMaterial3D:
	if _meteor_mat == null:
		_meteor_mat = StandardMaterial3D.new()
		_meteor_mat.albedo_color = Color("3a2a22")
		_meteor_mat.roughness = 1.0
		_meteor_mat.emission_enabled = true
		_meteor_mat.emission = Color("ff5a1a")
		_meteor_mat.emission_energy_multiplier = 0.9
	return _meteor_mat


## a faceted rock column, unit radius and height (base at y 0), flaring into a rubble skirt at the foot
func _column_mesh() -> ArrayMesh:
	var N := 9
	var levels := [[0.0, 1.42], [0.06, 1.12], [0.22, 1.0], [0.45, 0.95], [0.7, 0.9], [0.92, 0.84], [1.0, 0.66]]
	var a0 := randf() * TAU
	var rings: Array = []
	for lv in levels:
		var ring := []
		for i in N:
			var a := a0 + float(i) / N * TAU + (randf() - 0.5) * 0.25
			var rr: float = lv[1] * (0.9 + randf() * 0.18)
			ring.append(Vector3(cos(a) * rr, lv[0] + (randf() - 0.5) * 0.02, sin(a) * rr))
		rings.append(ring)
	var lo := Color("5e4a36")
	var hi := Color("b89a76")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for j in rings.size() - 1:
		var A: Array = rings[j]
		var B: Array = rings[j + 1]
		for i in N:
			var i2 := (i + 1) % N
			var col := lo.lerp(hi, clampf(float(levels[j][0]) * 1.1 + 0.1, 0.0, 1.0)).darkened(randf() * 0.18)
			st.set_color(col)
			# Godot front faces wind clockwise when viewed from outside.
			st.add_vertex(A[i])
			st.add_vertex(B[i2])
			st.add_vertex(B[i])
			st.add_vertex(A[i])
			st.add_vertex(A[i2])
			st.add_vertex(B[i2])
	var top: Array = rings[rings.size() - 1]
	var c := Vector3(0, 1.04, 0)
	for i in N:
		st.set_color(hi.darkened(randf() * 0.12))
		st.add_vertex(c)
		st.add_vertex(top[i])
		st.add_vertex(top[(i + 1) % N])
	st.generate_normals()
	return st.commit()


## an open cone for the funnel: radius .18 at the foot → 1 at the top, unit height, uv.y up the funnel
func _funnel_mesh() -> ArrayMesh:
	var N := 32
	var M := 18
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in M:
		var y0 := float(j) / M
		var y1 := float(j + 1) / M
		var r0 := 0.18 + 0.82 * pow(y0, 0.8)
		var r1 := 0.18 + 0.82 * pow(y1, 0.8)
		for i in N:
			var u0 := float(i) / N
			var u1 := float(i + 1) / N
			var a0 := u0 * TAU
			var a1 := u1 * TAU
			var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p10 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p01 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			st.set_uv(Vector2(u0, y0)); st.set_normal(Vector3(cos(a0), 0, sin(a0))); st.add_vertex(p00)
			st.set_uv(Vector2(u1, y1)); st.set_normal(Vector3(cos(a1), 0, sin(a1))); st.add_vertex(p11)
			st.set_uv(Vector2(u1, y0)); st.set_normal(Vector3(cos(a1), 0, sin(a1))); st.add_vertex(p10)
			st.set_uv(Vector2(u0, y0)); st.set_normal(Vector3(cos(a0), 0, sin(a0))); st.add_vertex(p00)
			st.set_uv(Vector2(u0, y1)); st.set_normal(Vector3(cos(a0), 0, sin(a0))); st.add_vertex(p01)
			st.set_uv(Vector2(u1, y1)); st.set_normal(Vector3(cos(a1), 0, sin(a1))); st.add_vertex(p11)
	return st.commit()


func _funnel_mat(c: Color, alpha: float, scroll: Vector2, rep: Vector2) -> ShaderMaterial:
	if _funnel == null:
		_funnel = Shader.new()
		_funnel.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.6, 0.9, 0.75, 1.0);
uniform float alpha = 0.5;
uniform float boost = 1.0;
uniform vec2 scroll = vec2(0.2, -0.9);
uniform vec2 rep = vec2(3.0, 2.0);
void vertex() {
	float h = UV.y;
	float phase = TIME * 1.65 + h * 13.0;
	VERTEX.xz *= 1.0 + 0.075 * sin(h * 27.0 - TIME * 5.0);
	VERTEX.xz += vec2(cos(phase), sin(phase)) * 0.10 * smoothstep(0.0, 0.19, h);
}
void fragment() {
	vec2 uv = UV * rep + scroll * TIME;
	float s = 0.5 + 0.5 * sin((uv.x + uv.y * 0.35) * 6.2831853);
	s = smoothstep(0.3, 1.0, s) * (0.75 + 0.25 * sin(uv.y * 17.0 + uv.x * 3.0));
	float f = 1.0 - abs(dot(NORMAL, VIEW));
	float edge = smoothstep(0.0, 0.032, UV.y) * (1.0 - smoothstep(0.68, 1.0, UV.y));
	float turn = UV.x * 2.0 - UV.y * 14.0 + TIME * 1.16;
	float helix = 1.0 - smoothstep(0.014, 0.064, abs(fract(turn) - 0.5));
	float stripe = helix * (0.52 + 0.48 * sin(TIME * 2.0 + 29.0 * UV.y));
	ALBEDO = mix(tint.rgb * (0.55 + s), tint.rgb + vec3(0.28), stripe) * boost;
	ALPHA = clamp(alpha * (s * (0.3 + f) + 1.3 * stripe) * edge, 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _funnel
	m.set_shader_parameter("tint", c)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("scroll", scroll)
	m.set_shader_parameter("rep", rep)
	return m


## a soft fresnel shell (halos, the time bubble: rings = slow latitude bands)
func _fresnel_mat(c: Color, alpha: float, energy := 1.0, rings := false) -> ShaderMaterial:
	if _fresnel == null:
		_fresnel = Shader.new()
		_fresnel.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha = 0.5;
uniform float energy = 1.0;
uniform float rings = 0.0;
void fragment() {
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.2);
	float band = mix(1.0, 0.6 + 0.4 * sin(UV.y * 70.0 - TIME * 1.5), rings);
	ALBEDO = tint.rgb * energy * (0.3 + 1.5 * f) * band;
	ALPHA = clamp(alpha * (0.1 + f), 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _fresnel
	m.set_shader_parameter("tint", c)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("rings", 1.0 if rings else 0.0)
	return m


static func _ease_out_back(x: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)


static func _ease_in_out_cubic(x: float) -> float:
	return 4.0 * x * x * x if x < 0.5 else 1.0 - pow(-2.0 * x + 2.0, 3.0) / 2.0


static func ease_out_cubic(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)
