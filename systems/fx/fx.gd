extends Node
## G.sys("fx") — spell and world effects, the port of the web src/fx/* (docs/systems/fx.md). Soft anime look: additive
## soft sprites and gentle glows over HDR, smoke and dust that take the sky light, ground pieces draped by Decals.
##
##   burst(name, at, o)            one-shot by name (recipes.gd BURSTS); unknown names make a small puff
##   emitter(name, o) -> handle    continuous (pos settable each frame, rate, active, stop(), remove())
##   flames(max) -> handle         instanced flame cards for many cells: set_cell(i, pos, size, strength), count
##   ring(pos, o)  sigil(pos, o)   expanding ground ring / layered rune circle (draped)
##   circle(pos, o) -> handle      the web's layered rune circle facing any way (circles.gd; every spell:cast draws its own)
##   gust(pos, dir, strength, dur, radius) -> handle   a visual-only puff of wind (hair, robe); gust_at(pos) reads them
##   decal(o) -> handle            persistent draped field look (puddle charged icesheet frost mud lava steam scorch char disc)
##   mark(x, z, r, kind, s)  unmark(x, z, r)   cheap persistent ground marks (pooled, capped by quality)
##   bolt(from, to, o)  beam(o)  trail(o)       lightning, beams, ribbons behind bolts
##   flash(pos, color, energy, dur, range)  light(pos, color, energy, range)   pooled OmniLights
##   sky_flash(color, k)  shake(amount, dur)  shape(o)  element_color(el)  clear()  stats()  step(dt)
##
## Positions are world Vector3; colours Color, int hex (0xRRGGBB) or an element name. Every handle is safe to use after
## it was removed, and calls with a missing world, camera or sky do nothing harmful.

const Specs := preload("res://systems/fx/specs.gd")
const Recipes := preload("res://systems/fx/recipes.gd")
const Parts := preload("res://systems/fx/parts.gd")
const Ground := preload("res://systems/fx/ground.gd")
const Ribbons := preload("res://systems/fx/ribbons.gd")
const Shapes := preload("res://systems/fx/shapes.gd")
const FlamesMod := preload("res://systems/fx/flames.gd")
const Lights := preload("res://systems/fx/lights.gd")
const Circles := preload("res://systems/fx/circles.gd")
const Bodies := preload("res://systems/fx/bodies.gd")

## Element colours (web book.js).
const ELEMENT_COLOR := {
	"fire": Color("#ff7a2a"), "water": Color("#58c6ff"), "ice": Color("#bfefff"), "wind": Color("#b6f5d0"),
	"thunder": Color("#b98cff"), "earth": Color("#c49a6c"), "sun": Color("#ffd27a"), "moon": Color("#b9a8ff"),
	"charm": Color("#fff0c8"), "guard": Color("#ffe6a6"), "shikigami": Color("#fff3d6"), "kinkan": Color("#ffd060"),
	"dark": Color("#8a3cff"),
}
const FAR := 140.0            # particles past this (x the burst's reach) are skipped
const CHARGE_T := 0.9         # web magic.js charge: the circles draw on over .9 s (the spell's charge time)
const GUSTS := 8
const UP := Vector3.UP


## A visual-only puff of wind (web fx.duel.gust → elements addWind {kind: "gust", visual: true}): actors' hair, robe and
## cape lean into it (F.gust_at); nothing is pushed. pos / dir / strength settable; dur INF = until removed.
class Gust:
	extends RefCounted
	var pos := Vector3.ZERO
	var dir := Vector3.UP
	var strength := 9.0
	var radius := 3.5
	var dur := 0.9
	var t := 0.0
	var removed := false

	func remove() -> void:
		removed = true


class Emitter:
	extends RefCounted
	var name := ""
	var pos := Vector3.ZERO
	var rate := 1.0
	var active := true
	var removed := false
	var stopped := false
	var radius := 0.0
	var _fx
	var _layers: Array = []   # [Parts.Slot, base rate]
	var charge_t := -1.0      # a charge (>= 0): its circles and updraft grow with it (web magic.js charge)
	var color := Color("ffe6a8")
	var circles: Array = []   # the charge's [wand circle, ground circle] handles (null when no slot / not on foot)
	var gust = null
	var full := false
	var _pos := Vector3.INF
	var _rate := -1.0
	var _on := true

	## Stop spawning; live particles finish, then the nodes go back to the pool.
	func stop() -> void:
		if _fx and not stopped:
			_fx._emitter_end(self, false)

	## Gone now.
	func remove() -> void:
		if _fx and not removed:
			_fx._emitter_end(self, true)


var now := 0.0
var root: Node3D
var parts
var ground
var ribbons
var shapes
var flames_mod
var lights
var circles
var bodies
var q := 1.0
## live gusts (actors skip gust_at while 0)
var gust_n := 0
var _gusts: Array = []
var _charges: Array = []
var _emitters: Array = []
var _ends := PackedFloat32Array()
var _end_head := 0
var _later: Array = []
var _trauma := 0.0
var _decay := 1.0
var _shake_t := 0.0
var _shaking := false
var _tint: ColorRect
var _tint_col := Color.BLACK
var _tint_t := 0.0
var _tint_dur := 0.0
var _warned := {}
var _ready_ok := false
## rock chunks thrown as physics bodies (systems/physics) instead of sprites
var chunk_bodies := 0


func setup() -> void:
	_build()


func _build() -> void:
	if _ready_ok:
		return
	var qd: Dictionary = G.quality if G.quality is Dictionary else {}
	q = clampf(float(qd.get("particles", qd.get("flora_density", 1.0))), 0.4, 1.3)
	root = Node3D.new()
	root.name = "fx"
	var parent: Node = G.world_root if G.world_root else self
	parent.add_child(root)
	parts = Parts.new()
	parts.setup(root, q)
	ground = Ground.new()
	ground.setup(root, qd)
	ribbons = Ribbons.new()
	ribbons.setup(root)
	shapes = Shapes.new()
	shapes.setup(root)
	flames_mod = FlamesMod.new()
	flames_mod.setup(root)
	lights = Lights.new()
	lights.setup(root)
	circles = Circles.new()
	circles.setup(root, q)
	bodies = Bodies.new()
	bodies.setup(root, q)
	G.on("spell:cast", _on_cast)
	_ends.resize(256)
	var cl := CanvasLayer.new()
	cl.name = "fx_tint"
	cl.layer = -40
	add_child(cl)
	_tint = ColorRect.new()
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cm := CanvasItemMaterial.new()
	cm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_tint.material = cm
	_tint.visible = false
	cl.add_child(_tint)
	_ready_ok = true
	if G.params.has("fx-demo"):
		var demo = load("res://systems/fx/demo.gd").new()
		add_child(demo)


func _process(dt: float) -> void:
	step(dt)


## Advance every effect by dt (game seconds). _process calls it; tests call it to run time forward.
func step(dt: float) -> void:
	if not _ready_ok:
		return
	now += dt
	parts.update(now)
	ground.update(now, dt)
	ribbons.update(now, dt)
	shapes.update(now, dt)
	flames_mod.update(now)
	lights.update(now)
	circles.update(now)
	var S = G.sys("spells")
	var pj = S.get("proj") if S != null else null
	bodies.watch(pj.list if pj != null else null)
	bodies.update(now, dt)
	for e in _charges:
		_charge_step(e, dt)
	if gust_n > 0:
		_gust_step(dt)
	_sync_emitters()
	if _later.size() > 0:
		var i := _later.size() - 1
		while i >= 0:
			var l: Array = _later[i]
			if now >= float(l[0]):
				_later.remove_at(i)
				burst(l[1], l[2], l[3])
			i -= 1
	_shake_step(dt)
	if _tint_t > 0.0:
		_tint_t = maxf(0.0, _tint_t - dt)
		var k := _tint_t / maxf(_tint_dur, 1e-3)
		_tint.color = _tint_col * (k * k)
		_tint.visible = _tint_t > 0.0


# ---- helpers ----

func element_color(el: String) -> Color:
	return ELEMENT_COLOR.get(el, Color.WHITE)


## Any colour-ish value -> sRGB Color (or def).
func _col(v, def: Color) -> Color:
	if v is Color:
		return v
	if v is int or v is float:
		var h := int(v)
		if h < 0:
			return def
		return Color.hex(((h & 0xffffff) << 8) | 0xff)
	if v is String:
		if ELEMENT_COLOR.has(v):
			return ELEMENT_COLOR[v]
		return Color.from_string(v, def)
	return def


static func _v4(c: Color) -> Vector4:
	var l := c.srgb_to_linear()
	return Vector4(l.r, l.g, l.b, 1.0)


func _cam() -> Camera3D:
	var c: Camera3D = G.camera
	if c and is_instance_valid(c) and c.is_inside_tree():
		return c
	return null


static func _aim(v: Vector3) -> Basis:
	if v.length_squared() < 1e-8:
		return Basis()
	v = v.normalized()
	if v.dot(UP) > 0.9999:
		return Basis()
	if v.dot(UP) < -0.9999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(UP, v))


func _warn(kind: String, name: String) -> void:
	var k := kind + ":" + name
	if not _warned.has(k):
		_warned[k] = true
		print("[fx] unknown %s \"%s\" (%s)" % [kind, name, "a small puff instead" if kind == "burst" else "an inert handle"])


# ---- bursts ----

func burst(name: String, at: Vector3, o := {}) -> void:
	if not _ready_ok:
		return
	var steps = Recipes.BURSTS.get(name)
	if steps == null:
		_warn("burst", name)
		steps = Recipes.BURSTS["_puff"]
	if o == null:
		o = {}
	var sc := maxf(0.05, float(o.get("scale", 1.0)))
	var power := clampf(float(o.get("power", 1.0)), 0.25, 3.0)
	var reach := float(Recipes.BIG.get(name, 1.0)) * sc
	var cam := _cam()
	var dist := 30.0
	var on_screen := true
	if cam:
		dist = cam.global_position.distance_to(at)
		on_screen = dist < reach * 2.5 + 4.0 or cam.is_position_in_frustum(at)
	var gy := Ground.ground_y(at.x, at.z, at.y)
	var grounded := bool(o.get("grounded", absf(at.y - gy) < 0.8 * maxf(1.0, sc)))
	# web recipes.js near(): the kit's ground marks lie under a blast within 1.6 m (x scale) of the ground, as a crater
	# dug under it a moment before (its ground then lower than `grounded` allows) still leaves its scorch
	var near_g := absf(at.y - gy) < 1.6 * maxf(1.0, sc)
	var dir: Vector3 = o.get("dir", Vector3.ZERO) if o.get("dir") is Vector3 else Vector3.ZERO
	var normal := UP
	if o.get("normal") is Vector3 and o.normal.length_squared() > 1e-6:
		normal = o.normal.normalized()
	elif name.begins_with("hit_") and dir.length_squared() > 1e-6 and not grounded:
		normal = -dir.normalized()
	if dir.length_squared() < 1e-6:
		dir = normal
	var b_norm := _aim(normal)
	var b_dir := _aim(dir)
	var lod := 1.0 if dist < 40.0 else maxf(0.2, 40.0 / (dist / maxf(1.0, reach)))
	var k := q * float(o.get("count", 1.0)) * lod * power
	var do_parts := on_screen and dist < FAR * maxf(1.0, reach * 0.5)
	var has_col := o.has("color") and o.color != null
	var ccol := _col(o.get("color"), Color.WHITE)
	var c2 := _col(o.get("color2"), Color("#bfefff"))
	var radius_k := float(o.get("radius", 0.0))
	var end := now
	# web fx.js burst(): every hit within 65 m throws 4 ballistic impact trails of its colour (fireVolumes.js)
	if name.begins_with("hit_") and do_parts and dist < 65.0 and k > 0.15:
		var tc: Color = ccol if has_col else ELEMENT_COLOR.get(name.substr(4), Color("ffd38a"))
		ribbons.impact_trails(at, normal, sc * 0.65, tc, 4)
	var thermal := not has_col or _is_fire(ccol)
	for st in steps:
		var op: String = st[0]
		var at_k := op.find("@")
		if at_k >= 0:
			var fl := op.substr(at_k + 1)
			if (fl.contains("g") and not (near_g if op.begins_with("mark") else grounded)) or (fl.contains("t") and not thermal) \
					or (fl.contains("n") and thermal):
				continue
			op = op.substr(0, at_k)
		match op:
			"p":
				if not do_parts:
					continue
				var spec: String = st[1]
				var n := float(st[2]) * k
				# the rock chunks fly as Jolt bodies near the camera (systems/physics): they bounce, roll and settle
				# instead of falling through the ground; far away (or with no physics system) they stay sprites
				if spec == "chunks":
					if o.get("chunks") == false:
						continue
					var ph = G.sys("physics")
					if ph and ph.has_method("chunks") and ph.near_camera(at):
						var cn := int(n)
						if randf() < n - float(cn):
							cn += 1
						var cs := Specs.get_spec("chunks")
						chunk_bodies += ph.chunks(at, (b_dir if (int(st[5]) if st.size() > 5 else 0) == 1 else b_norm) * (sc * (float(st[3]) if st.size() > 3 else 1.0)), cn,
							{"size": cs.size, "speed": cs.speed, "cone": cs.cone, "col": cs.col, "col2": cs.col2})
						continue
				var size := float(st[3]) if st.size() > 3 else 1.0
				var cv = st[4] if st.size() > 4 else -1
				var aim := int(st[5]) if st.size() > 5 else 0
				var tint := Vector4.ZERO
				var tintable := bool(Specs.SPECS.get(spec, {}).get("tint", true))
				var ci := int(cv)
				if ci == Recipes.C2:
					tint = _v4(c2)
				elif ci >= 0 and (ci & Recipes.FIXED) != 0:
					tint = _v4(_col(ci & 0xffffff, Color.WHITE))
				elif has_col and tintable:
					tint = _v4(ccol)
				elif ci >= 0:
					tint = _v4(_col(ci, Color.WHITE))
				var bb: Basis = b_dir if aim == 1 else (Basis() if aim == 2 else b_norm)
				var sz := sc * size
				if radius_k > 0.0 and spec in ["dust_ring", "crown", "ripple", "runes", "rise"]:
					sz = maxf(sz, radius_k * size * 0.5)
				var e: float = parts.fire(spec, at, bb * sz, n, tint)
				end = maxf(end, e)
			"light":
				if dist > 160.0:
					continue
				var lc := _step_col(st[1], has_col, ccol)
				# web X.light: candela x power x max(1, scale^2), reach x sqrt(scale), then the flash budget
				lights.flash_cd(at + normal * 0.6 * sc, lc, float(st[2]) * power * maxf(1.0, sc * sc), float(st[3]), float(st[4]) * sqrt(maxf(sc, 0.3)))
			"shake":
				var near := 8.0 + 6.0 * sc
				var far := near + 45.0 * sc
				var kk := 1.0 - smoothstep(near, far, dist)
				if kk > 0.0:
					shake(float(st[1]) * kk * sqrt(power), float(st[2]))
			"ring":
				if dist > FAR * 1.5:
					continue
				ground.ring(at, float(st[1]) * sc, _step_col(st[2], has_col, ccol), float(st[3]), float(st[4]), 0.16, 2.6 * minf(1.2, sqrt(power)))
				end = maxf(end, now + float(st[3]) + float(st[4]))
			"disc":
				if dist > FAR * 1.5:
					continue
				ground.disc(at, float(st[1]) * sc, _step_col(st[2], has_col, ccol), float(st[3]), float(st[4]) * minf(1.2, power))
				end = maxf(end, now + float(st[3]))
			"sigil":
				if dist > FAR:
					continue
				# web X.sigil: the layered circle (circles.js) flat on the ground, else facing the burst's normal
				circles.sigil(Vector3(at.x, gy + 0.07, at.z) if grounded else at, UP if grounded else normal, float(st[1]) * sc,
					_step_col(st[2], has_col, ccol), float(st[3]), (float(st[4]) if st.size() > 4 else 1.0) * 1.3, 0.7)
				end = maxf(end, now + float(st[3]))
			"mark":
				# the kit's eroding disc (systems/marks stains, web kit.mark) where the marks system draws the kind
				var mk = G.sys("marks")
				if not (mk and mk.has_method("stain") and mk.stain(at.x, at.z, at.y, float(st[1]) * sc, st[2], float(st[3]))):
					ground.mark(at.x, at.z, float(st[1]) * sc, st[2], 1.0, float(st[3]))
			"shock":
				# web thermalBlast K.shock(P0, sc 2.4, {up: normal, dur .28, width .055, I .8}): drawn round the burst
				# whether or not it sits on the ground (the client's flat ground ring needed the 0.8 m test)
				if not do_parts:
					continue
				shapes.add({"kind": "ring", "pos": at, "up": normal, "radius": float(st[1]) * sc, "life": float(st[3]),
					"width": float(st[4]), "grow0": 0.25, "grow": 1.0, "alpha": float(st[5]) * 0.625}, _step_col(st[2], has_col, ccol))
				end = maxf(end, now + float(st[3]))
			"shape":
				if not do_parts:
					continue
				var kind: String = st[1]
				var p := at
				if kind == "dome":
					p = Vector3(at.x, gy, at.z) if grounded else at
				shapes.add({"kind": kind, "pos": p, "radius": float(st[2]) * sc, "life": float(st[4]), "grow": float(st[5]), "alpha": float(st[6]), "height": float(st[7]) * sc}, _step_col(st[3], has_col, ccol))
				end = maxf(end, now + float(st[4]))
			"arc":
				if not do_parts:
					continue
				var ac := _step_col(st[3], has_col, ccol)
				for i in int(st[1]):
					var d := Vector3(randf() * 2.0 - 1.0, randf() * 2.0 - 1.0, randf() * 2.0 - 1.0).normalized()
					if d.dot(normal) < 0.0:
						d = -d
					var L := float(st[2]) * sc * (0.55 + 0.45 * randf())
					ribbons.bolt(at, at + d * L, ac, 0.14 * sqrt(sc), float(st[4]), 0, 1.3)
			"trails":   # ["trails", radius k, count]: the web's ballistic impact trails (fireVolumes.js impactTrails)
				if not do_parts:
					continue
				ribbons.impact_trails(at, normal, float(st[1]) * sc, Color("ff771e"), roundi(float(st[2]) * clampf(q, 0.0, 1.0)))
			"bloom":
				if not do_parts:
					continue
				flames_mod.bloom(at, normal, float(st[1]) * sc, int(st[2]) != 0, q)
				end = maxf(end, now + (0.72 if int(st[2]) != 0 else 0.52) * 1.6)
			"later":
				var o2 := o.duplicate()
				o2["scale"] = sc * float(st[6])
				_later.append([now + float(st[1]), st[2], at + Vector3(float(st[3]), float(st[4]), float(st[5])) * sc, o2])
	_ends[_end_head] = maxf(end, now + 0.05)
	_end_head = (_end_head + 1) % _ends.size()


func _step_col(v, has_col: bool, ccol: Color) -> Color:
	var ci := int(v)
	if ci >= 0 and (ci & Recipes.FIXED) != 0:
		return _col(ci & 0xffffff, Color.WHITE)
	if has_col:
		return ccol
	return _col(ci, Color.WHITE)


# ---- emitters ----

func emitter(name: String, o := {}) -> Object:
	var e := Emitter.new()
	e._fx = self
	e.name = name
	if o == null:
		o = {}
	e.pos = o.get("pos", Vector3.ZERO) if o.get("pos") is Vector3 else Vector3.ZERO
	e.rate = float(o.get("rate", 1.0))
	e.active = bool(o.get("active", true))
	if name == "charge" and _ready_ok:
		e.charge_t = 0.0
		e.color = _col(o.get("color"), Color("ffe6a8"))
		_charges.append(e)
	if not _ready_ok:
		e.removed = true
		e.stopped = true
		return e
	var layers = Recipes.EMITTERS.get(name)
	if layers == null:
		_warn("emitter", name)
		e.removed = true
		e.stopped = true
		return e
	var sc := maxf(0.05, float(o.get("scale", 1.0)))
	var has_col := o.has("color") and o.color != null
	var tint := _v4(_col(o.get("color"), Color.WHITE)) if has_col else Vector4.ZERO
	var all: Array = layers
	if name == "tornado":
		var el := str(o.get("el", ""))
		if Recipes.TORNADO_EL.has(el):
			all = layers + [[Recipes.TORNADO_EL[el], 1.0, false, "rh"]]
			if not has_col:
				tint = _v4(ELEMENT_COLOR[el].lerp(Color.WHITE, 0.35))
	e.radius = float(o.get("radius", 0.0))
	for L in all:
		var spec: String = L[0]
		var bs: Dictionary = parts.base(spec).get("s", {})
		if bs.is_empty():
			continue
		var sized: String = L[3]
		var r0 := float(bs.r)
		var h0 := float(bs.h)
		var r := r0 * sc
		var h := h0 * sc
		var area := 1.0
		if sized.contains("r") and o.has("radius"):
			r = maxf(0.05, float(o.radius))
			var kr := r / maxf(r0 * sc, 0.05)
			area = kr * kr if int(bs.shape) != 1 else kr
		if sized.contains("h") and o.has("height"):
			h = maxf(0.1, float(o.height))
			if int(bs.shape) == 3:
				area *= h / maxf(h0 * sc, 0.1)
		var sl = parts.hold(spec, area)
		if sl == null:
			continue
		var nd: GPUParticles3D = sl.node
		nd.global_transform = Transform3D(Basis() * sc, e.pos)
		if sized.contains("r"):
			sl.mat.set_shader_parameter("radius", r / sc)
		if sized.contains("h"):
			sl.mat.set_shader_parameter("height", h / sc)
		if spec == "e_rain" and o.has("height"):
			sl.mat.set_shader_parameter("life", Vector2(h / 19.0, h / 17.0) / sc)
			nd.lifetime = h / 17.0 / sc + 0.05
			nd.restart()
			nd.emitting = true
		if bool(L[2]) and tint.w > 0.0:
			sl.mat.set_shader_parameter("tint", tint)
		var R := r + 2.0
		nd.visibility_aabb = AABB(Vector3(-R, -R - 2.0, -R) / sc, Vector3(R * 2.0, h + R * 2.0 + 8.0, R * 2.0) / sc)
		nd.amount_ratio = clampf(0.5 * e.rate * float(L[1]), 0.0, 1.0)
		nd.emitting = e.active
		e._layers.append([sl, float(L[1])])
	e._pos = e.pos
	e._rate = e.rate
	e._on = e.active
	_emitters.append(e)
	return e


func _emitter_end(e: Emitter, kill: bool) -> void:
	if e.charge_t >= 0.0:
		_charge_end(e)
	for l in e._layers:
		parts.drop(l[0], kill)
	e._layers.clear()
	e.stopped = true
	e.active = false
	if kill:
		e.removed = true
	_emitters.erase(e)


func _sync_emitters() -> void:
	var cam := _cam()
	var cp := cam.global_position if cam else Vector3.ZERO
	for e in _emitters:
		var em: Emitter = e
		var on := em.active
		if cam and on:
			on = cp.distance_to(em.pos) < FAR + em.radius + 20.0
		if em.pos != em._pos:
			em._pos = em.pos
			for l in em._layers:
				l[0].node.global_position = em.pos
		if em.rate != em._rate:
			em._rate = em.rate
			for l in em._layers:
				l[0].node.amount_ratio = clampf(0.5 * em.rate * float(l[1]), 0.0, 1.0)
		if on != em._on:
			em._on = on
			for l in em._layers:
				l[0].node.emitting = on


# ---- the rest of the API ----

func flames(max_cells: int) -> Object:
	if not _ready_ok:
		return null
	return flames_mod.add(max_cells)


func ring(pos: Vector3, o := {}) -> void:
	if not _ready_ok:
		return
	if o == null:
		o = {}
	ground.ring(pos, float(o.get("radius", 4.0)), _col(o.get("color"), Color.WHITE), float(o.get("dur", 0.5)), float(o.get("delay", 0.0)), float(o.get("width", 0.16)), float(o.get("intensity", 1.0)) * 2.6)


## web fx.sigil: the layered rune circle flat on the ground under pos (o.y: at that height), drawing itself on, turning
## and fading (circles.gd sigil). o: radius 2, color or el, dur 1.5 (0 = held: remove() it), intensity 1, spin .7.
## Returns the circle's handle when held, else true; null without a slot.
func sigil(pos: Vector3, o := {}):
	if o == null:
		o = {}
	if not _ready_ok:
		return null
	var def := Color("#ffd98a")
	if o.get("el") is String and ELEMENT_COLOR.has(o.el):
		def = ELEMENT_COLOR[o.el]
	var y := float(o.y) if o.has("y") else _ground_y(pos.x, pos.z, pos.y) + 0.07
	return circles.sigil(Vector3(pos.x, y, pos.z), UP, float(o.get("radius", 2.0)), _col(o.get("color"), def), float(o.get("dur", 1.5)),
		float(o.get("intensity", 1.0)) * 1.3, float(o.get("spin", 0.7)) * 1.1)


## The web's layered magic circle (circles.js) anywhere, facing o.normal (or o.dir; default up). o: radius 1, color
## (Color / hex / element), intensity 1.4, spin .9, layers (mask: 1 outer band, 2 star, 4 inner ring, 8 core; 15 all),
## dur .8, out_dur, out "flare" | "collapse" | "fade", draw .22 (s to draw on), fill, delay, ground (flat on the ground
## below pos), handle (held: a Handle with pos, normal, radius, charge, release(style, dur), kill(), alive). Returns
## the Handle with o.handle, else true; null when every slot is held.
func circle(pos: Vector3, o := {}):
	if not _ready_ok:
		return null
	if o == null:
		o = {}
	var c := o.duplicate()
	var def := Color("#ffd98a")
	c.color = _col(o.get("color"), def)
	var n = o.get("normal", o.get("dir", UP))
	c.normal = n if n is Vector3 else UP
	c.pos = pos
	if o.get("ground", false):
		c.pos = Vector3(pos.x, _ground_y(pos.x, pos.z, pos.y) + 0.07, pos.z)
		c.normal = UP
	if not c.has("spin"):
		c.spin = 0.9
	if not c.has("dur"):
		c.dur = 0.8
	if not c.has("draw"):
		c.draw = 0.22
	return circles.add(c)


func _ground_y(x: float, z: float, y: float) -> float:
	var w = G.sys("world")
	if w and w.has_method("height_at"):
		return float(w.height_at(x, z))
	return y


## web magic.js onCast: the circles (circles.cast: a charge's lingering ones flare), then the release at the wand — a
## shock ring round the hand facing the cast and a short flash — and the element's signature there (fire: a small bloom
## of flame cards; thunder: two or three short arcs; wind and ice draw theirs in systems/marks). A big cast at her feet
## adds a thin shock ring running out, a ring of dust, a column of light, the rush of air that lifts her hair and robe,
## and sparkle hanging in the air at the wand.
func _on_cast(e) -> void:
	if not _ready_ok or not (e is Dictionary) or not (e.get("pos") is Vector3):
		return
	var cam := _cam()
	var P: Vector3 = e.pos
	var F = circles.cast(e, cam.global_position if cam else P, _ground_y)
	var sp := str(e.get("spell", ""))
	if sp == "guard" or sp == "charm" or (cam and cam.global_position.distance_to(P) > Circles.FAR):
		return
	var el := "sun" if sp in ["shikigami", "kinkan"] else sp
	if not Circles.COL.has(el):
		return
	var big := str(e.get("form", "")) == "big" or sp == "shikigami" or sp == "kinkan"
	var col := Color.hex((int(Circles.COL[el]) << 8) | 0xff)
	var D: Vector3 = e.dir if e.get("dir") is Vector3 and (e.dir as Vector3).length_squared() > 1e-8 else UP
	D = D.normalized()
	# the release (web K.shock(P, big ? 1.1 : .6, col, {up: D, dur: big ? .35 : .22, width: .3, I: 2}), fx.flash)
	shapes.add({"kind": "ring", "pos": P, "up": D, "radius": 1.1 if big else 0.6, "life": 0.35 if big else 0.22,
		"width": 0.3, "grow0": 0.25, "grow": 1.0, "alpha": 1.25}, col)
	lights.flash_cd(P, col, 40.0 if big else 14.0, 0.3 if big else 0.16, 9.0 if big else 5.0)
	match el:
		"fire":   # web combustion.bloom at the hand (flame cards: elements/flames.js burst)
			flames_mod.bloom(P, D, 0.58 if big else 0.29, false, q)
		"thunder":   # web fx.lightning to 2 / 3 points .6-1.3 m round the hand, no impact, no branches, .12 s
			for i in 3 if big else 2:
				var d := Vector3(randf_range(-1.0, 1.0), randf_range(-0.2, 1.0), randf_range(-1.0, 1.0)).normalized()
				ribbons.bolt(P, P + d * randf_range(0.6, 1.3), col, 0.1, 0.12, 0, 2.0)
	if F is Vector3:
		# a big release under her (her feet: the ground circle's centre)
		ring(F, {"radius": 2.6, "color": col, "dur": 0.45, "delay": 0.08, "width": 0.06, "intensity": 0.5})
		burst("dust_ring", F, {"scale": 0.9})
		shape({"kind": "column", "pos": F, "radius": 0.65, "height": 2.2, "color": col, "alpha": 0.8, "life": 0.5, "grow": 1.1})
		# hair and robe lift in the rush of the release (web fx.duel.gust(F + 1 m up, (-D.x .55, .85, -D.z .55), 11, .9,
		# 3.2)); sparkle hangs in the air after it
		gust(F + UP, Vector3(-D.x * 0.55, 0.85, -D.z * 0.55), 11.0, 0.9, 3.2)
		burst("sparkle_hang", P, {"color": col, "scale": 1.0})


func _exit_tree() -> void:
	G.off("spell:cast", _on_cast)


func decal(o := {}) -> Object:
	if o == null:
		o = {}
	if not _ready_ok:
		return null
	var style := str(o.get("style", "disc"))
	var h = ground.field(o, _col(o.get("color"), Color.WHITE), style)
	if o.has("color2"):
		h.color2 = _col(o.color2, Color.WHITE)
	return h


func mark(x: float, z: float, r: float, kind: String, s := 1.0) -> void:
	if _ready_ok:
		ground.mark(x, z, r, kind, s, 0.0)


func unmark(x: float, z: float, r: float) -> void:
	if _ready_ok:
		ground.unmark(x, z, r)


func bolt(from: Vector3, to: Vector3, o := {}) -> void:
	if not _ready_ok:
		return
	if o == null:
		o = {}
	var col := _col(o.get("color"), ELEMENT_COLOR.thunder)
	var dur := float(o.get("dur", 0.25))
	var cam := _cam()
	if cam and cam.global_position.distance_to((from + to) * 0.5) > FAR * 2.0:
		return
	ribbons.bolt(from, to, col, float(o.get("width", 0.36)), dur, int(o.get("branches", 3)), float(o.get("intensity", 1.6)), float(o.get("ground_radius", 0.0)))
	if o.get("impact", true):
		var t := _v4(col)
		parts.fire("flash", to, Basis() * 0.9, 1.0, t)
		parts.fire("sparks", to, Basis(), 14.0 * q, _v4(col.lerp(Color.WHITE, 0.5)))
		lights.flash(to + Vector3(0, 0.5, 0), col, 6.0, dur * 1.2, 16.0)


func beam(o := {}) -> Object:
	if o == null:
		o = {}
	var def := Color("#ffd27a")
	if o.get("el") is String and ELEMENT_COLOR.has(o.el):
		def = ELEMENT_COLOR[o.el]
	if not _ready_ok:
		var b = Ribbons.Beam.new()
		b.removed = true
		return b
	return ribbons.beam(o, _col(o.get("color"), def))


func trail(o := {}) -> Object:
	if o == null:
		o = {}
	if not _ready_ok:
		var t = Ribbons.Trail.new()
		t.removed = true
		return t
	if o.get("style") == "comet":
		o = o.duplicate()
		o.color2 = _col(o.get("color2", o.get("color")), Color("#ffd27a"))
	return ribbons.trail(o, _col(o.get("color"), Color("#fff3c4")))


func flash(pos: Vector3, color = Color.WHITE, energy := 4.0, dur := 0.25, range := 12.0) -> void:
	if _ready_ok:
		lights.flash(pos, _col(color, Color.WHITE), energy, dur, range)


## the web's flash (fx/lights.js): candela as the web asks, budgeted and reach-capped in lights.gd flash_cd
func flash_cd(pos: Vector3, color = Color.WHITE, candela := 40.0, dur := 0.25, range := 12.0) -> void:
	if _ready_ok:
		lights.flash_cd(pos, _col(color, Color.WHITE), candela, dur, range)


## a fire-coloured burst (the book's ff7a2a, the web's element ff8a2a) is thermal (web recipes.js thermal())
static func _is_fire(c: Color) -> bool:
	return absf(c.r - 1.0) < 0.03 and c.g > 0.45 and c.g < 0.57 and absf(c.b - 0.165) < 0.04


func light(pos: Vector3, color = Color.WHITE, energy := 2.0, range := 8.0, decay := 1.2) -> Object:
	if not _ready_ok:
		var l = Lights.Light.new()
		l.removed = true
		return l
	return lights.light(pos, _col(color, Color.WHITE), energy, range, decay)


func sky_flash(color = Color.WHITE, k := 0.15) -> void:
	var c := _col(color, Color.WHITE)
	var sky = G.sys("sky")
	if sky and sky.has_method("flash"):
		sky.flash(c, 0.15 + k * 1.2)
	if _tint:
		_tint_col = Color(c.r, c.g, c.b, 1.0) * clampf(k * 0.6, 0.0, 0.6)
		_tint_col.a = 1.0
		_tint_dur = 0.08 + k * 0.8
		_tint_t = _tint_dur
		_tint.visible = true


func shake(amount: float, dur := 0.3) -> void:
	if not (amount > 0.0):
		return
	_trauma = minf(1.0, _trauma + amount)
	_decay = maxf(_trauma / maxf(dur, 0.05), 0.4)


func _shake_amount() -> float:
	var sv = G.sys("save")
	if sv and sv.has_method("setting"):
		var v = sv.setting("shake", true)
		if v is bool:
			return 1.0 if v else 0.0
		if v is float or v is int:
			return float(v)
	return 1.0


func _shake_step(dt: float) -> void:
	var cs = G.sys("camera")
	if _trauma <= 0.0:
		if _shaking:
			_shaking = false
			if cs:
				cs.set("shake", Vector3.ZERO)
		return
	_shake_t += dt
	_trauma = maxf(0.0, _trauma - _decay * dt)
	var cam := _cam()
	if cs == null or cam == null:
		return
	var k := _trauma * _trauma * 0.55 * _shake_amount()
	var t := _shake_t
	var nx := sin(t * 41.3) * 0.55 + sin(t * 23.1 + 1.7) * 0.3 + sin(t * 67.7 + 4.1) * 0.15
	var ny := sin(t * 37.9 + 2.3) * 0.55 + sin(t * 19.7 + 0.4) * 0.3 + sin(t * 71.3 + 5.2) * 0.15
	var b := cam.global_transform.basis
	cs.set("shake", b.x.normalized() * nx * k + b.y.normalized() * ny * k)
	_shaking = true


func shape(o := {}) -> Object:
	if o == null:
		o = {}
	if not _ready_ok:
		var s = Shapes.Shape.new()
		s.removed = true
		return s
	return shapes.add(o, _col(o.get("color"), Color.WHITE))


## Drop everything on screen (scene changes, tests).
func clear() -> void:
	if not _ready_ok:
		return
	for e in _emitters.duplicate():
		e.remove()
	_emitters.clear()
	_later.clear()
	parts.clear()
	ground.clear()
	ribbons.clear()
	shapes.clear()
	flames_mod.clear()
	lights.clear()
	circles.clear()
	bodies.clear()
	for e in _charges:
		e.charge_t = -1.0
	_charges.clear()
	for g in _gusts:
		g.removed = true
	_gusts.clear()
	gust_n = 0
	for i in _ends.size():
		_ends[i] = 0.0
	_trauma = 0.0
	_shake_step(0.0)
	_tint_t = 0.0
	if _tint:
		_tint.visible = false


## Counters for tests and the debug overlay (O(pools); not for every frame).
func stats() -> Dictionary:
	if not _ready_ok:
		return {"bursts": 0, "emitters": 0, "decals": 0, "marks": 0, "lights": 0, "particles_live": 0}
	var live := 0
	for e in _ends:
		if e > now:
			live += 1
	var pc: Dictionary = parts.counts()
	var gc: Dictionary = ground.counts()
	var rc: Dictionary = ribbons.counts()
	return {
		"bursts": live, "emitters": _emitters.size(), "decals": gc.decals, "marks": gc.marks, "sigils": gc.sigils + circles.sigils(),
		"rings": gc.rings, "lights": lights.counts(), "shapes": shapes.counts(), "flames": flames_mod.counts(),
		"beams": rc.beams, "segments": rc.segments, "particles_live": pc.particles, "particle_nodes": pc.nodes,
		"particle_busy": pc.busy, "particle_held": pc.held, "particle_fires": pc.fires, "decal_nodes": gc.nodes, "shake": _trauma,
		"circles": circles.live(), "circles_spawned": circles.spawned, "bodies": bodies.count(), "gusts": gust_n,
		"chunk_bodies": chunk_bodies,
	}


# ---- the charge (web magic.js charge) ------------------------------------------------------------------------------

## A charge emitter's circles: one grows at the wand facing her aim (its layers drawing on as the charge builds), on
## foot a ground circle under her from a third of the way, and an updraft at her feet lifts her hair and robe.
func _charge_step(e: Emitter, dt: float) -> void:
	e.charge_t += dt
	var k := minf(1.0, e.charge_t / CHARGE_T)
	var P = G.sys("player")
	var pp: Vector3 = P.pos if P != null and P.get("pos") is Vector3 else e.pos
	var near: bool = P != null and e.pos.distance_squared_to(pp) < 9.0
	var D := Vector3.ZERO
	var S = G.sys("spells") if near else null
	if S != null and S.get("aim") is Dictionary and S.aim.get("dir") is Vector3:
		D = S.aim.dir
	if D.length_squared() < 1e-6:
		var cam := _cam()
		D = -cam.global_transform.basis.z if cam else Vector3(0, 0, 1)
	D = D.normalized()
	if e.circles.is_empty():   # once per charge
		var v = circle(e.pos, {"normal": D, "radius": 0.45, "color": e.color, "handle": true, "charge": 0.0, "spin": 1.7,
			"intensity": 1.45, "layers": 15})
		var g = null
		if near and not bool(P.get("on_broom")) and pp.y - _ground_y(pp.x, pp.z, pp.y) < 1.5:
			g = circle(pp, {"ground": true, "radius": 1.3, "color": e.color, "handle": true, "charge": 0.0, "spin": 0.8,
				"intensity": 0.95, "layers": 15})
		e.circles = [v if v is Object else null, g if g is Object else null]
		if P != null:
			e.gust = gust(pp, UP, 2.0, INF, 2.6)
	var ee := 1.0 - (1.0 - k) * (1.0 - k)
	var v = e.circles[0]
	var g = e.circles[1]
	if v != null:
		v.pos = e.pos + D * (0.62 + 0.18 * ee) + Vector3(0.0, 0.06, 0.0)
		v.normal = D
		v.radius = 0.42 + 0.48 * ee
		v.charge = k * 1.04
	if g != null:
		g.pos = Vector3(pp.x, _ground_y(pp.x, pp.z, pp.y) + 0.07, pp.z)
		g.radius = 1.25 + 1.05 * ee
		g.charge = maxf(0.0, (k - 0.3) / 0.7) * 1.04
	if e.gust != null:
		e.gust.pos = pp
		e.gust.strength = 2.0 + 7.0 * ee
	if k >= 1.0 and not e.full:
		e.full = true
		if v != null:
			v.set_intensity(1.85)
		if g != null:
			g.set_intensity(1.15)


## The charge ends: its circles linger for the cast (circles.linger), else fold away; the updraft stops.
func _charge_end(e: Emitter) -> void:
	_charges.erase(e)
	e.charge_t = -1.0
	for h in e.circles:
		if h != null and not circles.linger(h):
			h.release("collapse", 0.22)
	e.circles.clear()
	if e.gust != null:
		e.gust.remove()
		e.gust = null


# ---- gusts (web fx.duel.gust: a visual-only wind field) ------------------------------------------------------------

## A visual gust: pos, dir, strength (m/s at the centre), dur (s; INF until removed), radius (m).
func gust(pos: Vector3, dir := Vector3.UP, strength := 9.0, dur := 0.9, radius := 3.5) -> Gust:
	var g := Gust.new()
	g.pos = pos
	g.dir = dir.normalized() if dir.length_squared() > 1e-8 else UP
	g.strength = strength
	g.dur = dur
	g.radius = radius
	if not _ready_ok:
		g.removed = true
		return g
	if _gusts.size() >= GUSTS:
		_gusts[0].removed = true
		_gusts.remove_at(0)
	_gusts.append(g)
	gust_n = _gusts.size()
	return g


## The visual gusts at a point, m/s (web weather.js addField, kind gust): within the radius, strongest at the centre,
## rising over .6 s, flaring up and fading over its life. Zero when none is near.
func gust_at(p: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for g in _gusts:
		var r2: float = g.radius * g.radius
		var d2: float = p.distance_squared_to(g.pos)
		if d2 >= r2 or g.removed:
			continue
		var env := minf(1.0, g.t / 0.6)
		var life := 1.0
		if g.dur != INF:
			env *= 1.0 - smoothstep(g.dur - 1.0, g.dur, g.t)
			life = maxf(0.0, 1.0 - g.t / g.dur)
		out += g.dir * g.strength * (1.0 - sqrt(d2 / r2)) * env * (0.35 + 0.65 * life)
	return out


func _gust_step(dt: float) -> void:
	var i := _gusts.size() - 1
	while i >= 0:
		var g: Gust = _gusts[i]
		g.t += dt
		if g.removed or g.t >= g.dur:
			g.removed = true
			_gusts.remove_at(i)
		i -= 1
	gust_n = _gusts.size()
