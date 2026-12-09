extends RefCounted
## 术 arts (web src/spells/arts.js): 月 moon grab / hold / hurl (4 mana/s while held; a hurled thing hits for
## clamp(10 + mass × .7, 14, 70) × clamp(speed / 25, .6, 1.4)), 式神 two paper cranes (30 s; each darts at the nearest foe
## within 18 m every 1.4 s: sun r 1.3, 10 dmg), 金冠 kinkan (the gauge ultimate: a 14 m pillar of light after .9 s, sun
## 3p 140 dmg, then three 30 dmg pulses .5 s apart), and the guard (she raises it through player.play_action; combat
## blocks / reflects foe bolts and beams — here only spell projectiles of another team: reflect within .25 s, else block).

const Book := preload("res://systems/spells/book.gd")
const PERFECT := 0.25
const HURL_SPEED := 34.0

var S
var guard = null                     # {t, alive} while she guards
var hold = null                      # {body | foe, t, tether, em}
var thrown: Array = []
var cranes = null                    # {list, t, life, power, team}
var kinkans: Array = []
var _crane_mesh: ArrayMesh
var _crane_mat: StandardMaterial3D
var _sphere := SphereShape3D.new()
var _sq := PhysicsShapeQueryParameters3D.new()
var _q: Array = []


func _init(spells) -> void:
	S = spells


func _P():
	return G.sys("player")


func _E():
	return G.sys("elements")


func _fwd() -> Vector3:
	var a = S.aim
	var d: Vector3 = a.dir if a.get("dir") is Vector3 else Vector3.ZERO
	d.y = 0.0
	if d.length_squared() < 1e-4:
		var P = _P()
		var yaw: float = P.yaw if P else 0.0
		d = Vector3(sin(yaw), 0, cos(yaw))
	return d.normalized()


func _ppos() -> Vector3:
	var P = _P()
	return P.pos if P else Vector3.ZERO


# ---------------------------------------------------------------------------------------------------------------------
# guard
# ---------------------------------------------------------------------------------------------------------------------
func start_guard(c: Dictionary) -> Dictionary:
	if guard != null and guard.alive:
		return guard
	guard = {"t": 0.0, "alive": true, "caster": c.caster}
	var P = _P()
	if P and c.caster is String and c.caster == "player":
		P.play_action("guard")
		S.burst("hit_sun", P.pos + Vector3(0, 1.0, 0) + _fwd() * 0.35, {"scale": 1.1})
		S.sfx("buff_defense", P.pos, 0.7)
	guard.stop = stop_guard
	return guard


func stop_guard(_g = null) -> void:
	if guard == null or not guard.alive:
		return
	guard.alive = false
	var P = _P()
	if P:
		P.play_action("guard_end")
	guard = null


func _guard_center() -> Vector3:
	return _ppos() + Vector3(0, 1.6 * 0.6, 0) + _fwd() * 0.35


## a spell projectile p moving a → b: does her raised guard stop it? true when handled
func guard_check(p, a: Vector3, b: Vector3) -> bool:
	if guard == null or not guard.alive or p.team == "player":
		return false
	var c := _guard_center()
	var R: float = 1.45 + p.radius
	if S.proj.seg_seg(a, b, c, c) > R * R:
		return false
	var f := _fwd()
	if (a - c).dot(f) < -0.2:
		return false
	if guard.t < PERFECT:
		_reflect(p, c, f)
	else:
		_block(p, c, f)
	return true


func _reflect(p, c: Vector3, f: Vector3) -> void:
	var P = _P()
	if P:
		P.play_action("guard_hit", {"face_aim": false})
		P.play_action("guard")
	var owner = p.owner
	p.team = "player"
	p.owner = "player"
	p.reflected = true
	p.power *= 1.25
	p.age = 0.0
	p.life = maxf(p.life, 2.5)
	p.pos = c + f * 1.6
	var sp := maxf(p.vel.length(), 24.0) * 1.2
	var tp = S.proj.target_point(owner)
	if tp != null:
		p.vel = (tp - p.pos).normalized() * sp
		p.target = owner
		p.turn = maxf(p.turn, 2.5)
		p.gravity = 0.0
	else:
		p.vel = f * sp
	p.speed = sp
	S.burst("clash", p.pos, {"color": Book.color("guard"), "color2": p.color, "scale": 1.2})
	S.ring(p.pos, {"color": Book.color("guard"), "radius": 2.4, "dur": 0.35})
	S.flash(p.pos, Book.color("guard"), 120.0, 0.2, 14.0)
	S.text(p.pos, G.t("spells.msg.perfect"), {"kind": "call", "color": Color("ffe6a6"), "dur": 0.9})
	S.sfx("bell_small", p.pos, 1.0, 1.4)
	S.sfx("hit_sun", p.pos)
	S.hitstop(0.09)
	S.shake(0.25, p.pos)
	S.add_gauge(0.08, "player")
	G.emit("spell:clash", {"pos": p.pos, "a": "guard", "b": p.el, "result": "reflect", "defender": "player", "attacker": owner})


func _block(p, c: Vector3, f: Vector3) -> void:
	var P = _P()
	var heavy: bool = p.damage * p.power >= 22.0
	if P:
		P.play_action("guard_break" if heavy else "guard_hit", {"face_aim": false})
		P.play_action("guard")
	var v := c + f * 1.2
	S.burst("hit_" + (p.el if p.el != "" else "sun"), v, {"dir": f, "scale": 1.0})
	S.burst("hit_sun", v, {"dir": f, "scale": 0.8})
	S.sfx("hit_heavy", v, 0.6)
	if P:
		P.take_damage(p.damage * p.power, {"element": p.el, "from": p.owner, "source": p.owner})
	S.shake(0.1, v)
	G.emit("spell:clash", {"pos": v, "a": "guard", "b": p.el, "result": "block"})
	S.proj.release(p, "blocked")


# ---------------------------------------------------------------------------------------------------------------------
# 月 grab / hold / hurl
# ---------------------------------------------------------------------------------------------------------------------
func holds_for(caster) -> bool:
	return hold != null and hold.caster == caster


var holding:
	get:
		if hold == null:
			return null
		return hold.body if hold.body != null else hold.foe


func _grabbable(b) -> bool:
	return b is RigidBody3D and is_instance_valid(b) and not b.freeze and b.mass < 450.0 and (b.collision_layer & 4) == 0 \
		and not b.has_meta("held")


func _nearest_body(at: Vector3, r: float):
	var vp = G.world_root if G.world_root else S
	if vp == null or not vp.is_inside_tree():
		return null
	var space: PhysicsDirectSpaceState3D = vp.get_world_3d().direct_space_state
	_sphere.radius = r
	_sq.shape = _sphere
	_sq.transform = Transform3D(Basis(), at)
	_sq.collision_mask = 0xFFFFFFFF
	var best = null
	var bd := INF
	for h in space.intersect_shape(_sq, 24):
		var b = h.collider
		if not _grabbable(b):
			continue
		var d: float = b.global_position.distance_to(at)
		if d < bd:
			bd = d
			best = b
	return best


func grab(c: Dictionary) -> Dictionary:
	if hold != null and hold.caster == c.caster:
		hurl(c)
		return {"hurled": true}
	var body = null
	var foe = null
	var t = c.get("target")
	if t is RigidBody3D and _grabbable(t):
		body = t
	if body == null and t is Object and is_instance_valid(t) and t.get("pos") is Vector3 and not (t is RigidBody3D):
		var fr := float(t.get("radius")) if t.get("radius") != null else 1.0
		var boss = t.get("boss")
		if fr < 0.75 and not (boss == true) and str(t.get("team")) != c.team and not t.get("dead"):
			foe = t
	if body == null and foe == null:
		var at: Vector3 = c.point if c.get("point") is Vector3 else c.origin + c.dir * 6.0
		body = _nearest_body(at, 2.6)
	if body == null and foe == null:
		S.burst("hit_moon", c.point if c.get("point") is Vector3 else c.origin, {"scale": 0.6})
		return {"failed": true}
	var thing_pos: Vector3 = body.global_position if body else foe.pos
	hold = {"body": body, "foe": foe, "caster": c.caster, "team": c.team, "t": 0.0, "tether": null, "em": null,
		"rad": _body_radius(body) if body else 0.5}
	if body:
		body.set_meta("held", true)
		body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		body.freeze = true
	if foe:
		foe.set("held", true)
		if foe.has_method("stun"):
			foe.stun(1.0)
	var fx = G.sys("fx")
	if fx:
		if fx.has_method("beam"):
			hold.tether = fx.beam({"from": c.origin, "to": thing_pos, "color": Book.color("moon"), "width": 0.16, "intensity": 0.8})
		if fx.has_method("emitter"):
			hold.em = fx.emitter("motes", {"pos": thing_pos, "color": Book.color("moon"), "scale": 0.8})
	S.burst("hit_moon", thing_pos, {"scale": 1.2})
	S.sfx("cast_moon", thing_pos)
	return {"grabbed": body if body else foe, "stop": drop}


func _hold_point() -> Vector3:
	var big: float = minf(1.5, hold.rad) if hold.body else 0.5
	return _ppos() + Vector3(0, 1.7 + big * 0.5 + sin(hold.t * 2.4) * 0.12, 0) + _fwd() * (2.3 + big)


func _body_radius(b: Node3D) -> float:
	for ch in b.get_children():
		if ch is CollisionShape3D and ch.shape:
			var aabb: AABB = ch.shape.get_debug_mesh().get_aabb() if ch.shape.has_method("get_debug_mesh") else AABB()
			return maxf(0.3, aabb.size.length() * 0.35)
	return 0.5


func _update_hold(dt: float) -> void:
	if hold == null:
		return
	hold.t += dt
	var P = _P()
	var gone: bool = (hold.body != null and not is_instance_valid(hold.body)) or (hold.foe != null and (not is_instance_valid(hold.foe) or hold.foe.get("dead") == true))
	if gone or P == null or P.dead:
		drop()
		return
	if not P.spend_mana(float(Book.BOOK.moon.small.per_sec) * dt):
		S.toast("noMana")
		drop()
		return
	var tp := _hold_point()
	var thing_pos: Vector3
	if hold.body:
		var b: RigidBody3D = hold.body
		b.global_position = b.global_position.lerp(tp, clampf(dt * 12.0, 0.0, 1.0))
		thing_pos = b.global_position
	else:
		var f = hold.foe
		var np: Vector3 = (f.pos as Vector3).lerp(tp, clampf(dt * 8.0, 0.0, 1.0))
		if f.has_method("set_pos"):
			f.set_pos(np)
		else:
			f.set("pos", np)
		if f.has_method("stun"):
			f.stun(0.3)
		thing_pos = np
	if hold.tether != null and hold.tether.has_method("set_ends"):
		hold.tether.set_ends(S.hand_pos(), thing_pos)
	if hold.em != null:
		hold.em.pos = thing_pos


func _release_hold() -> Dictionary:
	var h: Dictionary = hold
	if h.body and is_instance_valid(h.body):
		h.body.remove_meta("held")
		h.body.freeze = false
	if h.foe and is_instance_valid(h.foe):
		h.foe.set("held", false)
	if h.tether != null and h.tether.has_method("remove"):
		h.tether.remove()
	if h.em != null and h.em.has_method("remove"):
		h.em.remove()
	hold = null
	return h


func drop() -> void:
	if hold == null:
		return
	var h := _release_hold()
	if h.body and is_instance_valid(h.body):
		h.body.linear_velocity = Vector3(0, -1, 0)
		S.burst("hit_moon", h.body.global_position, {"scale": 0.6})


func hurl(c: Dictionary) -> void:
	if hold == null:
		return
	var h := _release_hold()
	var thing = h.body if h.body else h.foe
	if thing == null or not is_instance_valid(thing):
		return
	var tp: Vector3 = thing.global_position if h.body else thing.pos
	var d: Vector3 = (c.point - tp) if c.get("point") is Vector3 else c.dir
	if d.length_squared() < 1.0:
		d = c.dir
	d = d.normalized()
	if h.body:
		var b: RigidBody3D = h.body
		b.linear_velocity = d * HURL_SPEED + Vector3(0, 2, 0)
		# a hurled thing tumbles end over end (spin across the throw) and sweeps its path while fast (34 m/s is
		# .57 m a physics tick: without continuous collision it could pass through a thin wall or a foe's shield)
		var side := d.cross(Vector3.UP)
		b.angular_velocity = (side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT) * -6.0 + d * 1.5
		b.continuous_cd = true
		b.sleeping = false
	else:
		if thing.get("vel") is Vector3:
			thing.set("vel", d * HURL_SPEED * 0.6)
	var fx = G.sys("fx")
	var trail = fx.trail({"color": Book.color("moon"), "color2": Color("6a5acd"), "width": 0.6, "life": 0.35, "pos": tp}) if fx and fx.has_method("trail") else null
	thrown.append({"thing": thing, "body": h.body != null, "team": h.team, "caster": h.caster, "t": 0.0, "hit": {}, "trail": trail,
		"rad": h.rad + 0.7})
	S.burst("hit_moon", tp, {"dir": d, "scale": 1.4})
	S.sfx("whoosh", tp, 0.9)
	S.shake(0.12, tp)


func _update_thrown(dt: float) -> void:
	var E = _E()
	for i in range(thrown.size() - 1, -1, -1):
		var th: Dictionary = thrown[i]
		th.t += dt
		var b = th.thing
		if b == null or not is_instance_valid(b) or th.t > 2.5:
			if th.trail != null and th.trail.has_method("stop"):
				th.trail.stop()
			if th.body and b != null and is_instance_valid(b) and b is RigidBody3D:
				(b as RigidBody3D).continuous_cd = false
			thrown.remove_at(i)
			continue
		var bp: Vector3 = b.global_position if th.body else b.pos
		if th.trail != null and th.trail.has_method("push"):
			th.trail.push(bp)
		var vel: Vector3 = b.linear_velocity if th.body else (b.get("vel") if b.get("vel") is Vector3 else Vector3.ZERO)
		var sp := vel.length()
		if sp < 4.0 or E == null:
			continue
		var mass: float = b.mass if th.body else 20.0
		var rad: float = th.rad
		for r in E.query_all(bp, rad + 1.5, _q):
			if not S.proj.hostile(r, th.team) or th.hit.has(r) or (not th.body and r.foe == b):
				continue
			if Vector3(r.pos.x, r.cy(), r.pos.z).distance_to(bp) > rad + r.radius:
				continue
			th.hit[r] = true
			var dmg := roundf(clampf(10.0 + mass * 0.7, 14.0, 70.0) * clampf(sp / 25.0, 0.6, 1.4))
			if th.body and r.get("foe") is Object:
				# it strikes the foe and rebounds (momentum shared: a light crate bounces back off a heavy foe)
				var fo = r.foe
				var fm := 80.0
				var ph = G.sys("physics")
				if ph and fo.get("radius") != null and fo.get("height") != null:
					fm = ph.foe_mass(float(fo.radius), float(fo.height))
				var nrm: Vector3 = vel.normalized()
				var vn := vel.dot(nrm)
				var e := 0.3
				var after := vn * (mass - e * fm) / (mass + fm)
				(b as RigidBody3D).linear_velocity = vel + nrm * (after - vn) + Vector3(0, 2.0, 0)
			E.apply("moon", bp, rad + 0.4, 1.0, {"source": th.caster, "team": th.team, "damage": dmg, "heavy": true, "no_ground": true,
				"spell": "moon", "kind": "spell"})
			S.burst("hit_moon", bp, {"scale": 1.3})
			S.sfx("hit_heavy", bp)
			S.shake(0.2, bp)
			S.hitstop(0.05)


# ---------------------------------------------------------------------------------------------------------------------
# 式神 paper cranes
# ---------------------------------------------------------------------------------------------------------------------
func summon(c: Dictionary) -> Dictionary:
	if cranes != null:
		dismiss()
	var list: Array = []
	var cp := _ppos()
	var parent: Node = G.world_root if G.world_root else S
	for i in 2:
		var root := Node3D.new()
		root.name = "shikigami_crane"
		var body := MeshInstance3D.new()
		body.mesh = _crane()
		body.material_override = _crane_material()
		root.add_child(body)
		var wl := MeshInstance3D.new()
		wl.mesh = _wing_mesh()
		wl.material_override = _crane_material()
		var wr := MeshInstance3D.new()
		wr.mesh = wl.mesh
		wr.material_override = _crane_material()
		wr.scale = Vector3(-1, 1, 1)
		root.add_child(wl)
		root.add_child(wr)
		root.scale = Vector3.ONE * 1.6
		root.position = cp + Vector3(0, 1.8, 0)
		parent.add_child(root)
		var fx = G.sys("fx")
		var tr = fx.trail({"color": Color("fff6dd"), "color2": Color("ffc860"), "width": 0.12, "life": 0.3, "pos": root.position}) if fx and fx.has_method("trail") else null
		list.append({"node": root, "wl": wl, "wr": wr, "i": i, "state": "orbit", "t": 0.0, "cd": 0.6 + i * 0.6, "target": null,
			"from": Vector3.ZERO, "to": Vector3.ZERO, "vel": Vector3.ZERO, "trail": tr})
		S.burst("summon", root.position, {"color": Color("fff3d6"), "scale": 0.7})
	cranes = {"list": list, "caster": c.caster, "team": c.team, "t": 0.0, "life": 30.0, "power": c.power}
	S.burst("feathers", cp + Vector3(0, 1.6, 0), {"color": Color.WHITE, "scale": 1.0})
	S.sfx("paper", cp)
	S.sfx("wing_flap", cp)
	return {"cranes": cranes, "stop": dismiss}


func dismiss() -> void:
	if cranes == null:
		return
	for k in cranes.list:
		if is_instance_valid(k.node):
			S.burst("summon", k.node.position, {"color": Color("fff3d6"), "scale": 0.6})
			k.node.queue_free()
		if k.trail != null and k.trail.has_method("stop"):
			k.trail.stop()
	cranes = null


func _seek(team: String):
	var cp := _ppos()
	var cb = G.sys("combat")
	if cb and cb.has_method("nearest"):
		var f = cb.nearest(cp, 18.0, func(e): return e != null and not e.dead and str(e.get("team")) != team)
		if f != null:
			return f
	var E = _E()
	if E:
		return E.nearest(cp, 18.0, func(r): return S.proj.hostile(r, team) and (r.living or r.kind == "creature"))
	return null


func _update_cranes(dt: float) -> void:
	if cranes == null:
		return
	cranes.t += dt
	var P = _P()
	if cranes.t > cranes.life or P == null or P.dead:
		dismiss()
		return
	var cp := _ppos()
	for k in cranes.list:
		var g: Node3D = k.node
		if not is_instance_valid(g):
			continue
		k.t += dt
		var flap := sin(k.t * (26.0 if k.state == "dart" else 12.0) + k.i) * 0.7
		k.wl.rotation.z = flap
		k.wr.rotation.z = -flap
		var v := Vector3.ZERO
		match k.state:
			"orbit":
				var a: float = cranes.t * 1.9 + k.i * PI
				v = Vector3(cp.x + cos(a) * 1.5, cp.y + 1.9 + sin(cranes.t * 2.6 + k.i) * 0.25, cp.z + sin(a) * 1.5)
				k.vel = v - g.position
				g.position = g.position.lerp(v, clampf(dt * 6.0, 0.0, 1.0))
				k.cd -= dt
				if k.cd <= 0.0:
					k.cd = 1.4
					var tgt = _seek(cranes.team)
					var tp = S.proj.target_point(tgt)
					if tp != null:
						k.target = tgt
						k.to = tp
						k.state = "dart"
						k.t = 0.0
						k.from = g.position
						S.sfx("wing_flap", g.position, 0.5)
			"dart":
				var tp = S.proj.target_point(k.target)
				if tp != null:
					k.to = tp
				var e := clampf(k.t / 0.32, 0.0, 1.0)
				v = k.from.lerp(k.to, 1.0 - pow(1.0 - e, 3.0))
				v.y += sin(e * PI) * 1.2
				k.vel = v - g.position
				g.position = v
				if e >= 1.0:
					var E = _E()
					if E:
						E.apply("sun", k.to, 1.3, 0.6 * cranes.power, {"source": cranes.caster, "team": cranes.team, "damage": 10, "no_ground": true,
							"spell": "shikigami", "kind": "spell"})
					S.burst("hit_sun", k.to, {"scale": 0.8})
					S.burst("feathers", k.to, {"color": Color.WHITE, "scale": 0.5})
					S.sfx("paper", k.to, 0.6, 1.3)
					k.state = "back"
					k.t = 0.0
					k.from = g.position
			_:
				var e := clampf(k.t / 0.45, 0.0, 1.0)
				var a: float = cranes.t * 1.9 + k.i * PI
				v = Vector3(cp.x + cos(a) * 1.5, cp.y + 1.9, cp.z + sin(a) * 1.5)
				k.vel = v - g.position
				g.position = k.from.lerp(v, 1.0 - pow(1.0 - e, 3.0))
				if e >= 1.0:
					k.state = "orbit"
		if k.vel.length_squared() > 1e-6:
			g.rotation.y = atan2(k.vel.x, k.vel.z)
			g.rotation.x = -clampf(k.vel.y * 2.0, -0.6, 0.6)
		if k.trail != null and k.trail.has_method("push"):
			k.trail.push(g.position)


func _crane_material() -> StandardMaterial3D:
	if _crane_mat == null:
		_crane_mat = StandardMaterial3D.new()
		_crane_mat.albedo_color = Color("fffaf0")
		_crane_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_crane_mat.emission_enabled = true
		_crane_mat.emission = Color("ffe9c0")
		_crane_mat.emission_energy_multiplier = 0.35
		_crane_mat.roughness = 0.9
	return _crane_mat


## the folded body: a slim diamond with a raised neck and tail (forward = +z)
func _crane() -> ArrayMesh:
	if _crane_mesh != null:
		return _crane_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var nose := Vector3(0, 0.12, 0.34)
	var tail := Vector3(0, 0.1, -0.3)
	var top := Vector3(0, 0.06, 0.0)
	var bl := Vector3(-0.05, -0.05, 0.0)
	var br := Vector3(0.05, -0.05, 0.0)
	for tri in [[nose, top, bl], [nose, br, top], [nose, bl, br], [tail, bl, top], [tail, top, br], [tail, br, bl]]:
		for p in tri:
			st.add_vertex(p)
	st.generate_normals()
	_crane_mesh = st.commit()
	return _crane_mesh


func _wing_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for p in [Vector3(0, 0.04, 0.1), Vector3(0.34, 0.06, -0.02), Vector3(0, 0.04, -0.08)]:
		st.add_vertex(p)
	st.generate_normals()
	return st.commit()


# ---------------------------------------------------------------------------------------------------------------------
# 金冠 kinkan
# ---------------------------------------------------------------------------------------------------------------------
func kinkan(c: Dictionary) -> Dictionary:
	var cp: Vector3 = c.caster_pos
	var center: Vector3 = c.point if c.get("point") is Vector3 and (c.point as Vector3).distance_to(cp) < 26.0 else cp + _fwd() * 8.0
	var W = G.sys("world")
	center.y = W.height_at(center.x, center.z) if W else center.y
	var R := 14.0
	var is_p: bool = c.caster is String and c.caster == "player"
	S.sigil(center, {"color": Book.color("kinkan"), "radius": R, "dur": 3.6, "spin": 0.8})
	S.ring(center, {"color": Book.color("kinkan"), "radius": R, "dur": 1.0, "intensity": 2.0})
	S.sfx("shrine_bell", center)
	S.sfx("koto_stinger", center, 0.8)
	var P = _P()
	if is_p and P:
		P.set_control(false)
		P.invulnerable(3.2)
	var k := {"t": 0.0, "center": center, "R": R, "team": c.team, "caster": c.caster, "power": c.power, "is_p": is_p, "hit_n": 0,
		"node": null, "outer": null, "inner": null, "beam": null, "released": false}
	kinkans.append(k)
	return {"center": center}


func _update_kinkan(dt: float) -> void:
	for i in range(kinkans.size() - 1, -1, -1):
		var k: Dictionary = kinkans[i]
		k.t += dt
		var center: Vector3 = k.center
		var R: float = k.R
		var E = _E()
		if k.t > 0.9 and k.node == null:
			_kinkan_open(k)
			var v := center + Vector3(0, 1, 0)
			if E:
				E.apply("sun", v, R, 3.0 * k.power, {"source": k.caster, "team": k.team, "damage": 140, "spell": "kinkan", "kind": "big"})
				E.push(center, R, 12.0, 0.9, k.team)
			S.burst("purify", v, {"scale": 4.0, "power": 3.0})
			S.burst("explosion_big", v, {"color": Book.color("sun"), "scale": 1.4, "power": 3.0})
			S.flash(v, Book.color("kinkan"), 500.0, 0.8, 70.0)
			S.sky_flash(Color("ffe2a0"), 0.4)
			S.sfx("explosion_large", center)
			S.sfx("learn_fanfare", center, 0.6)
			S.shake(1.0, center)
			S.hitstop(0.12)
			k.hit_n = 1
		if k.node != null:
			var life: float = k.t - 0.9
			var kk: float = (1.0 - pow(1.0 - clampf(life / 0.35, 0.0, 1.0), 3.0)) * clampf((2.6 - life) / 0.7, 0.0, 1.0)
			if is_instance_valid(k.outer):
				k.outer.scale = Vector3(R * (0.4 + 0.6 * kk), 240.0, R * (0.4 + 0.6 * kk))
				k.inner.scale = Vector3(R * 0.22 * kk + 0.1, 240.0, R * 0.22 * kk + 0.1)
				(k.outer.material_override as ShaderMaterial).set_shader_parameter("alpha", 0.75 * kk)
				(k.inner.material_override as ShaderMaterial).set_shader_parameter("alpha", 0.5 * kk)
			if k.hit_n < 4 and life > k.hit_n * 0.5:
				k.hit_n += 1
				if E:
					E.apply("sun", center + Vector3(0, 1, 0), R, 1.5 * k.power, {"source": k.caster, "team": k.team, "damage": 30, "spell": "kinkan", "kind": "big"})
				S.ring(center, {"color": Book.color("kinkan"), "radius": R, "dur": 0.6, "intensity": 2.0})
				S.shake(0.3, center)
			if life > 1.1 and k.is_p and not k.released:
				k.released = true
				var P = _P()
				if P:
					P.set_control(true)
			if life > 2.6:
				_kinkan_close(k)
				kinkans.remove_at(i)


func _kinkan_open(k: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "kinkan_pillar"
	root.position = k.center
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 1.0
	mesh.radial_segments = 40
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var outer := MeshInstance3D.new()
	outer.mesh = mesh
	outer.position.y = 120.0
	outer.material_override = S.entities._funnel_mat(Book.color("kinkan"), 0.0, Vector2(0.1, -1.4), Vector2(6, 3))
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inner := MeshInstance3D.new()
	inner.mesh = mesh
	inner.position.y = 120.0
	inner.material_override = S.entities._fresnel_mat(Color("fff1c0"), 0.0, 1.6)
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer)
	root.add_child(inner)
	var parent: Node = G.world_root if G.world_root else S
	parent.add_child(root)
	k.node = root
	k.outer = outer
	k.inner = inner
	var fx = G.sys("fx")
	if fx and fx.has_method("beam"):
		k.beam = fx.beam({"from": k.center + Vector3(0, 220, 0), "to": k.center, "color": Book.color("kinkan"), "width": 5.0, "intensity": 1.1})


func _kinkan_close(k: Dictionary) -> void:
	if k.node != null and is_instance_valid(k.node):
		k.node.queue_free()
	if k.beam != null and k.beam.has_method("remove"):
		k.beam.remove()
	if k.is_p and not k.released:
		var P = _P()
		if P:
			P.set_control(true)


# ---------------------------------------------------------------------------------------------------------------------
func update(dt: float) -> void:
	if guard != null:
		guard.t += dt
		var P = _P()
		if P and (P.dead or not P.guarding):
			guard.alive = false
			guard = null
	_update_hold(dt)
	_update_thrown(dt)
	_update_cranes(dt)
	_update_kinkan(dt)


func clear() -> void:
	if hold != null:
		drop()
	dismiss()
	if guard != null:
		stop_guard()
	for th in thrown:
		if th.trail != null and th.trail.has_method("stop"):
			th.trail.stop()
	thrown.clear()
	for k in kinkans:
		_kinkan_close(k)
	kinkans.clear()
