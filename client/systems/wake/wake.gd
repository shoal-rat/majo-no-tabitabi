extends Node
## systems/wake — the broom's wake memory (docs/systems/wake.md). Ports the web's world/flora/wake-field.js
## (MeadowWakeField: sparse world tiles, the sweep's stamping model) and the cross sections of world/broom-air-trail.js
## (record), as world/flora/slipstream.js drives them: a low pass over the meadow combs the blades flat along her track
## and fans them out toward its edges (rising again over 18-40 s), strips the flower sprays' petals (back over
## 70-120 s), and over water lays the trail's foam freshness (exp(-age / 9 s)), which the water shader turns into churn,
## lace and flecks (web glsl.js trail).
##
## Storage (as the web): world tiles of 8 x 8 texels (1 m; 1.5 m on low) from a fixed pool (640; 320 on low) keep
## their history for 125 s, so a track survives her flying off and coming back. The GPU copy is a window round her
## (256 texels; 128 on low), addressed toroidally (texel = world texel mod N, sampled with repeat): moving the window
## only encodes the tiles that enter it. Unlike the web, the CPU never re-encodes a fading texel: each texel is written
## once when stamped, with the time and length of its fade, and the shaders work out what is left
## (render/wake.gdshaderinc). Two RGBA8 maps:
##   mv_wake    (linear)  r, g lean of the blades (signed, 128 = 0), b laid over, a petals stripped (land) | foam (water)
##   mv_wake_t  (nearest) r laid time, b strip / foam time (0.5 s steps, mod 128 s), g laid fade (0.25 s steps),
##                        a strip fade (0.5 s steps; 0 = the foam's exp(-age / 9 s))
##   mv_wake_rect  window x0, z0 (m), span (m; 0 = nothing to read), texel (m)
##   mv_wake_info  x the wake clock mod 128 s, y the water's foam lattice (m: 1.6 / 1.9 / 2.2 on high / med / low),
##                 z 1 while any foam may show (the water reads the map), w 1 while any laid / stripped meadow may (grass)
## A window slot is cleared once every texel in it has faded (before any time code could wrap). The water reads the
## trail's foam as the web's water reads its copy of the map (world/water.js, pressure-field.js paintFoam): on a world
## lattice of foamCell m, refreshed every 0.12 s while the brush presses the water (0.25 s otherwise); the meadow's
## stamps reach the map within 0.05 s (web: 1/30 s).
##
## Feeds: "broom:wake" (systems/player/broom.gd, every physics tick of a pass under 6 m) → a cross section of the air
## trail every 1.2-2.3 m (0.16 s), each stamped from the one before. API: record(pos, vel, surface, wet, turn) ·
## sweep(from_x, from_z, section) · at(x, z) → {x, z, flat, strip, foam} · clear() · stats() · seed_pass(a, b, speed,
## clearance, wet) (tests / perf: a straight pass) · frozen (the clock stands still) · shown (false: the maps are not read)

const Broom := preload("res://systems/player/broom.gd")

const TILE := 8
const TT := TILE * TILE
const STRIDE := 10                # lean x, lean z, laid, laid time, laid dur, strip, strip time, strip dur, foam, foam time
const FOAM_TAU := 9.0             # s (web FOAM_TAU)
const FOAM_END := 45.0            # 5 tau: foam gone (web foamLeft)
const PRINT_S := [2.6, 2.4]       # s the air's print stays on the water: a light pass, and what a hard one adds
const LIFE := 125.0               # s a tile keeps its history (web WAKE_LIFE)
const TQ := 0.5                   # s per step of a time code
const TMOD := 128.0               # time codes wrap every 128 s (256 steps); every fade is over by 120 s
const DQ := 0.25                  # s per step of the laid fade code
const UPLOAD := 0.05              # s between uploads while she stamps the meadow (web: 1/30)
const FOAM_EVERY := [0.06, 0.25]  # s between uploads of water stamps only: brush pressing / not
const EXPIRE := 0.25              # s between checks for faded slots (web DECAY_STEP)

var cell := 1.0
var n := 256
var slots := 32
var pool_n := 640
var lattice := 1.6                # m between the water's foam samples (web pressure-field.js foamCell)
var frozen := false
var shown := true

# last sweep (web field.W / shift / force): for tests and the stats
var force := 0.0
var width := 0.0
var shift := 0.0

var stamped := 0
var uploads := 0
var sections := 0
var encodes := 0

# 64-bit: the stamp times are compared with the 64-bit clock; in 32 bits a fresh stamp read back after an hour of
# play rounds to a slightly negative age, and the fades read that as nothing laid yet (3.3 MB on high)
var _d := PackedFloat64Array()
var _tkey := PackedInt64Array()   # pool tile → its world tile key (-1 free)
var _tix := PackedInt32Array()    # its first texel (world texel index)
var _tiz := PackedInt32Array()
var _ttime := PackedFloat64Array()
var _tiles := {}                  # key → pool index
var _cursor := 0
var _skey := PackedInt64Array()   # window slot → the tile key it shows (-1 none)
var _suntil := PackedFloat64Array()   # window slot → when every texel in it has faded (0 = blank)
var _inked := 0
var _next_expiry := INF
var _foam_until := 0.0            # when the last foam stamped fades (the water skips the map after it)
var _land_until := 0.0            # when the last meadow stamp fades (the grass skips the map after it)
var _b1 := PackedByteArray()
var _b2 := PackedByteArray()
var _img1: Image
var _img2: Image
var _tex1: ImageTexture
var _tex2: ImageTexture
var _tx0 := 0
var _tz0 := 0
var _placed := false
var _now := 0.0
var _dirty := false
var _quick := false               # something other than water foam waits for the upload
var _last_up := -INF
var _last_exp := -INF
var _rect_sent := Vector4.INF
var _world = null
var _water = null

# the air trail (web BroomAirTrail): the newest cross section and the one before it
var _sec := {"x": 0.0, "z": 0.0, "dx": 0.0, "dz": 1.0, "time": -INF, "bare": true, "wet": false, "drive": 0.0,
	"speed": 0.0, "gust": 1.0, "clearance": 9.0, "turn": 0.0, "half": 1.0}
var _count := 0
var _last_pos := Vector2(NAN, NAN)
var _prev := {"x": 0.0, "z": 0.0, "time": -INF, "bare": true, "wet": false}
var _has_prev := false


func _init() -> void:
	name = "wake"


func setup() -> void:
	var tier := str(G.quality.get("name", "high"))
	var small := tier == "low"
	lattice = 2.2 if small else 1.9 if tier == "med" else 1.6
	cell = 1.5 if small else 1.0
	n = 128 if small else 256
	pool_n = 320 if small else 640
	slots = n / TILE
	_d.resize(pool_n * TT * STRIDE)
	_d.fill(0.0)
	_tkey.resize(pool_n)
	_tkey.fill(-1)
	_tix.resize(pool_n)
	_tiz.resize(pool_n)
	_ttime.resize(pool_n)
	_ttime.fill(-INF)
	_skey.resize(slots * slots)
	_skey.fill(-1)
	_suntil.resize(slots * slots)
	_suntil.fill(0.0)
	_b1.resize(n * n * 4)
	_b2.resize(n * n * 4)
	_blank()
	_img1 = Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, _b1)
	_img2 = Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, _b2)
	_tex1 = ImageTexture.create_from_image(_img1)
	_tex2 = ImageTexture.create_from_image(_img2)
	RenderingServer.global_shader_parameter_set("mv_wake", _tex1)
	RenderingServer.global_shader_parameter_set("mv_wake_t", _tex2)
	shown = str(G.params.get("wake", "on")) != "off"   # --wake=off: nothing is read (A/B captures)
	_send_rect()
	G.on("broom:wake", _on_broom_wake)


func _exit_tree() -> void:
	G.off("broom:wake", _on_broom_wake)


func _physics_process(dt: float) -> void:
	if not frozen:
		_now += maxf(dt, 0.0)


func _process(_dt: float) -> void:
	if _b1.is_empty():
		return
	if _inked > 0 and _now >= _next_expiry and (_now - _last_exp >= EXPIRE or _now < _last_exp):
		_last_exp = _now
		_expire()
	if _dirty:
		var every := UPLOAD
		if not _quick:
			if _water == null:
				_water = G.sys("water")
			every = FOAM_EVERY[0] if _water and float(_water.get("wake_strength")) > 0.012 else FOAM_EVERY[1]
		if _now - _last_up >= every or _now < _last_up:
			_upload()
	_send_rect()


## Wipe the memory and the maps.
func clear() -> void:
	_tkey.fill(-1)
	_ttime.fill(-INF)
	_tiles.clear()
	_cursor = 0
	_skey.fill(-1)
	_suntil.fill(0.0)
	_inked = 0
	_foam_until = 0.0
	_land_until = 0.0
	_next_expiry = INF
	_count = 0
	_has_prev = false
	_last_pos = Vector2(NAN, NAN)
	_placed = false
	_blank()
	_dirty = true
	_quick = true


func stats() -> Dictionary:
	return {"tiles": _tiles.size(), "inked": _inked, "stamped": stamped, "uploads": uploads, "sections": sections,
		"encodes": encodes, "rect": _rect(), "now": _now, "cell": cell, "n": n}


# ---- the air trail (web world/broom-air-trail.js record + world/flora/slipstream.js update) --------------------------

func _on_broom_wake(w) -> void:
	var P = G.sys("player")
	if P == null or not (w is Dictionary):
		return
	var b = P.get("broom")
	var turn := 0.0
	if b:
		turn = clampf(0.45 * float(b.yaw_rate) / 1.05 + 0.55 * (-sin(float(b.bank)) / 0.72), -1.0, 1.0)
	var at: Vector3 = w.get("pos", P.pos)
	record(P.pos, P.vel, at.y, str(w.get("surface", "ground")) == "water", turn)


## One tick of a pass: pos = her position, vel her velocity, surface = the height of the ground / water under her.
## Sheds a cross section every 1.2-2.3 m (or 0.16 s) and stamps the stretch since the one before.
func record(pos: Vector3, vel: Vector3, surface: float, wet: bool, turn := 0.0) -> void:
	var speed := Vector2(vel.x, vel.z).length()
	var here := Vector2(pos.x, pos.z)
	if _count > 0 and (_now < float(_sec.time) or here.distance_to(_last_pos) > 14.0):
		_count = 0
	_last_pos = here
	var drive := Broom.wake_drive(speed)
	var clearance := pos.y - surface
	if drive < 0.025 or clearance > 5.0:
		return
	var dx := vel.x / speed
	var dz := vel.z / speed
	var x := pos.x - 0.8 * dx
	var z := pos.z - 0.8 * dz
	var spacing := 1.2 + 1.1 * drive
	if _count > 0 and _now - float(_sec.time) < 0.16 and Vector2(x - _sec.x, z - _sec.z).length() < spacing:
		return
	var bare := wet or surface - _height(x, z) > 1.8
	_sec.x = x
	_sec.z = z
	_sec.dx = dx
	_sec.dz = dz
	_sec.time = _now
	_sec.bare = bare
	_sec.wet = wet
	_sec.drive = drive
	_sec.speed = speed
	# unsteady shedding: the strength gusts along the trail, so no two stretches are alike
	_sec.gust = 1.0 + 0.09 * sin(_now * 7.3 + 1.7 * sin(_now * 2.9)) + 0.05 * sin(_now * 17.1)
	_sec.clearance = clearance
	_sec.turn = turn
	_sec.half = spacing * 0.65
	_count += 1
	sections += 1
	_place(pos.x, pos.z)
	# web slipstream: stamp from the section before when they belong together, else from just behind this one
	var linked: bool = _has_prev and _prev.wet == wet and (not _prev.bare or _prev.wet) and _now - float(_prev.time) < 0.4 \
		and Vector2(x - _prev.x, z - _prev.z).length() < 9.0
	var back := minf(1.4, float(_sec.half))
	var fx: float = _prev.x if linked else x - dx * back
	var fz: float = _prev.z if linked else z - dz * back
	sweep(fx, fz, _sec)
	_prev.x = x
	_prev.z = z
	_prev.time = _now
	_prev.bare = bare
	_prev.wet = wet
	_has_prev = true


## A straight pass from a to b (xz, m) at `speed` m/s, `clearance` m over the ground / water (tests, perf): records a
## section every physics tick's worth of travel, as a flight would.
func seed_pass(a: Vector2, b: Vector2, speed := 15.0, clearance := 1.0, wet := false) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.1:
		return
	var dir := d / len
	var step := speed / 60.0
	var s := 0.0
	_count = 0
	_has_prev = false
	_last_pos = Vector2(NAN, NAN)
	while s <= len:
		var p := a + dir * s
		var surf := _level(p.x, p.y) if wet else _height(p.x, p.y)
		record(Vector3(p.x, surf + clearance, p.y), Vector3(dir.x * speed, 0.0, dir.y * speed), surf, wet)
		if not frozen:
			_now += 1.0 / 60.0
		s += step


# ---- the stamp (web MeadowWakeField.sweep) ---------------------------------------------------------------------------

static func laid_left(age: float, dur: float) -> float:
	return 0.0 if age < 0.0 or age >= dur else 1.0 - smoothstep(0.12 * dur, dur, age)


static func strip_left(age: float, dur: float) -> float:
	return 0.0 if age < 0.0 or age >= dur else 1.0 - smoothstep(0.2 * dur, dur, age)


static func foam_left(age: float) -> float:
	return 0.0 if age < 0.0 or age > FOAM_END else exp(-age / FOAM_TAU)


## Stamp the ground (or water) between two cross sections of the air trail: from (fx, fz) to the section s.
func sweep(fx: float, fz: float, s: Dictionary) -> void:
	force = 0.0
	if s.bare and not s.wet:
		return
	var close := 1.0 - smoothstep(0.8, 6.5, float(s.clearance))   # a broom 3 m up still lays a clear swath
	var f := minf(1.2, float(s.drive) * close * float(s.get("gust", 1.0)))
	if f < 0.02:
		return
	var sx: float = s.x
	var sz: float = s.z
	var run := Vector2(sx - fx, sz - fz).length()
	if run < 0.05:
		return
	var dx := (sx - fx) / run
	var dz := (sz - fz) / run
	var turn: float = s.get("turn", 0.0)
	var f1 := minf(1.0, f)
	var W := 1.45 + 3.3 * f                       # half-width of the laid channel's core (m)
	var sh := turn * (0.45 + 1.25 * f)            # the vortex pair is thrown to the outside of a turn
	var reach := W * 2.4 * (1.0 + 0.4 * absf(turn)) + absf(sh) + cell
	var strip_peak := 1.0 - exp(-pow(f / 0.55, 1.6))
	var laid_dur := 18.0 + 22.0 * f1
	var strip_dur := 70.0 + 50.0 * f1
	force = f
	width = W
	shift = sh
	var wet: bool = s.wet
	var time: float = s.time
	var i0 := floori((minf(fx, sx) - reach) / cell)
	var i1 := floori((maxf(fx, sx) + reach) / cell)
	var j0 := floori((minf(fz, sz) - reach) / cell)
	var j1 := floori((maxf(fz, sz) + reach) / cell)
	var skims := 1.0 - smoothstep(1.25, 2.4, float(s.clearance))   # foam wants her low; the air's print shows from higher
	var lo := -0.4 * cell
	var hi := run + 0.4 * cell
	for iz in range(j0, j1 + 1):
		var z := (iz + 0.5) * cell
		var rz := z - fz
		for ix in range(i0, i1 + 1):
			var x := (ix + 0.5) * cell
			var rx := x - fx
			# each texel takes the stronger of the stamps that reach it (max, not sum): consecutive segments overlap a
			# little instead of feathering, which would leave a weaker stripe across the track at every section
			var along := rx * dx + rz * dz
			if along < lo or along > hi:
				continue
			var lat0 := rz * dx - rx * dz                # + is the outside of a positive turn
			var lat := lat0 - sh
			var side := -1.0 if lat < 0.0 else 1.0
			var outer := turn * side
			var bank := 1.0 + 0.42 * outer
			var sig := 0.62 * W * (1.0 + 0.25 * outer)
			var q := lat * lat / (sig * sig)
			var bell := 0.74 * exp(-q) + 0.26 * exp(-q / 5.3)
			var pressure := minf(1.0, f * bank * bell * 1.3)
			if pressure < 0.02:
				continue
			if wet:
				if not _is_water(x, z):
					continue
				# a churned track right under the broom, its edge wandering, and the surface torn on either side where
				# the vortices sweep over it
				var r := (0.9 + 1.7 * f) * (0.72 + 0.2 * sin(x * 1.31 + z * 0.73) + 0.16 * sin(x * 0.47 - z * 1.93))
				var core := (1.0 - smoothstep(0.2 * r, r, absf(lat0))) * minf(1.0, f * 1.35)
				var ring := (absf(lat) - 0.85 * W) / (0.45 + 0.35 * f)
				var torn := exp(-ring * ring) * 0.30 * f * bank
				var fresh := minf(1.0, maxf(core, torn)) * skims
				var ow := _texel(ix, iz, time)
				if fresh >= 0.02:
					_d[ow + 8] = maxf(_d[ow + 8] * foam_left(time - _d[ow + 9]), fresh)
					_d[ow + 9] = time
					_foam_until = maxf(_foam_until, time + FOAM_END)
				# the air she drags along lies on the water as a print of fine ripples, running out to both sides
				var out := clampf(lat / (0.5 * W), -1.0, 1.0)
				_d[ow] = clampf(pressure * (dx * 0.5 - dz * out), -1.0, 1.0)
				_d[ow + 1] = clampf(pressure * (dz * 0.5 + dx * out), -1.0, 1.0)
				_d[ow + 2] = pressure
				_d[ow + 3] = time
				_d[ow + 4] = PRINT_S[0] + PRINT_S[1] * f1
				_foam_until = maxf(_foam_until, time + _d[ow + 4])
				stamped += 1
				_write(ix, iz, ow, true)
				continue
			if not _is_meadow(x, z):
				continue
			var o := _texel(ix, iz, time)
			# laid over: along the middle the air dragged with the rider combs the blades flat in the direction of
			# travel (one lay, like a mown stripe); toward the edges they fan outward
			var laid_age := time - _d[o + 3]
			var keep := laid_left(laid_age, _d[o + 4])
			var old_laid := _d[o + 2] * keep
			var laid := maxf(old_laid, minf(0.96, pressure * 0.97))
			var fan := clampf(lat / (0.35 * W), -1.0, 1.0) * bank
			var comb := 0.85 - 0.5 * minf(1.0, absf(fan))
			var k := minf(1.0, pressure * 1.6)
			_d[o] = clampf(_d[o] * keep * (1.0 - k) + pressure * (dx * comb - dz * fan * 0.8), -1.0, 1.0)
			_d[o + 1] = clampf(_d[o + 1] * keep * (1.0 - k) + pressure * (dz * comb + dx * fan * 0.8), -1.0, 1.0)
			_d[o + 4] = maxf(laid_dur, _d[o + 4] - laid_age) if laid > old_laid + 0.01 else maxf(1.0, _d[o + 4] - laid_age)
			_d[o + 2] = laid
			_d[o + 3] = time
			# petals: most from the middle of the track, more the faster the pass, the outside of a turn takes more; the
			# map keeps the most ever taken, a second pass takes the difference
			var strip_age := time - _d[o + 6]
			var old_strip := _d[o + 5] * strip_left(strip_age, _d[o + 7])
			var sig_s := 0.55 * W * (1.0 + 0.3 * outer)
			var qs := lat * lat / (sig_s * sig_s)
			var take := minf(0.98, strip_peak * bank * (0.78 * exp(-qs) + 0.22 * exp(-qs / 5.3)) * (0.8 + 0.4 * patch(x, z)) * 1.15)
			if take - old_strip > 0.0:
				_d[o + 5] = take
				_d[o + 6] = time
				_d[o + 7] = strip_dur
			stamped += 1
			_land_until = maxf(_land_until, time + maxf(_d[o + 4], strip_dur))
			_write(ix, iz, o, false)


## A brief local pressure wave from a cast or a stamped-out step. Reuse
## the ground field in all tiers. Never erase a long comb from the broom,
## pluck flowers, generate sea foam or link into the next flight section.
func gust(at: Vector3, radius: float, power: float, flow := Vector3.ZERO) -> void:
	if not shown or radius < 0.3 or power <= 0.0 or _b1.is_empty():
		return
	var r := minf(6.4, radius)
	var centre := Vector2(at.x, at.z)
	var along := Vector2(flow.x, flow.z).normalized()
	var active := false
	var reach := r + cell * 0.53
	for iz in range(floori((at.z - reach) / cell), ceili((at.z + reach) / cell)):
		var z := (iz + 0.5) * cell
		for ix in range(floori((at.x - reach) / cell), ceili((at.x + reach) / cell)):
			var x := (ix + 0.5) * cell
			var out := Vector2(x, z) - centre
			var d2 := out.length_squared()
			if d2 >= reach * reach:
				continue
			var pressure := minf(power, 0.95) * (1.0 - smoothstep(0.17 * r * r, reach * reach, d2))
			if pressure < 0.035:
				continue
			var h := _height(x, z)
			if absf(at.y - h) > 2.45 or h < 0.55 or h < _level(x, z):
				continue
			if not active:
				active = true
				_place(at.x, at.z)
			var o := _texel(ix, iz, _now)
			var age := maxf(0.0, _now - _d[o + 3])
			if _d[o + 4] - age > 2.5 or _d[o + 2] * laid_left(age, _d[o + 4]) > pressure:
				continue
			var axis := (out.normalized() + along * 1.38).normalized() * pressure
			_d[o] = axis.x
			_d[o + 1] = axis.y
			_d[o + 2] = pressure
			_d[o + 3] = _now
			_d[o + 4] = 2.5
			_land_until = maxf(_land_until, _now + 2.5)
			_write(ix, iz, o, false)


## Decayed state at a world point (tools and tests; web MeadowWakeField.at).
func at(x: float, z: float) -> Dictionary:
	var ix := floori(x / cell)
	var iz := floori(z / cell)
	var p: int = _tiles.get(_key(floori(float(ix) / TILE), floori(float(iz) / TILE)), -1)
	if p < 0 or _now - _ttime[p] >= LIFE:
		return {"x": 0.0, "z": 0.0, "flat": 0.0, "strip": 0.0, "foam": 0.0}
	var o := (p * TT + (iz - _tiz[p]) * TILE + ix - _tix[p]) * STRIDE
	var e := laid_left(_now - _d[o + 3], _d[o + 4])
	return {"x": _d[o] * e, "z": _d[o + 1] * e, "flat": _d[o + 2] * e,
		"strip": _d[o + 5] * strip_left(_now - _d[o + 6], _d[o + 7]), "foam": _d[o + 8] * foam_left(_now - _d[o + 9])}


## Tufts a metre or three across hold on, or go early. 0..1 (web wakePatch).
static func patch(x: float, z: float) -> float:
	return 0.62 * _value_noise(x / 2.7, z / 2.7) + 0.38 * _value_noise(x / 0.95 + 17.3, z / 0.95 - 5.1)


static func _hash(ix: int, iz: int) -> float:
	var h := (ix * 374761393 + iz * 668265263) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return float(h ^ (h >> 16)) / 4294967296.0


static func _value_noise(x: float, z: float) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - ix
	var fz := z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var a := _hash(ix, iz)
	var b := _hash(ix + 1, iz)
	var c := _hash(ix, iz + 1)
	var d := _hash(ix + 1, iz + 1)
	return a + (b - a) * fx + (c - a) * fz + (a - b - c + d) * fx * fz


func _height(x: float, z: float) -> float:
	if _world == null:
		_world = G.sys("world")
	return float(_world.height_at(x, z)) if _world and _world.has_method("height_at") else 0.0


func _level(x: float, z: float) -> float:
	if _water == null:
		_water = G.sys("water")
	return float(_water.level_at(x, z)) if _water and _water.has_method("level_at") else 0.0


func _is_water(x: float, z: float) -> bool:
	return _height(x, z) < _level(x, z)


## Where the meadow may grow (web meadowSurvey, its cheap part): dry land above the shore. The grass shader keeps the
## blades off paths, banks and plots itself, so a laid texel there shows nothing.
func _is_meadow(x: float, z: float) -> bool:
	var h := _height(x, z)
	return h >= 0.55 and h >= _level(x, z)


# ---- tiles (web MeadowWakeField tileAt / allocate / release) ---------------------------------------------------------

static func _key(tx: int, tz: int) -> int:
	return (tz + 32768) * 65536 + tx + 32768


## The data offset of world texel (ix, iz), its tile made (or taken from the pool) on first use.
func _texel(ix: int, iz: int, time: float) -> int:
	var tx := floori(float(ix) / TILE)
	var tz := floori(float(iz) / TILE)
	var id := _key(tx, tz)
	var p: int = _tiles.get(id, -1)
	if p < 0:
		p = _allocate(time)
		_tkey[p] = id
		_tix[p] = tx * TILE
		_tiz[p] = tz * TILE
		_ttime[p] = time
		var o0 := p * TT * STRIDE
		for i in TT * STRIDE:
			_d[o0 + i] = 0.0
		_tiles[id] = p
	_ttime[p] = maxf(_ttime[p], time)
	return (p * TT + (iz - _tiz[p]) * TILE + ix - _tix[p]) * STRIDE


func _allocate(time: float) -> int:
	for k in pool_n:
		var p := _cursor
		_cursor = (_cursor + 1) % pool_n
		if _tkey[p] == -1:
			return p
		if time - _ttime[p] >= LIFE or time < _ttime[p] - 1.0:
			_release(p)
			return p
	# every tile is still recovering: the one allocated longest ago gives way
	var q := _cursor
	_cursor = (_cursor + 1) % pool_n
	_release(q)
	return q


func _release(p: int) -> void:
	if _tkey[p] != -1 and _tiles.get(_tkey[p], -1) == p:
		_tiles.erase(_tkey[p])
	_tkey[p] = -1


# ---- the window (web MeadowWakeField.refresh / encode) ---------------------------------------------------------------

func _slot(tx: int, tz: int) -> int:
	return posmod(tz, slots) * slots + posmod(tx, slots)


## Centre the window on (x, z): the slots that now show another tile are encoded from it, or cleared.
func _place(x: float, z: float) -> void:
	var tx0 := floori(x / (cell * TILE)) - (slots >> 1)
	var tz0 := floori(z / (cell * TILE)) - (slots >> 1)
	if _placed and tx0 == _tx0 and tz0 == _tz0:
		return
	_placed = true
	_tx0 = tx0
	_tz0 = tz0
	for j in slots:
		for i in slots:
			var tx := tx0 + i
			var tz := tz0 + j
			var id := _key(tx, tz)
			var sl := _slot(tx, tz)
			if _skey[sl] == id:
				continue
			_skey[sl] = id
			var p: int = _tiles.get(id, -1)
			if p >= 0 and _now - _ttime[p] < LIFE:
				_encode(p, sl)
			elif _suntil[sl] > 0.0:
				_clear_slot(sl)


## Write tile p into window slot sl (every texel with its fade).
func _encode(p: int, sl: int) -> void:
	encodes += 1
	var until := 0.0
	var sx := (sl % slots) * TILE
	var sz := (sl / slots) * TILE
	for j in TILE:
		for k in TILE:
			until = maxf(until, _enc_texel((p * TT + j * TILE + k) * STRIDE, ((sz + j) * n + sx + k) * 4))
	_set_until(sl, until)
	_dirty = true
	_quick = true


## A texel just stamped: written straight into the maps when its tile is the one its window slot shows.
func _write(ix: int, iz: int, o: int, wet: bool) -> void:
	if not _placed:
		return
	var tx := floori(float(ix) / TILE)
	var tz := floori(float(iz) / TILE)
	var sl := _slot(tx, tz)
	if _skey[sl] != _key(tx, tz):
		return
	var until := _enc_texel(o, (posmod(iz, n) * n + posmod(ix, n)) * 4)
	if until > _suntil[sl]:
		_set_until(sl, until)
	_dirty = true
	_quick = _quick or not wet


func _set_until(sl: int, until: float) -> void:
	if until <= _now:
		until = 0.0
	if (_suntil[sl] > 0.0) != (until > 0.0):
		_inked += 1 if until > 0.0 else -1
	_suntil[sl] = until
	if until > 0.0:
		_next_expiry = minf(_next_expiry, until)


## Encode data offset o into byte offset b of both maps; returns when the texel has faded (0: blank now).
func _enc_texel(o: int, b: int) -> float:
	var laid := _d[o + 2]
	var lt := _d[o + 3]
	var ld := _d[o + 4]
	var lend := lt + ld if laid > 0.004 else 0.0
	var strip := _d[o + 5]
	var send := _d[o + 6] + _d[o + 7] if strip > 0.004 else 0.0
	var foam := _d[o + 8]
	var fend := _d[o + 9] + FOAM_END if foam > 0.004 else 0.0
	var until := 0.0
	if lend > _now:
		_b1[b] = clampi(128 + roundi(127.0 * _d[o]), 1, 255)
		_b1[b + 1] = clampi(128 + roundi(127.0 * _d[o + 1]), 1, 255)
		_b1[b + 2] = clampi(roundi(255.0 * laid), 0, 255)
		_b2[b] = posmod(floori(lt / TQ), 256)
		_b2[b + 1] = clampi(roundi(ld / DQ), 1, 255)
		until = lend
	else:
		_b1[b] = 128
		_b1[b + 1] = 128
		_b1[b + 2] = 0
		_b2[b] = 0
		_b2[b + 1] = 0
	if send > _now:
		_b1[b + 3] = clampi(roundi(255.0 * strip), 0, 255)
		_b2[b + 2] = posmod(floori(_d[o + 6] / TQ), 256)
		_b2[b + 3] = clampi(roundi(_d[o + 7] / TQ), 1, 255)
		until = maxf(until, send)
	elif fend > _now:
		_b1[b + 3] = clampi(roundi(255.0 * foam), 0, 255)
		_b2[b + 2] = posmod(floori(_d[o + 9] / TQ), 256)
		_b2[b + 3] = 0
		until = maxf(until, fend)
	else:
		_b1[b + 3] = 0
		_b2[b + 2] = 0
		_b2[b + 3] = 0
	return until


func _clear_slot(sl: int) -> void:
	var sx := (sl % slots) * TILE
	var sz := (sl / slots) * TILE
	for j in TILE:
		var b := ((sz + j) * n + sx) * 4
		for k in TILE:
			_b1[b] = 128
			_b1[b + 1] = 128
			_b1[b + 2] = 0
			_b1[b + 3] = 0
			_b2[b] = 0
			_b2[b + 1] = 0
			_b2[b + 2] = 0
			_b2[b + 3] = 0
			b += 4
	_set_until(sl, 0.0)
	_dirty = true
	_quick = true


## Clear the slots whose every texel has faded (before any of their time codes can wrap).
func _expire() -> void:
	var nxt := INF
	for sl in slots * slots:
		var u := _suntil[sl]
		if u <= 0.0:
			continue
		if u <= _now:
			_clear_slot(sl)
		else:
			nxt = minf(nxt, u)
	_next_expiry = nxt


func _blank() -> void:
	for b in range(0, n * n * 4, 4):
		_b1[b] = 128
		_b1[b + 1] = 128
		_b1[b + 2] = 0
		_b1[b + 3] = 0
		_b2[b] = 0
		_b2[b + 1] = 0
		_b2[b + 2] = 0
		_b2[b + 3] = 0


func _upload() -> void:
	_dirty = false
	_quick = false
	_last_up = _now
	_img1.set_data(n, n, false, Image.FORMAT_RGBA8, _b1)
	_img2.set_data(n, n, false, Image.FORMAT_RGBA8, _b2)
	_tex1.update(_img1)
	_tex2.update(_img2)
	uploads += 1


func _rect() -> Vector4:
	return Vector4(_tx0 * TILE * cell, _tz0 * TILE * cell, n * cell if _inked > 0 and _placed and shown else 0.0, cell)


func _send_rect() -> void:
	var r := _rect()
	if r != _rect_sent:
		_rect_sent = r
		RenderingServer.global_shader_parameter_set("mv_wake_rect", r)
	if r.z > 0.0:
		RenderingServer.global_shader_parameter_set("mv_wake_info", Vector4(fmod(_now, TMOD), lattice,
			1.0 if _now < _foam_until else 0.0, 1.0 if _now < _land_until else 0.0))
