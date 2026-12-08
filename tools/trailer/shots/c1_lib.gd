extends RefCounted
## c1_lib — helpers for capture group C1 (chapter three, the wood and the bright flower sea). Copied from group B's
## b_lib.gd (cast / tick / read / fast / pilot / fly_to / npc) plus chapter-three handles (the stage X, its sea, quiet
## lines). Casts go through the raw spells.cast with her cast animation, so the stage's own listeners take them like any
## of her casts (the shot camera is not her aim).
##   var L = preload("res://tools/trailer/shots/c1_lib.gd").new()
##   L.cast(R, "water", point)  ·  L.tick(R) in drive  ·  L.pilot(R, pts, speed)  ·  L.X(R).sea

const Book := preload("res://systems/spells/book.gd")
const STEP := 1.0 / 60.0

var _pend: Array = []     # casts waiting for the throw's release: {t, el, form, point}


func S(R):
	return R.story_sys


## The chapter's stage (systems/story/client/ep3_stage.gd): .sea .wood .field, led/set_led, anchor, npc_pos.
func X(R):
	return R.story_sys.layer.module("ep3")


## Mark the stage's one-off lines as said, so a beat does not stop her mid-shot (ledger vars ep3_<k>).
func quiet(R, keys: Array) -> void:
	var x = X(R)
	for k in keys:
		x.set_led(k, true)


## Press on through the lines (Space) until cond() or n presses.
func read(R, cond: Callable, n := 400) -> void:
	for k in n:
		if cond.call():
			return
		R.ui.input.press("Space")
		await R.frames(3)


func talking(R) -> bool:
	var s = S(R)
	return s != null and s.dialogue.active


## Cast `el` at `point` as she would: the element on the book, the throw (she turns to the point), the effect at the
## throw's release. Call tick(R) every physics tick (from drive).
func cast(R, el: String, point, form := "small") -> void:
	var sp = G.sys("spells")
	if sp == null:
		return
	sp.select(el)
	var def: Dictionary = Book.BOOK.get(el, {})
	var f: Dictionary = def.get(form, def.get("small", {}))
	var plan: Dictionary = sp._plan(el, form, def, f) if f.has("anim") else {"delay": 0.0}
	if str(plan.get("anim", "")) != "":
		var ao := {"face": point.call() if point is Callable else point}
		if plan.has("from"):
			ao.from = plan.from
		R.P.play_action(plan.anim, ao)
	_pend.append({"t": float(plan.get("delay", 0.0)), "el": el, "form": form, "point": point})


func tick(_R) -> void:
	for i in range(_pend.size() - 1, -1, -1):
		var c: Dictionary = _pend[i]
		c.t = float(c.t) - STEP
		if float(c.t) <= 0.0:
			_pend.remove_at(i)
			var sp = G.sys("spells")
			if sp:
				var q: Vector3 = c.point.call() if c.point is Callable else c.point
				sp.cast(c.el, c.form, {"caster": "player", "team": "player", "point": q})


## In setup (untimed): cast and let it fly.
func cast_now(R, el: String, point, form := "small") -> void:
	cast(R, el, point, form)
	for k in 40:
		tick(R)
		await R.frames(1)
		if _pend.is_empty():
			break


## On the broom along `pts` (Vector3s, in order) at about `speed` m/s: steers at the next point, which counts once she
## is within `reach` m (flat); holds each point's height. Returns the index of the point she is heading for.
var pilot_i := 0

func pilot_reset() -> void:
	pilot_i = 0


func pilot(R, pts: Array, speed := 14.0, reach := 4.0) -> int:
	var P = R.P
	if not P.on_broom or pts.is_empty():
		return pilot_i
	while pilot_i < pts.size() - 1 and Vector2(pts[pilot_i].x - P.pos.x, pts[pilot_i].z - P.pos.z).length() < reach:
		pilot_i += 1
	var aim: Vector3 = pts[mini(pilot_i, pts.size() - 1)]
	var d := Vector3(aim.x - P.pos.x, 0.0, aim.z - P.pos.z)
	var head: float = atan2(d.x, d.z) if d.length() > 0.4 else float(P.broom.course)
	var sp: float = maxf(4.0, absf(float(P.broom.speed)))
	var eta: float = maxf(0.35, d.length() / sp)
	var vy_want := clampf((aim.y - P.pos.y) / eta * 1.2, -9.0, 9.0)
	var pitch := asin(clampf(vy_want / (sp * 0.6), -0.84, 0.71)) - 0.2
	R.steer(head, pitch)
	var fwd := 1.0 if float(P.broom.speed) < speed else 0.0
	R.move(0.0, fwd)
	R.hold("jump", fwd <= 0.0 and vy_want > 1.0)
	R.hold("descend", fwd <= 0.0 and vy_want < -1.0)
	return pilot_i


## On the broom: steer toward p at about `speed` m/s; the pitch holds p's height (never under min_h over the ground).
func fly_to(R, p: Vector3, speed := 14.0, min_h := 1.5) -> void:
	var P = R.P
	if not P.on_broom:
		return
	var d := Vector3(p.x - P.pos.x, 0.0, p.z - P.pos.z)
	var head: float = atan2(d.x, d.z) if d.length() > 0.3 else float(P.broom.course)
	var sp: float = maxf(4.0, absf(float(P.broom.speed)))
	var g: float = R.ground(P.pos.x, P.pos.z)
	var want_y := maxf(p.y, g + min_h)
	var vy_want := clampf((want_y - P.pos.y) * 1.8, -8.0, 8.0)
	var pitch := asin(clampf(vy_want / (sp * 0.6), -0.84, 0.71)) - 0.2
	R.steer(head, pitch)
	R.move(0.0, 1.0 if float(P.broom.speed) < speed else 0.0)


## Long untimed setup: the rig force-draws every frame; with the root viewport inactive those draws cost nothing.
## Switch it back on before setup ends (the preroll settles TAA and the exposure).
func fast(R, on: bool) -> void:
	var vp: Viewport = R.get_viewport()
	if vp:
		RenderingServer.viewport_set_active(vp.get_viewport_rid(), not on)


## The bands met along a straight line: [[band, from m, to m], …] sampled every 0.5 m over `len` m (seams of pale or
## violet under `seam` m are folded into their neighbours).
## Flowers per 2 m cell of the sea's grid (all five colours), built once: the grid gives a cell a band if it holds a
## single head, so grass with a few strays reads as a band; `band(sea, x, z)` is the band only where the cell is full
## (>= THICK of the 80th-percentile count), else -1.
const THICK := 0.45
const SEA_CELL := 2.0     # ep3_flowersea.gd CELL
var _dn := PackedInt32Array()
var _dmin := 1

func density(R, sea) -> void:
	if not _dn.is_empty():
		return
	var n: int = sea._gn
	_dn.resize(n * n)
	# the heads straight from the baked instance blocks the sea reads (its own per-band point lists stay empty:
	# _grid_task appends to copies of the packed arrays)
	var heads := 0
	for f in sea._bake_blocks():
		var fa := FileAccess.open(str(f[0]), FileAccess.READ)
		if fa == null:
			continue
		fa.seek(int(f[1]))
		var stride: int = f[3]
		var buf := fa.get_buffer(int(f[2]) * stride * 4).to_float32_array()
		for k in int(f[2]):
			var i := int((buf[k * stride + 3] - sea._gx0) / SEA_CELL)
			var j := int((buf[k * stride + 11] - sea._gz0) / SEA_CELL)
			if i >= 0 and j >= 0 and i < n and j < n:
				_dn[j * n + i] += 1
				heads += 1
	var full: Array = []
	for v in _dn:
		if v > 0:
			full.append(v)
	full.sort()
	var p80: int = full[int(full.size() * 0.8)] if not full.is_empty() else 1
	_dmin = maxi(1, int(p80 * THICK))
	R.note("sea density: %d heads, %d cells with flowers, median %d, p80 %d, max %d -> full at >= %d" % [heads, full.size(),
		full[full.size() / 2] if not full.is_empty() else 0, p80, full[-1] if not full.is_empty() else 0, _dmin])


func cell_n(sea, x: float, z: float) -> int:
	var n: int = sea._gn
	var i := int((x - sea._gx0) / SEA_CELL)
	var j := int((z - sea._gz0) / SEA_CELL)
	if _dn.is_empty() or i < 0 or j < 0 or i >= n or j >= n:
		return 0
	return _dn[j * n + i]


func band(sea, x: float, z: float) -> int:
	var b: int = sea.band_at(x, z)
	if b < 0 or _dn.is_empty():
		return b
	# a cell and its four neighbours together (one thin cell on a seam is not a gap)
	var c: float = SEA_CELL
	var k := cell_n(sea, x, z) * 2 + cell_n(sea, x + c, z) + cell_n(sea, x - c, z) + cell_n(sea, x, z + c) + cell_n(sea, x, z - c)
	return b if k >= _dmin * 6 else -1


## How full of flowers the disc of radius r round p is (0..1: the share of 2 m cells that are full).
func full_k(sea, p: Vector3, r: float) -> float:
	var tot := 0
	var ok := 0
	var c: float = SEA_CELL
	var m := int(ceil(r / c))
	for a in range(-m, m + 1):
		for b in range(-m, m + 1):
			if a * a + b * b > m * m:
				continue
			tot += 1
			if band(sea, p.x + a * c, p.z + b * c) >= 0:
				ok += 1
	return float(ok) / maxf(1.0, tot)


func runs(sea, p: Vector3, dir: Vector3, len: float, seam := 1.6) -> Array:
	var out: Array = []
	var s := 0.0
	while s <= len:
		var q := p + dir * s
		var b: int = band(sea, q.x, q.z)
		if out.is_empty() or out[-1][0] != b:
			out.append([b, s, s])
		else:
			out[-1][2] = s
		s += 0.5
	# fold short seams
	var k := 1
	while k < out.size() - 1:
		if out[k][0] in [3, 4, -1] and out[k][2] - out[k][1] < seam and out[k - 1][0] == out[k + 1][0]:
			out[k - 1][2] = out[k + 1][2]
			out.remove_at(k + 1)
			out.remove_at(k)
		else:
			k += 1
	return out


## The longest straight run of `band` in the sea (heads over a 4 m grid, every 10°): {p (its start), dir, len}.
## `face` (flat, unit) keeps only runs heading within `max_ang` of it (so the chase looks that way).
func longest(R, sea, bd: int, min_flat := 3.0, face := Vector3.ZERO, max_ang := PI) -> Dictionary:
	density(R, sea)
	var best := {"len": 0.0}
	var c: Vector3 = sea.centre
	for xi in range(-15, 16):
		for zi in range(-15, 16):
			var p := c + Vector3(xi * 4.0, 0, zi * 4.0)
			if band(sea, p.x, p.z) != bd:
				continue
			for a in 36:
				var d := Vector3(sin(a * TAU / 36.0), 0, cos(a * TAU / 36.0))
				if face != Vector3.ZERO and d.angle_to(face) > max_ang:
					continue
				var r: Array = runs(sea, p, d, 60.0)
				var L: float = r[0][2] - r[0][1] if r[0][0] == bd else 0.0
				if L > best.len and absf(R.ground(p.x, p.z) - R.ground(p.x + d.x * L, p.z + d.z * L)) < min_flat:
					best = {"len": L, "p": p, "dir": d}
	return best


## A straight line crossing `order` bands in turn (each at least `w` m wide): {p (where the first band starts), dir,
## marks: [from, to] of each band along dir}. Searched over a 4 m grid every 10°.
func crossing(R, sea, order: Array, w := 5.0, away := Vector3.INF, min_d := 0.0, behind := 0.0, ahead := 0.0) -> Dictionary:
	density(R, sea)
	var best := {"score": -1.0}
	var c: Vector3 = sea.centre
	for xi in range(-14, 15):
		for zi in range(-14, 15):
			var p := c + Vector3(xi * 4.0, 0, zi * 4.0)
			if band(sea, p.x, p.z) != order[0]:
				continue
			for a in 36:
				var d := Vector3(sin(a * TAU / 36.0), 0, cos(a * TAU / 36.0))
				if (behind > 0.0 and not sea.inside(p - d * behind)) or (ahead > 0.0 and not sea.inside(p + d * ahead)):
					continue
				if away != Vector3.INF:
					# the whole line (from `behind` back to `ahead` on, at least 40 m) clear of `away` by min_d
					var v := Vector3(away.x - p.x, 0, away.z - p.z)
					var s := clampf(v.dot(d), -maxf(behind, 8.0), maxf(ahead, 40.0))
					if (v - d * s).length() < min_d:
						continue
				var r: Array = runs(sea, p - d * 8.0, d, 50.0)
				for i in r.size() - order.size() + 1:
					var ok := true
					var mn := 1e9
					for j in order.size():
						var seg: Array = r[i + j]
						if seg[0] != order[j] or (j > 0 and seg[2] - seg[1] < w):
							ok = false
							break
						if j > 0:
							mn = minf(mn, seg[2] - seg[1])
					if not ok:
						continue
					# the bands in the middle even (no one much wider than another), the ground flat
					var a0: Vector3 = p - d * 8.0 + d * float(r[i + 1][1])
					var a1: Vector3 = p - d * 8.0 + d * float(r[i + order.size() - 1][2])
					var flat := absf(R.ground(a0.x, a0.z) - R.ground(a1.x, a1.z))
					var span := float(r[i + order.size() - 1][2]) - float(r[i + 1][1])
					var score := mn - flat * 2.0 - maxf(0.0, span - order.size() * 9.0) * 0.3
					if score > best.score:
						var marks: Array = []
						for j in order.size():
							marks.append([float(r[i + j][1]) - 8.0, float(r[i + j][2]) - 8.0])
						best = {"score": score, "p": p, "dir": d, "marks": marks}
	if not best.has("dir") and (min_d > 4.0 or w > 3.0):
		R.note("crossing %s: none at w %.1f min_d %.1f, easing" % [order, w, min_d])
		return crossing(R, sea, order, w * 0.8, away, min_d * 0.6, behind, ahead)
	return best


## Day one on the flower sea (step c_e3_crown, the sea `bloom`): jump, read the step's opening lines, mark the sea's
## one-off lines as said (no beat stops her mid-shot); `picked` = her three flowers in hand already (no pick on the way).
func sea_setup(R, picked := true) -> void:
	await R.story("flowers", "c_e3_crown")
	var S = R.story_sys
	await read(R, func(): return not S.busy and not talking(R), 80)
	var x = X(R)
	if picked:
		x.vars()["e3_picks"] = {"0": true, "1": true, "2": true}
	quiet(R, ["sea_wind", "sea_water", "sea_fire", "sea_ice", "sea_ice2", "seaTurn"])
	await R.until(func(): return x.sea.grid_ready, 20.0)


## The pos of a cast member (null when not staged).
func npc(id: String):
	var C = G.sys("cast")
	return C.pos_of(id) if C else null


func anchor(R, name: String) -> Vector3:
	return S(R).anchor(name)
