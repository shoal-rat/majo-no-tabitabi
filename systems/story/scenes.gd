extends Node3D
## The episodes' small staged scenes (web src/story/episode-scenes.js): the laundry basket of the chores, Fran's storm
## of the trial (a ring on the ground that falls where she stood), the three stars of the practice, the roof crash of
## episode two and the tiles mended by magic, Saya's hoop course with Saya flying her line 1.15 s behind.
##   star_pos(i) / hoop_pos(i) · reset(step_id) · tick(dt) · await repair() · await crash()
## Counters go to the tracked step's vars (evaded, stormHits, stars, rings) and are saved as they change.

signal _repaired
signal _crashed

const STAR_OFFSETS := [Vector3(-6, 1.9, -5), Vector3(2.5, 2.7, -7), Vector3(7, 2.15, -2)]
const FLIGHT_FALLBACK := [Vector3(0, 3, -13), Vector3(-12, 4.7, -32), Vector3(-34, 3.6, -41)]
const SCATTERED := [[-0.92, -0.35, 0.6], [-0.58, 0.3, -0.4], [-0.34, -0.75, 1.1], [0.66, 0.28, -0.25], [0.5, -0.6, 0.3],
	[0.74, 0.8, 0.25], [0.9, -0.62, -0.35]]
const GATHERED := [[-0.6, -0.35], [-0.6, -0.05], [-0.6, -0.65], [0.72, -0.15], [0.72, -0.45], [0.72, 0.15], [0.72, -0.75]]

var S
var flight: Array = []       # the hoop course's offsets from the practice anchor (web data episode-scenes flightOffsets: 5 rings)
var key := ""
var clock := 0.0
var interval := 0.45
var phase := 0
var target_point := Vector3.ZERO
var repair_t := 0.0
var repairing := false
var collision = null          # the crash in progress: {time, start, end, roof, facing, side, land, hit}
var last_p = null             # her position last frame on the course (a segment through the hoop counts)
var demo: Array = []          # Saya's follow line: [{position, time, yaw}]

var stars: Node3D
var star: MeshInstance3D
var signal_grp: Node3D
var warning: MeshInstance3D
var point: MeshInstance3D
var course: Node3D
var hoops: Array = []         # [{frame, torus}]
var basket: Node3D
var broken: Node3D
var tiles: Array = []         # [{piece, origin, dest, from_yaw}]
var _shake_t := 0.0
var _shake_amp := 0.0


func _init(story) -> void:
	S = story
	name = "scenes"


func _ready() -> void:
	# the props live in the 3D world, not under G (the story system's node)
	var holder := Node3D.new()
	holder.name = "story_scenes"
	if G.world_root:
		G.world_root.add_child(holder)
	else:
		add_child(holder)
	stars = Node3D.new()
	holder.add_child(stars)
	star = _mesh(stars, _octa(0.43), _flat(Color8(0xff, 0xdf, 0x8a)))
	var orbit := _mesh(stars, _torus(0.75, 0.027), _flat(Color8(0xf4, 0xc6, 0x78)))
	orbit.rotation.x = 0.84
	var ring2 := _mesh(stars, _torus(0.62, 0.016), _flat(Color8(0xff, 0xf2, 0xc0)))
	ring2.rotation.y = 0.8
	signal_grp = Node3D.new()
	holder.add_child(signal_grp)
	warning = _mesh(signal_grp, _torus(1.75, 0.065), _flat(Color8(0xf1, 0x95, 0x7e)))
	point = _mesh(signal_grp, _octa(0.29), _flat(Color8(0xff, 0xd9, 0xbc)))
	point.scale = Vector3(0.6, 2.5, 0.6)
	course = Node3D.new()
	holder.add_child(course)
	flight.clear()
	var sc = G.data("story.episode-scenes")
	for o in (sc.get("flightOffsets", []) if sc is Dictionary else []):
		flight.append(Vector3(float(o[0]), float(o[1]), float(o[2])))
	if flight.is_empty():
		flight = FLIGHT_FALLBACK.duplicate()
	for i in flight.size():
		var frame := Node3D.new()
		course.add_child(frame)
		var torus := _mesh(frame, _torus(2.65, 0.065), _flat(Color8(0x99, 0xdb, 0xc6)))
		torus.rotation.x = PI / 2   # the ring stands upright, facing along the course
		var tip := _mesh(frame, _octa(0.19), _flat(Color8(0xff, 0xec, 0xad)))
		tip.position = Vector3(0, 2.83, 0)
		tip.scale.y = 1.7
		for k in 3:
			var tail := _mesh(frame, _box(Vector3(0.1, 0.43 - k * 0.04, 0.01)), _flat(Color8(0x71, 0xaa, 0xae)))
			tail.position = Vector3(-0.21 + k * 0.21, -2.85, 0)
		hoops.append({"frame": frame, "torus": torus})
	basket = Node3D.new()
	holder.add_child(basket)
	var wicker := _lit(Color8(0xa7, 0x79, 0x51))
	var soft := _lit(Color8(0xc9, 0xc4, 0xb9))
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.47
	cyl.bottom_radius = 0.33
	cyl.height = 0.43
	_mesh(basket, cyl, wicker).position.y = 0.215
	var lip := _mesh(basket, _torus(0.464, 0.037), _lit(Color8(0xb5, 0x8a, 0x65)))
	lip.position.y = 0.423
	for i in 3:
		var sheet := _mesh(basket, _box(Vector3(0.63 - i * 0.07, 0.075, 0.46)), soft)
		sheet.position = Vector3(-0.035, i * 0.065 + 0.4, 0)
		sheet.rotation.y = i * 0.2
	broken = Node3D.new()
	holder.add_child(broken)
	for i in 7:
		var piece := _mesh(broken, _box(Vector3(0.36, 0.075, 0.25)), _lit(Color8(0x9a, 0x55, 0x4f) if i % 2 else Color8(0xb4, 0x75, 0x66)))
		tiles.append({"piece": piece, "origin": Vector3.ZERO, "dest": Vector3.ZERO, "yaw": float(SCATTERED[i][2])})
	reset("")
	G.on("spell:cast", _on_spell)


# ---- little mesh helpers ------------------------------------------------------------------------------------------------

static func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


static func _lit(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.94
	return m


static func _octa(r: float) -> Mesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 4
	m.rings = 2
	return m


static func _torus(r: float, thick: float) -> Mesh:
	var m := TorusMesh.new()
	m.inner_radius = r - thick
	m.outer_radius = r + thick
	m.rings = 44
	m.ring_segments = 7
	return m


static func _box(sz: Vector3) -> Mesh:
	var m := BoxMesh.new()
	m.size = sz
	return m


static func _mesh(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = mat
	parent.add_child(o)
	return o


## A small flash of light where something happened (web G.fx.burst 'summon'); the fx system's when there is one.
func burst(p: Vector3, color: Color, scale_k: float = 0.7) -> void:
	var fx = G.sys("fx")
	if fx and fx.has_method("burst"):
		fx.burst("summon", p, {"color": color, "scale": scale_k})
		return
	var parent: Node = stars.get_parent()
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	m.mesh = sm
	var mat := _flat(color)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material_override = mat
	parent.add_child(m)
	m.global_position = p
	m.scale = Vector3.ONE * 0.2 * scale_k
	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "scale", Vector3.ONE * 2.2 * scale_k, 0.45)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(m.queue_free)


func shake(amp: float, dur: float) -> void:
	_shake_amp = amp
	_shake_t = dur


func _sfx(id: String, opts: Dictionary = {}) -> void:
	var A = G.sys("audio")
	# the web calls names its table lacks (ui_ok): it plays nothing there, so nothing here either
	if A and A.has_method("sfx") and (not A.has_method("has") or A.has(id)):
		A.sfx(id, opts)


# ---- positions -----------------------------------------------------------------------------------------------------------

func _at(base: String, off: Vector3) -> Vector3:
	var p: Vector3 = S.anchor(base)
	p.x += off.x
	p.z += off.z
	p.y = S.ground(p.x, p.z) + off.y
	return p


func star_pos(i: int) -> Vector3:
	return _at("franTrial", STAR_OFFSETS[mini(i, 2)])


func hoop_pos(i: int) -> Vector3:
	return _at("practice", flight[clampi(i, 0, flight.size() - 1)])


func reset(id: String) -> void:
	key = id
	clock = 0.0
	phase = 0
	interval = 0.45
	last_p = null
	repair_t = 0.0
	demo.clear()
	if basket == null:
		return
	basket.visible = id == "chores"
	broken.visible = id == "repair"
	stars.visible = id == "practice"
	signal_grp.visible = false
	course.visible = id == "course"
	if basket.visible:
		basket.global_position = S.anchor("franLesson")
	if broken.visible:
		broken.global_position = S.anchor("repair")
		for i in tiles.size():
			var tile: Dictionary = tiles[i]
			tile.origin = Vector3(SCATTERED[i][0], 0.04, SCATTERED[i][1])
			tile.dest = Vector3(GATHERED[i][0], 0.04, GATHERED[i][1])
			tile.piece.position = tile.origin
			tile.piece.rotation = Vector3(0, tile.yaw, 0)
	if course.visible:
		# each ring faces along the arc (the tangent: from the ring before to the ring after)
		for i in hoops.size():
			var fr: Node3D = hoops[i].frame
			fr.global_position = hoop_pos(i)
			var tangent := hoop_pos(mini(hoops.size() - 1, i + 1)) - hoop_pos(maxi(0, i - 1))
			tangent.y = 0.0
			if tangent.length() > 0.01:
				fr.look_at(fr.global_position + tangent, Vector3.UP)


func _progress(name: String, value: int) -> void:
	var v = S.vars()
	if not (v is Dictionary) or (v.has(name) and int(v[name]) == value):
		return
	v[name] = float(value)   # a JSON number, as it comes back from the save (the web's numbers are all doubles)
	var Q = G.sys("quests")
	if Q:
		Q.refresh()
	S.save()


# ---- the practice: wind at the stars -------------------------------------------------------------------------------------

func _practice(v: Dictionary) -> void:
	stars.global_position = star_pos(int(v.get("stars", 0))) + Vector3(0, 0.11 * sin(clock * 2.0), 0)
	stars.rotation.y = clock * 0.9
	star.rotation.z = clock * 0.5


## spell:cast {caster, spell, pos, dir}: her wind along a line through the current star lights it.
func _on_spell(p) -> void:
	if key != "practice" or G.mode != "play" or not (p is Dictionary):
		return
	var who = p.get("caster")
	if not (str(who) == "player" or who == G.sys("player")) or str(p.get("spell", "")) != "wind":
		return
	var v = S.vars()
	if not (v is Dictionary) or int(v.get("stars", 0)) >= 3:
		return
	var dest := star_pos(int(v.get("stars", 0)))
	var from: Vector3 = p.get("pos", Vector3.ZERO)
	var dir: Vector3 = (p.get("dir", Vector3.FORWARD) as Vector3).normalized()
	var diff := dest - from
	var along := diff.dot(dir)
	if along < 0.0 or along > 35.0 or (diff - dir * along).length() > 1.65:
		return
	burst(dest, Color8(0xff, 0xd0, 0x82))
	_sfx("ui_confirm")   # web plays "ui_ok", a name its sound bank does not have (silent there)
	_progress("stars", int(v.get("stars", 0)) + 1)


# ---- the storm: Fran's falling marks at the trial ground -----------------------------------------------------------------

func _storm(dt: float, v: Dictionary) -> void:
	var P = G.sys("player")
	if P == null:
		return
	if not S.near(S.anchor("franTrial"), 16.0) or P.on_broom:
		phase = 0
		interval = 0.35
		signal_grp.visible = false
		return
	interval -= dt
	var C = G.sys("cast")
	if phase == 0 and interval <= 0.0:
		phase = 1
		interval = 1.42
		target_point = P.pos
		target_point.y = S.ground(P.pos.x, P.pos.z) + 0.08
		signal_grp.global_position = target_point
		signal_grp.visible = true
		if C:
			C.gesture("fran", "cast_raise")
	if phase == 0:
		return
	var amount := clampf(interval / 1.42, 0.0, 1.0)
	warning.scale = Vector3.ONE * (1.0 + 0.15 * sin(clock * 11.0))
	point.position.y = 0.1 + amount * amount * 6.5
	if interval > 0.0:
		return
	burst(target_point, Color8(0xf3, 0xbc, 0x8f))
	var avoided := Vector2(P.pos.x - target_point.x, P.pos.z - target_point.z).length() > 1.72
	var guarded: bool = P.guarding
	if avoided or guarded:
		if guarded:
			burst(P.pos + Vector3(0, 1, 0), Color8(0xbc, 0xe4, 0xee), 0.52)
		_progress("evaded", int(v.get("evaded", 0)) + 1)
	else:
		var hurt := maxf(0.0, minf(8.0, P.hp - 1.0))
		var fran = C.get_npc("fran") if C else null
		P.take_damage(hurt, {"element": "wind", "source": fran, "from": fran.pos if fran else null})
		_progress("stormHits", int(v.get("stormHits", 0)) + 1)
		var ui = G.sys("ui")
		if ui:
			ui.toast(G.t("story.ui.hit"), {"dur": 1.6})
	phase = 0
	signal_grp.visible = false
	interval = 0.72


# ---- the hoop course of episode two ------------------------------------------------------------------------------------------

func _training(v: Dictionary) -> void:
	var P = G.sys("player")
	if P == null:
		return
	var count := int(v.get("rings", 0))
	for i in hoops.size():
		hoops[i].frame.visible = i >= count
		(hoops[i].torus.material_override as StandardMaterial3D).albedo_color = Color8(0xe4, 0xcd, 0x78) if i == count else Color8(0x7d, 0xa8, 0xa0)
	if not P.on_broom:
		last_p = null
		return
	var pp: Vector3 = P.pos
	if key == "course" and count < hoops.size():
		var goal := hoop_pos(count)
		var prev: Vector3 = last_p if last_p is Vector3 else pp
		var delta := pp - prev
		var reach := clampf((goal - prev).dot(delta) / delta.length_squared(), 0.0, 1.0) if delta.length_squared() > 0.0 else 0.0
		if P.speed > 1.0 and delta.length_squared() < 100.0 and (prev + delta * reach).distance_to(goal) < 2.88:
			burst(goal, Color8(0xaf, 0xf1, 0xda))
			_progress("rings", count + 1)
	last_p = pp
	if not S.near(S.anchor("practice"), 95.0):
		demo.clear()
		return
	# Saya flies her line 1.15 s behind her, a little to the side
	if demo.is_empty() or clock - float(demo.back().time) >= 0.1:
		demo.append({"position": pp, "time": clock, "yaw": float(P.yaw)})
	var after := clock - 1.15
	while demo.size() > 2 and float(demo[1].time) <= after:
		demo.pop_front()
	if demo.size() < 2 or after < float(demo[0].time):
		return
	var a: Dictionary = demo[0]
	var b: Dictionary = demo[1]
	var k := clampf((after - float(a.time)) / maxf(1e-4, float(b.time) - float(a.time)), 0.0, 1.0)
	var yaw: float = a.yaw + atan2(sin(b.yaw - a.yaw), cos(b.yaw - a.yaw)) * k
	var following: Vector3 = (a.position as Vector3).lerp(b.position, k)
	following.x += 1.4 * cos(yaw)
	following.z -= 1.4 * sin(yaw)
	following.y += 0.24
	var C = G.sys("cast")
	if C:
		C.air_pose("saya", following, yaw, true)


# ---- the repair (episode two) -------------------------------------------------------------------------------------------------

func repair() -> void:
	repairing = true
	repair_t = 0.001
	var P = G.sys("player")
	if P:
		P.play_action("cast_raise", {"face": S.anchor("repair")})
	await _repaired


func _animate_repair(dt: float) -> void:
	if not repairing:
		return
	repair_t += dt
	var k := minf(1.0, repair_t / 1.1)
	for i in tiles.size():
		var tile: Dictionary = tiles[i]
		var p: Vector3 = (tile.origin as Vector3).lerp(tile.dest, k)
		p.y += sin(k * PI) * (0.36 + i * 0.09)
		tile.piece.position = p
		tile.piece.rotation = Vector3(0, lerp_angle(float(tile.yaw), 0.0, k), 0)
	if k >= 1.0:
		burst(broken.global_position, Color8(0xb4, 0xe6, 0xec), 0.6)
		repairing = false
		_repaired.emit()


# ---- the roof crash (episode two) ---------------------------------------------------------------------------------------------

func crash() -> void:
	var P = G.sys("player")
	if P == null:
		return
	var roof: Vector3 = S.anchor("roof")
	var end: Vector3 = P.pos
	end.y = clampf(end.y, roof.y + 2.4, roof.y + 7.0)
	var facing := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var side := Vector3(facing.z, 0, -facing.x)
	var start := end + facing * 16.0 + side * 4.0
	start.y += 1.0
	G.mode = "cutscene"
	P.set_control(false)
	var cam = G.sys("camera")
	if cam and cam.has_method("cinematic"):
		cam.cinematic(end + side * 6.0 + Vector3(0, 2.1, 0), end + Vector3(0, 0.9, 0), 0.35)
	var C = G.sys("cast")
	collision = {"time": 0.0, "start": start, "end": end, "roof": roof, "facing": facing, "side": side, "hit": false,
		"land": C.stand_point("saya", "roof") if C else roof}
	await _crashed


func _animate_crash(dt: float) -> void:
	if collision == null:
		return
	var c: Dictionary = collision
	var P = G.sys("player")
	c.time += dt
	var t := minf(1.0, c.time / 1.1)
	var pos: Vector3 = (c.start as Vector3).lerp(c.end, t)
	if t >= 1.0 and not c.hit:
		c.hit = true
		burst(c.end, Color8(0xf2, 0xda, 0xb3), 0.65)
		shake(0.22, 0.25)
		if P:
			P.dismount_broom("crash")
			P.teleport(Vector3(c.roof.x - 0.65, c.roof.y + 0.12, c.roof.z), false)
			P.play_action("hit", {"face_aim": false})
	if c.hit:
		# she lands where she then stands for the repair step (cast stand_point), on the ridge
		pos = pos.lerp(c.land, minf(1.0, (c.time - 1.1) / 0.48))
	var C = G.sys("cast")
	if C:
		C.air_pose("saya", pos, atan2(-c.facing.x, -c.facing.z), not c.hit)
	if c.time >= 1.65:
		collision = null
		var cam = G.sys("camera")
		if cam and cam.has_method("release"):
			cam.release()
		G.mode = "play"
		if P:
			P.set_control(true)
		_crashed.emit()


# ---- tick -------------------------------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	var id: String = S.current_id()
	if key != id:
		reset(id)
	clock += dt
	if collision != null:
		_animate_crash(dt)
	var v = S.vars()
	if not (v is Dictionary):
		v = {}
	if id == "practice":
		_practice(v)
	if id == "storm" and G.mode == "play":
		_storm(dt, v)
	# Saya rides a length behind her through all three broom lessons
	if (id == "course" or id == "stopStart" or id == "letGo") and G.mode == "play":
		_training(v)
	if id == "repair":
		_animate_repair(dt)
	if _shake_t > 0.0:
		_shake_t -= dt
		var cam = G.sys("camera")
		if cam and "shake" in cam:
			cam.shake = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake_amp * 0.3 if _shake_t > 0.0 else Vector3.ZERO
