extends Node
## systems/elements/destruction.gd — magic leaves its mark on the land (web world/destruction.js, the deform half of
## world/ground.js and world/destruction-ponds.js through dig_ponds.gd). systems/elements adds it as a child and
## forwards its API; it also works on its own (tests add it to the tree).
##
## Listens to what spells announce (element:applied, spell:meteor, physics:impact) and decides, per element, what each
## blast does to the land:
##   fire    bolt: a scorched star, a few sods thrown; charged blast: a scorched pit, clods and stones, trees beside it fall
##   thunder strike: a small blackened pit with forked burn streaks; the great strike: a deeper one
##   earth   rock pillar: the ground heaves into a low rocky mound that stays; meteor: rim of flying earth and stone, dust
##   sun     beam: a burnt line where it sweeps; a sun burst: a glassy scorched pit
##   wind    a tornado that lingers strips the grass bare (it grows back) and topples small trees
##   ice     frost bloom + ice shards; freezes crater ponds
##   water   fills crater ponds
## The ground changes through stamps [x, z, r, amount, rim, flags] (web spellScars v2) replayed into the world's
## deform grid (systems/world deform_read / deform_write); saves keep the stamps. Story places never change
## (world.carve_guard); walls of every pit slump to a slope she can walk out of.
##
## API (systems/elements forwards it): deform carve scars uncarve burns note_burn unburn ponds pond_at fill_pond
## freeze_pond thaw blast can_carve scar_feed save_state load_state stats clear.

const Ponds := preload("res://systems/elements/dig_ponds.gd")

# ---- the deform grid of the web (ground.js): 2 m cells over [-DHALF, DHALF]² -------------------------------------
const DHALF := 2450.0
const DG := 2.0
const DN := 2451                 # 1 + 2 DHALF / DG
const DEFORM_MIN := -14.0
const DEFORM_MAX := 10.0
const STAMP_GUARD := 1           # story places resist (carve_guard)
const STAMP_SLUMP := 2           # over-steep walls slump into the bowl
const STAMP_DEFAULT := 3
const SLUMP_RISE := 1.45         # steepest wall magic may leave, rise per 2 m step: open land ~36°
const SLUMP_RISE_ROAD := 1.15    # on and beside paths ~30°
const SLUMP_MARGIN := 4
const SLUMP_PASSES := 64
const SQRT2 := 1.4142135623730951
const SCAR_SAVE_CAP := 240       # saves keep at most this many stamps (repeats merged first, then the lightest old ones)
const SCAR_KEEP_RECENT := 48

# ---- destruction.js -----------------------------------------------------------------------------------------------
const CAP_DEPTH := {"fire": 2.6, "thunder": 2.2, "sun": 2.6, "earth": 3.2} # how deep repeated blasts may drill one spot
const CAP_MOUND := 2.2
const DEBRIS_PER_S := 46.0       # debris pieces per second shared by every blast
const BURN_FADE := 360.0         # burnt ground fades over this many seconds
const BURN_CELL := 4.0           # burns are remembered per 4 m cell
const BURN_CAP := 300            # burns kept in a save
const GREEN_START := 600.0       # a crater floor is bare this long, then grass takes it back
const GREEN_SPAN := 1800.0
const GREEN_LEFT := 0.35
const HEAVE_R := 3.6             # an earth heave is this exact stamp: its broken rock comes back with it
const REMNANT_CAP := 48
const REMNANT_PIECES := 4
const SOIL := [Color(0.431, 0.314, 0.22), Color(0.49, 0.365, 0.251), Color(0.353, 0.263, 0.188), Color(0.541, 0.416, 0.282)]
const SOD := Color(0.365, 0.541, 0.227)
const STONE := [Color(0.604, 0.6, 0.635), Color(0.525, 0.518, 0.557), Color(0.663, 0.655, 0.682)]

var ponds: Array:
	get: return _ponds.list if _ponds else []
## Remembered burnt cells [{x, z, r, s}] (s = the strength left now, 0..1).
var burns: Array:
	get:
		var out := []
		for b in _burns.values():
			out.append({"x": b.x, "z": b.z, "r": b.r, "s": maxf(0.0, _left(b, _t))})
		return out
## Broken rock on earth heaves [{x, z, seed}] (derived from the heave stamps).
var remnants: Array:
	get: return _rem

var _stamps: Array = []          # [x, z, r, amount, rim(, flags)] in the order they were dug (web spellScars)
var _burns: Dictionary = {}      # Vector2i cell -> {x, z, r, s, t}
var _scar_t: Dictionary = {}     # Vector2i(x·4, z·4) -> time the crater was dug
var _ponds
var _queue: Array = []           # blasts heard this frame
var _batch: Array = []
var _winds: Array = []           # lingering wind spots (tornadoes) {x, z, t, n}
var _rem: Array = []
var _rem_mm: MultiMeshInstance3D
var _rem_dirty := false
var _t := 0.0                    # play clock (this system pauses with the tree)
var _budget := DEBRIS_PER_S
var _prune_t := 10.0
var _off := 55                   # world cell of web cell 0: (world.HALF - DHALF) / DG
var _lines: Dictionary = {}      # "roads" / "rivers" -> [[PackedVector2Array, Rect2]]
var _unc := {"x": 1e9, "z": 1e9, "r": 0.0, "src": null}
var _ray := PhysicsRayQueryParameters3D.new()
var _thud_t: Dictionary = {}
var st := {"carves": 0, "marks": 0, "debris": 0, "felled": 0, "stripped": 0, "blasts": 0, "skipped": 0, "thuds": 0,
	"slump_passes": 0, "replays": 0, "beam_t": -9.0, "beam_x": 1e9, "beam_z": 1e9}
var _sl_lim := PackedFloat32Array()
var _sl_lock := PackedByteArray()


func _ready() -> void:
	_ponds = Ponds.new(self)
	_ray.collision_mask = 1
	G.on("element:applied", _on_applied)
	G.on("spell:meteor", _on_meteor)
	G.on("physics:impact", _on_impact)
	G.on("terrain:deformed", _on_deformed)
	G.on("terrain:scorch", _on_scorch)


func _exit_tree() -> void:
	G.off("element:applied", _on_applied)
	G.off("spell:meteor", _on_meteor)
	G.off("physics:impact", _on_impact)
	G.off("terrain:deformed", _on_deformed)
	G.off("terrain:scorch", _on_scorch)
	if _ponds:
		_ponds.clear()


func _process(dt: float) -> void:
	_t += dt
	_budget = minf(DEBRIS_PER_S, _budget + DEBRIS_PER_S * maxf(dt, 0.0))
	if not _queue.is_empty():
		_drain()
	_prune_t -= dt
	if _prune_t <= 0.0:
		_prune_t = 10.0
		_prune_burns(false)
	if _ponds:
		_ponds.update(dt)
	if _rem_dirty:
		_write_remnants()


# =================================================================================================================
# helpers
# =================================================================================================================

## The world system when it can be dug (null before its bake is loaded).
func world():
	var w = G.sys("world")
	if w == null or not w.get("ready_ok") or not w.has_method("deform_write"):
		return null
	_off = int(round((float(w.HALF) - DHALF) / DG))
	return w


func stamp_list() -> Array:
	return _stamps


func _fx():
	return G.sys("fx")


func fx_burst(kind: String, pos: Vector3, o: Dictionary = {}) -> void:
	var fx = _fx()
	if fx and fx.has_method("burst"):
		fx.burst(kind, pos, o)


## A burnt / wet / frosted patch goes into the land's mark map (systems/marks: web G.terrain.scorch); other kinds, or
## no mark map, as an fx ground decal.
func _mark(x: float, z: float, r: float, kind: String, s: float) -> void:
	var mk = G.sys("marks")
	if mk and mk.has_method("paint") and (kind == "burn" or kind == "wet" or kind == "frost"):
		mk.paint(x, z, r, kind, s)
		return
	var fx = _fx()
	if fx and fx.has_method("mark"):
		fx.mark(x, z, r, kind, s)


func _q() -> float:
	var p = G.quality.get("particles")
	if p == null:
		p = {"low": 0.5, "med": 0.8}.get(str(G.quality.get("name", "high")), 1.0)
	return clampf(float(p), 0.35, 1.0)


## Distance attenuation of feedback (shake, rumble) from the camera.
func _near_k(x: float, y: float, z: float, far := 60.0) -> float:
	var c: Camera3D = G.camera if G.camera and is_instance_valid(G.camera) else get_viewport().get_camera_3d()
	if c == null:
		return 1.0
	return clampf(1.0 - (c.global_position.distance_to(Vector3(x, y, z)) - 8.0) / far, 0.0, 1.0)


func _spend(n: int) -> int:
	var k := mini(n, int(floor(_budget)))
	_budget -= k
	return k


## Earth thrown out of a blast: n pieces (before quality), sods on top, stones among them.
func throw_earth(x: float, y: float, z: float, n: int, o: Dictionary = {}) -> int:
	var fx = _fx()
	if fx == null or not fx.has_method("burst"):
		return 0
	var m := _spend(int(round(n * _q())))
	if m <= 0:
		return 0
	var opts := {"count": m, "speed": o.get("speed", 7.0), "up": o.get("up", 7.0), "stones": o.get("stones", 0.25),
		"sods": o.get("sods", 0.25), "scale": o.get("size", 1.0), "spread": o.get("spread", 1.0), "soil": SOIL,
		"sod": SOD, "stone": STONE}
	# near the camera the clods, sods and stones are Jolt bodies (systems/physics): they land, roll and lie on the
	# ground a while; the fx burst then only adds its pebbles
	var ph = G.sys("physics")
	var at := Vector3(x, y + 0.35, z)
	if ph and ph.has_method("throw_earth") and ph.near_camera(at):
		ph.throw_earth(at, m, {"speed": opts.speed, "up": opts.up, "stones": opts.stones, "sods": opts.sods,
			"size": opts.scale, "spread": opts.spread, "soil": SOIL, "sod": SOD, "stone": STONE})
		opts["chunks"] = false
	fx.burst("earth", at, opts)
	st.debris += m
	return m


## A ragged burnt star around (x, z): `rays` streaks of small marks reaching `reach` metres.
func scorch_star(x: float, z: float, core: float, reach: float, rays: int, strength := 1.0, jag := 0.35, kind := "burn") -> void:
	_mark(x, z, core, kind, strength)
	if kind == "burn":
		note_burn(x, z, core + reach * 0.5, strength * 0.85)
	G.emit("terrain:scorch", {"x": x, "z": z, "r": core + reach * 0.5, "s": strength, "kind": kind, "source": "destruction"})
	var a0 := randf() * TAU
	for i in rays:
		var a := a0 + float(i) / rays * TAU + (randf() - 0.5) * 0.5
		var px := x
		var pz := z
		var steps := 2 + int(reach / 1.8)
		var ln := reach * (0.6 + randf() * 0.5)
		for k in range(1, steps + 1):
			a += (randf() - 0.5) * jag * 2.0
			px += cos(a) * ln / steps
			pz += sin(a) * ln / steps
			_mark(px, pz, maxf(0.7, core * 0.42 * (1.0 - float(k) / (steps + 1))), kind, strength * (1.0 - 0.3 * k / steps))
	st.marks += 1


## Grass and flowers cleared in a disc (they grow back after `regrow` s): look / flora listen.
func _clear_grass(x: float, z: float, r: float, regrow: float) -> void:
	G.emit("terrain:scorch", {"x": x, "z": z, "r": r, "s": 1.0, "kind": "clear", "regrow": regrow, "source": "destruction"})


func _rumble(x: float, y: float, z: float, vol: float, pitch := 0.8, sname := "rock_fall") -> void:
	if not (vol > 0.03):
		return
	var au = G.sys("audio")
	if au and au.has_method("sfx"):
		au.sfx(sname, {"pos": Vector3(x, y, z), "vol": minf(1.4, vol), "pitch": pitch})


func _shake(x: float, y: float, z: float, amount: float, dur := 0.35, far := 60.0) -> void:
	var k := _near_k(x, y, z, far)
	var fx = _fx()
	if k > 0.02 and fx and fx.has_method("shake"):
		fx.shake(amount * k, dur)


## Trees right beside a blast are thrown down away from it (craft keeps the stumps).
func _topple(x: float, z: float, r: float, o: Dictionary = {}) -> int:
	var cr = G.sys("craft")
	if cr == null or not cr.has_method("trees_near") or not cr.has_method("fell_tree"):
		return 0
	var w = world()
	var n := 0
	for t in cr.trees_near(Vector3(x, 0.0, z), r):
		var tp: Vector3 = t.get("pos", Vector3.INF)
		if not tp.is_finite() or (w and w.carve_guard(tp.x, tp.z) >= 0.999):
			continue
		if o.has("max_h") and float(t.get("height", 0.0)) > float(o.max_h):
			continue
		var d := Vector3(tp.x - x, 0.0, tp.z - z)
		if o.get("swirl", false):
			d = Vector3(-d.z, 0.0, d.x) + Vector3(tp.x - x, 0.0, tp.z - z) * 0.4
		if cr.fell_tree(tp, d):
			n += 1
			st.felled += 1
		if o.has("max") and n >= int(o.max):
			break
	return n


func _where(e: Dictionary) -> Dictionary:
	var w = world()
	var h: float = w.height_at(e.x, e.z)
	var top := h
	var sp := (G.world_root.get_world_3d().direct_space_state if G.world_root else null) as PhysicsDirectSpaceState3D
	if sp:
		_ray.from = Vector3(e.x, e.y + 1.2, e.z)
		_ray.to = Vector3(e.x, h - 0.2, e.z)
		var hit := sp.intersect_ray(_ray)
		# a deck / roof / bridge: a static (server or StaticBody) collider above the ground
		if not hit.is_empty() and (hit.collider == null or hit.collider is StaticBody3D):
			top = maxf(h, hit.position.y)
	var sea = w.get("sea_level")
	return {"h": h, "top": top, "platform": top > h + 0.35, "water": h < (0.0 if sea == null else float(sea)) + 0.15,
		"agl": e.y - maxf(h, top)}


# =================================================================================================================
# the ground: stamps → the world's deform grid (web ground.js deform / slump)
# =================================================================================================================

## Reshape the ground. amount < 0 digs a bowl |amount| m deep at the centre; amount > 0 raises a mound.
## o.rim (0.22): for craters, the fraction of the depth thrown up as a lip just outside r. o.flags (GUARD | SLUMP):
## story places resist, over-steep walls slump. Warded ground always resists. Offsets clamp to [-14, 10] m.
## Returns the terrain:deformed event ({x, z, r, amount, x0, x1, z0, z1, kind}) or {} when nothing changed.
func deform(x: float, z: float, r: float, amount: float, o: Dictionary = {}) -> Dictionary:
	if not (is_finite(x) and is_finite(z) and r > 0.0 and is_finite(amount)):
		return {}
	var legacy: bool = o.get("legacy", false)
	var rim := float(o.get("rim", 0.22))
	var flags := 0 if legacy else int(o.get("flags", STAMP_DEFAULT)) & 3
	var ev := _stamp(x, z, r, amount, rim, flags, legacy, "spell", o.get("source"))
	if not ev.is_empty():
		_stamps.append([x, z, r, amount, rim] if legacy else [x, z, r, amount, rim, flags])
	return ev


## The cell rectangle a stamp may write (web cells, inclusive): [ix0, iz0, ix1, iz1], or [] when off the grid.
static func _rect_of(x: float, z: float, r: float, amount: float, flags: int) -> Array:
	var R := r * 1.45 if amount < 0.0 else r
	var ix0 := maxi(0, floori((x - R + DHALF) / DG))
	var ix1 := mini(DN - 1, ceili((x + R + DHALF) / DG))
	var iz0 := maxi(0, floori((z - R + DHALF) / DG))
	var iz1 := mini(DN - 1, ceili((z + R + DHALF) / DG))
	if ix0 > ix1 or iz0 > iz1:
		return []
	if flags & STAMP_SLUMP:
		return [maxi(0, ix0 - SLUMP_MARGIN), maxi(0, iz0 - SLUMP_MARGIN), mini(DN - 1, ix1 + SLUMP_MARGIN), mini(DN - 1, iz1 + SLUMP_MARGIN)]
	return [ix0, iz0, ix1, iz1]


static func _rect_stamp(s: Array) -> Array:
	return _rect_of(s[0], s[1], s[2], s[3], int(s[5]) if s.size() > 5 else 0)


## One stamp into the grid (no record). Returns its event, {} when it changed nothing.
func _stamp(x: float, z: float, r: float, amount: float, rim: float, flags: int, legacy: bool, kind: String, source = null) -> Dictionary:
	var w = world()
	if w == null:
		return {}
	var R := r * 1.45 if amount < 0.0 else r
	var ix0 := maxi(0, floori((x - R + DHALF) / DG))
	var ix1 := mini(DN - 1, ceili((x + R + DHALF) / DG))
	var iz0 := maxi(0, floori((z - R + DHALF) / DG))
	var iz1 := mini(DN - 1, ceili((z + R + DHALF) / DG))
	if ix0 > ix1 or iz0 > iz1:
		return {}
	var slump := (flags & STAMP_SLUMP) != 0
	var m := SLUMP_MARGIN if slump else 0
	var jx0 := maxi(0, ix0 - m)
	var jx1 := mini(DN - 1, ix1 + m)
	var jz0 := maxi(0, iz0 - m)
	var jz1 := mini(DN - 1, iz1 + m)
	var W := jx1 - jx0 + 1
	var H := jz1 - jz0 + 1
	var warded: bool = w.guard_near(x, z, R) # no story place within reach: nothing in the block resists
	var guarded := (flags & STAMP_GUARD) != 0 and warded
	var g: PackedFloat32Array = w.deform_read(jx0 + _off, jz0 + _off, W, H)
	var changed := false
	for iz in range(iz0, iz1 + 1):
		var wz := iz * DG - DHALF
		var row := (iz - jz0) * W - jx0
		for ix in range(ix0, ix1 + 1):
			var wx := ix * DG - DHALF
			var d := sqrt((wx - x) * (wx - x) + (wz - z) * (wz - z))
			if d >= R or (amount > 0.0 and d >= r):
				continue
			var delta: float
			if d < r:
				var k := 1.0 - (d / r) * (d / r)
				delta = amount * k * k
			else: # the lip (craters only)
				var k := (d - r) / (R - r)
				delta = -amount * rim * sin(PI * k) * (1.0 - k * 0.5)
			if warded:
				var prot: float = w.carve_guard(wx, wz) if guarded else w.protection_at(wx, wz)
				if prot >= 1.0:
					continue
				delta *= 1.0 - prot
			if absf(delta) < 0.01:
				continue
			var i := row + ix
			var nv := clampf(g[i] + delta, DEFORM_MIN, DEFORM_MAX)
			if nv != g[i]:
				g[i] = nv
				changed = true
	if not changed:
		return {}
	if slump:
		var roads_near := _line_dist("roads", x, z, R + 2.0 * SLUMP_MARGIN * DG + 6.0) < R + 2.0 * SLUMP_MARGIN * DG + 6.0
		_slump(w, g, jx0, jz0, W, H, guarded, w.guard_near(x, z, R + SLUMP_MARGIN * DG * 1.5), roads_near)
	var ev := {"kind": kind, "x": x, "z": z, "r": R, "amount": amount, "source": source, "legacy": legacy}
	var e: Dictionary = w.deform_write(jx0 + _off, jz0 + _off, W, H, g, ev)
	if e.is_empty():
		ev.merge({"x0": jx0 * DG - DHALF, "x1": jx1 * DG - DHALF, "z0": jz0 * DG - DHALF, "z1": jz1 * DG - DHALF})
		return ev
	return e


## Let over-steep walls slide into the bowl: wherever magic made the ground between two neighbouring cells rise more
## than the walkable limit (and more than the land did by itself), half the excess moves from the high cell to the low
## one. Mass-conserving, deterministic (fixed order), warded cells never move. In place on the block g.
func _slump(w, g: PackedFloat32Array, jx0: int, jz0: int, W: int, H: int, guarded: bool, warded: bool, roads_near: bool) -> int:
	var n := W * H
	var base: PackedFloat32Array = w.base_read(jx0 + _off, jz0 + _off, W, H)
	if _sl_lim.size() < n:
		_sl_lim.resize(n)
		_sl_lock.resize(n)
	var k := 0
	for b in H:
		var wz := (jz0 + b) * DG - DHALF
		for a in W:
			var wx := (jx0 + a) * DG - DHALF
			_sl_lim[k] = SLUMP_RISE_ROAD if roads_near and _line_dist("roads", wx, wz, 5.0) < 5.0 else SLUMP_RISE
			var lock := 0
			if warded:
				lock = 1 if (w.carve_guard(wx, wz) if guarded else w.protection_at(wx, wz)) >= 0.999 else 0
			_sl_lock[k] = lock
			k += 1
	var passes := 0
	while passes < SLUMP_PASSES:
		var moved := 0
		for b in H:
			for a in W:
				var ka := b * W + a
				for q in 4: # right, down, down-right, down-left (the web order)
					var kb: int
					var span := 1.0
					if q == 0:
						if a >= W - 1:
							continue
						kb = ka + 1
					elif b >= H - 1:
						break
					elif q == 1:
						kb = ka + W
					elif q == 2:
						if a >= W - 1:
							continue
						kb = ka + W + 1
						span = SQRT2
					else:
						if a <= 0:
							continue
						kb = ka + W - 1
						span = SQRT2
					if _sl_lock[ka] or _sl_lock[kb]:
						continue
					var ga := g[ka]
					var gb := g[kb]
					if ga == 0.0 and gb == 0.0:
						continue
					var ba := base[ka]
					var bb := base[kb]
					var dh := ba + ga - bb - gb
					var lim := maxf(minf(_sl_lim[ka], _sl_lim[kb]) * span, absf(ba - bb))
					var ex := absf(dh) - lim
					if ex <= 1e-3:
						continue
					var t := ex * 0.5 if dh > 0.0 else -ex * 0.5
					g[ka] = clampf(ga - t, DEFORM_MIN, DEFORM_MAX)
					g[kb] = clampf(gb + t, DEFORM_MIN, DEFORM_MAX)
					moved += 1
		if moved == 0:
			break
		passes += 1
	st.slump_passes += passes
	return passes


## Carve (amount < 0) or heap (amount > 0) with the destruction rules: story places refuse, repeated blasts stop at
## `cap` metres below (or above) the land as it grew, stamps quantised so repeats at one spot merge in the save.
func carve(x: float, z: float, r: float, amount: float, rim := 0.3, cap := 3.0) -> Dictionary:
	var w = world()
	if w == null:
		return {}
	if w.carve_guard(x, z) >= 0.999:
		return {}
	var off: float = w.deform_offset_at(x, z)
	if amount < 0.0:
		var room := cap + off
		if room <= 0.06:
			return {}
		amount = maxf(amount, -room)
	else:
		var room := cap - off
		if room <= 0.06:
			return {}
		amount = minf(amount, room)
	x = round(x * 4.0) / 4.0
	z = round(z * 4.0) / 4.0
	r = round(r * 20.0) / 20.0
	amount = round(amount * 100.0) / 100.0
	if absf(amount) < 0.06:
		return {}
	var res := deform(x, z, r, amount, {"rim": rim, "source": "destruction"})
	if not res.is_empty():
		st.carves += 1
	return res


## True where magic may reshape the land.
func can_carve(x: float, z: float) -> bool:
	var w = world()
	return w != null and w.carve_guard(x, z) < 0.999


## Every crater and heap: [x, z, r, depth] (depth > 0 crater, < 0 heap), oldest first.
func scars() -> Array:
	var out := []
	for s in _stamps:
		out.append([s[0], s[1], s[2], -float(s[3])])
	return out


## Restoration (craft 溯光): the stamps whose centre lies within r of (x, z), scaled to k of their depth (1 = as dug,
## 0 = gone: the land as it was, and the stamps leave the save). Each step scales from the stamps as they were when
## this spot was first touched. Returns how many stamps it touched.
func uncarve(x: float, z: float, r: float, k := 0.0) -> int:
	if Vector2(float(_unc.x) - x, float(_unc.z) - z).length() > 0.5 or float(_unc.r) != r or _unc.src == null:
		_unc = {"x": x, "z": z, "r": r, "src": _stamps.duplicate(true)}
	var out := []
	var n := 0
	for s in _unc.src:
		if Vector2(s[0] - x, s[1] - z).length() >= r:
			out.append(s.duplicate())
			continue
		n += 1
		if k > 0.02:
			var c: Array = s.duplicate()
			c[3] = round(float(s[3]) * k * 100.0) / 100.0
			if absf(c[3]) >= 0.05:
				out.append(c)
	if n == 0:
		return 0
	_restore(out)
	if k <= 0.02:
		_unc.src = null
	return n


## Make the live stamps equal `list` (web restoreSpellScars). A list that extends the live one replays its tail. Else
## only the patch that changed replays: the rectangle of the stamps that differ, grown until no other stamp straddles
## its edge (a stamp reads and writes only its own rectangle, so everything outside is already right), is zeroed and
## its stamps replay in order — the same grid a full replay gives.
func _restore(list: Array) -> void:
	var w = world()
	if w == null:
		_stamps = list
		return
	var p := 0
	while p < _stamps.size() and p < list.size() and _stamps[p] == list[p]:
		p += 1
	w.deform_batch(true)
	if p == _stamps.size():
		for i in range(p, list.size()):
			_replay(list[i], true)
		w.deform_batch(false)
		_after_restore([], list.slice(p))
		return
	# the stamps that differ (as a multiset: the order of the rest is the same in both lists)
	var count := {}
	for s in list:
		var key := str(s)
		count[key] = int(count.get(key, 0)) + 1
	var U := Rect2i()
	var gone := []
	for s in _stamps:
		var key := str(s)
		if int(count.get(key, 0)) > 0:
			count[key] -= 1
		else:
			U = _grow(U, _rect_stamp(s))
			gone.append(s)
	for s in list:
		var key := str(s)
		if int(count.get(key, 0)) > 0:
			count[key] -= 1
			U = _grow(U, _rect_stamp(s))
	if U.size.x <= 0:
		w.deform_batch(false)
		_stamps = list
		return
	var grew := true
	while grew:
		grew = false
		for s in list:
			var rc := _rect_stamp(s)
			if rc.is_empty():
				continue
			var sr := Rect2i(rc[0], rc[1], rc[2] - rc[0] + 1, rc[3] - rc[1] + 1)
			if U.intersects(sr) and not U.encloses(sr):
				U = U.merge(sr)
				grew = true
	st.replays += 1
	var big := U.get_area() > 1_000_000
	if big: # most of the map: start from the baked land
		w.deform_clear()
	else:
		var zero := PackedFloat32Array()
		zero.resize(U.get_area())
		w.deform_write(U.position.x + _off, U.position.y + _off, U.size.x, U.size.y, zero)
	var keep := []
	var replayed := []
	for s in list:
		var rc := _rect_stamp(s)
		var inside := not rc.is_empty() and (big or U.intersects(Rect2i(rc[0], rc[1], rc[2] - rc[0] + 1, rc[3] - rc[1] + 1)))
		if not inside:
			keep.append(s)
		elif _replay(s, false):
			keep.append(s)
			replayed.append(s)
	_stamps = keep
	w.deform_batch(false)
	var x0 := U.position.x * DG - DHALF
	var z0 := U.position.y * DG - DHALF
	if _ponds:
		if big:
			_ponds.clear()
		else:
			_ponds.on_reset(x0, x0 + (U.size.x - 1) * DG, z0, z0 + (U.size.y - 1) * DG)
	_after_restore(gone, replayed)


static func _grow(U: Rect2i, rc: Array) -> Rect2i:
	if rc.is_empty():
		return U
	var r := Rect2i(rc[0], rc[1], rc[2] - rc[0] + 1, rc[3] - rc[1] + 1)
	return r if U.size.x <= 0 else U.merge(r)


func _replay(s: Array, record: bool) -> bool:
	var legacy := s.size() == 5
	var ev := _stamp(s[0], s[1], s[2], s[3], s[4], 0 if legacy else int(s[5]), legacy, "restoreSpell")
	if ev.is_empty():
		return false
	if record:
		_stamps.append(s)
	return true


## After a replay: craters there are surveyed for ponds again, heave rock follows its stamps.
func _after_restore(gone: Array, replayed: Array) -> void:
	if _ponds:
		var n := 0
		for i in range(replayed.size() - 1, -1, -1):
			var s: Array = replayed[i]
			if s[3] < -0.4 and n < 32:
				_ponds.queue_survey(s[0], s[1], s[2] * 1.45)
				n += 1
	for s in gone:
		_rem_drop(s[0], s[1], s[2] * 1.45 + SLUMP_MARGIN * DG)
	for s in replayed:
		_rem_note(s[0], s[1], s[2], s[3])
	_rem_dirty = true


# =================================================================================================================
# burnt ground (remembered per 4 m cell, fades over BURN_FADE s)
# =================================================================================================================

static func _left(b: Dictionary, t: float) -> float:
	return b.s - (t - b.t) / BURN_FADE


func note_burn(x: float, z: float, r: float, s: float) -> void:
	var k := Vector2i(roundi(x / BURN_CELL), roundi(z / BURN_CELL))
	var b: Dictionary = _burns.get(k, {})
	if not b.is_empty():
		b.s = minf(1.0, maxf(_left(b, _t), s))
		b.t = _t
		b.r = maxf(b.r, r)
		return
	if _burns.size() > 900:
		_prune_burns(true)
	_burns[k] = {"x": x, "z": z, "r": r, "s": minf(1.0, s), "t": _t}


func _prune_burns(hard: bool) -> void:
	for k in _burns.keys():
		if _left(_burns[k], _t) <= 0.03:
			_burns.erase(k)
	if hard and _burns.size() > 900:
		var old := _burns.keys()
		old.sort_custom(func(a, b): return _burns[a].t < _burns[b].t)
		for i in old.size() - 600:
			_burns.erase(old[i])


## Restoration (craft 溯光): burnt cells within r of (x, z) heal — the scorch drains to `level` (call it with a falling
## level for the animation; 0 drops the records and brings the grass back). Returns how many cells it dropped.
func unburn(x: float, z: float, r: float, level := 0.0) -> int:
	var mk = G.sys("marks")
	if mk and mk.has_method("erase"):
		mk.erase(x, z, r, "burn", level)
	var fx = _fx()
	if fx and fx.has_method("unmark"):
		if fx.get_method_argument_count("unmark") >= 4:
			fx.unmark(x, z, r, level)
		elif level <= 0.001:
			fx.unmark(x, z, r)
	if level > 0.001:
		return 0
	var n := 0
	for k in _burns.keys():
		var b: Dictionary = _burns[k]
		if Vector2(b.x - x, b.z - z).length() < r + b.r * 0.5:
			_burns.erase(k)
			n += 1
	G.emit("terrain:scorch", {"x": x, "z": z, "r": r + 1.0, "s": 0.0, "kind": "restore", "source": "destruction"})
	return n


# =================================================================================================================
# ponds (dig_ponds.gd)
# =================================================================================================================

## The pond at (x, z) ({x, z, level, top, frozen, node …}) or {}.
func pond_at(x: float, z: float) -> Dictionary:
	return _ponds.find(x, z) if _ponds else {}


func fill_pond(x: float, z: float, power := 1.0, r := 2.0) -> bool:
	return _ponds.fill(x, z, r, power) if _ponds and world() else false


func freeze_pond(x: float, z: float, r := 2.0) -> bool:
	return _ponds.freeze(x, z, r) > 0 if _ponds else false


func thaw(x: float, z: float, r: float) -> void:
	if _ponds:
		_ponds.thaw(x, z, r)


# =================================================================================================================
# listening
# =================================================================================================================

func _on_applied(e) -> void:
	if not (e is Dictionary) or _queue.size() > 96:
		return
	var p = e.get("pos")
	if not (p is Vector3) or not p.is_finite():
		return
	var info: Dictionary = e.get("info", {}) if e.get("info") is Dictionary else {}
	# A restricted column may stop just below an arch. A second metre of
	# terrain rise underneath it would negate that headroom.
	if e.get("element") == "earth" and info.get("no_heave", false):
		return
	_queue.append({"kind": "el", "element": str(e.get("element", "")), "x": p.x, "y": p.y, "z": p.z,
		"radius": float(e.get("radius", 1.0)), "power": float(e.get("power", 1.0)), "team": str(e.get("team", "neutral")),
		"source": info.get("source"), "no_ground": bool(info.get("no_ground", false)), "heavy": bool(info.get("heavy", false)),
		"aimed": info.get("dir") is Vector3 and info.dir != Vector3.ZERO})


func _on_meteor(e) -> void:
	var p = e.get("pos") if e is Dictionary else null
	if p is Vector3:
		_queue.append({"kind": "meteor", "element": "earth", "x": p.x, "y": p.y, "z": p.z, "radius": 9.0, "power": 2.0,
			"team": "player", "crater": bool(e.get("crater", false))})


## A heavy body landing hard (craft parts: {body, speed, pos, mass}).
func _on_impact(e) -> void:
	if not (e is Dictionary) or e.get("other") != null or float(e.get("speed", 0.0)) < 9.0:
		return
	var b = e.get("body")
	var mass := float(e.get("mass", b.get("mass") if b is Object and b.get("mass") != null else 0.0))
	if mass < 120.0 or (b is Node and b.is_in_group("debris")):
		return
	var id: int = b.get_instance_id() if b is Object else 0
	if _t - float(_thud_t.get(id, -9.0)) < 0.45:
		return
	_thud_t[id] = _t
	var p = e.get("pos", b.global_position if b is Node3D else null)
	if p is Vector3 and _queue.size() < 96:
		_queue.append({"kind": "thud", "element": "", "x": p.x, "y": p.y, "z": p.z, "radius": 1.5,
			"power": minf(3.0, float(e.speed) / 9.0), "team": "neutral"})


func _on_deformed(e) -> void:
	if not (e is Dictionary):
		return
	var kind := str(e.get("kind", ""))
	if kind == "reset":
		if _ponds:
			_ponds.clear()
		return
	if kind == "restore":
		return
	if kind == "spell":
		var k := Vector2i(roundi(float(e.x) * 4.0), roundi(float(e.z) * 4.0))
		if not _scar_t.has(k):
			_scar_t[k] = _t
		if float(e.amount) < 0.0:
			note_burn(e.x, e.z, float(e.r) * 0.85, minf(0.85, 0.6 - float(e.amount) * 0.06)) # the rim the ground paints
	if _ponds and (kind == "spell" or kind == "restoreSpell"):
		_ponds.on_deform(e)
	if kind == "spell" or kind == "restoreSpell":
		_rem_note(e.x, e.z, float(e.r), float(e.amount))


func _on_scorch(e) -> void:
	if e is Dictionary and e.get("source") != "destruction" and str(e.get("kind", "")) == "burn" and e.get("x") != null:
		note_burn(float(e.x), float(e.z), float(e.get("r", 2.0)), float(e.get("s", e.get("strength", 1.0))))


# =================================================================================================================
# the rules (web destruction.js)
# =================================================================================================================

func _on_fire(e: Dictionary, g: Dictionary) -> void:
	thaw(e.x, e.z, e.radius)
	if e.radius >= 5.5 and e.power >= 1.15:
		var k := clampf(e.power / 1.4, 0.7, 1.5)
		st.blasts += 1
		carve(e.x, e.z, 2.5 + 0.35 * k, -0.85 * k, 0.4, CAP_DEPTH.fire)
		scorch_star(e.x, e.z, 3.6, 6.5, 8, 1.0, 0.3)
		throw_earth(e.x, g.h, e.z, 12, {"speed": 8.0, "up": 8.0, "stones": 0.2, "sods": 0.3, "spread": 1.6})
		# Keep the dust at the sheared rim instead of hiding a staggered foe.
		fx_burst("dust_ring", Vector3(e.x, g.h + 0.13, e.z), {"scale": 1.23})
		_topple(e.x, e.z, 3.2)
		_rumble(e.x, g.h, e.z, 0.7 * _near_k(e.x, g.h, e.z), 0.75, "rock_crumble")
		_clear_grass(e.x, e.z, 4.2, 160.0)
	elif e.radius >= 2.4 and e.power >= 0.75:
		scorch_star(e.x, e.z, 1.5, 2.6, 5, 0.85, 0.45)
		throw_earth(e.x, g.h, e.z, 3, {"speed": 4.0, "up": 5.0, "stones": 0.0, "sods": 0.5, "size": 0.8, "spread": 0.6})
		_clear_grass(e.x, e.z, 1.6, 120.0)


func _on_thunder(e: Dictionary, g: Dictionary) -> void:
	var great: bool = e.radius >= 3.8 and e.power >= 1.5
	st.blasts += 1
	if great:
		carve(e.x, e.z, 2.4, -1.3, 0.42, CAP_DEPTH.thunder)
		scorch_star(e.x, e.z, 2.6, 6.0, 6, 1.0, 0.75)
		throw_earth(e.x, g.h, e.z, 9, {"speed": 7.0, "up": 9.0, "stones": 0.3, "sods": 0.25, "spread": 1.2})
		_rumble(e.x, g.h, e.z, 0.8 * _near_k(e.x, g.h, e.z), 0.65)
	else:
		carve(e.x, e.z, 1.6, -0.6, 0.45, CAP_DEPTH.thunder)
		scorch_star(e.x, e.z, 1.6, 3.4, 4, 0.95, 0.8)
		throw_earth(e.x, g.h, e.z, 4, {"speed": 5.0, "up": 7.0, "stones": 0.25, "sods": 0.3, "size": 0.8, "spread": 0.6})
	_clear_grass(e.x, e.z, 3.0 if great else 1.5, 140.0)


func _on_earth(e: Dictionary, g: Dictionary) -> void:
	# a rock pillar thrusting up (apply at the ground + ~1 m, radius ~2.8): the ground heaves around its foot
	if e.radius >= 2.0 and e.radius <= 4.2 and g.agl > -0.5 and g.agl < 2.2 and e.team != "enemy" and (e.heavy or not e.no_ground):
		st.blasts += 1
		carve(e.x, e.z, HEAVE_R, 1.1, 0.0, CAP_MOUND)
		throw_earth(e.x, g.h, e.z, 6, {"speed": 5.0, "up": 6.0, "stones": 0.45, "sods": 0.25, "spread": 2.2})


func _on_meteor_blast(e: Dictionary) -> void:
	var w = world()
	var h: float = w.height_at(e.x, e.z)
	st.blasts += 1
	# the meteor dug its own crater (spells: deform r 9, -4, rim 0.28): throw its earth, raise the dust
	throw_earth(e.x, h, e.z, 26, {"speed": 11.0, "up": 12.0, "stones": 0.35, "sods": 0.25, "size": 1.25, "spread": 4.0})
	# the fire blast itself is the spell's (the "crater" recipe at scale 1, as the web); here only its dust rises
	fx_burst("dust_ring", Vector3(e.x, h + 0.3, e.z), {"scale": 3.0})
	for i in 6:
		var a := float(i) / 6.0 * TAU + randf() * 0.5
		var d := 9.0 + randf() * 3.0
		var x: float = e.x + cos(a) * d
		var z: float = e.z + sin(a) * d
		fx_burst("dust", Vector3(x, w.height_at(x, z) + 0.6, z), {"scale": 2.4})
	scorch_star(e.x, e.z, 7.5, 13.0, 10, 1.0, 0.3)
	_topple(e.x, e.z, 17.0, {"max_h": 30.0})
	_rumble(e.x, h, e.z, 1.1 * _near_k(e.x, h, e.z, 90.0), 0.55)
	_shake(e.x, h, e.z, 0.35, 0.8, 90.0)


func _on_sun(e: Dictionary, g: Dictionary) -> void:
	if e.power >= 1.5:
		thaw(e.x, e.z, e.radius)
	if e.radius >= 4.0 and e.power >= 2.2:
		st.blasts += 1
		carve(e.x, e.z, clampf(e.radius * 0.32, 1.6, 3.4), -1.0, 0.32, CAP_DEPTH.sun)
		scorch_star(e.x, e.z, clampf(e.radius * 0.55, 2.5, 6.0), clampf(e.radius * 0.9, 4.0, 10.0), 9, 1.0, 0.25)
		throw_earth(e.x, g.h, e.z, 8, {"speed": 8.0, "up": 8.0, "stones": 0.25, "sods": 0.2, "spread": 1.5})
		_clear_grass(e.x, e.z, clampf(e.radius * 0.6, 2.0, 6.0), 180.0)
	elif e.radius >= 1.6 and e.radius <= 3.0 and e.power < 2.0:
		# the beam's burning spot: a line of burnt ground where it sweeps
		if _t - st.beam_t < 0.07 and Vector2(e.x - st.beam_x, e.z - st.beam_z).length() < 0.8:
			return
		st.beam_t = _t
		st.beam_x = e.x
		st.beam_z = e.z
		_mark(e.x, e.z, 1.15, "burn", 0.9)
		note_burn(e.x, e.z, 1.15, 0.9)
		_clear_grass(e.x, e.z, 1.1, 150.0)
		if randf() < 0.25:
			throw_earth(e.x, g.h, e.z, 1, {"speed": 2.0, "up": 3.0, "stones": 0.0, "sods": 0.6, "size": 0.6, "spread": 0.3})


func _on_ice(e: Dictionary, g: Dictionary) -> void:
	if _ponds:
		_ponds.freeze(e.x, e.z, e.radius + 1.0)
	if e.radius >= 6.0 and e.power >= 1.5:
		var m := _spend(int(round(8 * _q())))
		if m > 0:
			fx_burst("earth", Vector3(e.x, g.h + 0.6, e.z), {"count": m, "speed": 5.0, "up": 6.0, "spread": 1.5,
				"scale": 2.0, "material": "ice", "kind": "shard", "colors": [Color(0.847, 0.957, 1.0), Color(0.624, 0.847, 1.0)]})
			st.debris += m
		_mark(e.x, e.z, e.radius * 1.15, "frost", 1.0)


func _on_water(e: Dictionary) -> void:
	if _ponds and world():
		_ponds.fill(e.x, e.z, e.radius, e.power)


func _on_wind(e: Dictionary, g: Dictionary) -> void:
	# a wind that keeps blowing on one spot (the tornado ticks every ~0.8 s) strips it bare; an aimed gust does not
	if e.aimed:
		return
	var spot: Dictionary = {}
	for s in _winds:
		if _t - s.t < 1.5 and Vector2(s.x - e.x, s.z - e.z).length() < 3.0:
			spot = s
			break
	if spot.is_empty():
		if _winds.size() > 8:
			_winds.pop_front()
		spot = {"x": e.x, "z": e.z, "t": _t, "n": 0}
		_winds.append(spot)
	spot.t = _t
	spot.n += 1
	spot.x += (e.x - spot.x) * 0.5
	spot.z += (e.z - spot.z) * 0.5
	if spot.n < 2 or e.team == "enemy":
		return
	var R := clampf(e.radius, 3.0, 8.0)
	_clear_grass(e.x, e.z, R * 1.05, 70.0)
	G.emit("terrain:scorch", {"x": e.x, "z": e.z, "r": R * 0.85, "s": 1.0, "kind": "strip", "regrow": 140.0, "source": "destruction"})
	st.stripped += 1
	throw_earth(e.x, g.h, e.z, 2, {"speed": 3.0, "up": 10.0, "stones": 0.0, "sods": 0.8, "size": 0.7, "spread": R * 0.6})
	if spot.n >= 4 and spot.n % 2 == 0:
		_topple(e.x, e.z, R * 0.95, {"max_h": 11.0, "max": 1, "swirl": true})


func _on_thud(e: Dictionary) -> void:
	var w = world()
	var h: float = w.height_at(e.x, e.z)
	if e.y - h > 1.6:
		return
	st.thuds += 1
	fx_burst("dust", Vector3(e.x, h + 0.2, e.z), {"scale": 0.8 + e.power * 0.4})
	throw_earth(e.x, h, e.z, 2, {"speed": 2.5, "up": 3.5, "stones": 0.0, "sods": 0.4, "size": 0.7, "spread": 0.4})


func _handle(e: Dictionary) -> void:
	if e.kind == "meteor":
		_on_meteor_blast(e)
		return
	if e.kind == "thud":
		_on_thud(e)
		return
	# the rock pillar's own blow is a heavy, ground-less earth apply: it is exactly what heaves the ground
	if e.no_ground and not (e.element == "earth" and e.heavy):
		if e.element == "ice" and _ponds:
			_ponds.freeze(e.x, e.z, e.radius + 1.0)
		return
	var g := _where(e)
	if g.water:
		if e.element == "ice" and _ponds:
			_ponds.freeze(e.x, e.z, e.radius + 1.0)
		return
	# high above the ground (a hit in the air or on a crown) or on a deck / roof / bridge: the land stays
	if g.platform or g.agl > e.radius * 0.5 + 1.8:
		if e.element == "water":
			_on_water(e)
		return
	if world().carve_guard(e.x, e.z) >= 0.999:
		st.skipped += 1
		return
	if e.team == "enemy" and e.element != "wind":
		# enemy magic scuffs, but never reshapes or wrecks
		if e.radius >= 3.0 and e.power >= 1.2:
			throw_earth(e.x, g.h, e.z, 3, {"speed": 4.0, "up": 5.0, "stones": 0.2, "sods": 0.3, "size": 0.8})
		return
	match e.element:
		"fire": _on_fire(e, g)
		"thunder": _on_thunder(e, g)
		"earth": _on_earth(e, g)
		"sun": _on_sun(e, g)
		"ice": _on_ice(e, g)
		"water": _on_water(e)
		"wind": _on_wind(e, g)


## One frame's blasts: a meteor swallows the fire / earth applies it made at the same spot; same-element blasts within
## 1.5 m merge into the strongest.
func _drain() -> void:
	_batch.clear()
	for e in _queue:
		if e.kind == "meteor":
			for i in range(_batch.size() - 1, -1, -1):
				var b: Dictionary = _batch[i]
				if b.kind == "el" and Vector2(b.x - e.x, b.z - e.z).length() < 3.0 and b.radius >= 6.0:
					_batch.remove_at(i)
			_batch.append(e)
			continue
		if e.kind == "el":
			if e.element == "earth" and e.radius >= 8.0:
				continue # the meteor's own apply: handled by spell:meteor
			var skip := false
			for b in _batch:
				if e.element == "fire" and b.kind == "meteor" and Vector2(b.x - e.x, b.z - e.z).length() < 3.0:
					skip = true
					break
				if e.element != "wind" and e.element != "sun" and b.kind == "el" and b.element == e.element and Vector2(b.x - e.x, b.z - e.z).length() < 1.5:
					if e.radius * e.power > b.radius * b.power:
						b.merge(e, true)
					skip = true
					break
			if skip:
				continue
		_batch.append(e)
	_queue.clear()
	if world() == null:
		return
	for e in _batch:
		_handle(e)


## Queue a blast as if a spell had applied `element` there (tests, scripted scenes).
func blast(element: String, pos: Vector3, radius := 3.0, power := 1.0, o: Dictionary = {}) -> bool:
	if not (is_finite(pos.x) and is_finite(pos.z)) or _queue.size() > 96:
		return false
	var w = world()
	var y: float = pos.y if not is_nan(pos.y) else (w.height_at(pos.x, pos.z) + 0.5 if w else 0.0)
	_queue.append({"kind": "el", "element": element, "x": pos.x, "y": y, "z": pos.z, "radius": radius, "power": power,
		"team": str(o.get("team", "player")), "source": o.get("source"), "no_ground": false, "heavy": bool(o.get("heavy", false)),
		"aimed": o.get("dir") is Vector3})
	return true


# =================================================================================================================
# grass over craters (web scarFeed): the bare discs nearest (cx, cz) for the grass shader, k = bareness
# =================================================================================================================

func scar_feed(cx: float, cz: float, out: Array, max_n := 12) -> int:
	var tmp := []
	for i in range(_stamps.size() - 1, -1, -1):
		var s: Array = _stamps[i]
		var d := Vector2(s[0] - cx, s[1] - cz).length()
		if d > 170.0:
			continue
		var A := absf(s[3])
		var thr := 0.25 if s[3] < 0.0 else 0.6 # bare where the bowl is deeper than ~0.3 m or the heap taller than ~0.6 m
		if A <= thr:
			continue
		var rb: float = s[2] * sqrt(maxf(0.0, 1.0 - sqrt(thr / A))) / 0.78 + 0.3
		var t0 = _scar_t.get(Vector2i(roundi(s[0] * 4.0), roundi(s[1] * 4.0)))
		var gk := 1.0 if t0 == null else clampf((_t - float(t0) - GREEN_START) / GREEN_SPAN, 0.0, 1.0)
		var k := 1.0 - (1.0 - GREEN_LEFT) * gk
		var rr := rb * (1.0 - 0.2 * gk)
		var dup := false
		for f in tmp:
			if absf(f.x - s[0]) < 0.6 and absf(f.z - s[1]) < 0.6:
				f.r = maxf(f.r, rr)
				f.k = maxf(f.k, k)
				dup = true
				break
		if not dup:
			tmp.append({"x": s[0], "z": s[1], "r": rr, "d": d, "k": k})
		if tmp.size() > 64:
			break
	tmp.sort_custom(func(a, b): return a.d < b.d)
	var n := mini(tmp.size(), max_n)
	out.resize(n)
	for i in n:
		out[i] = Vector4(tmp[i].x, tmp[i].z, tmp[i].r, tmp[i].k)
	return n


# =================================================================================================================
# broken rock on earth heaves (derived from the heave stamps; one MultiMesh)
# =================================================================================================================

func _rem_note(x: float, z: float, R: float, amount: float) -> void:
	if amount > 0.3 and absf(R - HEAVE_R) < 1e-3:
		for r in _rem:
			if Vector2(r.x - x, r.z - z).length() < 1.5:
				_rem_dirty = true
				return
		if _rem.size() >= REMNANT_CAP:
			_rem.pop_front()
		var seed := ((roundi(x * 4.0) * 73856093) ^ (roundi(z * 4.0) * 19349663)) & 0xffffffff
		_rem.append({"x": x, "z": z, "seed": seed})
		_rem_dirty = true
		return
	for r in _rem:
		if absf(r.x - x) < R + 3.0 and absf(r.z - z) < R + 3.0:
			_rem_dirty = true
			return


func _rem_drop(x: float, z: float, R: float) -> void:
	for i in range(_rem.size() - 1, -1, -1):
		if Vector2(_rem[i].x - x, _rem[i].z - z).length() < R + 1.0:
			_rem.remove_at(i)
			_rem_dirty = true


func _write_remnants() -> void:
	_rem_dirty = false
	var w = world()
	if w == null:
		return
	if _rem_mm == null:
		if _rem.is_empty():
			return
		var mesh := SphereMesh.new() # a faceted lump: few segments, flat shaded
		mesh.radial_segments = 6
		mesh.rings = 3
		mesh.radius = 1.0
		mesh.height = 1.8
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.9
		mesh.material = mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = REMNANT_CAP * REMNANT_PIECES
		mm.visible_instance_count = 0
		_rem_mm = MultiMeshInstance3D.new()
		_rem_mm.name = "DestructionRemnants"
		_rem_mm.multimesh = mm
		(G.world_root if G.world_root else self).add_child(_rem_mm)
	var mm: MultiMesh = _rem_mm.multimesh
	var n := 0
	var rng := RandomNumberGenerator.new()
	for r in _rem:
		rng.seed = int(r.seed) if int(r.seed) != 0 else 1
		for k in REMNANT_PIECES:
			var big := k == 0
			var a := rng.randf() * TAU
			var d := rng.randf() * 0.5 if big else 0.8 + rng.randf() * 1.1
			var x: float = r.x + cos(a) * d
			var z: float = r.z + sin(a) * d
			var sz := 0.75 + rng.randf() * 0.35 if big else 0.28 + rng.randf() * 0.3
			var b := Basis.from_euler(Vector3((rng.randf() - 0.5) * 0.7, rng.randf() * TAU, (rng.randf() - 0.5) * 0.7))
			b = b.scaled_local(Vector3(sz * (0.8 + rng.randf() * 0.3), sz * (1.25 if big else 0.7), sz))
			mm.set_instance_transform(n, Transform3D(b, Vector3(x, w.height_at(x, z) + sz * (0.25 if big else 0.1), z)))
			var c: Color = STONE[(k + (int(r.seed) & 3)) % 3]
			var ck := 0.85 + rng.randf() * 0.2
			mm.set_instance_color(n, Color(c.r * ck, c.g * ck, c.b * ck))
			n += 1
	mm.visible_instance_count = n


# =================================================================================================================
# save / load / stats
# =================================================================================================================

static func _valid_stamp(s) -> bool:
	if not (s is Array) or not (s.size() == 5 or s.size() == 6):
		return false
	for v in s:
		if not (v is float or v is int) or not is_finite(float(v)):
			return false
	if s.size() == 6 and (float(s[5]) != floorf(float(s[5])) or s[5] < 0 or s[5] > 3):
		return false
	return absf(s[0]) <= DHALF and absf(s[1]) <= DHALF and s[2] > 0 and s[2] <= 120 and absf(s[3]) <= 60 and s[4] >= 0 and s[4] <= 2


static func _stamp_weight(s: Array, i: int, n: int) -> float:
	return absf(s[3]) * s[2] * s[2] * (4.0 if s.size() == 5 else 1.0) * (0.35 + float(i) / n)


## The stamps to persist (web saveSpellScars): v2 repeats at the same spot merged into the first, then beyond
## SCAR_SAVE_CAP the lightest older stamps left out (the newest SCAR_KEEP_RECENT always stay).
func save_stamps() -> Array:
	var out := []
	var seen := {}
	for s in _stamps:
		if s.size() == 6:
			var key := "%s,%s,%s,%s,%s%s" % [s[0], s[1], s[2], s[4], s[5], "-" if s[3] < 0 else "+"]
			if seen.has(key) and absf(out[seen[key]][3] + s[3]) <= 60.0:
				out[seen[key]][3] = round((out[seen[key]][3] + s[3]) * 1000.0) / 1000.0
				continue
			seen[key] = out.size()
		out.append(s.duplicate())
	if out.size() <= SCAR_SAVE_CAP:
		return out
	var n := out.size()
	var order := range(maxi(0, n - SCAR_KEEP_RECENT))
	order.sort_custom(func(a, b):
		var wa := _stamp_weight(out[a], a, n)
		var wb := _stamp_weight(out[b], b, n)
		return wa < wb or (wa == wb and a < b))
	var gone := {}
	for i in n - SCAR_SAVE_CAP:
		gone[order[i]] = true
	var kept := []
	for i in n:
		if not gone.has(i):
			kept.append(out[i])
	return kept


## Everything magic did to the land, for the save (systems/elements stores it).
func save_state() -> Dictionary:
	_prune_burns(false)
	var bl := _burns.values()
	bl.sort_custom(func(a, b): return a.t > b.t)
	var burns_out := []
	for i in mini(bl.size(), BURN_CAP):
		var b: Dictionary = bl[i]
		burns_out.append_array([roundi(b.x * 10.0), roundi(b.z * 10.0), roundi(b.r * 10.0), roundi(_left(b, _t) * 100.0)])
	var stamps := save_stamps()
	var times := []
	var seen := {}
	for s in stamps:
		var k := Vector2i(roundi(s[0] * 4.0), roundi(s[1] * 4.0))
		if seen.has(k) or not _scar_t.has(k):
			continue
		seen[k] = true
		times.append_array([k.x, k.y, roundi(_t - float(_scar_t[k]))])
	var pd := []
	if _ponds:
		for p in _ponds.list:
			pd.append([snappedf(p.x, 0.01), snappedf(p.z, 0.01), snappedf(p.R, 0.01), snappedf(p.level, 0.001), snappedf(p.frozen, 0.1)])
	return {"v": 1, "stamps": stamps, "burns": burns_out, "scar_age": times, "ponds": pd}


func load_state(d) -> void:
	if not (d is Dictionary):
		d = {}
	var stamps := []
	for s in d.get("stamps", []):
		if _valid_stamp(s):
			var c: Array = []
			for i in s.size():
				c.append(int(s[i]) if i == 5 else float(s[i]))
			stamps.append(c)
	_unc.src = null
	_restore(stamps)
	_scar_t.clear()
	var ta: Array = d.get("scar_age", [])
	for k in range(0, ta.size() - 2, 3):
		_scar_t[Vector2i(int(ta[k]), int(ta[k + 1]))] = _t - float(ta[k + 2])
	# burns: what was left of them at the save, fading on from now
	for k in _burns.keys():
		var b: Dictionary = _burns[k]
		_unmark_cell(b)
	_burns.clear()
	var bl: Array = d.get("burns", [])
	for k in range(0, bl.size() - 3, 4):
		var x := float(bl[k]) / 10.0
		var z := float(bl[k + 1]) / 10.0
		var r := float(bl[k + 2]) / 10.0
		var s := float(bl[k + 3]) / 100.0
		if not (is_finite(x) and is_finite(z)) or r <= 0.0 or r > 40.0 or s <= 0.03:
			continue
		_mark(x, z, r, "burn", s)
		_burns[Vector2i(roundi(x / BURN_CELL), roundi(z / BURN_CELL))] = {"x": x, "z": z, "r": r, "s": s, "t": _t}
	# ponds: filled / frozen water as it stood
	var w = world()
	if _ponds and w:
		_ponds.clear()
		for p in d.get("ponds", []):
			if p is Array and p.size() >= 5:
				var bottom: float = w.height_at(float(p[0]), float(p[1])) if w else 0.0
				var q: Dictionary = _ponds.survey(float(p[0]), float(p[1]), float(p[2]), maxf(0.0, float(p[3]) - bottom))
				if not q.is_empty():
					q.level = clampf(float(p[3]), q.level, q.top)
					q.r = _ponds.extent(q.x, q.z, q.level, q.R + 2.0)
					if float(p[4]) > 0.0:
						q.frozen = 0.0
						_ponds.freeze(q.x, q.z, 0.5)
						q.frozen = float(p[4])
		_ponds.update(0.0)
	_rem_dirty = true


func _unmark_cell(b: Dictionary) -> void:
	var fx = _fx()
	if fx and fx.has_method("unmark") and fx.get_method_argument_count("unmark") <= 3:
		fx.unmark(b.x, b.z, b.r)


func stats() -> Dictionary:
	var s := st.duplicate()
	s.erase("beam_t")
	s.erase("beam_x")
	s.erase("beam_z")
	s["queue"] = _queue.size()
	s["winds"] = _winds.size()
	s["scars"] = _stamps.size()
	s["saved_scars"] = save_stamps().size()
	s["burns"] = _burns.size()
	s["remnants"] = _rem.size()
	s["ponds"] = _ponds.stats() if _ponds else null
	return s


## The land as baked: every stamp, burn and pond gone.
func clear() -> void:
	_stamps.clear()
	_unc.src = null
	var w = world()
	if w:
		w.deform_clear()
	for k in _burns.keys():
		_unmark_cell(_burns[k])
	_burns.clear()
	var mk = G.sys("marks")
	if mk and mk.has_method("clear"):
		mk.clear()
	_scar_t.clear()
	_winds.clear()
	_queue.clear()
	if _ponds:
		_ponds.clear()
	_rem.clear()
	_rem_dirty = true


# =================================================================================================================
# roads and rivers (assets/world/anchors.json polylines; web roadDist / riverDist)
# =================================================================================================================

## Distance from (x, z) to the nearest road / river centreline, looking only `reach` metres out (INF beyond).
func river_dist(x: float, z: float, reach := 1e9) -> float:
	return _line_dist("rivers", x, z, reach)


func _line_dist(kind: String, x: float, z: float, reach: float) -> float:
	if _lines.is_empty():
		_load_lines()
	var best := INF
	var p := Vector2(x, z)
	for l in _lines.get(kind, []):
		var box: Rect2 = l[1]
		if not box.grow(minf(reach, 1e6)).has_point(p):
			continue
		var pts: PackedVector2Array = l[0]
		for i in pts.size() - 1:
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
	return best


func _load_lines() -> void:
	_lines = {"roads": [], "rivers": []}
	var path := "res://assets/world/anchors.json"
	if not FileAccess.file_exists(path):
		return
	var an = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (an is Dictionary):
		return
	for kind in ["roads", "rivers"]:
		for row in an.get(kind, []):
			var pts := PackedVector2Array()
			for q in row.get("pts", []):
				pts.append(Vector2(float(q[0]), float(q[1])))
			if pts.size() < 2:
				continue
			var box := Rect2(pts[0], Vector2.ZERO)
			for q in pts:
				box = box.expand(q)
			_lines[kind].append([pts, box])
