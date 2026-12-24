class_name FoeBody
extends RefCounted
## Foe bodies (web src/actors/creature.js createCreature / acquireCreature, src/combat/bodies.js, the rig for humanoids):
##   - creatures: the sculpted pack GLBs (wolf_wild, bat_star, stag_frost, snake_ember, golem_rock) with their own clips,
##     cel-shaded through Look.apply (creature path: cel + ink outline);
##   - procedural: 流浪书页 pages (three leaves round a spine), 泥沼团 mud, 迷路的灯火 lost flame;
##   - humanoids: an Actor (the heroine's rig and clip set) in a rogue's hat and cloak colours.
## Pooled per kind (4 each). FoeBody.build(e) / release(e) / play(e, state, o) / update(e, dt) / flash(e) / dissolve(e).

const WindroseWolf := preload("res://systems/combat/windrose_wolf.gd")
const Regalia := preload("res://systems/combat/regalia.gd")
const MODELS := "res://assets/web/models/"
## asset id -> GLB (the web swaps the pack bodies for the sculpt kit: creature.js KIT_BODY / KIT_OWN, golem-body.js)
const ASSET := {
	"ani_wolf": "sculpt/wolf_wild.glb", "mon_bat": "sculpt/bat_star.glb", "sculpt_froststag": "sculpt/stag_frost.glb",
	"sculpt_embersnake": "sculpt/snake_ember.glb", "mon_golem_big": "sculpt/golem_rock.glb",
	"mon_slime": "creatures/mon_slime.glb", "mon_ghost": "creatures/mon_ghost.glb", "ani_stag": "creatures/ani_stag.glb",
}
const ACTOR_DIR := "res://assets/web/models/chars/"

static var _scenes: Dictionary = {}
static var _asked: Dictionary = {}         # path -> true while a thread reads it
static var _pool: Dictionary = {}          # key -> Array[Node3D]
static var _flash_mat: StandardMaterial3D
static var _mats: Dictionary = {}
static var _page_mesh: ArrayMesh


static func key_of(e: Foe) -> String:
	if e.stardust_wolf:
		return "glb:windrose_wolf"
	if e.def.get("humanoid", false):
		return "actor:" + str(e.def.get("asset", ""))
	if e.def.get("body", "") != "":
		return "prim:" + str(e.def.body)
	return "glb:" + str(e.def.get("asset", ""))


## Build (or take from the pool) the body of e and put it in the world.
static func build(e: Foe, parent: Node3D) -> void:
	# opts.node: wear a body someone else owns (Fran's story actor in the spar). Never pooled, freed or reparented.
	var ext = e.opts.get("node")
	if ext is Node3D and is_instance_valid(ext):
		e.node = ext
		e.body = ext
		e.actor = ext if ext is Actor else (ext.get_meta("actor") if ext.has_meta("actor") else null)
		e.anim_player = null
		e.clips = {}
		e.parts = {}
		e.data["_external"] = true
		e._anim = ""
		e.busy = false
		return
	var key := key_of(e)
	var n: Node3D = null
	var p: Array = _pool.get(key, [])
	while p.size() > 0 and n == null:
		var c = p.pop_back()
		if is_instance_valid(c):
			n = c
	if n == null:
		n = _make(e, key)
	e.node = n
	e.body = n.get_meta("body", n)
	e.actor = n.get_meta("actor") if n.has_meta("actor") else null
	e.anim_player = n.get_meta("anim") if n.has_meta("anim") else null
	e.clips = _clip_map(e)
	e.parts = n.get_meta("parts", {})
	n.visible = true
	n.scale = Vector3.ONE * float(e.def.get("node_scale", 1.0))
	if n.get_parent() != parent:
		if n.get_parent():
			n.get_parent().remove_child(n)
		parent.add_child(n)
	n.global_position = e.pos
	n.rotation.y = e.yaw
	e._anim = ""
	e.busy = false
	if e.actor:
		e.actor.stop("upper", 0.0)
		e.actor.play("idle", {"fade": 0.0})
	else:
		play(e, "fly" if e.fly else "idle", {"fade": 0.0})


static func release(e: Foe) -> void:
	var n := e.node
	e.node = null
	if n == null or not is_instance_valid(n):
		return
	_set_overlay(n, null)
	if e.data.get("_external", false):
		return
	if n.get_parent():
		n.get_parent().remove_child(n)
	var key := key_of(e)
	if not _pool.has(key):
		_pool[key] = []
	if _pool[key].size() < 4:
		n.visible = false
		n.scale = Vector3.ONE
		n.rotation = Vector3.ZERO
		var b: Node3D = n.get_meta("body", n)
		b.scale = Vector3.ONE * float(n.get_meta("base_scale", 1.0))
		_pool[key].append(n)
	else:
		n.queue_free()


static func clear_pool() -> void:
	Regalia.clear()
	for k in _pool:
		for n in _pool[k]:
			if is_instance_valid(n):
				n.queue_free()
	_pool.clear()


# ---- making bodies ---------------------------------------------------------------------------------------------------

static func _make(e: Foe, key: String) -> Node3D:
	var root := Node3D.new()
	root.name = "foe_" + e.type
	var parts := {}
	var body: Node3D
	var sc := float(e.def.get("scale", 1.0))
	if key.begins_with("actor:"):
		var aid := str(e.def.get("asset", "char_villager_c"))
		var a := Actor.create(aid, str(e.def.get("actor_path", ACTOR_DIR + aid + ".glb")))
		if a:
			root.add_child(a)
			Look.apply(a, aid, {"character": true})
			root.set_meta("actor", a)
			body = a
		else:
			body = _capsule(Color(0.3, 0.25, 0.4))
			root.add_child(body)
	elif key.begins_with("prim:"):
		match str(e.def.body):
			"pages": body = _pages(parts)
			"mud": body = _mud(parts)
			"flame": body = _flame(parts)
			_: body = _capsule(Color(0.6, 0.6, 0.6))
		root.add_child(body)
		body.scale = Vector3.ONE * sc
	else:
		var ps: PackedScene = _scene(file_of(e.def))
		if ps:
			body = ps.instantiate()
			Look.apply(body, str(e.def.get("asset", "")), {"creature": true})
			if not e.stardust_wolf or not WindroseWolf.new().fit(body, parts):
				Regalia.fit(body, str(e.def.get("asset", "")), parts)
			var ap: AnimationPlayer = body.find_child("AnimationPlayer", true, false)
			if ap:
				root.set_meta("anim", ap)
		else:
			body = _capsule(Color(0.4, 0.4, 0.5))
		root.add_child(body)
		body.scale = Vector3.ONE * sc
	root.set_meta("body", body)
	root.set_meta("base_scale", body.scale.x)
	root.set_meta("parts", parts)
	return root


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		if _asked.erase(path):
			_scenes[path] = ResourceLoader.load_threaded_get(path)
		else:
			_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	return _scenes[path]


## The file a kind's body comes from, "" for those built in code.
static func file_of(def: Dictionary) -> String:
	var asset := str(def.get("asset", ""))
	if def.get("humanoid", false):
		return str(def.get("actor_path", ACTOR_DIR + asset + ".glb"))
	if def.get("body", "") != "":
		return ""
	return MODELS + str(ASSET.get(asset, "creatures/%s.glb" % asset))


## Have a body's file read on a thread, for later.
static func ask(path: String) -> void:
	if path != "" and not _scenes.has(path) and not _asked.has(path) and ResourceLoader.exists(path) \
			and ResourceLoader.load_threaded_request(path) == OK:
		_asked[path] = true


## Have n bodies of a kind in hand (the pool holds four), one thing a call: true when nothing is left to do.
static func stock(type: String, def: Dictionary, n: int) -> bool:
	var path := file_of(def)
	ask(path)
	if _asked.has(path):
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_scene(path)
		return false
	var e := Foe.new(type, def, Vector3.ZERO, {})
	var key := key_of(e)
	if not _pool.has(key):
		_pool[key] = []
	if _pool[key].size() >= mini(n, 4):
		return true
	var body := _make(e, key)
	body.visible = false
	_pool[key].append(body)
	return false


static func _capsule(c: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var m := CapsuleMesh.new()
	m.radius = 0.4
	m.height = 1.6
	mi.mesh = m
	mi.position.y = 0.8
	mi.material_override = Look.toon(c)
	var n := Node3D.new()
	n.add_child(mi)
	return n


static func _mat(key: String, make: Callable) -> Material:
	if not _mats.has(key):
		_mats[key] = make.call()
	return _mats[key]


static func _glow(c: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


## 流浪书页: three curled leaves hinged on a spine, ink eyes in a rune circle, a glowing rune ring (bodies.js makePages).
static func _pages(parts: Dictionary) -> Node3D:
	if _page_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var nx := 8
		var ny := 6
		for j in ny:
			for i in nx:
				for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
					var u := float(i + q[0]) / nx
					var v := float(j + q[1]) / ny
					var x := u * 0.5
					var y := (v - 0.5) * 0.62
					st.set_uv(Vector2(u, 1.0 - v))
					st.add_vertex(Vector3(x, y, sin(x * 4.2) * 0.05 + y * y * 0.12))
		st.generate_normals()
		_page_mesh = st.commit()
	var mat := _mat("page", func():
		var m := Look.toon(Color("#f4e6c4"), {"surface": "none"})
		var tex := _page_texture()
		if tex:
			m.set_shader_parameter("albedo_tex", tex)
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = tex
		sm.albedo_color = Color(1, 1, 1)
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.emission_enabled = true
		sm.emission = Color("#3a2a10")
		sm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		return sm)
	var g := Node3D.new()
	var spine := Node3D.new()
	spine.position.y = 0.9
	g.add_child(spine)
	var leaves: Array = []
	for i in 3:
		var hinge := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _page_mesh
		mi.material_override = mat
		mi.scale.x = 1.0 if i == 1 else -1.0
		mi.position.z = (i - 1) * 0.015
		hinge.add_child(mi)
		spine.add_child(hinge)
		leaves.append(hinge)
	var rune := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.12
	tm.outer_radius = 0.155
	tm.rings = 28
	tm.ring_segments = 4
	rune.mesh = tm
	rune.rotation.x = PI * 0.5
	rune.position = Vector3(0.27, 0.02, 0.06)
	rune.scale = Vector3(1, 0.15, 1)
	rune.material_override = _mat("rune", func(): return _glow(Color("#ffb070"), 2.6))
	leaves[1].add_child(rune)
	parts["leaves"] = leaves
	parts["rune"] = rune
	return g


static func _page_texture() -> Texture2D:
	if _mats.has("page_tex"):
		return _mats["page_tex"]
	var W := 128
	var H := 160
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.957, 0.902, 0.769))
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	# handwriting rows
	for row in 13:
		if row > 3 and row < 9:
			continue
		var y := 14 + row * 10
		var px := 12 + rng.randi_range(0, 6)
		while px < 112:
			var w := 4 + rng.randi_range(0, 11)
			for x in range(px, mini(px + w, 118)):
				img.set_pixel(x, y + rng.randi_range(-1, 1), Color(0.2, 0.14, 0.16))
			px += w + 3 + rng.randi_range(0, 4)
	# the rune circle with two ink eyes
	for a in 180:
		var t := a / 180.0 * TAU
		for r in [15.0, 22.0]:
			img.set_pixel(int(64 + cos(t) * r), int(74 + sin(t) * r), Color(0.63, 0.27, 0.16))
	for s in [-1, 1]:
		for dy in range(-4, 5):
			for dx in range(-3, 4):
				if dx * dx / 10.0 + dy * dy / 19.0 <= 1.0:
					img.set_pixel(64 + s * 7 + dx, 72 + dy, Color(0.14, 0.1, 0.17))
		img.set_pixel(65 + s * 7, 70, Color.WHITE)
	# foxing
	for i in 18:
		var cx := rng.randi_range(0, W - 1)
		var cy := rng.randi_range(0, H - 1)
		img.set_pixel(cx, cy, Color(0.59, 0.39, 0.2))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_mats["page_tex"] = tex
	return tex


## 泥沼团: a lumpy wet mud dome with pale eyes, and a crust that shows while baked (bodies.js makeMud).
static func _mud(parts: Dictionary) -> Node3D:
	var g := Node3D.new()
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.6
	sm.height = 0.85
	sm.radial_segments = 20
	sm.rings = 12
	mi.mesh = sm
	mi.position.y = 0.36
	mi.scale = Vector3(1.08, 0.82, 1.08)
	mi.material_override = _mat("mud", func(): return Look.toon(Color("#8a6644"), {"surface": "earth"}))
	g.add_child(mi)
	var crust := MeshInstance3D.new()
	crust.mesh = sm
	crust.position.y = 0.36
	crust.scale = Vector3(1.12, 0.86, 1.12)
	crust.material_override = _mat("crust", func(): return Look.toon(Color("#d9b98c"), {"surface": "stone"}))
	crust.visible = false
	g.add_child(crust)
	for s in [-1, 1]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.07
		em.height = 0.12
		eye.mesh = em
		eye.position = Vector3(0.16 * s, 0.58, 0.46)
		eye.material_override = _mat("mud_eye", func(): return _glow(Color("#fff3d0"), 1.4))
		g.add_child(eye)
	parts["crust"] = crust
	return g


## 迷路的灯火: a warm lantern flame with a halo and two eyes (bodies.js makeLostFlame).
static func _flame(parts: Dictionary) -> Node3D:
	var g := Node3D.new()
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.7
	core.mesh = sm
	core.position.y = 0.45
	core.material_override = _mat("flame", func(): return _glow(Color("#ffa040"), 2.4))
	g.add_child(core)
	var inner := MeshInstance3D.new()
	var sm2 := SphereMesh.new()
	sm2.radius = 0.16
	sm2.height = 0.42
	inner.mesh = sm2
	inner.position.y = 0.42
	inner.material_override = _mat("flame_in", func(): return _glow(Color("#fff0c0"), 3.0))
	g.add_child(inner)
	var halo := OmniLight3D.new()
	halo.light_color = Color("#ffa040")
	halo.light_energy = 1.2
	halo.omni_range = 4.0
	halo.position.y = 0.5
	halo.shadow_enabled = false
	g.add_child(halo)
	for s in [-1, 1]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.04
		em.height = 0.07
		eye.mesh = em
		eye.position = Vector3(0.08 * s, 0.5, 0.25)
		eye.material_override = _mat("flame_eye", func():
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("#3a1a10")
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			return m)
		g.add_child(eye)
	parts["core"] = core
	return g


## A rogue's hat and band in the look's colours on a humanoid (bodies.js dressRogue, simplified: hat + brim + band).
static func dress(e: Foe, look: Dictionary) -> void:
	if e.actor == null or e.parts.has("hat_done"):
		return
	e.parts["hat_done"] = true
	if look.get("hat") == null:
		return
	var hat := Node3D.new()
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.17
	cm.height = 0.42
	cone.mesh = cm
	cone.position.y = 0.3
	cone.rotation.x = -0.25
	cone.material_override = Look.toon(Color.hex(int(look.hat) << 8 | 0xff))
	hat.add_child(cone)
	var brim := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.34
	bm.bottom_radius = 0.34
	bm.height = 0.02
	brim.mesh = bm
	brim.position.y = 0.1
	brim.material_override = cone.material_override
	hat.add_child(brim)
	if look.get("band") != null:
		var band := MeshInstance3D.new()
		var bd := CylinderMesh.new()
		bd.top_radius = 0.165
		bd.bottom_radius = 0.175
		bd.height = 0.05
		band.mesh = bd
		band.position.y = 0.13
		band.material_override = Look.toon(Color.hex(int(look.band) << 8 | 0xff))
		hat.add_child(band)
	e.actor.attach(hat, "head", Vector3(0, 0.12, 0))
	e.parts["hat"] = hat


# ---- clips -----------------------------------------------------------------------------------------------------------

## state -> AnimationPlayer animation (def.clips names the pack clip: 'Idle' matches 'AnimalArmature|Idle').
static func _clip_map(e: Foe) -> Dictionary:
	var out := {}
	var ap := e.anim_player
	if ap == null:
		return out
	var names := ap.get_animation_list()
	var want: Dictionary = e.def.get("clips", {})
	for st in want:
		var c := str(want[st])
		for n in names:
			if n == c or n.ends_with("|" + c):
				out[st] = n
				break
	for st in ["idle", "move", "run", "attack", "hit", "death", "fly"]:
		if out.has(st):
			continue
		var pat: String = {"idle": "Idle", "move": "Walk", "run": "Gallop", "attack": "Attack", "hit": "Hit", "death": "Death", "fly": "Flying"}[st]
		for n in names:
			if n.find(pat) >= 0:
				out[st] = n
				break
	# directional hit reactions where the model has them (the four-legged beasts)
	for n in names:
		if n.ends_with("HitReact_Left"):
			out["hit_l"] = n
		elif n.ends_with("HitReact_Right"):
			out["hit_r"] = n
	if not out.has("run") and out.has("move"):
		out["run"] = out["move"]
	if not out.has("fly") and out.has("idle"):
		out["fly"] = out["idle"]
	return out


## Play a logical state. o: {once, speed, fade, next, restart, layer}. Humanoids go through the Actor.
static func play(e: Foe, state: String, o: Dictionary = {}) -> bool:
	if e.actor:
		var map := {"move": "walk", "attack": "cast_throw", "hit": "hit", "death": "death", "fly": "sit_broom"}
		var s := str(map.get(state, state)) if not e.actor.has(state) else state
		if not e.actor.has(s):
			return false
		if s == e._anim and not o.get("restart", false) and not o.get("once", false):
			return true
		if o.get("layer", "") != "upper" and not o.get("once", false):
			e._anim = s
		return e.actor.play(s, o)
	var ap := e.anim_player
	if ap == null or not e.clips.has(state):
		return false
	var an: String = e.clips[state]
	var once: bool = o.get("once", false)
	if not once and e._anim == state and not o.get("restart", false):
		return true
	if not once and e.busy:
		e._next_state = state
		return true
	var sp := float(o.get("speed", 1.0))
	ap.play(an, float(o.get("fade", 0.2)), sp)
	var a := ap.get_animation(an)
	if once:
		a.loop_mode = Animation.LOOP_NONE
		e.busy = true
		e._one_t = a.length / maxf(0.05, absf(sp))
		e._next_state = str(o.get("next", e._anim if e._anim != "" else "idle"))
	else:
		a.loop_mode = Animation.LOOP_LINEAR
		e._anim = state
	return true


## Per-frame placement + clip bookkeeping + flash / dissolve (web Enemy.render).
static func update(e: Foe, dt: float, t: float) -> void:
	var n := e.node
	if n == null:
		return
	_aura(e)
	Regalia.animate(e)
	var y := e.pos.y - e.sink
	var bob := float(e.def.get("bob", 0.0))
	if bob > 0.0:
		y += sin(t * 2.2 + e.id) * bob
	var p := _pose(e)
	_pose_step(e, p, dt)
	var at := Vector3(e.pos.x, y, e.pos.z)
	if float(p.shud) > 0.0:
		at += p.shud_off
	n.global_position = at
	if e.data.get("_external", false):
		n.rotation.y = e.yaw
	else:
		# the lean (world x / z) as pitch and roll at its feet, in its own frame
		var l: Vector2 = p.l
		var fx := sin(e.yaw)
		var fz := cos(e.yaw)
		n.rotation = Vector3(l.x * fx + l.y * fz, e.yaw, -(l.x * fz - l.y * fx))
	if e.anim_player:
		e.anim_player.speed_scale = 0.0 if e.frozen else e.k * (0.6 if e.stun_t > 0.0 else 1.0)
	if e.busy:
		var clip_rate := e.anim_player.speed_scale if e.anim_player else (0.0 if e.frozen else e.k)
		e._one_t -= dt * clip_rate
		if e._one_t <= 0.0:
			e.busy = false
			var nx := e._next_state
			e._anim = ""
			if not e.dead:
				play(e, nx if nx != "" else "idle")
	# the walk / run blend; never over a one-shot (death, dodge, a fall) or a rider sitting on a broom
	if e.actor and not e.actor.busy and not e.data.get("mounted", false) and not e.data.get("no_loco", false):
		e.actor.move(Vector2(e.move.x, e.move.z).length() * (0.0 if e.frozen else 1.0))
	# the wind-up: a slight swell (look only; web cr.tell exaggerates the clip)
	var b := e.body
	if b and not e.actor:
		var base := float(n.get_meta("base_scale", 1.0))
		var s := base * float(e.data.get("scale_k", 1.0)) * (1.0 + 0.04 * e.tell)
		if e.dissolve_t >= 0.0:
			e.dissolve_t += dt
			var k := clampf(e.dissolve_t / maxf(0.01, e.dissolve_dur), 0.0, 1.0)
			s = base * float(e.data.get("scale_k", 1.0)) * (1.0 - k * k)
		# squash (< 0) and stretch (> 0) keep the volume roughly: what the height loses goes to the girth
		var q := clampf(float(p.s), -0.28, 0.22)
		b.scale = Vector3(1.0 - q * 0.5, 1.0 + q, 1.0 - q * 0.5) * maxf(s, 0.001)
	if e.flash_t > 0.0:
		e.flash_t -= dt
		if e.flash_t <= 0.0:
			_set_overlay(n, null)


# ---- aura -------------------------------------------------------------------------------------------------------------

const AURA_RALLY := Color("#ff8a50")

## A slow drift of motes round a foe that matters (web duel / beasts aura_*): a rallied foe's ember red, an elite's
## affix colour, a rogue mage's element. Only while it fights (aggro, awake); the fx system's emitter, removed with
## the foe (own) or on its defeat (aura_off).
static func _aura(e: Foe) -> void:
	var col = null
	if not e.dead and e.aggro and not e.dormant:
		if e.data.get("rally_aura", false):
			col = AURA_RALLY
		elif e.stardust_wolf:
			col = Color("99efff")
		elif e.elite:
			col = e.data.get("elite_col", Color("#ffe08a"))
		elif e.def.get("humanoid", false) and e.data.get("el") is String and (e.type == "caster" or e.type == "raider"):
			col = CombatShots.EL_COL.get(e.data.el, null)
	var au = e.data.get("_aura")
	if au != null and (col == null or col != e.data.get("_aura_col")):
		aura_off(e)
		au = null
	if col == null:
		return
	if au == null:
		var F = G.sys("fx")
		if F == null or not F.has_method("emitter"):
			return
		au = F.emitter("motes", {"pos": e.center(), "color": col, "radius": maxf(0.5, e.radius * 1.3), "rate": 0.9})
		e.data["_aura"] = au
		e.data["_aura_col"] = col
	au.pos = Vector3(e.pos.x, e.pos.y + e.height * (0.82 if e.stardust_wolf else 0.35), e.pos.z)


static func aura_off(e: Foe) -> void:
	var au = e.data.get("_aura")
	e.data.erase("_aura")
	if au != null and au.has_method("stop"):
		au.stop()


# ---- posture ----------------------------------------------------------------------------------------------------------

## Body language over the clips (look only: the point's motion, the timings and the rules stay as they are). Per foe a
## damped spring leans the node at its feet (a world x / z lean turned into pitch and roll) and squashes the body:
##   wind-up: crouch and rear back with the tell · release: a stretch and a lunge into the blow · each blow: a recoil
##   away from it, a squash, a shudder while the hit-stop holds · knocked back: leans with the slide and kicks up dust
##   where the feet scrape · landing from a fall: a squash and dust · staggered: a slow drunken wobble.
## Heavy foes and bosses answer at 40 %; humanoids lean but never squash. State: e.data._pose (one Dictionary, made once).
const LEAN_MAX := 0.42

static func _pose(e: Foe) -> Dictionary:
	var p = e.data.get("_pose")
	if p == null:
		p = {"l": Vector2.ZERO, "vl": Vector2.ZERO, "s": 0.0, "vs": 0.0, "tell": 0.0, "air": false, "vy": 0.0, "dust": 0.0,
			"shud": 0.0, "shud_k": 0.0, "shud_off": Vector3.ZERO,
			"k": 0.4 if e.def.get("heavy", false) or e.boss else 1.0}
		e.data["_pose"] = p
	return p


## A blow lands: dir is the push (horizontal, unit or zero), n the damage.
static func recoil(e: Foe, dir: Vector3, n: float) -> void:
	if e.node == null or e.data.get("_external", false):
		return
	var p := _pose(e)
	var k := clampf(0.3 + n * 0.014, 0.3, 1.0) * float(p.k)
	if dir.length_squared() > 1e-4:
		p.vl += Vector2(dir.x, dir.z) * k * 7.5
	if not e.actor:
		p.vs -= k * 3.2
	p.shud = 0.14
	p.shud_k = k


## The clip for a blow from dir: the beasts' left / right reactions where the model has them.
static func hit_state(e: Foe, dir: Vector3) -> String:
	if not (e.clips.has("hit_l") and e.clips.has("hit_r")) or dir.length_squared() < 1e-4:
		return "hit"
	# pushed toward its own left (local +x) = struck on its right side
	return "hit_r" if dir.x * cos(e.yaw) - dir.z * sin(e.yaw) > 0.0 else "hit_l"


static func _pose_step(e: Foe, p: Dictionary, dt: float) -> void:
	if e.data.get("_external", false) or dt <= 0.0:
		return
	var C = G.sys("combat")
	var K := float(p.k) * (0.6 if e.actor else 1.0)
	var fwd := Vector2(sin(e.yaw), cos(e.yaw))
	var vh := Vector2(e.vel.x, e.vel.z)
	var sp := vh.length()
	# where the spring pulls: the wind-up's rear, the slide, the stagger's wobble
	var lt := Vector2.ZERO
	var st := 0.0
	if not e.dead:
		if e.atk != null and not e.atk.fired and e.atk.name == "lunge":
			# Hindquarters coil before take-off, forequarters stay low.
			lt += fwd * (0.069 * e.tell * K)
			st -= 0.19 * smoothstep(0.06, 0.85, e.tell)
		elif float(e.data.get("charge", 0.0)) > 0.0:
			lt += fwd * 0.19
			st -= 0.055
		elif e.atk != null and not e.atk.fired and e.atk.name == "slam":
			lt -= fwd * (0.22 * sin(e.tell * 2.85) * K)
			st += 0.066 * sin(e.tell * PI) - 0.13 * smoothstep(0.75, 1.0, e.tell)
		else:
			lt -= fwd * (0.16 * e.tell * K)
			st -= (0.11 if not e.actor else 0.0) * e.tell * K
		if sp > 1.2:
			if e.type == "wolf" and e.reach_hold > 0.0:
				# The leap clip already stretches the neck and shoulders.
				# Follow the ballistic arc with a small pitch instead of
				# rotating the entire animal nose-first into the ground.
				lt -= fwd * (clampf(e.vel.y * 0.026, -0.10, 0.10) * K)
			else:
				lt += vh * ((0.05 if not e.grounded else 0.032) * K)
		if e.stun_t > 0.0:
			var tt: float = C.time if C else 0.0
			lt += Vector2(sin(tt * 7.3 + e.id), cos(tt * 5.9 + e.id)) * 0.09 * K
	# the release: the tell drops from a full wind-up to nothing as the blow goes out
	if float(p.tell) > 0.55 and e.tell == 0.0 and not e.dead:
		p.vl += fwd * ((-0.8 if e.type == "wolf" and e.reach_hold > 0.0 else 3.0) * K)
		if not e.actor:
			p.vs += 2.6 * K
	p.tell = e.tell
	# landing from a fall or a launch
	if not e.fly:
		if not e.grounded:
			p.air = true
			p.vy = e.vel.y
		elif p.air:
			p.air = false
			if float(p.vy) < -3.0:
				var hard := clampf(-float(p.vy) * 0.09, 0.0, 1.0)
				if not e.actor:
					p.vs -= hard * 3.0 * K
				_dust(e, 0.5 + hard * 0.5)
	# dust where the feet scrape through a slide
	if e.grounded and not e.fly and sp > 3.0:
		p.dust -= dt
		if float(p.dust) <= 0.0:
			p.dust = 0.075
			_dust(e, clampf(0.3 + sp * 0.05, 0.3, 0.7))
	# the springs (semi-implicit Euler; dt is the game's, so they hold still through a hit-stop)
	var l: Vector2 = p.l
	var vl: Vector2 = p.vl
	vl += ((lt - l) * 150.0 - vl * 15.0) * dt
	l += vl * dt
	if l.length() > LEAN_MAX:
		l = l.normalized() * LEAN_MAX
		vl *= 0.5
	p.l = l
	p.vl = vl
	var vs := float(p.vs) + ((st - float(p.s)) * 230.0 - float(p.vs) * 17.0) * dt
	p.vs = vs
	p.s = float(p.s) + vs * dt
	# the shudder: a fast jitter while the hit-stop holds the blow (the frame clock runs on through it)
	if float(p.shud) > 0.0:
		var rdt: float = C.rdt if C else dt
		p.shud = float(p.shud) - rdt
		var rt: float = C.rt if C else 0.0
		var a := 0.045 * float(p.shud_k) * clampf(float(p.shud) / 0.14, 0.0, 1.0)
		p.shud_off = Vector3(sin(rt * 97.0 + e.id), 0.0, cos(rt * 83.0 + e.id * 2.0)) * a


static func _dust(e: Foe, k: float) -> void:
	dust_at(e, Vector3(e.pos.x, e.pos.y + 0.05, e.pos.z), k)


## A dust puff at a foe's feet (skids, landings, a body hitting the ground), sized by the foe.
static func dust_at(e: Foe, at: Vector3, k: float) -> void:
	var F = G.sys("fx")
	if F and F.has_method("burst") and F.get("_ready_ok") == true:
		F.burst("dust", at, {"scale": k * clampf(e.radius / 0.6, 0.6, 1.8)})


static func overlay_off(e: Foe) -> void:
	if e.node:
		_set_overlay(e.node, null)


static func flash(e: Foe, sec := 0.07) -> void:
	if e.node == null:
		return
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.albedo_color = Color(1, 0.97, 0.9, 0.55)
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_set_overlay(e.node, _flash_mat)
	e.flash_t = sec


static func _set_overlay(n: Node, m: Material) -> void:
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).material_overlay = m


## Start the death dissolve (creatures shrink away; humanoids play death and fade out).
static func dissolve(e: Foe, dur: float) -> void:
	e.dissolve_t = 0.0
	e.dissolve_dur = dur
