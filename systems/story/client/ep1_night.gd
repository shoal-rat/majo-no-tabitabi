extends Node3D
## ep1_night — ep1-09 「守夜星」 (docs/story/scripts/ep1-09.md): the night before the trial. The stars (a dim field and the
## named ones: the watch star, the seven of the broom), centred on her so they sit at fixed directions like a sky; the
## lamp Fran left burning at the porch's east end; and the pointing task on the meadow: Fran describes a star, she looks
## and points ({interact}); judged by the angle between the camera's view and the star. No marker: the sky is the
## puzzle. Hint after 3 misses, wider (and the asked star pulses) after 5.
##
##   var N = B.night · N.reset(id, restore) · N.tick(dt) · await N.sky_task(ok, part) → bool   (part 1: the watch star and
##   the broom's head; part 2: the light that is not a star) · N.dir_of(name) → Vector3 · N.target(name) → Vector3

const STEPS := ["c_e1_night", "c_e1_nightFly", "c_e1_nightSky"]
const R := 300.0                  # m: how far the sky is drawn (the camera's far plane is 4 km)
const FIELD := 110                # dim stars at density 1
const TOL := 3.0                  # degrees between her view and the star; after five misses TOL_WIDE
const TOL_WIDE := 5.5
## named stars: [azimuth from +z toward +x, elevation] in degrees, radius m at R
const WATCH := [-12.0, 34.0, 2.3]
## the broom's seven, to the watch star's left (facing north, +x is on the left): the handle points back at the watch star
const BROOM := [[8.0, 30.0, 1.1], [12.0, 28.4, 1.1], [16.0, 26.8, 1.2],                            # the handle
	[20.0, 25.4, 1.3], [22.5, 27.2, 1.4], [23.0, 24.0, 1.3], [25.5, 25.8, 1.2]]                  # the head (bristles)
const HEAD := [22.75, 25.6]
const LAMP_AT := Vector3(2066.6, 0.0, -23.4)   # the post at the porch's east end (y from the ground)

var B          # the stage
var S
var key := ""
var _t := 0.0
var _built := false
var _mats := {}
var dome: Node3D                  # the sky, kept on her
var watch: MeshInstance3D
var head: Array = []               # the four bristle stars
var lamp: Node3D
var lamp_glow: MeshInstance3D
var _ask := {"on": false, "name": "", "wide": false}


func _init(stage) -> void:
	B = stage
	S = stage.S
	name = "night"


func mat(id: String) -> Material:
	if _mats.has(id):
		return _mats[id]
	var s := StandardMaterial3D.new()
	s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s.disable_fog = true
	match id:
		"star":
			s.albedo_color = Color(0.92, 0.95, 1.0)
		"star_dim":
			s.albedo_color = Color(0.7, 0.76, 0.9)
		"star_warm":
			s.albedo_color = Color(1.0, 0.93, 0.78)
		"glow":
			s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			s.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			s.albedo_color = Color(1.0, 0.72, 0.35, 0.55)
			s.disable_fog = false
		"flame":
			s.albedo_color = Color(1.0, 0.86, 0.55)
			s.disable_fog = false
		"post":
			s.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			s.albedo_color = Color(0.22, 0.16, 0.12)
			s.disable_fog = false
	_mats[id] = s
	return s


func _sphere(r: float, segs := 8) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segs
	m.rings = maxi(3, segs / 2)
	return m


func _density() -> float:
	var q = G.quality
	return clampf(float(q.get("density", 1.0)) if q is Dictionary else 1.0, 0.4, 2.0)


## The unit direction of [azimuth, elevation] in degrees (azimuth from +z toward +x).
static func dir(az: float, el: float) -> Vector3:
	var a := deg_to_rad(az)
	var e := deg_to_rad(el)
	return Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e))


func _build() -> void:
	if _built:
		return
	_built = true
	dome = Node3D.new()
	dome.top_level = true
	add_child(dome)
	# the dim field (one draw): seeded, kept off the named stars
	var rng := RandomNumberGenerator.new()
	rng.seed = 364
	var n := int(FIELD * _density())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _sphere(0.55, 6)
	mm.instance_count = n
	var named: Array = [dir(WATCH[0], WATCH[1])]
	for s in BROOM:
		named.append(dir(s[0], s[1]))
	var i := 0
	var guard := 0
	while i < n and guard < n * 20:
		guard += 1
		var d := dir(rng.randf() * 360.0, 8.0 + pow(rng.randf(), 0.8) * 70.0)
		var near := false
		for q in named:
			if d.angle_to(q) < deg_to_rad(3.5):
				near = true
				break
		if near:
			continue
		var sc := 0.6 + rng.randf() * 0.9
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), d * R))
		i += 1
	mm.instance_count = i
	var field := MultiMeshInstance3D.new()
	field.multimesh = mm
	field.material_override = mat("star_dim")
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.add_child(field)
	# the named stars
	watch = _star(WATCH, "star_warm")
	for k in BROOM.size():
		var m := _star(BROOM[k], "star")
		if k >= 3:
			head.append(m)
	# the lamp Fran left burning: a post at the porch's east end, a lantern and its glow
	var y := _ground(LAMP_AT.x, LAMP_AT.z)
	lamp = Node3D.new()
	lamp.position = Vector3(LAMP_AT.x, y, LAMP_AT.z)
	add_child(lamp)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.09, 2.5, 0.09)
	post.mesh = pm
	post.material_override = mat("post")
	post.position = Vector3(0, 1.25, 0)
	lamp.add_child(post)
	var core := MeshInstance3D.new()
	core.mesh = _sphere(0.12)
	core.material_override = mat("flame")
	core.position = Vector3(0, 2.42, 0)
	lamp.add_child(core)
	lamp_glow = MeshInstance3D.new()
	lamp_glow.mesh = _sphere(0.55)
	lamp_glow.material_override = mat("glow")
	lamp_glow.position = Vector3(0, 2.42, 0)
	lamp_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.add_child(lamp_glow)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.5)
	light.light_energy = 1.4
	light.omni_range = 6.0
	light.shadow_enabled = false
	light.position = Vector3(0, 2.42, 0)
	lamp.add_child(light)
	dome.visible = false
	lamp.visible = false


func _star(s: Array, m: String) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = _sphere(float(s[2]), 8)
	o.material_override = mat(m)
	o.position = dir(float(s[0]), float(s[1])) * R
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.add_child(o)
	return o


func _ground(x: float, z: float) -> float:
	var P = G.sys("player")
	return P.ground_y_at(x, z, 1000.0) if P and P.has_method("ground_y_at") else 0.0


func reset(id: String, _restore := false) -> void:
	key = id
	var mine := STEPS.has(id)
	if not mine and not _built:
		return
	if mine:
		_build()
	dome.visible = mine
	lamp.visible = mine
	_ask.on = false
	_pulse(false)


func tick(dt: float) -> void:
	if not _built or not dome.visible:
		return
	_t += dt
	var P = G.sys("player")
	if P:
		dome.global_position = P.pos
	lamp_glow.scale = Vector3.ONE * (1.0 + 0.08 * sin(_t * 5.3) + 0.05 * sin(_t * 8.9))
	if _ask.on and _ask.wide:
		var k := 1.0 + 0.45 * (0.5 + 0.5 * sin(_t * 4.0))
		match str(_ask.name):
			"watch":
				watch.scale = Vector3.ONE * k
			"head":
				for m in head:
					(m as Node3D).scale = Vector3.ONE * k
			"lamp":
				lamp_glow.scale = Vector3.ONE * (k + 0.4)


func _pulse(_on := false) -> void:
	if watch:
		watch.scale = Vector3.ONE
		for m in head:
			(m as Node3D).scale = Vector3.ONE


## Where a named thing is in the world now (the stars ride on her; the lamp stays at the porch).
func target(what: String) -> Vector3:
	match what:
		"watch":
			return dome.global_position + dir(WATCH[0], WATCH[1]) * R
		"head":
			return dome.global_position + dir(HEAD[0], HEAD[1]) * R
		"lamp":
			return lamp_glow.global_position
	return Vector3.INF


## How far (degrees) her view is from a named thing.
func off(what: String) -> float:
	var cam = G.sys("camera")
	var c: Camera3D = cam.cam if cam else null
	if c == null:
		return 180.0
	var fwd := -c.global_transform.basis.z
	var to := target(what) - c.global_position
	return rad_to_deg(fwd.angle_to(to)) if to.length() > 0.01 else 180.0


## Point out the asked things in turn (part 1: "watch", "head"; part 2: "lamp"). Lines: c_e1_sky<Name>Ask is said by the
## scene before; on a hit c_e1_sky<Name>Ok; another named thing → c_e1_skyIs<That>; anything else → c_e1_skyMiss once,
## then a toast; hint c_e1_sky<Name>Hint after 3 misses; after 5 the tolerance widens and the asked one pulses.
func sky_task(ok: Callable, asks: Array) -> bool:
	var P = G.sys("player")
	for what in asks:
		var misses := 0
		var generic := 0
		_ask.on = true
		_ask.name = what
		_ask.wide = false
		await B.say("c_e1_sky%sAsk" % str(what).capitalize())
		if not ok.call():
			return _end(false)
		B.task_card("story.ep1.task.sky_" + str(what))
		while true:
			var hit := {"on": false}
			var h = B.hot(func(): return P.pos if P else null, "story.prompt.c_e1_point", func(): hit.on = true, 3.0)
			while not hit.on:
				await get_tree().process_frame
				if not ok.call():
					break
			if h and h.has_method("remove"):
				h.remove()
			B._hot.erase(h)
			if not ok.call():
				return _end(false)
			if P and P.has_method("play_action"):
				P.play_action("wave")
			var tol := TOL_WIDE if _ask.wide else TOL
			if off(what) <= tol:
				B.burst(target(what) if what == "lamp" else P.pos + Vector3(0, 2.2, 0), Color("ffe2a8"), 0.25)
				await B.say("c_e1_sky%sOk" % str(what).capitalize())
				break
			misses += 1
			var other := ""
			for o in ["watch", "head", "lamp"]:
				if o != what and off(o) <= TOL:
					other = o
			if other != "":
				await B.say("c_e1_skyIs%s" % other.capitalize())
			elif generic == 0:
				generic += 1
				await B.say("c_e1_skyMiss")
			else:
				B.toast(G.t("story.ep1.skyMiss"))
			if not ok.call():
				return _end(false)
			if misses == 3:
				await B.say("c_e1_sky%sHint" % str(what).capitalize())
			if misses >= 5 and not _ask.wide:
				_ask.wide = true
			B.task_card("story.ep1.task.sky_" + str(what))
		if not ok.call():
			return _end(false)
		_pulse(false)
	return _end(true)


func _end(done: bool) -> bool:
	_ask.on = false
	_pulse(false)
	B.coach({})
	return done
