extends RefCounted
## 纸鸟 (the book's shikigami): two birds folded from the leaking-star witch's notebook, out for LIFE s. In a fight each
## darts at the nearest foe within REACH every 1.4 s (web numbers: sun r 1.3, 10 dmg). Otherwise they bring her what
## lies out of reach: pickups, and whatever another system offers (`keepers`). They keep formation beside the broom,
## come to rest when she stands still (on her hat, or one on her head and one on the air beside her), and never wake a
## foe that has not noticed her.
##
##   summon(c) · dismiss() · update(dt) · flock (null or {list, caster, team, t, life, power})
##   keepers: objects with bird_seek(from, reach) -> Dictionary with "pos" (and "gone" once it is no more) | null,
##   bird_carry(thing, pos) every tick on the way home, bird_give(thing) when it is there or the bird is called off.
##   systems/collect is one.

const SHADER := preload("res://systems/spells/paper_bird.gdshader")
const LIFE := 30.0
const REACH := 18.0
const STRIKE := 1.4            # s between two attacks of one bird
const REST := 2.4              # s she must stand still before they settle
const CROWN := 0.232           # m from her head bone to a bird sitting on her hair

var S
var flock = null
var keepers: Array = []
var fighting := false          # they were asked to fight, not to fetch
var _mesh: ArrayMesh
var _mat: ShaderMaterial
var _still := 0.0
var _head := -1                # her head bone, in `_bones`
var _bones: Skeleton3D


func _init(spells) -> void:
	S = spells


func summon(c: Dictionary) -> Dictionary:
	if flock != null:
		dismiss()
	var list: Array = []
	var P = G.sys("player")
	var cp: Vector3 = P.pos if P else Vector3.ZERO
	var parent: Node = G.world_root if G.world_root else S
	for i in 2:
		var n := MeshInstance3D.new()
		n.name = "paper_bird"
		n.mesh = _fold()
		n.material_override = _paper()
		n.position = S.hand_pos() + Vector3(0, 0.25 + 0.2 * i, 0)
		parent.add_child(n)
		var fx = G.sys("fx")
		var tr = fx.trail({"color": Color("ffdf92"), "width": 0.024, "life": 0.36, "intensity": 1.3, "pos": n.position}) if fx and fx.has_method("trail") else null
		list.append({"node": n, "i": i, "state": "orbit", "t": 0.0, "age": -0.12 * i, "cd": 0.6 + i * 0.6, "target": null, "keeper": null,
			"from": Vector3.ZERO, "to": Vector3.ZERO, "span": 0.32, "vel": Vector3(0.6 - 1.2 * i, 3.4, 0.0), "yaw": P.yaw if P else 0.0, "bank": 0.0,
			"ph": i * 2.0, "amp": 0.6, "fold": 0.0, "sits": false, "trail": tr})
	flock = {"list": list, "caster": c.caster, "team": c.team, "t": 0.0, "life": LIFE, "power": c.power}
	_still = 0.0
	S.flourish("cranes", cp + Vector3.UP * 0.66, Vector3.UP, 1.71, 1.06)
	S.burst("pages", cp + Vector3(0, 1.5, 0), {"scale": 0.7})
	S.sfx("paper", cp)
	S.sfx("wing_flap", cp)
	return {"cranes": flock, "stop": dismiss}


func dismiss() -> void:
	if flock == null:
		return
	for k in flock.list:
		_let_go(k)
		if is_instance_valid(k.node):
			S.burst("summon", k.node.position, {"color": Color("fff3d6"), "scale": 0.5})
			k.node.queue_free()
		if k.trail != null and k.trail.has_method("stop"):
			k.trail.stop()
	flock = null


## Called off: its keeper gets the thing back, wherever it is by then.
func _let_go(k: Dictionary) -> void:
	if k.keeper and k.target != null and not k.target.get("gone", false):
		k.keeper.bird_give(k.target)
	k.target = null
	k.keeper = null


## The nearest foe worth a peck. One that has not noticed her is left alone, unless she has locked on to it.
func _foe(team: String, at: Vector3):
	var cb = G.sys("combat")
	var calm: bool = cb != null and not cb.in_combat
	if cb and cb.has_method("nearest"):
		var f = cb.nearest(at, REACH, func(e): return e != null and not e.dead and str(e.get("team")) != team and not (
			calm and e is Foe and not e.aggro and not is_same(e, cb.lock_target)))
		if f != null:
			return f
	var E = G.sys("elements")
	if E:
		return E.nearest(at, REACH, func(r): return S.proj.hostile(r, team) and (r.living or r.kind == "creature") and not (
			calm and r.get("foe") is Foe and not r.foe.aggro))
	return null


## Where bird i would like to be: circling her, or just behind her shoulders in the air.
func _slot(k: Dictionary, P) -> Vector3:
	if P.on_broom or P.gliding:
		var side := 1.0 if k.i == 0 else -1.0
		var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
		return P.pos + Vector3(f.z, 0, -f.x) * (side * 1.55) - f * (0.55 + 0.25 * sin(flock.t * 1.3 + k.i)) + Vector3(0, 1.35 + 0.16 * sin(flock.t * 2.1 + k.i * 2.0), 0)
	var a: float = flock.t * 1.75 + k.i * PI
	return P.pos + Vector3(cos(a) * 1.55, 1.85 + sin(flock.t * 2.2 + k.i) * 0.22, sin(a) * 1.55)


func update(dt: float) -> void:
	if flock == null:
		return
	flock.t += dt
	var P = G.sys("player")
	if flock.t > flock.life or P == null or P.dead:
		dismiss()
		return
	var cb = G.sys("combat")
	fighting = cb != null and cb.in_combat
	_still = _still + dt if not fighting and P.grounded and P.speed < 0.15 and not P.guarding and not P.aiming else 0.0
	for k in flock.list:
		if is_instance_valid(k.node):
			_fly(k, P, fighting, dt)


func _fly(k: Dictionary, P, fight: bool, dt: float) -> void:
	var g: MeshInstance3D = k.node
	k.age += dt
	k.t += dt
	k.cd -= dt
	var pos: Vector3 = g.position
	var was := pos
	match k.state:
		"orbit", "perch":
			if k.cd <= 0.0:
				_choose(k, P, fight)
			if k.state == "orbit" and _still > REST + 0.7 * k.i and flock.life - flock.t > 3.0:
				k.state = "perch"
			elif k.state == "perch" and _still <= 0.0:
				k.state = "orbit"
				k.vel = Vector3(0, 2.6, 0)
				S.sfx("wing_flap", pos, 0.3)
			if k.state == "orbit" or k.state == "perch":
				var to := _slot(k, P)
				var stiff := 24.0
				if k.state == "perch":
					to = _seat(k, P)
					stiff = 60.0
				k.vel += ((to - pos) * stiff - k.vel * 2.0 * sqrt(stiff) * 0.82) * dt
				if k.vel.length_squared() > 1600.0:
					k.vel = k.vel.limit_length(40.0)
				pos += k.vel * dt
				if pos.distance_squared_to(to) > 900.0:      # she was carried off (a teleport)
					pos = to
		"dart":
			var tp = S.proj.target_point(k.target)
			if tp != null:
				k.to = tp
			pos = _arc(k, k.to, 1.2)
			if k.t >= k.span:
				var E = G.sys("elements")
				if E:
					E.apply("sun", k.to, 1.3, 0.6 * flock.power, {"source": flock.caster, "team": flock.team, "damage": 10, "no_ground": true,
						"spell": "shikigami", "kind": "spell"})
				S.flourish("quill", k.to, Vector3.UP, 1.28, 0.41)
				S.burst("hit_sun", k.to, {"scale": 0.8})
				S.burst("feathers", k.to, {"color": Color.WHITE, "scale": 0.5})
				S.sfx("paper", k.to, 0.6, 1.3)
				_turn_home(k, pos, 0.45)
		"fetch":
			if not k.keeper or k.target == null or k.target.get("gone", false):
				_let_go(k)
				_turn_home(k, pos, 0.4)
			else:
				pos = _arc(k, k.target.pos, 0.9)
				if k.t >= k.span:
					S.burst("spark", pos, {"scale": 0.5, "color": Color("ffe6a8")})
					S.sfx("paper", pos, 0.4, 1.5)
					var away := pos.distance_to(P.pos)
					var keeper = k.keeper
					var thing = k.target
					_turn_home(k, pos, clampf(0.3 + away * 0.035, 0.35, 1.1))
					k.state = "carry"
					k.keeper = keeper
					k.target = thing
		_:
			var chest: Vector3 = P.pos + Vector3(0, 1.15, 0)
			var goal := chest if k.state == "carry" else _slot(k, P)
			pos = _arc(k, goal, 0.8 if k.state == "carry" else 0.0)
			if k.state == "carry":
				k.keeper.bird_carry(k.target, pos + Vector3(0, -0.16, 0))
			if k.t >= k.span:
				if k.state == "carry":
					k.keeper.bird_give(k.target)
					k.cd = 0.12
				k.target = null
				k.keeper = null
				k.state = "orbit"
				k.vel = (pos - was) / maxf(dt, 1e-3) * 0.35
	if k.state != "orbit" and k.state != "perch":
		k.vel = (pos - was) / maxf(dt, 1e-3)
	g.position = pos
	_pose(k, P, dt)
	if k.trail != null and k.trail.has_method("push"):
		var eye: Camera3D = G.camera
		if is_instance_valid(eye) and eye.global_position.distance_squared_to(pos) < 3.2:
			k.trail.last = pos             # close to the lens the line would be a bar across the picture
		else:
			k.trail.push(pos)


## Point on the way from k.from to `to`: quick off, soft in, over a small hill.
func _arc(k: Dictionary, to: Vector3, rise: float) -> Vector3:
	var u := clampf(k.t / k.span, 0.0, 1.0)
	return (k.from as Vector3).lerp(to, 1.0 - pow(1.0 - u, 2.4)) + Vector3(0, sin(u * PI) * rise, 0)


func _turn_home(k: Dictionary, pos: Vector3, span: float) -> void:
	k.state = "back"
	k.t = 0.0
	k.from = pos
	k.span = span


func _choose(k: Dictionary, P, fight: bool) -> void:
	k.cd = STRIKE
	var tgt = _foe(flock.team, P.pos)
	var tp = S.proj.target_point(tgt)
	if tp != null:
		k.target = tgt
		k.to = tp
		k.span = 0.32
		k.state = "dart"
	elif not fight:
		k.cd = 0.25
		for h in keepers:
			var thing = h.bird_seek(P.pos + Vector3(0, 0.9, 0), REACH)
			if thing != null:
				k.keeper = h
				k.target = thing
				k.span = clampf(0.28 + k.node.position.distance_to(thing.pos) * 0.032, 0.3, 0.95)
				k.state = "fetch"
				break
	if k.state == "dart" or k.state == "fetch":
		k.t = 0.0
		k.from = k.node.position
		S.sfx("wing_flap", k.from, 0.5)


## Where bird i rests: on her hat's brim, a side each; without a hat the first has her head and the other lies on the
## air by her shoulder. k.sits tells which.
func _seat(k: Dictionary, P) -> Vector3:
	var a = P.actor
	k.sits = false
	if a is Actor and a.skeleton and a.is_visible_in_tree():
		if _bones != a.skeleton:
			_bones = a.skeleton
			_head = _bones.find_bone("J_Bip_C_Head")
		var brim: Vector2 = a.pose.hat if a.pose else Vector2.ZERO
		if _head >= 0 and (k.i == 0 or brim.x > 0.15):
			k.sits = true
			var h := _bones.global_transform * _bones.get_bone_global_pose(_head)
			var up := h.basis.y.normalized()
			if brim.x > 0.15:
				return h.origin + up * (brim.y + 0.05) + h.basis.x.normalized() * brim.x * (0.74 if k.i == 0 else -0.74)
			return h.origin + up * CROWN - h.basis.z.normalized() * 0.01
	var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
	return P.pos + Vector3(f.z, 0, -f.x) * (0.55 if k.i == 0 else -0.55) + f * 0.06 + Vector3(0, 1.30 + 0.05 * sin(flock.t * 1.5 + k.i), 0)


func _pose(k: Dictionary, P, dt: float) -> void:
	var g: MeshInstance3D = k.node
	var perched: bool = k.state == "perch" and k.vel.length_squared() < 0.6
	k.fold = move_toward(k.fold, (1.0 if k.sits else 0.42) if perched else 0.0, dt * 4.0)
	var v: Vector3 = k.vel
	var level := Vector2(v.x, v.z).length()
	var yaw: float = k.yaw
	var want: float = P.yaw + (0.95 if k.i == 0 else -0.5) if perched else (atan2(v.x, v.z) if level > 0.35 else yaw)
	var turn := angle_difference(yaw, want)
	k.yaw = yaw + turn * minf(1.0, dt * 11.0)
	k.bank = lerpf(k.bank, clampf(-turn * 0.9, -0.75, 0.75) * (1.0 - k.fold), minf(1.0, dt * 6.0))
	var climb := atan2(v.y, maxf(level, 2.0))
	# it beats its wings to climb and to hurry, and rides on them the rest of the time
	var effort := clampf(0.42 + v.y * 0.16 + (0.45 if k.state == "dart" or k.state == "fetch" else 0.0) + 0.2 * sin(flock.t * 0.9 + k.i * 2.0), 0.12, 1.0)
	k.amp = lerpf(k.amp, effort * 0.82, minf(1.0, dt * 7.0))
	k.ph = fposmod(k.ph + dt * lerpf(7.0, 21.0, effort), TAU)
	var grown := smoothstep(0.0, 0.35, k.age) * smoothstep(0.0, 0.5, flock.life - flock.t)
	var b := Basis(Vector3.UP, k.yaw + (1.0 - grown) * 5.0) * Basis(Vector3.RIGHT, -clampf(climb, -0.7, 0.7) * (1.0 - k.fold)) * Basis(Vector3.BACK, k.bank)
	g.basis = b.scaled(Vector3.ONE * maxf(0.001, grown * lerpf(1.12, 0.52, k.fold)))
	var w = G.sys("weather")
	var dark: float = float(w.state.night) if w else 0.0
	MvDrawParam.put(g, &"pose", Vector4(k.ph, k.amp * (1.0 - k.fold), k.fold, lerpf(0.14, 0.5, dark)))


func _paper() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
		_mat.set_shader_parameter("look_noise", Look.noise())
		_mat.set_shader_parameter("look_trans", 0.35)
	return _mat


## The folded crane, facing +z, about 0.8 m from wing tip to wing tip: a keel, a bent neck, a tail, two creased wings.
func _fold() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hump := Vector3(0, 0.082, 0)
	var keel := Vector3(0, -0.062, -0.004)
	var fore := Vector3(0, 0.022, 0.115)
	var aft := Vector3(0, 0.022, -0.115)
	var beak := Vector3(0, 0.150, 0.372)
	var brow := Vector3(0, 0.226, 0.292)
	var tip := Vector3(0, 0.214, -0.336)
	for s in [-1.0, 1.0]:
		var hip := Vector3(s * 0.043, 0.004, 0)
		var a := Vector3(s * 0.017, 0.006, 0.106)
		var b := Vector3(s * 0.017, 0.006, -0.106)
		var cheek := Vector3(s * 0.007, 0.203, 0.297)
		for tri in [[hump, fore, hip], [hump, hip, aft], [hip, a, keel], [hip, keel, b], [fore, a, hip], [aft, hip, b],
				[a, fore, brow], [a, brow, cheek], [brow, beak, cheek], [b, tip, aft], [keel, a, fore], [keel, aft, b]]:
			for p in tri:
				st.set_color(Color(0, 0, 1.0 if p == beak or p == tip else 0.0))
				st.set_uv(Vector2(p.z, p.y))
				st.add_vertex(p)
		# the wing: a kite with a crease from the back to the tip
		var rf := Vector3(s * 0.012, 0.055, 0.098)
		var rm := Vector3(s * 0.012, 0.070, 0.0)
		var rb := Vector3(s * 0.012, 0.055, -0.098)
		var ff := Vector3(s * 0.205, 0.060, 0.082)
		var mm := Vector3(s * 0.205, 0.080, -0.012)
		var bb := Vector3(s * 0.205, 0.058, -0.104)
		var end := Vector3(s * 0.408, 0.072, -0.058)
		for tri in [[rf, ff, mm], [rf, mm, rm], [rm, mm, bb], [rm, bb, rb], [ff, end, mm], [mm, end, bb]]:
			for p in tri:
				st.set_color(Color(clampf(absf(p.x) / 0.41, 0.0, 1.0), 1, 0.0 if p == mm or p == rm else 1.0))
				st.set_uv(Vector2(p.x / 0.41, p.z / 0.21 + 0.5))
				st.add_vertex(p)
	st.generate_normals()
	_mesh = st.commit()
	return _mesh
