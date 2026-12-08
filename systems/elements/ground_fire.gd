extends RefCounted
## Ground fire (web src/elements/fire.js): a 2 m cell automaton on grassland — cells catch from neighbours (wind
## leans it, diagonals .7), lose strength per generation, burn 4.2–6.4 s, leave scorched grass for 150 s; watered
## ground resists 25 s; rain kills cells; a coarse 6 m heat grid feeds updrafts, light and thawing.
## Drawn by fx.flames (one instanced draw) as the web's tongues (elements/flames.js emitGround): per cell a middle
## tongue and, near, a hot front one at jittered spots; per 6 m heat patch of 1.5+ a big dim back tongue (2.6-5.2 m).
## Scorch goes out as `terrain:scorch` + the destruction burns list.

const C := preload("res://systems/elements/consts.gd")
const CELL := C.FIRE_CELL

var E                                  # elements system
var cells := {}                        # key -> cell Dictionary (burning)
var burnt := {}                        # key -> time it burnt out
var wet_cells := {}                    # key -> time the ground dries
var ok := {}                           # key -> 1 eligible / 0 not
var heat := {}                         # coarse key -> {n, sx, sy, sz}
var _pool: Array = []
var _born: Array = []
var _dead: Array = []
var _scorch := {}
var _acc := 0.0
var _prune_t := 0.0
var _flames = null                     # fx.flames handle: [0, CAP) middle tongues, [CAP, 2 CAP) front, then backs
var _slots := {}                       # key -> flame slot index (middle; its front tongue is CAP + i)
var _back_n := 0                       # back tongues shown last frame
var _free_slots: Array = []
var _data: Image = null                # terrain data (g path m, b river m) at 4 m, loaded on the first ignite
var _data_tried := false
var _data_n := 0
var _data_cell := 2.0


func _init(elements) -> void:
	E = elements


static func key(ix: int, iz: int) -> int:
	return (ix + 2048) * 4096 + (iz + 2048)


var count: int:
	get:
		return cells.size()


func _world():
	return G.sys("world")


func _now() -> float:
	return E.time


## path / river distance from the baked data texture (web roadDist / riverDist), 4 m resolution
func _road_river(x: float, z: float) -> Vector2:
	if not _data_tried:
		_data_tried = true
		var path := "res://assets/world/terrain/data_rgba16f.bin"
		if FileAccess.file_exists(path):
			var n := 2560
			var bytes := FileAccess.get_file_as_bytes(path)
			if bytes.size() == n * n * 8:
				var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBAH, bytes)
				img.resize(n / 2, n / 2, Image.INTERPOLATE_NEAREST)
				_data = img
				_data_n = n / 2
				_data_cell = 4.0
	if _data == null:
		return Vector2(99, 99)
	var i := clampi(int((x + 2560.0) / _data_cell), 0, _data_n - 1)
	var j := clampi(int((z + 2560.0) / _data_cell), 0, _data_n - 1)
	var c := _data.get_pixel(i, j)
	return Vector2(c.g, c.b)


## Can grass burn at cell (ix, iz)? Cached; cleared where the ground is reshaped.
func eligible_cell(ix: int, iz: int) -> bool:
	var k := key(ix, iz)
	var v = ok.get(k)
	if v != null:
		return v == 1
	v = 0
	var W = _world()
	if W:
		var x := (ix + 0.5) * CELL
		var z := (iz + 0.5) * CELL
		var h: float = W.height_at(x, z)
		var sea: float = 0.0
		if h > sea + 0.6 and h < 62.0 and W.water_level_at(x, z) == -INF:
			var nrm: Vector3 = W.ground_normal(x, z)
			var slope := sqrt(maxf(0.0, 1.0 - nrm.y * nrm.y)) / maxf(0.05, nrm.y)
			var guard := 0.0
			if W.has_method("protection_at"):
				guard = W.protection_at(x, z)
			var dig := 0.0
			if W.has_method("deform_offset_at"):
				dig = W.deform_offset_at(x, z)
			if slope < 0.8 and guard < 0.35 and dig > -0.8:
				var rr := _road_river(x, z)
				if rr.x > 2.4 and rr.y > 4.5:
					v = 1
	if ok.size() > 250000:
		ok.clear()
	ok[k] = v
	return v == 1


func eligible(x: float, z: float) -> bool:
	return eligible_cell(floori(x / CELL), floori(z / CELL))


func _can_burn(ix: int, iz: int, now: float) -> bool:
	var k := key(ix, iz)
	if cells.has(k):
		return false
	var b = burnt.get(k)
	if b != null and now - float(b) < C.FIRE_REGROW:
		return false
	var w = wet_cells.get(k)
	if w != null and float(w) > now:
		return false
	return eligible_cell(ix, iz)


static func _hash2(a: float, b: float) -> float:
	var s := sin(a * 127.1 + b * 311.7) * 43758.5453
	return s - floorf(s)


func _light(ix: int, iz: int, s: float, now: float):
	if cells.size() + _born.size() >= C.FIRE_CAP:
		return null
	var k := key(ix, iz)
	for c in _born:
		if c.k == k:
			return null
	var x := (ix + 0.5) * CELL
	var z := (iz + 0.5) * CELL
	if E.weather.is_raining_at(x, z):
		return null
	var c: Dictionary = _pool.pop_back() if not _pool.is_empty() else {}
	c.k = k
	c.ix = ix
	c.iz = iz
	c.x = x
	c.z = z
	c.age = 0.0
	c.s = s
	c.t0 = now
	c.life = C.FIRE_LIFE[0] + (C.FIRE_LIFE[1] - C.FIRE_LIFE[0]) * _hash2(ix * 3.1, iz * 7.7)
	# two flame tongues at jittered spots inside the cell (web fire.js light)
	c.ax = x + (_hash2(ix, iz * 1.3) - 0.5) * 1.3
	c.az = z + (_hash2(ix * 1.7, iz) - 0.5) * 1.3
	c.bx = x + (_hash2(ix * 2.3, iz + 5) - 0.5) * 1.5
	c.bz = z + (_hash2(ix + 9, iz * 2.9) - 0.5) * 1.5
	var W = _world()
	c.ay = W.height_at(c.ax, c.az) if W else 0.0
	c.by = W.height_at(c.bx, c.bz) if W else 0.0
	c.y = (c.ay + c.by) * 0.5
	c.sa = _hash2(ix * 5.1, iz * 3.3)
	c.sb = _hash2(ix * 1.9, iz * 8.1)
	c.size = 0.8 + 0.4 * _hash2(ix + 3, iz + 7)
	_born.append(c)
	return c


func _commit_born() -> void:
	for c in _born:
		cells[c.k] = c
		_show(c)
		E.on_cell_ignite(c)
	_born.clear()


func _kill(c: Dictionary, now: float, scorched: bool) -> void:
	cells.erase(c.k)
	_hide(c)
	if scorched:
		burnt[c.k] = now
		var sk := key(floori(c.x / 8.0), floori(c.z / 8.0))
		var s = _scorch.get(sk)
		if s == null:
			s = {"n": 0, "sx": 0.0, "sz": 0.0, "x0": INF, "x1": -INF, "z0": INF, "z1": -INF}
			_scorch[sk] = s
		s.n += 1
		s.sx += c.x
		s.sz += c.z
		s.x0 = minf(s.x0, c.x)
		s.x1 = maxf(s.x1, c.x)
		s.z0 = minf(s.z0, c.z)
		s.z1 = maxf(s.z1, c.z)
	_pool.append(c)


func _flush_scorch() -> void:
	if _scorch.is_empty():
		return
	for s in _scorch.values():
		var x: float = s.sx / s.n
		var z: float = s.sz / s.n
		var r := maxf(1.4, Vector2(s.x1 - s.x0, s.z1 - s.z0).length() * 0.5 + 1.4)
		E.scorch(x, z, r, "burn", 1.0)
	_scorch.clear()


func rebuild_heat() -> void:
	heat.clear()
	for c in cells.values():
		var w := 0.5 if c.age < 0.4 or c.age > c.life * 0.8 else 1.0
		add_heat(c.x, c.y, c.z, w)


func add_heat(x: float, y: float, z: float, w: float) -> void:
	var k := key(floori(x / C.HEAT_CELL), floori(z / C.HEAT_CELL))
	var h = heat.get(k)
	if h == null:
		h = {"n": 0.0, "sx": 0.0, "sy": 0.0, "sz": 0.0}
		heat[k] = h
	h.n += w
	h.sx += x * w
	h.sy += y * w
	h.sz += z * w


func heat_at(x: float, z: float) -> float:
	var h = heat.get(key(floori(x / C.HEAT_CELL), floori(z / C.HEAT_CELL)))
	return float(h.n) if h != null else 0.0


func _tick(now: float) -> void:
	var cap_k := sqrt(maxf(0.0, 1.0 - float(cells.size()) / C.FIRE_CAP))
	for c in cells.values():
		c.age += C.FIRE_TICK
		var w = wet_cells.get(c.k)
		if (w != null and float(w) > now) or E.weather.is_raining_at(c.x, c.z):
			if c.s > -1.0:
				c.s = -1.0
				c.life = minf(c.life, c.age + 0.7)
		if c.age >= c.life:
			_dead.append(c)
			continue
		if c.s <= 0.0 or c.age < C.FIRE_CATCH or c.age > c.life * 0.86 or cap_k <= 0.0:
			continue
		var bw: Vector3 = E.weather.breeze_at(Vector3(c.x, c.y + 1.0, c.z))
		var ws := Vector2(bw.x, bw.z).length()
		var ux := bw.x / ws if ws > 1e-3 else 0.0
		var uz := bw.z / ws if ws > 1e-3 else 0.0
		var wk := minf(ws, 9.0) * 0.3
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var diag := dx != 0 and dz != 0
				var align := (dx * ux + dz * uz) / (1.4142 if diag else 1.0)
				var k := maxf(0.12, 1.0 + align * wk)
				var p := C.FIRE_RATE * C.FIRE_TICK * k * (0.7 if diag else 1.0) * cap_k * (0.55 + 0.45 * minf(1.0, c.s))
				if randf() >= p:
					continue
				if not _can_burn(c.ix + dx, c.iz + dz, now):
					continue
				var s: float = c.s - C.FIRE_DECAY * (1.0 - 0.75 * maxf(0.0, align) * minf(1.0, ws / 6.0)) - randf() * 0.025
				if s <= 0.0:
					continue
				_light(c.ix + dx, c.iz + dz, s, now)
	for c in _dead:
		_kill(c, now, true)
	_dead.clear()
	_commit_born()
	_flush_scorch()
	rebuild_heat()
	_prune_t += C.FIRE_TICK
	if _prune_t > 10.0:
		_prune_t = 0.0
		if burnt.size() > 30000:
			for k in burnt.keys():
				if now - float(burnt[k]) > C.FIRE_REGROW:
					burnt.erase(k)
		if wet_cells.size() > 30000:
			for k in wet_cells.keys():
				if float(wet_cells[k]) < now:
					wet_cells.erase(k)


## cell indices inside the disc
func _disc(x: float, z: float, r: float) -> Array:
	var out := []
	var ix0 := floori((x - r) / CELL)
	var ix1 := floori((x + r) / CELL)
	var iz0 := floori((z - r) / CELL)
	var iz1 := floori((z + r) / CELL)
	var r2 := (r + CELL * 0.5) * (r + CELL * 0.5)
	for ix in range(ix0, ix1 + 1):
		for iz in range(iz0, iz1 + 1):
			var dx := (ix + 0.5) * CELL - x
			var dz := (iz + 0.5) * CELL - z
			if dx * dx + dz * dz <= r2:
				out.append(Vector2i(ix, iz))
	return out


## Set grass alight in the disc. Returns how many cells caught.
func ignite(x: float, z: float, r := 1.0, power := 1.0) -> int:
	var now := _now()
	var s := minf(1.5, 0.55 + 0.35 * power)
	var n := 0
	for c in _disc(x, z, maxf(r, 0.6)):
		if _can_burn(c.x, c.y, now) and _light(c.x, c.y, s, now) != null:
			n += 1
	_commit_born()
	return n


func extinguish(x: float, z: float, r := 1.0) -> int:
	var now := _now()
	var n := 0
	var r2 := (r + 1.0) * (r + 1.0)
	for c in cells.values():
		var dx: float = c.x - x
		var dz: float = c.z - z
		if dx * dx + dz * dz <= r2:
			_dead.append(c)
			n += 1
	for c in _dead:
		_kill(c, now, c.age > 1.0)
	_dead.clear()
	_flush_scorch()
	if n:
		rebuild_heat()
	return n


func wet(x: float, z: float, r: float, sec := C.FIRE_WET_GROUND) -> void:
	var until := _now() + sec
	for c in _disc(x, z, r):
		var k := key(c.x, c.y)
		if float(wet_cells.get(k, 0.0)) < until:
			wet_cells[k] = until


func is_wet_at(x: float, z: float) -> bool:
	var w = wet_cells.get(key(floori(x / CELL), floori(z / CELL)))
	return w != null and float(w) > _now()


func is_burning_at(x: float, z: float) -> bool:
	return cells.has(key(floori(x / CELL), floori(z / CELL)))


## Wind over a fire: small, young flames blow out; the rest flare and leap downwind. -> {out, fanned}
func fan(x: float, z: float, r: float, dx: float, dz: float, power := 1.0) -> Dictionary:
	var now := _now()
	var out := 0
	var fanned := 0
	var l := Vector2(dx, dz).length()
	if l < 1e-6:
		l = 1.0
	dx /= l
	dz /= l
	var hop: Array = []
	for c in cells.values():
		var ex: float = c.x - x
		var ez: float = c.z - z
		if ex * ex + ez * ez > r * r:
			continue
		if c.s < 0.22 * power or c.age > c.life * 0.8:
			_dead.append(c)
			out += 1
			continue
		c.s = minf(1.6, c.s + 0.12 * power)
		fanned += 1
		hop.append(c)
	for c in hop:
		var hops := 1 + int(randf() * (1.0 + 2.0 * power))
		for h in range(1, hops + 1):
			var ix := floori((c.x + dx * CELL * h) / CELL)
			var iz := floori((c.z + dz * CELL * h) / CELL)
			if _can_burn(ix, iz, now):
				_light(ix, iz, c.s - C.FIRE_DECAY * h * 0.5, now)
	for c in _dead:
		_kill(c, now, c.age > 1.0)
	_dead.clear()
	_commit_born()
	_flush_scorch()
	return {"out": out, "fanned": fanned}


func update(dt: float) -> bool:
	if dt <= 0.0:
		return false
	_acc += dt
	var ticked := false
	var n := 0
	while _acc >= C.FIRE_TICK and n < 3:
		_acc -= C.FIRE_TICK
		_tick(_now())
		ticked = true
		n += 1
	if _acc > C.FIRE_TICK:
		_acc = 0.0
	_style()
	return ticked


func invalidate(x0: float, x1: float, z0: float, z1: float) -> void:
	for ix in range(floori(x0 / CELL), floori(x1 / CELL) + 1):
		for iz in range(floori(z0 / CELL), floori(z1 / CELL) + 1):
			ok.erase(key(ix, iz))


func clear() -> void:
	for c in cells.values():
		_hide(c)
		_pool.append(c)
	cells.clear()
	burnt.clear()
	wet_cells.clear()
	heat.clear()


# ---- look: fx.flames slots ------------------------------------------------------------------------------------------
const BACK_MAX := 96


func _ensure_flames() -> bool:
	if _flames != null and not _flames.removed:
		return true
	# fx.clear() (scene changes) removes every flame handle: take a new one, or the next fire burns invisible
	_flames = null
	_slots.clear()
	_back_n = 0
	var fx = G.sys("fx")
	if fx == null or not fx.has_method("flames"):
		return false
	_flames = fx.flames(C.FIRE_CAP * 2 + BACK_MAX)
	if _flames == null:
		return false
	_free_slots.clear()
	for i in range(C.FIRE_CAP - 1, -1, -1):
		_free_slots.append(i)
	return true


func _show(c: Dictionary) -> void:
	if not _ensure_flames() or _free_slots.is_empty():
		return
	var i: int = _free_slots.pop_back()
	_slots[c.k] = i


func _hide(c: Dictionary) -> void:
	if _flames == null or not _slots.has(c.k):
		return
	var i: int = _slots[c.k]
	_slots.erase(c.k)
	_flames.set_cell(i, Vector3.ZERO, 0.0, 0.0)
	_flames.set_cell(C.FIRE_CAP + i, Vector3.ZERO, 0.0, 0.0)
	_free_slots.append(i)


## the web's tongues (elements/flames.js emitGround): a cell grows in .6 s, shrinks and cools over the last 40 % of its
## life; the middle tongue is 2.3 x its size (2.6 far / low) by .56 of that wide, the front one (near, not low) 1.05 x
## 1.65; a heat patch of 1.5+ (3+ on low) within 160 m stands a back tongue 2.6-5.2 m tall, .95 as wide, dim
func _style() -> void:
	if _flames == null or _flames.removed:
		return
	var cam = G.camera
	var has_cam: bool = cam is Node3D and cam.is_inside_tree()
	var cp: Vector3 = cam.global_position if has_cam else Vector3.ZERO
	var low := _low()
	var far2 := 45.0 * 45.0 if low else 75.0 * 75.0
	if not has_cam:   # no view (tests, loading): everything counts as near
		far2 = INF
	for c in cells.values():
		var i = _slots.get(c.k)
		if i == null:
			continue
		var g := smoothstep(0.0, 0.6, c.age)
		var end := 1.0 - smoothstep(c.life * 0.6, c.life, c.age)
		var sz: float = c.size * (0.25 + 0.75 * g) * (0.3 + 0.7 * end) * (0.75 + 0.35 * clampf(c.s, 0.3, 1.3))
		var heat_k := 0.35 + 0.65 * end
		var dx: float = c.x - cp.x
		var dz: float = c.z - cp.z
		var near: bool = dx * dx + dz * dz < far2
		var mh: float = (2.3 if near and not low else 2.6) * sz * (0.75 + 0.5 * c.sa)
		_flames.set_cell(i, Vector3(c.ax, c.ay - 0.15, c.az), maxf(0.01, mh * 0.56), heat_k, 1, 1.0 / 0.56)
		if near and not low:
			_flames.set_cell(C.FIRE_CAP + i, Vector3(c.bx, c.by - 0.15, c.bz), maxf(0.01, 1.05 * sz), heat_k * 0.95, 2, 1.65 / 1.05)
		else:
			_flames.set_cell(C.FIRE_CAP + i, Vector3.ZERO, 0.0, 0.0)
	var j := 0
	var base := C.FIRE_CAP * 2
	var nmin := 3.0 if low else 1.5
	for h in heat.values():
		if float(h.n) < nmin or j >= BACK_MAX:
			continue
		var x: float = h.sx / h.n
		var z: float = h.sz / h.n
		if has_cam and (x - cp.x) * (x - cp.x) + (z - cp.z) * (z - cp.z) > 160.0 * 160.0:
			continue
		var k := minf(1.0, float(h.n) / 5.0)
		var bh := 2.6 + 2.6 * k
		_flames.set_cell(base + j, Vector3(x, h.sy / h.n - 0.3, z), bh * 0.95, 0.55 + 0.3 * k, 0, 1.0 / 0.95)
		j += 1
	for jj in range(j, _back_n):
		_flames.set_cell(base + jj, Vector3.ZERO, 0.0, 0.0)
	_back_n = j


## web quality() < .6 (the particles share; by tier name when the table has none, as destruction.gd)
func _low() -> bool:
	var qd: Dictionary = G.quality if G.quality is Dictionary else {}
	var p = qd.get("particles")
	if p == null:
		p = {"low": 0.5, "med": 0.8}.get(str(qd.get("name", "high")), 1.0)
	return float(p) < 0.6
