extends RefCounted
## Ground pigment projects through a native decal or compatibility volume. Rings, rune circles,
## puddles, lava and scorch drape over slopes, steps and roots. Web sources: src/fx/decals.js (RING, DISC), circles.js
## (the layered rune circle), kit.js marks, src/elements/fields.js (field looks).
##
## Items animate here (rings grow and fade, sigils turn and bloom, fields fade in and out); static ones leave the
## active list. Nodes are pooled; marks are capped by quality, the oldest recycled.

const FX_LAYER := 1 << 19      # render layer 20: every fx mesh (decals skip it)

const Projector := preload("res://systems/fx/ground_projector.gd")
const Tex := preload("res://systems/fx/tex.gd")

const CAP_NODES := 320
## Glow of each field style (emission energy at alpha 1).
const FIELD_GLOW := {"lava": 3.2, "charged": 1.6, "puddle": 0.5, "icesheet": 0.35}
const FIELD_STYLES := ["puddle", "charged", "icesheet", "frost", "mud", "lava", "steam", "scorch", "char", "disc", "wet", "crack"]
const MARK_KINDS := ["scorch", "char", "frost", "mud", "wet", "crack"]


class Item:
	extends RefCounted
	var node: Node3D
	var kind := ""            # ring | sigil | disc | field | mark
	var birth := 0.0
	var dur := 0.0            # 0 = until removed
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var r := 1.0
	var r0 := 0.0
	var col := Color.WHITE
	var energy := 1.0
	var alpha := 1.0          # target alpha
	var cur := 0.0            # current alpha
	var fade_in := 0.0
	var out_at := INF         # game time the fade out starts
	var out_dur := 0.4
	var spin := 0.0
	var ang := 0.0
	var layer := 0            # sigil layer 0 outer, 1 inner, 2 glow
	var style := ""
	var s := 1.0
	var active := false
	var dead := false


## Handles point to their items, never the reverse. The pool retains the
## animated items until their fade ends even if the caller drops the handle.
## decal(o) handle: pos / radius / alpha / color update the Decal at once.
class FieldDecal:
	extends RefCounted
	var _g
	var _it: Item
	var style := ""
	var color2 := Color.WHITE
	var pos: Vector3:
		set(v):
			pos = v
			if _g and _it:
				_g._field_pos(_it, v)
	var radius: float:
		set(v):
			radius = v
			if _g and _it:
				_it.r = maxf(0.05, v)
				_g._field_size(_it)
	var alpha: float:
		set(v):
			alpha = v
			if _g and _it:
				_it.alpha = clampf(v, 0.0, 1.0)
				_g._wake(_it)
	var color: Color:
		set(v):
			color = v
			if _g and _it:
				_it.col = v
				_it.node.modulate = v
	var removed: bool:
		get: return _it == null or _it.dead

	func remove(fade := 0.4) -> void:
		if _g and _it and not _it.dead:
			_g._fade_out(_it, fade)


## sigil handle: pos moves the circle, remove() folds it away.
class Sigil:
	extends RefCounted
	var _g
	var _items: Array = []
	var pos: Vector3:
		set(v):
			pos = v
			if _g:
				for it in _items:
					_g._field_pos(it, v)

	func remove(fade := 0.3) -> void:
		if _g:
			for it in _items:
				if not it.dead:
					_g._fade_out(it, fade)


var root: Node3D
var now := 0.0
var mark_cap := 96
## Decal.cull_mask: everything but the fx layer (a decal tints the albedo of what it touches, and on a premultiplied
## particle quad that lights the whole quad). The rider already has a separate visual layer for reflections.
var decal_mask := 0xFFFFF & ~(FX_LAYER | PlayerSystem.RIDER_LAYER)
var _free: Array[Node3D] = [] # pooled hidden stamps
var _active: Array = []       # items animating
var _marks: Array = []        # live mark items (oldest first)
var _all: Array = []          # every live field / sigil item (clear() and handles)
var _dt := 0.016
var _fields := 0
var _sigils := 0
var _rings := 0
var nodes := 0


func setup(parent: Node3D, quality: Dictionary) -> void:
	root = parent
	var fl := float(quality.get("particles", quality.get("flora_density", 1.0)))
	mark_cap = int(clampf(96.0 * fl, 40.0, 128.0))


static func ground_y(x: float, z: float, fallback: float) -> float:
	var w = G.sys("world")
	if w and w.has_method("height_at"):
		var h: float = w.height_at(x, z)
		if is_finite(h) and h > -1000.0:
			return h
	return fallback


func _node() -> Node3D:
	var d: Node3D
	if _free.size() > 0:
		d = _free.pop_back()
	else:
		if nodes >= CAP_NODES:
			return null
		if Projector.needed():
			d = Projector.new()
		else:
			d = Decal.new()
			d.cull_mask = decal_mask
			d.upper_fade = 0.25
			d.lower_fade = 0.35
			d.normal_fade = 0.25
			d.distance_fade_enabled = true
			d.distance_fade_begin = 150.0
			d.distance_fade_length = 40.0
		root.add_child(d)
		nodes += 1
	d.visible = true
	d.rotation = Vector3.ZERO
	return d


func _release(it: Item) -> void:
	if it.dead:
		return
	it.dead = true
	match it.kind:
		"field": _fields -= 1
		"sigil":
			if it.layer == 0:
				_sigils -= 1
		"ring": _rings -= 1
	if it.node:
		it.node.visible = false
		it.node.texture_albedo = null
		it.node.texture_emission = null
		_free.append(it.node)
		it.node = null


func _wake(it: Item) -> void:
	if not it.active and not it.dead:
		it.active = true
		_active.append(it)


func _setup_item(it: Item, style: String, x: float, z: float, y: float, r: float) -> bool:
	var d := _node()
	if d == null:
		return false
	var t := Tex.get_tex(style)
	d.texture_albedo = t.albedo
	d.texture_emission = t.emission
	d.emission_energy = 0.0
	d.albedo_mix = 0.0
	it.node = d
	it.style = style
	if it.kind != "mark":
		_all.append(it)
	it.x = x
	it.z = z
	it.y = ground_y(x, z, y)
	it.r = r
	it.birth = now
	d.modulate = it.col
	_field_size(it)
	d.global_position = Vector3(x, it.y, z)
	return true


func _field_size(it: Item) -> void:
	if it.node == null:
		return
	var rr := it.r
	it.node.size = Vector3(rr * 2.0, clampf(rr * 0.9 + 1.6, 2.0, 14.0), rr * 2.0)


func _field_pos(it: Item, p: Vector3) -> void:
	if it.node == null or it.dead:
		return
	it.x = p.x
	it.z = p.z
	it.y = ground_y(p.x, p.z, p.y)
	it.node.global_position = Vector3(it.x, it.y, it.z)


func _fade_out(it: Item, fade: float) -> void:
	it.out_at = now
	it.out_dur = maxf(0.0, fade)
	if fade <= 0.0:
		_release(it)
		return
	_wake(it)


# ---- the public pieces (fx.gd forwards) ----

func ring(pos: Vector3, radius: float, col: Color, dur: float, delay: float, width: float, energy: float, on_surface := false) -> void:
	var it := Item.new()
	it.kind = "ring"
	it.col = col
	var stroke := "ring_fine" if width <= 0.09 else "ring"
	if not _setup_item(it, stroke, pos.x, pos.z, pos.y, maxf(radius * 0.15, 0.1)):
		return
	if on_surface:
		it.y = pos.y
		it.node.global_position = pos
	it.birth = now + delay
	it.dur = maxf(0.05, dur)
	it.r0 = radius
	it.energy = energy
	it.node.visible = delay <= 0.0
	_rings += 1
	_wake(it)


func disc(pos: Vector3, radius: float, col: Color, dur: float, energy: float) -> void:
	var it := Item.new()
	it.kind = "disc"
	it.col = col
	if not _setup_item(it, "glow", pos.x, pos.z, pos.y, radius):
		return
	it.dur = maxf(0.05, dur)
	it.energy = energy
	_wake(it)


func sigil(pos: Vector3, radius: float, col: Color, dur: float, energy: float) -> Sigil:
	var h := Sigil.new()
	h._g = self
	var specs := [["sigil_outer", 1.0, 0.45], ["sigil_inner", 0.74, -0.8], ["glow", 1.15, 0.0]]
	for i in specs.size():
		var it := Item.new()
		it.kind = "sigil"
		it.layer = i
		it.col = col
		if not _setup_item(it, specs[i][0], pos.x, pos.z, pos.y, radius * float(specs[i][1])):
			continue
		it.r0 = it.r
		it.spin = float(specs[i][2])
		it.ang = randf() * TAU
		it.dur = maxf(0.0, dur)
		it.energy = energy * (0.35 if i == 2 else 1.0)
		if dur > 0.0:
			it.out_at = now + dur - minf(0.45, dur * 0.3)
			it.out_dur = minf(0.45, dur * 0.3)
		h._items.append(it)
		_wake(it)
	if h._items.size() > 0:
		_sigils += 1
	h.pos = pos
	return h


func field(o: Dictionary, col: Color, style: String) -> FieldDecal:
	var h := FieldDecal.new()
	var p: Vector3 = o.get("pos", Vector3.ZERO)
	var it := Item.new()
	it.kind = "field"
	it.col = col
	if not FIELD_STYLES.has(style):
		style = "disc"
	if _setup_item(it, "soft" if style == "disc" else style, p.x, p.z, p.y, maxf(0.1, float(o.get("radius", 2.0)))):
		it.alpha = clampf(float(o.get("alpha", 1.0)), 0.0, 1.0)
		it.fade_in = maxf(0.0, float(o.get("fade_in", 0.3)))
		it.energy = float(FIELD_GLOW.get(style, 0.0))
		_fields += 1
		_wake(it)
		h._it = it
	h.style = style
	h._g = self
	h.pos = p
	h.radius = it.r
	h.alpha = it.alpha
	h.color = col
	h.color2 = o.get("color2", col) if o.get("color2") is Color else col
	return h


func mark(x: float, z: float, r: float, kind: String, s: float, life: float) -> void:
	if not MARK_KINDS.has(kind):
		kind = "scorch"
	r = maxf(0.1, r)
	for m in _marks:
		var it: Item = m
		if it.dead or it.style != kind or it.out_at < INF and it.dur <= 0.0:
			continue
		var dx := it.x - x
		var dz := it.z - z
		if dx * dx + dz * dz < (0.5 * r) * (0.5 * r):
			it.r = maxf(it.r, r)
			it.s = maxf(it.s, s)
			it.alpha = clampf(it.s, 0.0, 1.0)
			_field_size(it)
			if life <= 0.0:
				it.dur = 0.0
				it.out_at = INF
			elif it.dur > 0.0:
				it.dur = maxf(it.dur, now - it.birth + life)
				it.out_at = it.birth + it.dur - minf(1.5, it.dur * 0.4)
			_wake(it)
			return
	while _marks.size() >= mark_cap:
		var old: Item = _marks.pop_front()
		_release(old)
	var it := Item.new()
	it.kind = "mark"
	it.col = Color.WHITE
	if not _setup_item(it, kind, x, z, NAN, r):
		return
	if not is_finite(it.y):
		it.y = 0.0
		it.node.global_position = Vector3(x, 0.0, z)
	it.node.rotation.y = randf() * TAU
	it.s = s
	it.alpha = clampf(s, 0.0, 1.0)
	it.fade_in = 0.25
	it.dur = maxf(0.0, life)
	if life > 0.0:
		it.out_at = now + life - minf(1.5, life * 0.4)
		it.out_dur = minf(1.5, life * 0.4)
	_marks.append(it)
	_wake(it)


func unmark(x: float, z: float, r: float) -> void:
	for m in _marks:
		var it: Item = m
		if it.dead:
			continue
		var dx := it.x - x
		var dz := it.z - z
		if dx * dx + dz * dz <= r * r:
			_fade_out(it, 0.4)


func update(t: float, dt: float) -> void:
	now = t
	_dt = dt
	if _all.size() > 256:
		var k := 0
		while k < _all.size():
			if _all[k].dead:
				_all[k] = _all[_all.size() - 1]
				_all.pop_back()
			else:
				k += 1
	var i := _active.size() - 1
	while i >= 0:
		var it: Item = _active[i]
		var keep := true
		if it.dead:
			keep = false
		else:
			keep = _animate(it)
		if not keep:
			it.active = false
			_active[i] = _active[_active.size() - 1]
			_active.pop_back()
		i -= 1
	if _marks.size() > 0 and _marks[0].dead:
		var j := 0
		while j < _marks.size():
			if _marks[j].dead:
				_marks.remove_at(j)
			else:
				j += 1


## Animate one item; false = it no longer needs a per-frame update.
func _animate(it: Item) -> bool:
	var d := it.node
	if d == null:
		return false
	var age := now - it.birth
	if age < 0.0:
		return true
	var outk := 1.0
	if now >= it.out_at:
		outk = 1.0 - (now - it.out_at) / maxf(it.out_dur, 1e-3)
		if outk <= 0.0:
			_release(it)
			return false
	match it.kind:
		"ring":
			var t := age / it.dur
			if t >= 1.0:
				_release(it)
				return false
			d.visible = true
			var e := 1.0 - pow(1.0 - t, 3.0)
			it.r = lerpf(it.r0 * 0.15, it.r0, e)
			_field_size(it)
			var a := pow(1.0 - t, 1.4)
			d.emission_energy = it.energy * a
			d.albedo_mix = 0.55 * a
			return true
		"disc":
			var t := age / it.dur
			if t >= 1.0:
				_release(it)
				return false
			var a := pow(1.0 - t, 2.0) * smoothstep(0.0, 0.08, t)
			d.emission_energy = it.energy * a
			d.albedo_mix = 0.25 * a
			return true
		"sigil":
			# bloom in with a little overshoot, turn layer against layer, flare and fade on the way out
			var k := clampf(age / 0.28, 0.0, 1.0)
			var bloom := 1.0 + 0.08 * sin(k * PI) if k < 1.0 else 1.0
			var grow := lerpf(0.55, 1.0, 1.0 - pow(1.0 - k, 3.0)) * bloom
			var flare := 1.0
			if outk < 1.0:
				flare = 1.0 + (1.0 - outk) * 0.18
			it.r = it.r0 * grow * flare
			_field_size(it)
			it.ang += it.spin * _dt
			d.rotation.y = it.ang
			var a := k * outk
			var spike := 1.0 + (1.0 - outk) * 1.5 * outk
			d.emission_energy = it.energy * a * spike
			d.albedo_mix = (0.55 if it.layer < 2 else 0.15) * a
			return true
		"field", "mark":
			var target := it.alpha * outk
			if it.fade_in > 0.0 and age < it.fade_in:
				target *= age / it.fade_in
			it.cur = target
			d.albedo_mix = target
			d.emission_energy = it.energy * target
			if age < it.fade_in or it.out_at < INF:
				return true
			return false
	return false


func counts() -> Dictionary:
	var live := 0
	for m in _marks:
		if not m.dead:
			live += 1
	return {"decals": _fields, "marks": live, "sigils": _sigils, "rings": _rings, "nodes": nodes}


func clear() -> void:
	for it in _all:
		_release(it)
	for it in _active:
		_release(it)
	for m in _marks:
		_release(m)
	_marks.clear()
	_active.clear()
	_all.clear()
	_fields = 0
	_sigils = 0
	_rings = 0
