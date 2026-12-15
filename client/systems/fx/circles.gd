extends RefCounted
## fx/circles — the web's layered rune circles (src/fx/circles.js, style CIRCLE) and the circles of a cast (fx/magic.js
## onCast / castCircles): one MultiMesh of quads (fx_circle.gdshader), animated on the GPU. A circle faces any
## direction: flat on the ground under the caster, or across the line of a cast at the wand. Its four layers draw on
## like a pen (outer band first), turn against each other, and it leaves with a flare, a collapse or a fade.
##
##   add(o) -> Handle | true | null   o: pos, normal, ref, radius, color (Color, linear on the GPU), intensity, spin,
##        layers (mask 1 outer band, 2 star, 4 inner ring, 8 core), dur, out_dur, out ("flare" | "collapse" | "fade"),
##        draw (s to draw on), fill, delay, handle (held: lives until released; pos / normal / radius / charge follow)
##   cast(e) the circles of a spell:cast event (web magic.js): a quick small one at the wand, or for a big cast a
##        barrel of three down the line of the cast, and under her feet the layered ground circle (big casts, earth);
##        a charge's lingering circles near the cast flare out instead (the wand one) and fade (the ground one)
##   linger(h) a released charge circle waits LINGER s for its cast (flare_linger), else it collapses
##   sigil(pos, normal, r, color, dur, I, spin) the web's ground sigil (fx.js circleOpts): a fading layered circle
##
## Slots are reused oldest first (held ones are never stolen); the per-slot numbers live in a 4 x CAP float texture
## uploaded on a frame where something changed (a held circle's charge rides in its instance custom data: no upload
## per frame). Nothing alive: the node is hidden (no draw).

const SHADER := preload("res://systems/fx/fx_circle.gdshader")
const FX_LAYER := 1 << 19      # render layer 20, as every fx mesh (decals skip it)
const HELD := -1.0e6
const OUT := {"flare": 0.0, "collapse": 1.0, "fade": 2.0}
## web magic.js COL (the cast's colour by element)
const COL := {"fire": 0xff7a2a, "water": 0x58c6ff, "ice": 0xbfefff, "wind": 0xb6f5d0, "thunder": 0xb98cff,
	"earth": 0xc49a6c, "sun": 0xffd27a, "moon": 0xb9a8ff, "charm": 0xfff0c8}
const FAR := 90.0              # web onCast: no circles for a cast farther than this from the camera
const LINGER := 0.45           # web magic.js: a released charge circle waits this long for its cast


## A held circle (o.handle): move it, grow it, charge it, then release it.
class Handle:
	extends RefCounted
	var pos := Vector3.ZERO
	var normal := Vector3.UP
	var radius := 1.0
	var charge := -1.0
	var released := false
	var _pool
	var _slot := -1
	var _gen := 0
	var _rel_at := 0.0

	var alive: bool:
		get:
			return _pool != null and _pool._gen[_slot] == _gen and _pool._end[_slot] > _pool.now - 1e-4 and (not released or _pool.now < _rel_at)

	## Start leaving: "flare" (a bright spike as it widens), "collapse" (into the centre) or "fade".
	func release(style := "flare", dur := 0.3) -> Handle:
		if released or _pool == null or _pool._gen[_slot] != _gen:
			return self
		released = true
		_rel_at = _pool.now + dur
		_pool._release(_slot, style, dur)
		return self

	## Gone now.
	func kill() -> void:
		if _pool and _pool._gen[_slot] == _gen:
			_pool._free(_slot)
		released = true

	func remove() -> void:
		release("fade", 0.3)

	func set_intensity(i: float) -> Handle:
		if _pool and _pool._gen[_slot] == _gen:
			_pool._put(_slot, 7, i)
		return self


var cap := 40
var now := 0.0
var spawned := 0
var _mm: MultiMesh
var _node: MultiMeshInstance3D
var _mat: ShaderMaterial
var _img: Image
var _tex: ImageTexture
var _data := PackedFloat32Array()   # 16 per slot (4 texels)
var _end := PackedFloat32Array()    # game time a slot ends (INF while held), -1 free
var _gen := PackedInt32Array()
var _handles: Array = []
var _next := 0
var _dirty := false
var _until := -1.0                  # last end of a timed circle
var _lg: Array = []                 # lingering charge circles: [handle, ground circle, until]
var ground_flared := false          # the last flare_linger() faded a ground circle


func setup(parent: Node, q: float) -> void:
	cap = 24 if q < 0.6 else 40   # web: G.quality.particles < 0.6 ? 24 : 40
	_data.resize(cap * 16)
	_data.fill(0.0)
	_end.resize(cap)
	_end.fill(-1.0)
	_gen.resize(cap)
	_gen.fill(0)
	_handles.resize(cap)
	_img = Image.create_from_data(4, cap, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	_tex = ImageTexture.create_from_image(_img)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("data", _tex)
	var go := []
	var gi := []
	for i in 20:
		go.append(_glyph(11 + i * 7))
	for i in 12:
		gi.append(_glyph(53 + i * 7))
	_mat.set_shader_parameter("glyph_o", go)
	_mat.set_shader_parameter("glyph_i", gi)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = _quad()
	_mm.instance_count = cap
	for i in cap:
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1e-4, 1.0, 1e-4)), Vector3(0, -1e4, 0)))
		_mm.set_instance_custom_data(i, Color(-1.0, 0.0, 0.0, 0.0))
	_node = MultiMeshInstance3D.new()
	_node.name = "circles"
	_node.multimesh = _mm
	_node.material_override = _mat
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.layers = FX_LAYER
	_node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	_node.visible = false
	parent.add_child(_node)


## A quad in XZ, corners at -1..1 (the shader scales it by the circle's bloom).
static func _quad() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		st.set_uv(c * 0.5 + Vector2(0.5, 0.5))
		st.add_vertex(Vector3(c.x, 0.0, c.y))
	return st.commit()


## web circles.js hash(a, b) with JavaScript's number semantics (an int32 sum, a double product, int32 xors): 0..1
static func _jhash(a: int, b: int) -> float:
	var h := _i32(a * 374761393 + b * 668265263)
	h = h ^ _i32((h & 0xFFFFFFFF) >> 13)
	var hd := float(h) * 1274126177.0
	var hi := _i32(int(hd))
	h = hi ^ _i32((hi & 0xFFFFFFFF) >> 16)
	return float(h & 0xFFFFFFFF) / 4294967295.0


static func _i32(v: int) -> int:
	v = v & 0xFFFFFFFF
	return v - 0x100000000 if v >= 0x80000000 else v


## The web glyph(g, w, h, seed) choices: kind, hook side, cross-tick height, dot x (9 = no dot).
static func _glyph(seed: int) -> Vector4:
	var dot := _jhash(seed, 4) < 0.45
	return Vector4(_jhash(seed, 1), 1.0 if _jhash(seed, 2) < 0.5 else -1.0, _jhash(seed, 3), _jhash(seed, 5) if dot else 9.0)


## A free slot: an ended one, else the oldest timed one (held handles are never stolen). -1 when all are held.
func _slot() -> int:
	for k in cap:
		var i := (_next + k) % cap
		if _end[i] < now and not (_handles[i] != null and not _handles[i].released):
			_next = (i + 1) % cap
			return i
	var best := -1
	var bt := INF
	for i in cap:
		var h = _handles[i]
		if h != null and not h.released:
			continue
		if _end[i] < bt:
			bt = _end[i]
			best = i
	return best


func add(o: Dictionary):
	var s := _slot()
	if s < 0:
		return null
	_gen[s] += 1
	var p: Vector3 = o.get("pos", Vector3.ZERO)
	var n: Vector3 = o.get("normal", Vector3.UP)
	var held: bool = o.get("handle", false)
	var birth := now + float(o.get("delay", 0.0))
	var dur := maxf(0.05, float(o.get("dur", 1.0)))
	var out_dur := maxf(0.03, float(o.get("out_dur", minf(0.4, dur * 0.35))))
	var r := float(o.get("radius", 1.0))
	var c: Color = o.get("color", Color("ffd98a"))
	var l := c.srgb_to_linear()
	var b := s * 16
	_data[b] = birth
	_data[b + 1] = float(o.get("spin", 0.8))
	_data[b + 2] = float(o.get("draw", 0.25))
	_data[b + 3] = randf()
	_data[b + 4] = l.r
	_data[b + 5] = l.g
	_data[b + 6] = l.b
	_data[b + 7] = float(o.get("intensity", 1.4))
	_data[b + 8] = HELD if held else birth + dur - out_dur
	_data[b + 9] = out_dur
	_data[b + 10] = OUT.get(str(o.get("out", "flare")), 0.0)
	_data[b + 11] = float(o.get("charge", -1.0))
	_data[b + 12] = float(int(o.get("layers", 15)) & 15)
	_data[b + 13] = float(o.get("fill", 1.0))
	_data[b + 14] = 1.0
	_data[b + 15] = float(o.get("tag", 0.0))
	_mm.set_instance_custom_data(s, Color(float(o.get("charge", -1.0)), 0.0, 0.0, 0.0))
	_end[s] = INF if held else birth + dur
	if not held:
		_until = maxf(_until, birth + dur)
	_place(s, p, n, o.get("ref", Vector3.ZERO), r)
	_handles[s] = null
	_dirty = true
	_node.visible = true
	spawned += 1
	if held:
		var h := Handle.new()
		h._pool = self
		h._slot = s
		h._gen = _gen[s]
		h.pos = p
		h.normal = n
		h.radius = r
		h.charge = float(o.get("charge", -1.0))
		_handles[s] = h
		return h
	return true


## The slot's quad: centred on p, facing n, its in-plane X along ref (else any), corners at +-r.
func _place(s: int, p: Vector3, n: Vector3, ref: Vector3, r: float) -> void:
	var y := n.normalized() if n.length_squared() > 1e-8 else Vector3.UP
	var x := ref - y * ref.dot(y)
	if x.length_squared() < 1e-6:
		x = Vector3.UP.cross(y) if absf(y.y) < 0.99 else Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y)
	_mm.set_instance_transform(s, Transform3D(Basis(x * r, y, z * r), p))


func _release(s: int, style: String, dur: float) -> void:
	var b := s * 16
	_data[b + 8] = now
	_data[b + 9] = maxf(dur, 1e-3)
	_data[b + 10] = OUT.get(style, 0.0)
	_end[s] = now + dur
	_until = maxf(_until, now + dur)
	_dirty = true


func _free(s: int) -> void:
	_data[s * 16 + 14] = 0.0
	_end[s] = -1.0
	_dirty = true


func _put(s: int, k: int, v: float) -> void:
	_data[s * 16 + k] = v
	_dirty = true


## Per frame: held handles write their place and charge; the data goes up when it changed; nothing alive → hidden.
func update(t: float) -> void:
	now = t
	if not _node.visible:
		return
	if not _lg.is_empty():
		_linger_step()
	var held := false
	for s in cap:
		var h = _handles[s]
		if h == null:
			continue
		if _gen[s] != h._gen or _end[s] < now:
			_handles[s] = null
			continue
		if h.released:
			continue
		held = true
		_place(s, h.pos, h.normal, Vector3.ZERO, maxf(1e-3, h.radius))
		if _data[s * 16 + 11] != h.charge:
			_data[s * 16 + 11] = h.charge
			_mm.set_instance_custom_data(s, Color(h.charge, 0.0, 0.0, 0.0))
	if not held and now > _until + 0.05:
		_node.visible = false
		return
	if _dirty:
		_dirty = false
		_img.set_data(4, cap, false, Image.FORMAT_RGBAF, _data.to_byte_array())
		_tex.update(_img)
	_mat.set_shader_parameter("now", now)


func live() -> int:
	var n := 0
	for s in cap:
		if _end[s] > now and _data[s * 16 + 14] > 0.0:
			n += 1
	return n


## live sigils (fx.sigil and the recipes' sigil steps)
func sigils() -> int:
	var n := 0
	for s in cap:
		if _end[s] > now and _data[s * 16 + 14] > 0.0 and _data[s * 16 + 15] == 1.0:
			n += 1
	return n


## web fx.js sigil / X.sigil (circleOpts): a layered circle that draws itself on (.12-.4 s), turns and fades; layers
## 13 under r 1.2 (no star), else all. dur 0 = held until its handle is removed (returns the Handle).
func sigil(pos: Vector3, n: Vector3, r: float, col: Color, dur: float, I: float, spin: float, delay := 0.0):
	var held := dur <= 0.0
	var d := maxf(0.1, dur)
	return add({"pos": pos, "normal": n, "radius": r, "color": col, "intensity": I, "spin": spin, "layers": 13 if r < 1.2 else 15,
		"dur": d, "out_dur": minf(0.45, d * 0.3), "out": "fade", "draw": minf(0.4, maxf(0.12, d * 0.28)),
		"delay": delay, "handle": held, "tag": 1.0})


# ---- a charge's circles: linger, then flare with the cast or fold away (web magic.js lingerCircle / flareLinger) -----

## A released charge circle waits LINGER s for its cast; false when it is already gone.
func linger(h) -> bool:
	if h == null or not (h is Handle) or not h.alive:
		return false
	_lg.append([h, h.normal.y > 0.97 and h.radius > 1.0, now + LINGER])
	return true


## A cast at P: flare the lingering circles near it (wand 2.2 m, ground 3.5 m). True when the wand circle flared (no
## new one needed); ground_flared when the ground one faded (no new ground circle).
func flare_linger(P: Vector3, big: bool) -> bool:
	var wand := false
	ground_flared = false
	var i := _lg.size() - 1
	while i >= 0:
		var it: Array = _lg[i]
		var h: Handle = it[0]
		if not h.alive:
			_lg.remove_at(i)
		elif h.pos.distance_to(P) <= (3.5 if it[1] else 2.2):
			if it[1]:
				h.release("fade", 0.7)
				ground_flared = true
			else:
				h.release("flare", 0.42 if big else 0.26)
				wand = true
			_lg.remove_at(i)
		i -= 1
	return wand


func _linger_step() -> void:
	var i := _lg.size() - 1
	while i >= 0:
		var it: Array = _lg[i]
		var h: Handle = it[0]
		if not h.alive:
			_lg.remove_at(i)
		elif now >= float(it[2]):
			h.release("collapse", 0.22)
			_lg.remove_at(i)
		i -= 1


func clear() -> void:
	_lg.clear()
	for s in cap:
		var h = _handles[s]
		if h != null:
			h.released = true
		_handles[s] = null
		_gen[s] += 1
		_data[s * 16 + 14] = 0.0
		_end[s] = -1.0
	_until = -1.0
	_dirty = true
	if _node:
		_node.visible = false


# ---- the circles of a cast (web fx/magic.js onCast, castCircles) ------------------------------------------------------

## spell:cast {caster, spell, form, pos, dir}: the circle at the wand (a barrel of three down the line of a big cast)
## and, for a big cast or any earth cast, the layered circle on the ground under her. Returns that circle's centre
## (her feet) for a big cast, so the caller adds the rest of the release there; else null.
func cast(e: Dictionary, cam_pos: Vector3, ground: Callable):
	if not (e.get("pos") is Vector3):
		return null
	var spell := str(e.get("spell", ""))
	var el := "sun" if spell in ["charm", "guard", "shikigami", "kinkan"] else spell
	var big := str(e.get("form", "")) == "big" or spell == "shikigami" or spell == "kinkan"
	var P: Vector3 = e.pos
	var D: Vector3 = e.dir if e.get("dir") is Vector3 and (e.dir as Vector3).length_squared() > 1e-8 else Vector3.UP
	D = D.normalized()
	if spell == "guard":   # the ward snaps open in a ring of runes facing her front
		if P.distance_to(cam_pos) < 60.0:
			var f := Vector3(D.x, 0.0, D.z)
			f = f.normalized() if f.length_squared() > 1e-4 else Vector3(0, 0, 1)
			add({"pos": P + f * 0.55, "normal": f, "radius": 1.05, "color": Color.hex((COL.sun << 8) | 0xff), "layers": 9,
				"dur": 0.32, "draw": 0.07, "out_dur": 0.16, "out": "flare", "spin": 3.0, "intensity": 1.15})
		return null
	if spell == "charm" or not COL.has(el) or P.distance_to(cam_pos) > FAR:
		return null
	var col := Color.hex((int(COL[el]) << 8) | 0xff)
	if flare_linger(P, big):
		pass
	elif not big:
		add({"pos": P + D * 0.38, "normal": D, "radius": 0.38, "color": col, "layers": 9, "dur": 0.26, "draw": 0.06,
			"out_dur": 0.15, "out": "fade", "spin": 2.2, "intensity": 1.06})
	else:
		for i in 3:
			add({"pos": P + D * (0.35 + i * 0.7), "normal": D, "radius": [1.15, 0.8, 0.52][i], "color": col,
				"layers": [15, 3, 9][i], "dur": 0.8 - i * 0.08, "draw": 0.16, "out_dur": 0.32, "out": "flare",
				"spin": -2.2 if i == 1 else 1.6, "intensity": 0.98 if i == 0 else 0.74, "delay": i * 0.05})
	if not (big or el == "earth"):
		return null
	var cp = _caster_pos(e.get("caster"))
	if not (cp is Vector3):
		return null
	var gy: float = ground.call(cp.x, cp.z, cp.y + 0.5)
	var up := Vector3.UP
	var player = G.sys("player")
	if player and player.has_method("ray"):
		var floor_hit: Dictionary = player.ray(cp + Vector3.UP * 0.36, cp - Vector3.UP * 2.55)
		if not floor_hit.is_empty() and (floor_hit.normal as Vector3).y >= 0.59:
			gy = floor_hit.position.y
			up = floor_hit.normal
		elif gy > cp.y + 0.3:
			return null
	if cp.y - gy >= 2.5:   # no ground circle far below a flier
		return null
	var F := Vector3(cp.x, gy + 0.06, cp.z)
	if not ground_flared:
		add({"pos": F, "normal": up, "radius": 2.3 if big else 1.25, "color": col,
			"layers": 15 if big else 9, "dur": 1.35 if big else 0.8, "draw": 0.22 if big else 0.14, "out": "fade",
			"spin": 1.1 if big else 1.6, "intensity": 1.15 if big else 1.0})
	return F if big else null


static func _caster_pos(c):
	if c is String and c == "player":
		var P = G.sys("player")
		return P.get("pos") if P and P.get("pos") is Vector3 else null
	if c is Object and is_instance_valid(c):
		var p = c.get("pos")
		if p is Vector3:
			return p
		if c is Node3D:
			return (c as Node3D).global_position
	return null
