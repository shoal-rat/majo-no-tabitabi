extends RefCounted
## 术 arts (web src/spells/arts.js). 月 moon: grab / hold / hurl within REACH (4 mana/s while held; a hurled thing hits for
## clamp(10 + mass × .7, 14, 70) × clamp(speed / 25, .6, 1.4)); it lifts what lies loose: craft parts that are not tied to
## anything, bodies with the meta "moon" even while they are frozen, a small foe under the crosshair. 纸鸟: the paper
## birds (paper_birds.gd). 聚光 kinkan: the gauge ultimate, a pillar of light 14 m round after .9 s (sun 3p 140 dmg, then
## three 30 dmg pulses .5 s apart). Guard: she raises it through player.play_action; combat blocks / reflects foe bolts
## and beams, here only spell projectiles of another team (reflect within .25 s, else block).

const Book := preload("res://systems/spells/book.gd")
const PERFECT := 0.25
const HURL_SPEED := 34.0
const REACH := 15.0                  # m from her hand: how far off the moon still finds a thing
const COLUMN := preload("res://systems/spells/light_column.gdshader")
const COLUMN_H := 64.0

var S
var guard = null                     # {t, alive} while she guards
var hold = null                      # {body | foe, t, tether, em}
var thrown: Array = []
var birds                            # paper_birds.gd
var cranes:                          # null, or the birds that are out: {list, t, life, power, team}
	get: return birds.flock
var kinkans: Array = []
var _column: CylinderMesh
var _sphere := SphereShape3D.new()
var _sq := PhysicsShapeQueryParameters3D.new()
var _q: Array = []
var _glint_t := 0.0


func _init(spells) -> void:
	S = spells
	birds = preload("res://systems/spells/paper_birds.gd").new(spells)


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
	if not is_instance_valid(b) or not (b is RigidBody3D) or b.mass >= 450.0 or (b.collision_layer & 4) != 0 or b.has_meta("held"):
		return false
	if b is CraftPart:               # a knot stays a knot: the thread unties it, the moon does not tear it off
		var cr = G.sys("craft")
		return b.alive and b.group == "prop" and not b.held and not b.freeze and (cr == null or cr.assembly_of(b).size() < 2)
	return not b.freeze or b.has_meta("moon")


## A small foe of hers: what the moon can lift, the star thread can tie (systems/knots).
func liftable(f) -> bool:
	return _liftable(f, "player")


## Small enough to be carried off its feet, and no friend of whoever casts.
func _liftable(f, team: String) -> bool:
	if not is_instance_valid(f) or f is RigidBody3D or not (f.get("pos") is Vector3) or f.get("dead"):
		return false
	var def = f.get("def")
	return (float(f.get("radius")) if f.get("radius") != null else 1.0) < 0.75 and f.get("boss") != true and str(f.get("team")) != team \
		and not (def is Dictionary and def.get("anchored", false))


## What her moon would lift now: the thing or the small foe under the crosshair, else the first loose thing near the line
## she looks along; null with nothing in REACH. The search widens with the distance, like the circle of a lamp.
func moon_target():
	var from: Vector3 = S.hand_pos()
	var b = S.aim.body
	if _grabbable(b) and b.global_position.distance_to(from) < REACH + 1.0:
		return b
	if _liftable(S.aim.target, "player") and S.aim.target.pos.distance_to(from) < REACH:
		return S.aim.target
	var to: Vector3 = S.aim.point if S.aim.point is Vector3 else from + S.aim.dir * REACH
	var far := minf(REACH, from.distance_to(to))
	var dir: Vector3 = (to - from).normalized() if far > 0.5 else S.aim.dir
	var d := 2.0
	while d < far + 2.4:
		b = _nearest_body(from + dir * minf(d, far), 0.7 + 0.12 * d)
		if b != null and b.global_position.distance_to(from) < REACH + 1.0:
			return b
		d += 2.4
	return null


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
	if _grabbable(t):
		body = t
	elif _liftable(t, c.team):
		foe = t
	if body == null and foe == null:
		var at: Vector3 = c.point if c.get("point") is Vector3 else c.origin + c.dir * 6.0
		if at.distance_to(c.origin) < REACH + 2.6:
			body = _nearest_body(at, 2.6)
	if body == null and foe == null:
		S.burst("hit_moon", c.point if c.get("point") is Vector3 else c.origin, {"scale": 0.6})
		return {"failed": true}
	var thing_pos: Vector3 = body.global_position if body else foe.pos
	hold = {"body": body, "foe": foe, "caster": c.caster, "team": c.team, "t": 0.0, "tether": null, "em": null,
		"rad": _body_radius(body) if body else 0.5}
	if body:
		body.set_meta("held", true)
		body.sleeping = false
		if body is CraftPart:        # it is steered like a part on the thread: it bumps into walls and never passes them
			body.held = true
			body.drive_pos = thing_pos
			body.drive_basis = body.global_basis.orthonormalized()
			body.drive = true
		else:
			body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			body.freeze = true
	if foe:
		foe.set("held", true)
		if foe.has_method("stun"):
			foe.stun(1.0)
	var fx = G.sys("fx")
	if fx:
		if fx.has_method("beam"):
			hold.tether = fx.beam({"from": c.origin, "to": thing_pos, "el": "moon", "color": Book.color("moon"), "width": 0.16, "intensity": 0.8})
		if fx.has_method("emitter"):
			hold.em = fx.emitter("motes", {"pos": thing_pos, "color": Book.color("moon"), "scale": 0.8})
	S.flourish("moon", thing_pos, c.dir, 1.31, 0.72)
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
	var held = hold.foe if hold.foe != null else hold.body          # a thing that was freed compares equal to null
	var gone: bool = not is_instance_valid(held) or held.get("dead") == true
	var cr = G.sys("craft")
	if gone or P == null or P.dead or (cr and cr.busy):      # the thread needs the same hand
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
		if b is CraftPart:
			if not b.alive or b.global_position.distance_to(P.pos) > REACH * 2.0:      # broken in the air, or stuck behind a wall
				drop()
				return
			b.drive_pos = b.global_position.lerp(tp, clampf(dt * 30.0, 0.0, 1.0))
		else:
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


## With the moon chosen, the thing it would lift shimmers now and then.
func _glint(dt: float) -> void:
	_glint_t -= dt
	if _glint_t > 0.0:
		return
	_glint_t = 0.6
	if hold != null or S.selected != "moon" or not S._can_act():
		return
	var t = moon_target()
	if t != null:
		S.burst("moon_motes", t.global_position if t is RigidBody3D else t.center(), {"scale": 0.45})


func _release_hold() -> Dictionary:
	var h: Dictionary = hold
	if h.body and is_instance_valid(h.body):
		h.body.remove_meta("held")
		if h.body is CraftPart:
			h.body.drive = false
			h.body.held = false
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
	S.flourish("moon", tp, d, 1.43, 0.43)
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
			S.flourish("moon", bp, Vector3.UP, 1.52, 0.49)
			S.burst("hit_moon", bp, {"scale": 1.3})
			S.sfx("hit_heavy", bp)
			S.shake(0.2, bp)
			S.hitstop(0.05)


# ---------------------------------------------------------------------------------------------------------------------
# 纸鸟 paper birds
# ---------------------------------------------------------------------------------------------------------------------
func summon(c: Dictionary) -> Dictionary:
	return birds.summon(c)


func dismiss() -> void:
	birds.dismiss()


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
		"node": null, "outer": null, "inner": null, "released": false}
	kinkans.append(k)
	return {"center": center}


func _update_kinkan(dt: float) -> void:
	for i in range(kinkans.size() - 1, -1, -1):
		var k: Dictionary = kinkans[i]
		k.t += dt
		var center: Vector3 = k.center
		var R: float = k.R
		var E = _E()
		if k.t > 0.3 and k.node == null:
			_kinkan_open(k)
		if k.t > 0.9 and k.hit_n == 0:
			var v := center + Vector3(0, 1, 0)
			if E:
				E.apply("sun", v, R, 3.0 * k.power, {"source": k.caster, "team": k.team, "damage": 140, "spell": "kinkan", "kind": "big"})
				E.push(center, R, 12.0, 0.9, k.team)
			S.flourish("eclipse", center, Vector3.UP, R, 2.16)
			S.burst("purify", v, {"scale": 2.4, "power": 1.6})
			S.burst("earth", v, {"scale": 1.5})
			S.burst("dust_ring", center, {"scale": 2.2})
			S.flash(v + Vector3(0, 4, 0), Book.color("kinkan"), 120.0, 1.3, 46.0)
			S.sky_flash(Color("ffe2a0"), 0.06)
			S.sfx("explosion_large", center)
			S.sfx("learn_fanfare", center, 0.6)
			S.shake(1.0, center)
			S.hitstop(0.12)
			k.hit_n = 1
		if k.node != null:
			_kinkan_light(k)
		if k.hit_n > 0:
			var life: float = k.t - 0.9
			if k.hit_n < 4 and life > k.hit_n * 0.5:
				k.hit_n += 1
				if E:
					E.apply("sun", center + Vector3(0, 1, 0), R, 1.5 * k.power, {"source": k.caster, "team": k.team, "damage": 30, "spell": "kinkan", "kind": "big"})
				S.flourish("sun", center, Vector3.UP, R * 0.7, 0.62)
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


## The light: a thread comes down to the middle of the circle, opens into the pillar when it strikes, and is drawn up
## into a thread again. Two columns of one mesh: the pillar, and the lit air over the whole circle.
func _kinkan_open(k: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "kinkan_pillar"
	root.position = k.center
	if _column == null:
		_column = CylinderMesh.new()
		_column.top_radius = 1.0
		_column.bottom_radius = 1.0
		_column.height = 1.0
		_column.radial_segments = 40
		_column.rings = 12
		_column.cap_top = false
		_column.cap_bottom = false
	for part in ["inner", "outer"]:
		var mat := ShaderMaterial.new()
		mat.shader = COLUMN
		mat.render_priority = 1          # over the crowns of the trees behind it, which are drawn as glass too
		if part == "outer":
			mat.set_shader_parameter("thread", 0.02)
			mat.set_shader_parameter("foot", 0.0)
			mat.set_shader_parameter("shape", Vector4(0.0, 0.9, 1.0, 26.0))
		var n := MeshInstance3D.new()
		n.mesh = _column
		n.material_override = mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb = AABB(Vector3(-2.2, 0, -2.2), Vector3(4.4, 1.0, 4.4))
		root.add_child(n)
		k[part] = n
	(G.world_root if G.world_root else S).add_child(root)
	k.node = root
	_kinkan_light(k)


func _kinkan_light(k: Dictionary) -> void:
	if not is_instance_valid(k.outer):
		return
	var down: float = clampf((k.t - 0.3) / 0.3, 0.0, 1.0)
	var life: float = k.t - 0.9
	var open: float = (1.0 - pow(1.0 - clampf(life / 0.35, 0.0, 1.0), 3.0)) * smoothstep(0.0, 1.0, clampf((2.6 - life) / 0.8, 0.0, 1.0))
	var r: float = k.R * lerpf(0.012, 0.24, open)
	k.inner.scale = Vector3(r, COLUMN_H, r)
	k.outer.scale = Vector3(k.R * (0.55 + 0.38 * open), 26.0, k.R * (0.55 + 0.38 * open))
	var mi: ShaderMaterial = k.inner.material_override
	var mo: ShaderMaterial = k.outer.material_override
	mi.set_shader_parameter("shape", Vector4(2.6, 0.45, down, COLUMN_H))
	mi.set_shader_parameter("alpha", clampf((2.6 - life) / 0.25, 0.0, 1.0))
	mo.set_shader_parameter("alpha", open)


func _kinkan_close(k: Dictionary) -> void:
	if k.node != null and is_instance_valid(k.node):
		k.node.queue_free()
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
	_glint(dt)
	_update_thrown(dt)
	birds.update(dt)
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
