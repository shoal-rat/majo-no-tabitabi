class_name CombatFx
extends Node3D
## Combat's own effects (the parts of web src/fx/* that fights need to be readable): ground warnings (a fixed rim
## and an expanding front), ring pulses, glow bursts, starbursts, beams, lightning, point flashes and camera
## shake. Pooled MeshInstance3Ds with per-instance uniforms and a fixed mesh per shape,
## no allocation per frame once the pool is warm.
## With the fx system present (G.sys("fx"), docs/systems/fx.md), bursts go to its recipes of the same name (sparks,
## dust rings, Jolt chunks near the camera, motes), the shake to its trauma noise.
## The glow quads here stay the fallback without it (tests, a failed fx boot) and keep the
## starbursts, rings, shells, orbs and beams that fx has no twin for.

const Dial := preload("res://systems/combat/fall_dial.gd")
const DIAL_SHADER := preload("res://systems/combat/fall_dial.gdshader")
const SHADER := preload("res://systems/combat/cfx.gdshader")
const FxRecipes := preload("res://systems/fx/recipes.gd")
const COLORS := {
	"fire": Color("#ff8a3a"), "water": Color("#58c6ff"), "ice": Color("#bfefff"), "wind": Color("#9ff0c0"),
	"thunder": Color("#c39bff"), "earth": Color("#d6a96a"), "sun": Color("#ffd27a"), "moon": Color("#c8b8ff"),
	"star": Color("#ffe9b0"), "dark": Color("#8a3cff"), "warn": Color("#ff3b6b"),
}
## burst kind -> [colour, size m, life s]
const BURSTS := {
	"hit_dark": [Color("#8a3cff"), 0.9, 0.3], "hit_sun": [Color("#ffe08a"), 1.0, 0.3], "hit_fire": [Color("#ff8a3a"), 1.1, 0.35],
	"hit_water": [Color("#58c6ff"), 1.0, 0.3], "hit_ice": [Color("#bfefff"), 1.0, 0.3], "hit_wind": [Color("#c8f5dc"), 0.9, 0.3],
	"hit_thunder": [Color("#c39bff"), 1.1, 0.25], "hit_earth": [Color("#d6a96a"), 1.0, 0.35], "spark": [Color("#fff0c0"), 0.5, 0.18],
	"charge_done": [Color("#ffe9b0"), 1.0, 0.45], "purify": [Color("#d8f0ff"), 1.2, 0.7], "summon": [Color("#c39bff"), 1.4, 0.6],
	"dust": [Color("#b8a080"), 1.4, 0.6], "splash": [Color("#9ad8ff"), 1.2, 0.45], "steam": [Color("#e8eef0"), 1.4, 0.8],
	"explosion": [Color("#ffb347"), 2.2, 0.55], "shatter_rock": [Color("#c8b090"), 1.2, 0.4], "shatter_ice": [Color("#cff6ff"), 1.4, 0.4],
	"clash": [Color("#fff4e0"), 1.0, 0.3], "clash_big": [Color("#fff4e0"), 2.0, 0.45], "crater": [Color("#8a7458"), 2.0, 0.6],
	"pickup": [Color("#ffd76a"), 0.9, 0.4], "ignite": [Color("#ff9a3a"), 0.9, 0.4], "teleport": [Color("#c39bff"), 1.2, 0.5],
}

var accents := preload("res://systems/combat/impact.gd").new()
var _pool: Array = []          # free MeshInstance3D
var _live: Array = []          # {mi, t, dur, kind, grow: Vector2, base: float, fol: Callable?, rot}
var _dial: ArrayMesh
var _quad: QuadMesh
var _cyl: CylinderMesh
var _sphere: SphereMesh
var _lights: Array = []
var _shake := 0.0
var _shake_t := 0.0
var _shake_dur := 0.25
var time := 0.0
var spawned := 0
var routed := 0                 # bursts handed to the fx system (stats)


func _ready() -> void:
	name = "combat_fx"
	add_child(accents)
	_dial = Dial.mesh()
	_quad = QuadMesh.new()
	_quad.size = Vector2(2, 2)
	_cyl = CylinderMesh.new()
	_cyl.top_radius = 1.0
	_cyl.bottom_radius = 1.0
	_cyl.height = 1.0
	_cyl.radial_segments = 10
	_cyl.rings = 1
	_sphere = SphereMesh.new()
	_sphere.radius = 1.0
	_sphere.height = 2.0
	_sphere.radial_segments = 24
	_sphere.rings = 12
	for i in 3:
		var l := OmniLight3D.new()
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append({"l": l, "t": 0.0, "dur": 0.1, "e": 0.0})


## The fx system when it is up (null in bare tests or before it booted).
func _fx():
	var F = G.sys("fx")
	return F if F != null and F.get("_ready_ok") == true else null


static func color_of(c) -> Color:
	if c is Color:
		return c
	if c is String:
		return COLORS.get(c, Color.WHITE)
	if c is int or c is float:
		return Color.hex((int(c) << 8) | 0xff)
	return Color.WHITE


func _take(mesh: Mesh) -> MeshInstance3D:
	var mi: MeshInstance3D = null
	for i in range(_pool.size() - 1, -1, -1):
		if _pool[i].mesh == mesh:
			mi = _pool[i]
			_pool.remove_at(i)
			break
	if mi == null:
		mi = MeshInstance3D.new()
		mi.mesh = mesh
		var m := ShaderMaterial.new()
		m.shader = DIAL_SHADER if mesh == _dial else SHADER
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)
	mi.visible = true
	mi.rotation = Vector3.ZERO
	spawned += 1
	return mi


func _add(mi: MeshInstance3D, kind: float, dur: float, col: Color, extra := {}) -> Dictionary:
	MvDrawParam.put(mi, "life", 0.0)
	if mi.mesh == _dial:
		MvDrawParam.put(mi, "pigment", col.srgb_to_linear())
	else:
		MvDrawParam.put(mi, "kind", kind)
		MvDrawParam.put(mi, "col", col)
		MvDrawParam.put(mi, "alpha", float(extra.get("alpha", 1.0)))
		MvDrawParam.put(mi, "spin", float(extra.get("spin", 1.2)))
		MvDrawParam.put(mi, "thick", float(extra.get("thick", 0.06)))
	var h := {"mi": mi, "t": 0.0, "dur": maxf(0.01, dur), "kind": kind, "grow": extra.get("grow", Vector2.ONE),
		"base": mi.scale.x, "follow": extra.get("follow"), "alive": true, "keep": extra.get("keep", false)}
	_live.append(h)
	return h


## End a tracked effect early (seals dispelled, attacks cancelled).
func kill(h) -> void:
	if h is Dictionary and h.get("alive", false):
		h.t = h.dur


# ---- effects ---------------------------------------------------------------------------------------------------------

## The outer edge always marks the damage radius. A second edge advances
## to it as the cast winds up. Sample the floor once per cast, including
## on platforms where the terrain height alone would be misleading.
func warn(pos: Vector3, radius: float, dur: float, color = "warn", ground_y = null) -> Dictionary:
	var mi := _take(_dial)
	var at := Vector3(pos.x, pos.y if ground_y == null else float(ground_y), pos.z)
	var r := maxf(radius, 0.01)
	mi.global_position = at + Vector3.UP * 0.092
	mi.scale = Vector3.ONE * r
	mi.extra_cull_margin = r + 0.12
	var combat = G.sys("combat")
	MvDrawParam.put(mi, "cardinal", Dial.slope(combat, at, r, 0.0))
	MvDrawParam.put(mi, "diagonal", Dial.slope(combat, at, r, PI / 4))
	return _add(mi, 0.0, dur, color_of(color))


## A lesson can own its countdown, including a pause to read dialogue.
## Its owner must release the handle on cancellation as well as impact.
func drive_mark(h: Dictionary, fraction: float) -> void:
	if h.get("alive", false) and h.kind == 0.0:
		h["driven"] = true
		MvDrawParam.put(h.mi, "life", clampf(fraction, 0.0, 1.0))


## An expanding ring on the ground (shockwaves, landings): radius grows from 0.3 → 1 of `radius`.
func ring(pos: Vector3, radius: float, dur := 0.5, color = "dark", thick := 0.12) -> Dictionary:
	var mi := _take(_quad)
	mi.global_position = pos + Vector3(0, 0.08, 0)
	mi.rotation.x = -PI * 0.5
	mi.scale = Vector3.ONE * radius
	return _add(mi, 1.0, dur, color_of(color), {"thick": thick, "grow": Vector2(0.3, 1.0)})


## A soft glow puff (web fx.burst): kind picks colour, size and life; opts {color, scale}.
func burst(kind: String, pos: Vector3, opts := {}) -> Dictionary:
	var F = _fx()
	if F and FxRecipes.BURSTS.has(kind):
		var o := {"scale": float(opts.get("scale", 1.0))}
		if opts.has("color"):
			o["color"] = color_of(opts.color)
		if opts.get("dir") is Vector3:
			o["dir"] = opts.dir
		F.burst(kind, pos, o)
		routed += 1
		return {}
	var b: Array = BURSTS.get(kind, [Color.WHITE, 1.0, 0.3])
	var col: Color = color_of(opts.get("color", b[0]))
	var sz: float = float(b[1]) * float(opts.get("scale", 1.0))
	var mi := _take(_quad)
	mi.global_position = pos
	mi.scale = Vector3.ONE * sz * 0.5
	return _add(mi, 2.0, float(b[2]), col, {"grow": Vector2(0.5, 1.2)})


## A four-point star flash (web fx.starburst): opts {color, radius, dur}.
func starburst(pos: Vector3, opts := {}) -> Dictionary:
	var mi := _take(_quad)
	mi.global_position = pos
	var r := float(opts.get("radius", 1.4))
	mi.scale = Vector3.ONE * r
	return _add(mi, 3.0, float(opts.get("dur", 0.25)), color_of(opts.get("color", Color("#fff4e0"))), {"grow": Vector2(0.6, 1.15)})


## A lasting glow ball (foe bolts): move h.mi yourself, release() it when the bolt ends.
func orb(pos: Vector3, size: float, color) -> Dictionary:
	var mi := _take(_quad)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size
	return _add(mi, 2.0, 1e9, color_of(color), {"keep": true, "alpha": 1.4})


## A lit cylinder from a to b (beams, lightning bolts, bolt trails). Returns the handle; move it with set_beam().
func beam(a: Vector3, b: Vector3, width: float, color, dur := 9999.0) -> Dictionary:
	var mi := _take(_cyl)
	var h := _add(mi, 4.0, dur, color_of(color), {"keep": true})
	h["w"] = width
	set_beam(h, a, b)
	return h


func set_beam(h: Dictionary, a: Vector3, b: Vector3, width := -1.0) -> void:
	var mi: MeshInstance3D = h.mi
	if width > 0.0:
		h.w = width
	var d := b - a
	var L := maxf(0.01, d.length())
	mi.global_position = (a + b) * 0.5
	var up := d / L
	var basis := Basis()
	var x := up.cross(Vector3.FORWARD if absf(up.y) > 0.9 else Vector3.UP).normalized()
	var z := x.cross(up).normalized()
	basis = Basis(x * float(h.w), up * L, z * float(h.w))
	mi.global_basis = basis


## Lightning from the sky: a jagged line of three short beams (web fx.lightning).
func lightning(from: Vector3, to: Vector3, color = "thunder", dur := 0.22, width := 0.12) -> void:
	var p := from
	for i in 4:
		var k := float(i + 1) / 4.0
		var q := from.lerp(to, k)
		if i < 3:
			q += Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8))
		beam(p, q, width, color, dur)
		p = q


## A short point light (web fx.flash), capped to three live at once.
func flash(pos: Vector3, color, energy := 2.0, dur := 0.2, reach := 10.0) -> void:
	var best = _lights[0]
	for L in _lights:
		if L.t >= L.dur:
			best = L
			break
		if L.dur - L.t < best.dur - best.t:
			best = L
	var l: OmniLight3D = best.l
	l.global_position = pos
	l.light_color = color_of(color)
	l.omni_range = reach
	l.visible = true
	best.t = 0.0
	best.dur = dur
	best.e = energy


## Camera shake (web fx.shake(amount, dur)). With the fx system: its trauma shake (smooth noise, the settings'
## shake switch), sized so the peak offset matches this one's (trauma² × .55 = amount × .35); else camera.shake here.
func shake(amount: float, dur := 0.25) -> void:
	var F = _fx()
	if F and F.has_method("shake"):
		F.shake(sqrt(maxf(0.0, amount) * 0.636), dur)
		return
	if amount > _shake * maxf(0.0, 1.0 - _shake_t / maxf(0.01, _shake_dur)):
		_shake = amount
		_shake_t = 0.0
		_shake_dur = dur


## A shell around a warded foe: returns the handle; drive with set_shell().
func shell(color) -> Dictionary:
	var mi := _take(_sphere)
	return _add(mi, 5.0, 1e9, color_of(color), {"keep": true})


func shell_radii(r: float, hgt: float) -> Vector3:
	return Vector3(r * 1.05, hgt * 0.66 + 0.2, r * 1.05)


func set_shell(h: Dictionary, center: Vector3, r: float, hgt: float, fill: float, hit: float, crack: float, show: bool) -> void:
	var mi: MeshInstance3D = h.mi
	mi.visible = show
	if not show:
		return
	mi.global_position = center
	mi.scale = shell_radii(r, hgt)
	MvDrawParam.put(mi, "fill", fill)
	MvDrawParam.put(mi, "hit", hit)
	MvDrawParam.put(mi, "crack", crack)
	MvDrawParam.put(mi, "spin", time)


func release(h) -> void:
	if not (h is Dictionary) or not h.get("alive", false):
		return
	h.alive = false
	var mi: MeshInstance3D = h.mi
	mi.visible = false
	_pool.append(mi)
	_live.erase(h)


func clear() -> void:
	accents.clear()
	for h in _live.duplicate():
		release(h)
	for L in _lights:
		L.t = L.dur
		L.l.visible = false


func count() -> int:
	return _live.size()


func step(dt: float) -> void:
	time += dt
	accents.step(dt)
	for i in range(_live.size() - 1, -1, -1):
		var h: Dictionary = _live[i]
		if h.get("driven", false) and h.t < h.dur:
			continue
		h.t += dt
		var k: float = clampf(h.t / h.dur, 0.0, 1.0)
		var mi: MeshInstance3D = h.mi
		if h.t >= h.dur:
			h.alive = false
			mi.visible = false
			_pool.append(mi)
			_live.remove_at(i)
			continue
		if h.kind < 4.0:
			MvDrawParam.put(mi, "life", k)
			var g: Vector2 = h.grow
			if g != Vector2.ONE:
				var s: float = float(h.base) * lerpf(g.x, g.y, 1.0 - pow(1.0 - k, 2.0))
				mi.scale = Vector3.ONE * s
		elif h.kind < 5.0 and h.dur < 100.0:
			MvDrawParam.put(mi, "life", k)
		var f = h.follow
		if f is Callable and f.is_valid():
			mi.global_position = f.call()
	for L in _lights:
		if L.t < L.dur:
			L.t += dt
			var l: OmniLight3D = L.l
			l.light_energy = float(L.e) * (1.0 - L.t / L.dur)
			if L.t >= L.dur:
				l.visible = false
	var cam = G.sys("camera")
	if cam and "shake" in cam:
		if _shake > 0.0 and _shake_t < _shake_dur:
			_shake_t += dt
			var a := _shake * (1.0 - _shake_t / _shake_dur) * 0.35
			cam.shake = Vector3(randf_range(-a, a), randf_range(-a, a), randf_range(-a, a) * 0.3)
		elif cam.shake != Vector3.ZERO and _shake > 0.0:
			cam.shake = Vector3.ZERO
			_shake = 0.0
