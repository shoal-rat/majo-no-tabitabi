extends RefCounted
const Immersion := preload("res://systems/physics/immersion.gd")
## Ground fire (web src/elements/fire.js): a 2 m cell automaton on grassland — cells catch from neighbours (wind
## leans it, diagonals .7), lose strength per generation, burn 4.2–6.4 s, leave scorched grass for 150 s; watered
## ground resists 25 s; rain kills cells; a coarse 6 m heat grid feeds updrafts, light and thawing.
## Drawn by fx.flames (one instanced draw) as the web's tongues (elements/flames.js emitGround): per cell a middle
## tongue and, near, a hot front one at jittered spots; per 6 m heat patch of 1.5+ a big dim back tongue (2.6-5.2 m);
## per patch its firelight on the ground, and from 1.2 up 2-3 looping smoke puffs and (within 110 m) 2.5-5 embers.
## The web's four fire lights (flames.js pickLights) stand over the nearest patches.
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
var _flames = null                     # fx.flames handle, in draw order: smoke, glows, backs, middle, front, embers
var _slots := {}                       # key -> flame slot index (middle MID + i; its front tongue FRONT + i)
var _back_n := 0                       # back tongues shown last frame
var _glow_n := 0                       # glows, smoke and ember loops shown last frame
var _smoke_n := 0
var _ember_n := 0
var _wind := Vector2.ZERO              # m/s at the fire (smoke and embers drift with it), sampled every .2 s
var _lights: Array = []                # fx light handles (FIRE_LIGHTS), taken while there is fire
var _lt_w := PackedFloat32Array()      # target weight per light (web userData.target)
var _lt_i := PackedFloat32Array()      # its candela now
var _lt_pick := 0.0
var _night := 0.0
var _cand := PackedVector4Array()      # light candidates: x, y, z, distance
var _cand_w := PackedFloat32Array()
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
		if h > sea + 0.6 and h < 62.0 and Immersion.level(x, z) == -INF:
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


## Test transient coverage at ignition and at the fire tick, never in the
## static terrain cache. Dry fuel outside the snow line stays available.
static func _under_snow(x: float, z: float) -> bool:
	var look = G.sys("look")
	return look and look.seasons and look.seasons.winter > 0.5 and look.seasons.snow_at(x,z) > 0.5


func _light(ix: int, iz: int, s: float, now: float, source := 0, catch := C.FIRE_CATCH):
	if cells.size() + _born.size() >= C.FIRE_CAP:
		return null
	var k := key(ix, iz)
	for c in _born:
		if c.k == k:
			return null
	var x := (ix + 0.5) * CELL
	var z := (iz + 0.5) * CELL
	if E.weather.is_raining_at(x, z) or _under_snow(x,z):
		return null
	var W = _world()
	if W and W.has_method("bare_at") and W.bare_at(x, z):
		return null
	var c: Dictionary = _pool.pop_back() if not _pool.is_empty() else {}
	c.k = k
	c.ix = ix
	c.iz = iz
	c.x = x
	c.z = z
	c.age = 0.0
	c.source = source
	c.catch_time = catch
	c.s = s
	c.t0 = now
	c.life = C.FIRE_LIFE[0] + (C.FIRE_LIFE[1] - C.FIRE_LIFE[0]) * _hash2(ix * 3.1, iz * 7.7)
	# two flame tongues at jittered spots inside the cell (web fire.js light)
	c.ax = x + (_hash2(ix, iz * 1.3) - 0.5) * 1.3
	c.az = z + (_hash2(ix * 1.7, iz) - 0.5) * 1.3
	if catch > C.FIRE_CATCH:
		# The first tuft touches the visible end of the spark's flight.
		c.ax = x
		c.az = z
	c.bx = x + (_hash2(ix * 2.3, iz + 5) - 0.5) * 1.5
	c.bz = z + (_hash2(ix + 9, iz * 2.9) - 0.5) * 1.5
	_set_floor(c, _world())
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
		if (w != null and float(w) > now) or E.weather.is_raining_at(c.x, c.z) or _under_snow(c.x,c.z):
			if c.s > -1.0:
				c.s = -1.0
				c.life = minf(c.life, c.age + 0.7)
		if c.age >= c.life:
			_dead.append(c)
			continue
		if c.s <= 0.0 or c.age < c.catch_time or c.age > c.life * 0.86 or cap_k <= 0.0:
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
				_light(c.ix + dx, c.iz + dz, s, now, c.source)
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


## A single wind-borne coal lands in the cell directly underneath.
## Give the player time to blow it out before it takes. Descendants
## keep its origin for a targeted rescue, but spread at normal speed.
func ember(x: float, z: float, source: int, catch_time: float) -> bool:
	var ix := floori(x/CELL)
	var iz := floori(z/CELL)
	var now := _now()
	if not _can_burn(ix, iz, now):
		return false
	if _light(ix, iz, 0.64, now, source, maxf(C.FIRE_CATCH, catch_time)) == null:
		return false
	_commit_born()
	return true


func extinguish(x: float, z: float, r := 1.0, source := 0) -> int:
	var now := _now()
	var n := 0
	var r2 := (r + 1.0) * (r + 1.0)
	for c in cells.values():
		var dx: float = c.x - x
		var dz: float = c.z - z
		if dx * dx + dz * dz <= r2 and (source == 0 or source == c.source):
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
		if c.s < 0.22 * power or c.age > c.life * 0.8 or (power > 0.0 and c.catch_time > C.FIRE_CATCH and c.age < c.catch_time):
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
				_light(ix, iz, c.s - C.FIRE_DECAY * h * 0.5, now, c.source)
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
	_fire_lights(dt)
	return ticked


func _set_floor(c: Dictionary, world) -> void:
	c.ay = world.height_at(c.ax, c.az) if world else 0.0
	c.by = world.height_at(c.bx, c.bz) if world else 0.0
	c.y = (c.ay + c.by) * 0.5


# The event bounds are height samples. Include adjacent bilinear cells
# and the next sample used by ground_normal(). On restore, walking
# every two-metre square in a mostly empty 5.12 km world is prohibitive.
func invalidate(x0: float, x1: float, z0: float, z1: float) -> bool:
	var a := floori(x0 / CELL) - 2
	var b := floori(x1 / CELL) + 1
	var d := floori(z0 / CELL) - 2
	var e := floori(z1 / CELL) + 1
	if not ok.is_empty():
		var area := (b - a + 1) * (e - d + 1)
		if area > maxi(1024, ok.size()):
			ok.clear()
		else:
			for ix in range(a, b + 1):
				for iz in range(d, e + 1):
					ok.erase(key(ix, iz))
	if cells.is_empty():
		return false
	var world = _world()
	var refreshed := false
	for k in cells:
		var c: Dictionary = cells[k]
		if c.ix >= a and c.ix <= b and c.iz >= d and c.iz <= e:
			_set_floor(c, world)
			refreshed = true
	return refreshed


func clear() -> void:
	for c in cells.values():
		_hide(c)
		_pool.append(c)
	cells.clear()
	burnt.clear()
	wet_cells.clear()
	heat.clear()
	_lights_off()


# ---- look: fx.flames slots ------------------------------------------------------------------------------------------
const Flm := preload("res://systems/fx/flames.gd")
const BACK_MAX := 96
const SMOKE_MAX := 144
const EMBER_MAX := 240
const GLOW0 := SMOKE_MAX               # slot layout (draw order, web layers smoke / back / main / embers)
const BACK0 := GLOW0 + BACK_MAX
const MID := BACK0 + BACK_MAX
const FRONT := MID + C.FIRE_CAP
const EMBER0 := FRONT + C.FIRE_CAP
const SLOTS := EMBER0 + EMBER_MAX


func _ensure_flames() -> bool:
	if _flames != null and not _flames.removed:
		return true
	# fx.clear() (scene changes) removes every flame handle: take a new one, or the next fire burns invisible
	_flames = null
	_slots.clear()
	_back_n = 0
	_glow_n = 0
	_smoke_n = 0
	_ember_n = 0
	var fx = G.sys("fx")
	if fx == null or not fx.has_method("flames"):
		return false
	_flames = fx.flames(SLOTS)
	if _flames == null:
		return false
	_flames.grass = true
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
	_flames.set_cell(MID + i, Vector3.ZERO, 0.0, 0.0)
	_flames.set_cell(FRONT + i, Vector3.ZERO, 0.0, 0.0)
	_free_slots.append(i)


## the web's tongues (elements/flames.js emitGround): a cell grows in .6 s, shrinks and cools over the last 40 % of its
## life. Grass tongues scale with camera distance. The dim back tongue returns to 2.6–5.2 m beyond 38 m.
## Hot patches of 1.5+ (3+ on low) show it out to 160 m. All tiers retain the front layer in close combat.
func _style() -> void:
	if _flames == null or _flames.removed:
		return
	var cam = G.camera
	var has_cam: bool = cam is Node3D and cam.is_inside_tree()
	var cp: Vector3 = cam.global_position if has_cam else Vector3.ZERO
	var low := _low()
	var far2 := 17.0 * 17.0 if low else 75.0 * 75.0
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
		# A grass fire lies below the fight. Keep the large silhouettes for
		# distant patches, with no change to the cell's heat or behaviour.
		var distance_k := smoothstep(8.0, 32.0, sqrt(dx * dx + dz * dz)) if has_cam else 1.0
		var mh: float = lerpf(0.86, 2.3, distance_k) * sz * (0.63 + 0.68 * c.sa)
		var fh: float = lerpf(0.52, 1.6, distance_k) * sz * (0.68 + 0.56 * c.sb)
		if c.source != 0 and c.s > 0.0:
			# One young flame has to be legible above the shoulder-high
			# seasonal grass even before a heat cluster has formed.
			mh = maxf(mh,(1.24 + 0.42*g)*end)
			fh = maxf(fh,0.82*end)
		_flames.set_cell(MID + i, Vector3(c.ax, c.ay - 0.15, c.az), maxf(0.01, mh * 0.52), heat_k, 1, 1.0 / 0.52)
		if near:
			# The low tier already owns these slots. Ease the foreground
			# tongues out between 11 and 17 metres, keeping distant cells cheap.
			var front := 1.0 - smoothstep(121.0, 289.0, dx*dx + dz*dz) if low and has_cam else 1.0
			_flames.set_cell(FRONT + i, Vector3(c.bx, c.by - 0.15, c.bz), maxf(0.01, fh * 0.55), heat_k * 0.87 * front, 2, 1.0 / 0.55)
		else:
			_flames.set_cell(FRONT + i, Vector3.ZERO, 0.0, 0.0)
	# per heat patch (web emitGround): its firelight on the ground (the shader scales it by .02 + .24 night), a big dim
	# back tongue, looping smoke and embers off its own 6 m grid square (stable seeds while the centroid wanders)
	var j := 0
	var jg := 0
	var js := 0
	var je := 0
	var nmin := 3.0 if low else 1.5
	for h in heat.values():
		var n := float(h.n)
		if n < 0.6:
			continue
		var x: float = h.sx / n
		var y: float = h.sy / n
		var z: float = h.sz / n
		var d2 := (x - cp.x) * (x - cp.x) + (z - cp.z) * (z - cp.z) if has_cam else 0.0
		var k := minf(1.0, n / 5.0)
		if jg < BACK_MAX:
			var gs := 7.0 + 4.0 * k
			_flames.set_loop(GLOW0 + jg, Flm.GLOW, Vector3(x, y, z), n, 0.4 + 0.6 * k, Vector3(gs, gs, 0.0))
			jg += 1
		if n >= nmin and j < BACK_MAX and d2 < 160.0 * 160.0:
			var bh := lerpf(0.86 + 0.35 * k, 2.6 + 2.6 * k, smoothstep(9.0, 38.0, sqrt(d2)))
			_flames.set_cell(BACK0 + j, Vector3(x, y - 0.3, z), bh * 0.84, 0.42 + 0.29 * k, 0, 1.0 / 0.84)
			j += 1
		if n < 1.2 or d2 >= 170.0 * 170.0:
			continue
		var ix := floori(x / C.HEAT_CELL)
		var iz := floori(z / C.HEAT_CELL)
		var gp := Vector3((ix + 0.5) * C.HEAT_CELL, y, (iz + 0.5) * C.HEAT_CELL)
		var sd := _hash2(ix * 7 + 3, iz * 13 + 5) * 50.0
		var dens := minf(1.0, n / 3.5)
		var ns := 1 if low else (3 if n > 4.0 else 2)
		for i in ns:
			if js >= SMOKE_MAX:
				break
			_flames.set_loop(js, Flm.SMOKE, gp + Vector3(0.0, lerpf(0.65, 1.4 + 1.2 * k, smoothstep(9.0, 38.0, sqrt(d2))), 0.0), sd + i * 7.1, 0.38 * dens,
				Vector3(2.4, 6.0 + 5.0 * k, 1.7 + 1.4 * k), Vector3(_wind.x, _wind.y, 1.0 / (3.6 + i * 0.7)))
			js += 1
		if d2 < 110.0 * 110.0:
			var ne := roundi((2.0 if low else 5.0) * (0.5 + 0.5 * k))
			for i in ne:
				if je >= EMBER_MAX:
					break
				_flames.set_loop(EMBER0 + je, Flm.EMBER, gp + Vector3(0.0, 0.4, 0.0), sd + 30.0 + i * 3.3, 0.9,
					Vector3(2.8, 4.0 + 3.5 * k, 0.0), Vector3(_wind.x, _wind.y, 1.0 / (1.5 + (i % 3) * 0.45)))
				je += 1
	for jj in range(j, _back_n):
		_flames.set_cell(BACK0 + jj, Vector3.ZERO, 0.0, 0.0)
	for jj in range(jg, _glow_n):
		_flames.set_loop(GLOW0 + jj, Flm.GLOW, Vector3.ZERO, 0.0, 0.0)
	for jj in range(js, _smoke_n):
		_flames.set_loop(jj, Flm.SMOKE, Vector3.ZERO, 0.0, 0.0)
	for jj in range(je, _ember_n):
		_flames.set_loop(EMBER0 + jj, Flm.EMBER, Vector3.ZERO, 0.0, 0.0)
	_back_n = j
	_glow_n = jg
	_smoke_n = js
	_ember_n = je


# ---- the web's fire lights (elements/flames.js pickLights): four warm point lights over the nearest heat patches and
# burning things, re-picked every .2 s, at least 7 m apart, flickering, easing in and out; ~8 cd x weight by day,
# 28 by night (weight .5 + .12 per burning cell, at most 1.6), decay 2, reach 22 m
const FIRE_LIGHTS := 4
const LIGHT_COL := Color(1.0, 0.541, 0.227)   # 0xff8a3a
const CAND_MAX := 48


func _fire_lights(dt: float) -> void:
	_lt_pick -= dt
	if _lt_pick <= 0.0:
		_lt_pick = 0.2
		_pick_lights()
	if _lights.is_empty():
		return
	var t := _now()
	var lit := false
	for k in FIRE_LIGHTS:
		var sd := 11.3 + k * 23.7
		var fl := 0.78 + 0.14 * sin(t * 13.0 + sd) + 0.08 * sin(t * 29.0 + sd * 3.0)
		var tgt := _lt_w[k] * (8.0 + 20.0 * _night) * fl
		_lt_i[k] += (tgt - _lt_i[k]) * minf(1.0, dt * 10.0)
		if _lt_i[k] < 0.05 and _lt_w[k] == 0.0:
			_lt_i[k] = 0.0
		lit = lit or _lt_i[k] > 0.0
		var h = _lights[k]
		if not h.removed:
			h.energy = _lt_i[k] / PI
			if h.node:
				h.node.visible = _lt_i[k] > 0.0
	if not lit and heat.is_empty():
		_lights_off()


func _pick_lights() -> void:
	if heat.is_empty() and _lights.is_empty():
		return
	var cam = G.camera
	var cp: Vector3 = cam.global_position if cam is Node3D and cam.is_inside_tree() else Vector3.ZERO
	if _cand.size() != CAND_MAX:
		_cand.resize(CAND_MAX)
		_cand_w.resize(CAND_MAX)
	var cn := 0
	var near_p := Vector3.ZERO
	var near_d := INF
	for h in heat.values():
		var n := float(h.n)
		if n < 0.9 or cn >= CAND_MAX:
			continue
		var p := Vector3(h.sx / n, h.sy / n + 1.6, h.sz / n)
		var d := p.distance_to(cp)
		if d < near_d:
			near_d = d
			near_p = p
		if d < 90.0:
			_cand[cn] = Vector4(p.x, p.y, p.z, d)
			_cand_w[cn] = minf(1.6, 0.5 + n * 0.12)
			cn += 1
	for r in E.active:
		if cn >= CAND_MAX:
			break
		if r == null or r.dead or float(r.burning) <= 0.0:
			continue
		var p := Vector3(r.pos.x, r.cy() + r.height * 0.2, r.pos.z)
		var d := p.distance_to(cp)
		if d < 90.0:
			_cand[cn] = Vector4(p.x, p.y, p.z, d)
			_cand_w[cn] = minf(1.6, 0.5 + r.radius * r.height * 0.15)
			cn += 1
	if near_d < INF and E.weather != null:   # the drift of the smoke and embers: the breeze at the nearest patch
		var bw: Vector3 = E.weather.breeze_at(near_p)
		_wind = Vector2(snappedf(bw.x, 0.25), snappedf(bw.z, 0.25))
	var sky = G.sys("sky")
	_night = float(sky.weather.get("night", 0.0)) if sky != null and "weather" in sky else 0.0
	# nearest first (insertion sort, a few dozen at most), then spread: skip any within 7 m of one already chosen
	for i in range(1, cn):
		var c := _cand[i]
		var w := _cand_w[i]
		var j := i - 1
		while j >= 0 and _cand[j].w > c.w:
			_cand[j + 1] = _cand[j]
			_cand_w[j + 1] = _cand_w[j]
			j -= 1
		_cand[j + 1] = c
		_cand_w[j + 1] = w
	if cn > 0 and not _lights_on():
		return
	var k := 0
	for i in cn:
		if k >= FIRE_LIGHTS:
			break
		var c := _cand[i]
		var close := false
		for j in k:
			var lp: Vector3 = _lights[j].pos
			if Vector2(lp.x - c.x, lp.z - c.z).length() < 7.0:
				close = true
				break
		if close:
			continue
		if _lt_w[k] == 0.0:
			_lt_i[k] = 0.0
		_lights[k].pos = Vector3(c.x, c.y, c.z)
		_lt_w[k] = _cand_w[i]
		k += 1
	for kk in range(k, _lt_w.size()):
		_lt_w[kk] = 0.0


## take the four light handles (fx.clear() drops them: take new ones)
func _lights_on() -> bool:
	var ok := _lights.size() == FIRE_LIGHTS
	for h in _lights:
		ok = ok and not h.removed
	if ok:
		return true
	_lights_off()
	var fx = G.sys("fx")
	if fx == null or not fx.has_method("light"):
		return false
	for k in FIRE_LIGHTS:
		var h = fx.light(Vector3.ZERO, LIGHT_COL, 0.0, 22.0, 2.0)
		if h == null or h.removed:
			_lights_off()
			return false
		_lights.append(h)
	_lt_w.resize(FIRE_LIGHTS)
	_lt_i.resize(FIRE_LIGHTS)
	_lt_w.fill(0.0)
	_lt_i.fill(0.0)
	return true


func _lights_off() -> void:
	for h in _lights:
		h.remove()
	_lights.clear()
	_lt_w.fill(0.0)
	_lt_i.fill(0.0)


## web quality() < .6 (the particles share; by tier name when the table has none, as destruction.gd)
func _low() -> bool:
	var qd: Dictionary = G.quality if G.quality is Dictionary else {}
	var p = qd.get("particles")
	if p == null:
		p = {"low": 0.5, "med": 0.8}.get(str(qd.get("name", "high")), 1.0)
	return float(p) < 0.6
