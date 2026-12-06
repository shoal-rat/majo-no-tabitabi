class_name FoeBody
extends RefCounted
## Foe bodies (web src/actors/creature.js createCreature / acquireCreature, src/combat/bodies.js, the rig for humanoids):
##   - creatures: the sculpted pack GLBs (wolf_wild, bat_star, stag_frost, snake_ember, golem_rock) with their own clips,
##     cel-shaded through Look.apply (creature path: cel + ink outline);
##   - procedural: 流浪书页 pages (three leaves round a spine), 泥沼团 mud, 迷路的灯火 lost flame;
##   - humanoids: an Actor (the heroine's rig and clip set) in a rogue's hat and cloak colours.
## Pooled per kind (4 each). FoeBody.build(e) / release(e) / play(e, state, o) / update(e, dt) / flash(e) / dissolve(e).

const MODELS := "res://assets/web/models/"
## asset id -> GLB (the web swaps the pack bodies for the sculpt kit: creature.js KIT_BODY / KIT_OWN, golem-body.js)
const ASSET := {
	"ani_wolf": "sculpt/wolf_wild.glb", "mon_bat": "sculpt/bat_star.glb", "sculpt_froststag": "sculpt/stag_frost.glb",
	"sculpt_embersnake": "sculpt/snake_ember.glb", "mon_golem_big": "sculpt/golem_rock.glb",
	"mon_slime": "creatures/mon_slime.glb", "mon_ghost": "creatures/mon_ghost.glb", "ani_stag": "creatures/ani_stag.glb",
}
const ACTOR_DIR := "res://assets/web/models/chars/"

static var _scenes: Dictionary = {}
static var _pool: Dictionary = {}          # key -> Array[Node3D]
static var _flash_mat: StandardMaterial3D
static var _mats: Dictionary = {}
static var _page_mesh: ArrayMesh


static func key_of(e: Foe) -> String:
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
		var b: Node3D = n.get_meta("body", n)
		b.scale = Vector3.ONE * float(n.get_meta("base_scale", 1.0))
		_pool[key].append(n)
	else:
		n.queue_free()


static func clear_pool() -> void:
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
		var path: String = MODELS + str(ASSET.get(str(e.def.get("asset", "")), "creatures/%s.glb" % e.def.get("asset", "")))
		var ps: PackedScene = _scene(path)
		if ps:
			body = ps.instantiate()
			Look.apply(body, str(e.def.get("asset", "")), {"creature": true})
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
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	return _scenes[path]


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
	var y := e.pos.y
	var bob := float(e.def.get("bob", 0.0))
	if bob > 0.0:
		y += sin(t * 2.2 + e.id) * bob
	n.global_position = Vector3(e.pos.x, y, e.pos.z)
	n.rotation.y = e.yaw
	if e.anim_player:
		e.anim_player.speed_scale = 0.0 if e.frozen else e.k * (0.6 if e.stun_t > 0.0 else 1.0)
	if e.busy:
		e._one_t -= dt * (0.0 if e.frozen else 1.0)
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
		var s := base * float(e.data.get("scale_k", 1.0)) * (1.0 + 0.08 * e.tell)
		if e.dissolve_t >= 0.0:
			e.dissolve_t += dt
			var k := clampf(e.dissolve_t / maxf(0.01, e.dissolve_dur), 0.0, 1.0)
			s = base * float(e.data.get("scale_k", 1.0)) * (1.0 - k * k)
		b.scale = Vector3.ONE * maxf(s, 0.001)
	if e.flash_t > 0.0:
		e.flash_t -= dt
		if e.flash_t <= 0.0:
			_set_overlay(n, null)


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
