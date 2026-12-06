extends Node3D
## TODO(combat, magic): thin stand-ins so both episodes play before the combat and magic systems land. Each part
## switches itself off as soon as the real system is registered:
##   · no G.sys("magic") / G.sys("spells"): {attack} throws a small charm bolt, {cast} the selected spell (el1–el6 pick
##     wind water fire ice earth thunder) and emits "spell:cast" {caster: "player", spell, pos, dir, form: ""};
##     {guard} held raises her guard (player.play_action("guard") / "guard_end"), as magic's guard spell will.
##   · no G.sys("combat"): Fran's spar runs on spar.gd's own engine, whose bolts and ground marks are simulated here
##     (shots of team "enemy" hurt her through player.take_damage; her raised guard facing a bolt blocks it and emits
##     "spell:clash" {result: "block" | "reflect", defender: player, pos}; a reflected bolt flies back at Fran).
## Her bolts meet Fran through on_fran_hit (spar.gd). None of this is the web's combat feel; it only carries the story.

const SPELLS := ["wind", "water", "fire", "ice", "earth", "thunder"]
const COLORS := {"wind": Color("bdf0d8"), "water": Color("8fc8ee"), "fire": Color("ffa060"), "ice": Color("c8f0ff"),
	"earth": Color("c9a26b"), "thunder": Color("e8d8ff"), "sun": Color("ffe9b0")}
const PERFECT := 0.25      # a guard raised this recently reflects

var S
var shots: Array = []      # {pos, vel, el, team, damage, power, life, radius, node, data, turn, target}
var marks: Array = []      # ground marks: {pos, r, t, damage, el, node, answer}
var _guard_t := -9.0
var _time := 0.0
var _mesh_cache: Dictionary = {}


func _init(story) -> void:
	S = story
	name = "stubs"


var magic_absent: bool:
	get: return not G.has_sys("magic") and not G.has_sys("spells")


func _holder() -> Node3D:
	var h = get_meta("holder") if has_meta("holder") else null
	if h == null or not is_instance_valid(h):
		h = Node3D.new()
		h.name = "story_stub_fx"
		(G.world_root if G.world_root else self).add_child(h)
		set_meta("holder", h)
	return h


func _ball(color: Color, r: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	m.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	m.material_override = mat
	_holder().add_child(m)
	return m


func shoot(o: Dictionary) -> Dictionary:
	var s := {"pos": o.pos, "vel": o.dir.normalized() * float(o.get("speed", 12.0)), "el": str(o.get("el", "sun")),
		"team": str(o.get("team", "enemy")), "damage": float(o.get("damage", 8.0)), "power": float(o.get("power", 0.7)),
		"life": float(o.get("life", 3.0)), "radius": float(o.get("radius", 0.3)), "data": o.get("data", {}),
		"turn": float(o.get("turn", 0.0)), "target": o.get("target"), "alive": true, "age": 0.0}
	s["node"] = _ball(COLORS.get(s.el, Color.WHITE) if not o.has("color") else o.color, float(o.get("size", 0.3)))
	s.node.global_position = s.pos
	shots.append(s)
	return s


## A ground mark that bursts after `delay` s unless she left its circle (frost seal, star rain).
func mark(o: Dictionary) -> Dictionary:
	var m := {"pos": o.pos, "r": float(o.get("radius", 1.9)), "t": float(o.get("delay", 1.2)), "damage": float(o.get("damage", 10.0)),
		"el": str(o.get("el", "ice")), "data": o.get("data", {})}
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = m.r - 0.06
	tm.outer_radius = m.r
	ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = COLORS.get(m.el, Color.WHITE)
	ring.material_override = mat
	_holder().add_child(ring)
	ring.global_position = m.pos + Vector3(0, 0.08, 0)
	m["node"] = ring
	marks.append(m)
	return m


func clear(filter: Callable = Callable()) -> void:
	for s in shots.duplicate():
		if not filter.is_valid() or filter.call(s):
			_kill(s)
	for m in marks.duplicate():
		if not filter.is_valid() or filter.call(m):
			if is_instance_valid(m.node):
				m.node.queue_free()
			marks.erase(m)


func _kill(s: Dictionary) -> void:
	s.alive = false
	if is_instance_valid(s.node):
		s.node.queue_free()
	shots.erase(s)


# ---- her input while magic is absent ---------------------------------------------------------------------------------------

func _aim(P) -> Dictionary:
	var from: Vector3 = P.pos + Vector3(0, 1.35, 0)
	var dir := Vector3(sin(P.yaw), 0, cos(P.yaw))
	if G.camera:
		dir = -G.camera.global_transform.basis.z
	# a soft aim at Fran in the spar (the stand-in has no lock-on)
	var fran = S.spar.fran_center() if S.spar else null
	if fran is Vector3 and from.distance_to(fran) < 30.0:
		var to: Vector3 = (fran - from).normalized()
		if Vector2(to.x, to.z).normalized().dot(Vector2(dir.x, dir.z).normalized()) > cos(deg_to_rad(40.0)):
			dir = to
	return {"from": from, "dir": dir.normalized()}


func _input_tick() -> void:
	var P = G.sys("player")
	var inp = G.sys("input")
	if P == null or inp == null or P.dead:
		return
	var st: Dictionary = S.state()
	var can_guard := bool(st.get("abilities", {}).get("guard", false))
	var want_guard: bool = G.mode == "play" and can_guard and not P.on_broom and inp.held("guard")
	if want_guard and not P.guarding:
		P.play_action("guard")
		_guard_t = _time
	elif not want_guard and P.guarding:
		P.play_action("guard_end")
	if G.mode != "play":
		return
	for i in SPELLS.size():
		if inp.pressed("el%d" % (i + 1)) and int(st.get("spells", {}).get(SPELLS[i], 0)) > 0:
			st["selectedSpell"] = SPELLS[i]
			G.emit("spell:select", {"id": SPELLS[i]})
	if inp.pressed("attack") and not P.on_broom:
		var a := _aim(P)
		shoot({"pos": a.from + a.dir * 0.4, "dir": a.dir, "el": "sun", "team": "player", "speed": 26.0, "damage": 5.0,
			"power": 0.4, "life": 1.4, "size": 0.12, "radius": 0.25, "data": {"kind": "charm"}})
		P.play_action("cast_fire", {"face_aim": true})
		G.emit("spell:cast", {"caster": "player", "spell": "charm", "pos": a.from, "dir": a.dir, "form": ""})
	if inp.pressed("cast"):
		var el := str(st.get("selectedSpell", ""))
		if el == "" or int(st.get("spells", {}).get(el, 0)) <= 0:
			return
		if P.has_method("spend_mana") and not P.spend_mana(8.0):
			return
		var a := _aim(P)
		shoot({"pos": a.from + a.dir * 0.5, "dir": a.dir, "el": el, "team": "player", "speed": 20.0, "damage": 9.0,
			"power": 1.0, "life": 1.8, "size": 0.26, "radius": 0.45, "data": {"kind": "spell"}})
		P.play_action("cast_" + el if P.actor and P.actor.has("cast_" + el) else "cast_fire", {"face_aim": true})
		G.emit("spell:cast", {"caster": "player", "spell": el, "pos": a.from, "dir": a.dir, "form": ""})


# ---- tick ----------------------------------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_time += dt
	var sv = G.sys("save")
	if sv == null or not sv.started:
		return
	if magic_absent:
		_input_tick()
	if G.mode != "play" and G.mode != "talk":
		return
	var P = G.sys("player")
	for s in shots.duplicate():
		if not s.alive:
			continue
		s.age += dt
		s.life -= dt
		if s.life <= 0.0:
			_kill(s)
			continue
		if s.turn > 0.0 and P and s.team == "enemy":
			var want: Vector3 = (P.pos + Vector3(0, 1.0, 0) - s.pos).normalized() * s.vel.length()
			s.vel = s.vel.lerp(want, minf(1.0, dt * s.turn))
		s.pos += s.vel * dt
		s.node.global_position = s.pos
		if s.team == "enemy" and P:
			_hit_player(s, P)
		elif s.team == "player":
			if S.spar and S.spar.try_hit_fran(s):
				_kill(s)
		if s.alive and s.pos.y < S.ground(s.pos.x, s.pos.z, s.pos.y + 0.5) - 0.2:
			_kill(s)
	for m in marks.duplicate():
		m.t -= dt
		if is_instance_valid(m.node):
			m.node.scale = Vector3.ONE * (1.0 + 0.12 * sin(_time * 12.0))
		if m.t > 0.0:
			continue
		if P and Vector2(P.pos.x - m.pos.x, P.pos.z - m.pos.z).length() < m.r and P.iframes <= 0.0:
			_hurt(P, m.damage, m.el, m.pos, m.data)
		if is_instance_valid(m.node):
			m.node.queue_free()
		marks.erase(m)


func _hit_player(s: Dictionary, P) -> void:
	var c: Vector3 = P.pos + Vector3(0, 1.0, 0)
	if s.pos.distance_to(c) > s.radius + 0.45:
		return
	var from: Vector3 = s.pos - s.vel.normalized() * 2.0
	if P.guarding and _facing(P, from):
		# with magic registered her guard is spells' (arts.gd): its own clock says how fresh it is
		var sp = G.sys("spells")
		var age: float = float(sp.get("guard_age")) if sp and sp.get("guard_age") != null else _time - _guard_t
		var reflect := age < PERFECT
		G.emit("spell:clash", {"result": "reflect" if reflect else "block", "defender": P, "pos": s.pos, "data": s.data})
		if reflect:
			s.team = "player"
			s.vel = -s.vel
			s.data = (s.data as Dictionary).duplicate()
			s.data["reflected"] = true
			s.life = 2.0
			return
		_kill(s)
		return
	_kill(s)
	_hurt(P, s.damage, s.el, from, s.data)


func _facing(P, from: Vector3) -> bool:
	var d: Vector3 = from - P.pos
	d.y = 0.0
	return d.length_squared() < 1e-4 or d.normalized().dot(Vector3(sin(P.yaw), 0, cos(P.yaw))) > -0.1


func _hurt(P, amount: float, el: String, from: Vector3, data) -> void:
	var dealt: float = P.take_damage(amount * (S.spar.dmg_k() if S.spar else 1.0), {"element": el, "from": from})
	if S.spar:
		S.spar.on_player_hit(dealt, data)
