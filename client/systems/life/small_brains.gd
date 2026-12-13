extends RefCounted
## small life — how the species move (port of web src/world/life/kinds.js: perching flocks, circling birds, swooping
## companions, the geese skein, insects, fish, jellies, frogs, the starling murmuration, leaping fish). Pure
## simulation: writes agent fields that small.gd packs into the instanced bodies (small_meshes.gd). Also the context
## the behaviours read each frame: her (px …), the threats, ground, water surface, wind.
## Agents and groups are typed objects made at spawn time; update() allocates nothing.

enum { BIRD, INSECT, FROG, FISH, JELLY, LEAPER }                              # bodies
enum { IDLE, GROUND, FLEE, CIRCLE, LAND, SIT, HOP, GONE, UNDER, AIR }           # agent states
enum { B_PERCH, B_CIRCLE, B_SWOOP, B_SKEIN, B_INSECT, B_FISH, B_JELLY, B_FROG, B_MURMUR, B_LEAP }   # behaviours
enum { H_WANDER, H_ORBIT, H_DART, H_BEE }                                     # insect ways of flying

## a species (web KINDS row)
class Sp:
	var name := ""
	var body := 0
	var size := 1.0
	var a := Color.WHITE          # sRGB
	var b := Color.WHITE
	var hz := 0.0
	var amp := 0.0
	var glide := 0.0
	var g_amp := 0.0
	var speed := 0.0
	var legs := 0.0
	var neck := 0.0
	var beak := 0.0
	var scare := 0.0
	var kind := 0
	var wings: Array[Color] = []
	var rest := 0.0
	var lag := 0.0
	var stretch := 1.0
	var glow := 0.0


class Agent:
	var body := 0
	var sp: Sp
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var vx := 0.0
	var vy := 0.0
	var vz := 0.0
	var yaw := 0.0
	var pitch := 0.0
	var bank := 0.0
	var phase := 0.0
	var amp := 0.0
	var fold := 0.0
	var glow := 0.0
	var sh0 := 0.0
	var sh1 := 0.0
	var sh2 := 0.0
	var sh3 := 0.0
	var size := 1.0
	var s := 0.0                  # current fade 0..1 (small.gd)
	var s_t := 1.0                # fade target
	var fade_k := 1.2
	var hide := false
	var pa := 0.0                 # packed colour A (lit bodies)
	var pb := 0.0                 # packed colour B
	var col := Color()            # linear colour (fish, jelly rim)
	var col2 := Color()           # jelly core
	var state := IDLE
	var t := 0.0
	var flap_t := 0.0
	var gliding := false
	var yaw_rate := 0.0
	var delay := 0.0
	var ang := 0.0
	var dir := 0.0
	var lx := 0.0
	var lz := 0.0
	var hop_t := 0.0
	var hvx := 0.0
	var hvz := 0.0
	var pk := 0.0
	var look := 0.0
	var rr := 0.0
	var hh := 0.0
	var f0 := 0.0
	var f1 := 0.0
	var f2 := 0.0
	var f3 := 0.0
	var f4 := 0.0
	var R := 0.0
	var rank := 0.0
	var side := 0.0
	var wob := 0.0
	var ax := 0.0
	var ay := 0.0
	var az := 0.0
	var r := 0.0
	var ox := 0.0
	var oy := 0.0
	var oz := 0.0
	var rest_t := 0.0
	var resting := false
	var rx := 0.0
	var rz := 0.0
	var d_t := 0.0
	var tx := 0.0
	var ty := 0.0
	var tz := 0.0
	var has_t := false
	var v := 0.0
	var v_t := 0.6
	var turn := 0.0
	var croak := 0.0
	var ht := 0.0
	var hd := 0.0
	var h_h := 0.0
	var hx0 := 0.0
	var hz0 := 0.0
	var hy0 := 0.0
	var hx1 := 0.0
	var hz1 := 0.0
	var hy1 := 0.0
	var into := false
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	var k1 := 0.0
	var ry := 0.0                 # resting butterfly: ground at the rest spot
	var gx := INF                 # ground cache at the agent (ground_a)
	var gz := INF
	var gy := 0.0
	var qx := INF                 # ground cache at its steering target (ground_q)
	var qz := INF
	var qy := 0.0


class Group:
	var home_id := ""
	var def                       # small_kinds.gd Def
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var spot_x := 0.0             # the finder's spot (a tree-perch crown's centre)
	var spot_z := 0.0
	var agents: Array[Agent] = []
	var t := 0.0
	var leaving := false
	var dead := false
	var sp: Sp
	var mode := GROUND
	var hx := 0.0                 # home
	var hz := 0.0
	var air_t := 0.0
	var R := 0.0
	var H := 0.0
	var base := 0.0
	var lift := 0.0
	var cx := 0.0
	var cz := 0.0
	var h_min := 0.0
	var h_max := 0.0
	var dx := 0.0
	var dz := 0.0
	var lx := 0.0
	var ly := 0.0
	var lz := 0.0
	var yaw := 0.0
	var age := 0.0
	var light := false
	var rip_t := 0.0
	var how := H_WANDER
	var spread := 1.0
	var gdir := 0.0
	var crown := false            # perches in a tree crown (spot.crown_r / crown_top)
	var crown_r := 0.0
	var crown_top := 0.0
	var spot_y := 0.0
	var has_spot_y := false
	var wa := 0.0                 # bank spot: the angle toward the water
	var has_wa := false
	var hy := 0.0                 # ground at home
	var wind := Vector3.ZERO      # wind at the group, refreshed every WIND_EVERY s
	var wind_t := -1.0


## the module's own dice: the global randf() stream stays the game's (seeded tests, combat, spar)
static var rng := RandomNumberGenerator.new()

# ---- context (written by small.gd each frame) ------------------------------------------------------------------------
var L                             # the life system
var W                             # world
var Wa                            # water
var El                            # elements (wind), null when absent
var Fx
var tier := 1.0
var dt := 0.0
var time := 0.0
var px := 0.0
var py := 0.0
var pz := 0.0
var pyaw := 0.0
var pfast := false
var pvalid := false
var sx := 0.0                     # the flee source of the last threat() call
var sy := 0.0
var sz := 0.0
var _splash_o := {"scale": 0.5}
const WIND_EVERY := 0.25


## ground under an agent, sampled again only once it moved more than eps (m) on the 2 m height grid
func ground_a(a: Agent, x: float, z: float, eps: float) -> float:
	if absf(x - a.gx) + absf(z - a.gz) > eps:
		a.gx = x
		a.gz = z
		a.gy = ground(x, z)
	return a.gy


## ground under an agent's steering target (second cache slot)
func ground_q(a: Agent, x: float, z: float, eps: float) -> float:
	if absf(x - a.qx) + absf(z - a.qz) > eps:
		a.qx = x
		a.qz = z
		a.qy = ground(x, z)
	return a.qy


## the wind at a group (web: one windAt per group per frame; here refreshed every WIND_EVERY s)
func wind_g(g: Group, x: float, y: float, z: float) -> Vector3:
	if time >= g.wind_t:
		g.wind = wind(x, y, z)
		g.wind_t = time + WIND_EVERY
	return g.wind


func ground(x: float, z: float) -> float:
	return W.height_at(x, z) if W else 0.0


func surface(x: float, z: float) -> float:
	return Wa.level_at(x, z) if Wa else 0.0


func wind(x: float, y: float, z: float) -> Vector3:
	if El == null:
		return Vector3.ZERO
	return El.wind_at(Vector3(x, y, z))


## web water.ripple: a foam point on the surface (client water.wake)
func ripple(x: float, z: float, k: float) -> void:
	if Wa and Wa.has_method("wake"):
		Wa.wake(Vector3(x, 0.0, z), clampf(k * 1.6, 0.25, 1.0))


static func rnd(a: float, b: float) -> float:
	return a + rng.randf() * (b - a)


static func damp(a: float, b: float, k: float, h: float) -> float:
	return a + (b - a) * (1.0 - exp(-k * h))


static func ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## web threatAt: urgency 0..1 at (x, y, z) for a creature that minds her within `radius` (× 1.6 when she is fast);
## the flee source goes to sx / sy / sz
func threat(x: float, y: float, z: float, radius: float) -> float:
	var best := 0.0
	if pvalid:
		var r := radius * (1.6 if pfast else 1.0)
		var ddy := (py - y) * 0.6
		var dp := sqrt((px - x) * (px - x) + ddy * ddy + (pz - z) * (pz - z))
		if dp < r:
			best = 1.0 - dp / r * 0.5
			sx = px; sy = py; sz = pz
	if L:
		for th in L.threats:
			var tx: float = th.x
			var ty: float = th.y
			var tz: float = th.z
			var d := sqrt((tx - x) * (tx - x) + (ty - y) * (ty - y) * 0.36 + (tz - z) * (tz - z))
			var rr: float = th.r + radius * 0.4
			if d < rr:
				var u := minf(1.0, float(th.k) * (1.0 - d / rr) + 0.5)
				if u > best:
					best = u
					sx = tx; sy = ty; sz = tz
	return best


# ---- agents --------------------------------------------------------------------------------------------------------
static func pack(c: Color) -> float:
	return float(clampi(roundi(c.r * 255.0), 0, 255) + clampi(roundi(c.g * 255.0), 0, 255) * 256 + clampi(roundi(c.b * 255.0), 0, 255) * 65536)


## three's Color.offsetHSL on an sRGB colour
static func offset_hsl(c: Color, dh: float, ds: float, dl: float) -> Color:
	var mx := maxf(c.r, maxf(c.g, c.b))
	var mn := minf(c.r, minf(c.g, c.b))
	var l := (mx + mn) * 0.5
	var h := 0.0
	var s := 0.0
	if mx != mn:
		var d := mx - mn
		s = d / (2.0 - mx - mn) if l > 0.5 else d / (mx + mn)
		if mx == c.r:
			h = (c.g - c.b) / d + (6.0 if c.g < c.b else 0.0)
		elif mx == c.g:
			h = (c.b - c.r) / d + 2.0
		else:
			h = (c.r - c.g) / d + 4.0
		h /= 6.0
	h = fposmod(h + dh, 1.0)
	s = clampf(s + ds, 0.0, 1.0)
	l = clampf(l + dl, 0.0, 1.0)
	if s == 0.0:
		return Color(l, l, l)
	var q := l * (1.0 + s) if l < 0.5 else l + s - l * s
	var p := 2.0 * l - q
	return Color(_hue(p, q, h + 1.0 / 3.0), _hue(p, q, h), _hue(p, q, h - 1.0 / 3.0))


static func _hue(p: float, q: float, t: float) -> float:
	t = fposmod(t, 1.0)
	if t < 1.0 / 6.0:
		return p + (q - p) * 6.0 * t
	if t < 0.5:
		return q
	if t < 2.0 / 3.0:
		return p + (q - p) * 6.0 * (2.0 / 3.0 - t)
	return p


static func agent(body: int, sp: Sp, x: float, y: float, z: float) -> Agent:
	var a := Agent.new()
	a.body = body
	a.sp = sp
	a.x = x; a.y = y; a.z = z
	a.yaw = rnd(0.0, TAU)
	a.phase = rnd(0.0, TAU)
	a.size = sp.size if sp else 1.0
	a.pa = pack(sp.a if sp else Color.WHITE)
	a.pb = pack(sp.b if sp else Color.WHITE)
	a.t = rnd(0.0, 1.5)
	return a


static func bird_agent(sp: Sp, x: float, y: float, z: float) -> Agent:
	var a := agent(BIRD, sp, x, y, z)
	a.sh0 = sp.legs
	a.sh1 = sp.neck
	a.sh3 = sp.beak
	a.size = sp.size * rnd(0.9, 1.1)
	a.pa = pack(offset_hsl(sp.a, rnd(-0.015, 0.015), rnd(-0.05, 0.05), rnd(-0.04, 0.04)))
	return a


# ---- motion helpers ------------------------------------------------------------------------------------------------
func steer(a: Agent, tx: float, ty: float, tz: float, speed: float, k: float, arrive := 0.0) -> float:
	var dx := tx - a.x
	var dy := ty - a.y
	var dz := tz - a.z
	var d := sqrt(dx * dx + dy * dy + dz * dz)
	if d == 0.0:
		d = 1.0
	var sp := minf(speed, d * arrive) if arrive > 0.0 else speed
	var f := 1.0 - exp(-k * dt)
	a.vx += (dx / d * sp - a.vx) * f
	a.vy += (dy / d * sp - a.vy) * f
	a.vz += (dz / d * sp - a.vz) * f
	a.x += a.vx * dt
	a.y += a.vy * dt
	a.z += a.vz * dt
	return d


func orient(a: Agent, bank_k := 0.28) -> void:
	var h := sqrt(a.vx * a.vx + a.vz * a.vz)
	if h > 0.08:
		var dy := angle_difference(a.yaw, atan2(a.vx, a.vz))
		var step := dy * (1.0 - exp(-8.0 * dt))
		a.yaw_rate = damp(a.yaw_rate, step / maxf(dt, 1e-3), 6.0, dt)
		a.yaw += step
	else:
		a.yaw_rate = damp(a.yaw_rate, 0.0, 6.0, dt)
	a.pitch = damp(a.pitch, clampf(-atan2(a.vy, maxf(h, 0.3)) * 0.7, -0.7, 0.7), 5.0, dt)
	a.bank = damp(a.bank, clampf(-a.yaw_rate * bank_k, -0.95, 0.95), 5.0, dt)


func flap(a: Agent, climb: float) -> void:
	var sp := a.sp
	a.flap_t -= dt
	if a.flap_t <= 0.0:
		a.gliding = not a.gliding and climb < 0.25 and rng.randf() < sp.glide
		a.flap_t = rnd(0.7, 1.8) if a.gliding else rnd(0.5, 1.3)
	var g := a.gliding and climb < 0.25
	a.amp = damp(a.amp, sp.g_amp if g else sp.amp * (1.0 + clampf(climb, 0.0, 1.0) * 0.35), 7.0, dt)
	a.phase += dt * sp.hz * TAU * (0.25 if g else 1.0 + clampf(climb, 0.0, 1.0) * 0.5)
	if a.phase > TAU:
		a.phase -= TAU
	a.fold = damp(a.fold, 0.0, 10.0, dt)
	a.sh0 = damp(a.sh0, 0.0, 5.0, dt)


static func stand_h(a: Agent) -> float:
	return (0.1 + a.sp.legs) * a.size


## ground under a perched bird: the crown top inside a tree-perch crown (web g.groundFn); cached per agent
func gnd(g: Group, a: Agent, x: float, z: float) -> float:
	if g.crown and (x - g.spot_x) * (x - g.spot_x) + (z - g.spot_z) * (z - g.spot_z) < g.crown_r * g.crown_r:
		return g.crown_top
	return ground_a(a, x, z, 0.1)


# ---- dispatch --------------------------------------------------------------------------------------------------------
func init_group(g: Group, sp: Sp) -> void:
	var d = g.def
	g.sp = sp
	match int(d.beh):
		B_PERCH:
			perch_init(g, sp, d.n0, d.n1)
		B_CIRCLE:
			circle_init(g, sp, d.n0, d.n1, d.r0, d.r1, d.h0, d.h1)
		B_SWOOP:
			swoop_init(g, sp, d.n0, d.n1, d.h0, d.h1)
		B_SKEIN:
			skein_init(g, sp)
		B_INSECT:
			insect_init(g, sp, d.n0, d.n1, d.how)
		B_FISH:
			fish_init(g, d.light)
		B_JELLY:
			jelly_init(g)
		B_FROG:
			frog_init(g, sp)
		B_MURMUR:
			murmur_init(g, sp)
		B_LEAP:
			leap_init(g)


func update_group(g: Group) -> void:
	match int(g.def.beh):
		B_PERCH:
			perch_update(g)
		B_CIRCLE:
			circle_update(g)
		B_SWOOP:
			swoop_update(g)
		B_SKEIN:
			skein_update(g)
		B_INSECT:
			insect_update(g)
		B_FISH:
			fish_update(g)
		B_JELLY:
			jelly_update(g)
		B_FROG:
			frog_update(g)
		B_MURMUR:
			murmur_update(g)
		B_LEAP:
			leap_update(g)


# ---- perching flocks: songbirds, gulls, cranes (wade), finches in a tree crown ----------------------------------------
func perch_init(g: Group, sp: Sp, n0: float, n1: float) -> void:
	var n := maxi(2, roundi(rnd(n0, n1) * maxf(0.5, tier)))
	g.mode = GROUND
	g.hx = g.x
	g.hz = g.z
	g.hy = ground(g.x, g.z)
	g.air_t = 0.0
	var spread := 4.0 if sp.neck > 0.0 else 2.4
	for i in n:
		var r := sqrt(rng.randf()) * spread
		var an := rnd(0.0, TAU)
		var x := g.x + sin(an) * r
		var z := g.z + cos(an) * r
		var a := bird_agent(sp, x, 0.0, z)
		a.y = ground(x, z) + stand_h(a)
		a.fold = 1.0
		a.state = GROUND
		a.sh2 = 0.0
		g.agents.append(a)
	if g.crown:   # tree perch: scattered over the crown top
		for a in g.agents:
			var r := sqrt(rng.randf()) * g.crown_r * 0.9
			var an := rnd(0.0, TAU)
			a.x = g.x + sin(an) * r
			a.z = g.z + cos(an) * r
			a.y = g.crown_top + stand_h(a)


func perch_update(g: Group) -> void:
	var sp := g.sp
	var wader := sp.neck > 0.0
	g.t += dt
	var urg := threat(g.hx, g.hy, g.hz, sp.scare)
	if g.mode == GROUND and urg > 0.0:
		g.mode = AIR
		g.air_t = rnd(7.0, 13.0)
		g.R = rnd(8.0, 14.0) * (1.8 if wader else 1.0)
		g.H = rnd(5.0, 9.0) * (1.5 if wader else 1.0)
		for a in g.agents:
			var dx := a.x - sx
			var dz := a.z - sz
			var d := sqrt(dx * dx + dz * dz)
			if d == 0.0:
				d = 1.0
			var sp0 := sp.speed * rnd(0.7, 1.05) * (0.6 if wader else 1.0)
			a.vx = dx / d * sp0 + rnd(-1.5, 1.5)
			a.vz = dz / d * sp0 + rnd(-1.5, 1.5)
			a.vy = rnd(3.0, 5.0) * (0.6 if wader else 1.0)
			a.state = FLEE
			a.t = rnd(0.7, 1.3) * (1.6 if wader else 1.0)
			a.ang = atan2(a.x - g.hx, a.z - g.hz)
			a.gliding = false
			a.flap_t = 1.0
			a.delay = 0.0 if wader else rnd(0.0, 0.18)   # the burst ripples through the flock
	elif g.mode == AIR and urg > 0.0:
		g.air_t = maxf(g.air_t, 3.0)
	if g.mode == AIR:
		g.air_t -= dt
		if g.air_t <= 0.0:
			var dp := sqrt((px - g.hx) * (px - g.hx) + (pz - g.hz) * (pz - g.hz))
			if dp < sp.scare * 2.0:
				# she is still there: settle somewhere else, away from her
				var ax := g.hx - px
				var az := g.hz - pz
				var d := sqrt(ax * ax + az * az)
				if d == 0.0:
					d = 1.0
				var nx := g.hx + ax / d * rnd(14.0, 24.0)
				var nz := g.hz + az / d * rnd(14.0, 24.0)
				var gn := ground(nx, nz)
				if gn > (-0.65 if wader else 0.3) and (gn < -0.1 if wader else true):
					g.hx = nx; g.hz = nz; g.x = nx; g.z = nz; g.hy = gn
				g.air_t = 3.0
			else:
				g.mode = GROUND
				var spread := 4.0 if wader else 2.4
				for a in g.agents:
					var r := sqrt(rng.randf()) * spread
					var an := rnd(0.0, TAU)
					a.lx = g.hx + sin(an) * r
					a.lz = g.hz + cos(an) * r
					a.state = LAND
	var w := Vector3.ZERO
	if g.mode == AIR:
		w = wind_g(g, g.hx, g.hy + g.H, g.hz)
	for a in g.agents:
		_perch_agent(g, a, sp, w)


func _perch_agent(g: Group, a: Agent, sp: Sp, w: Vector3) -> void:
	var wader := sp.neck > 0.0
	if a.state == GROUND:
		a.t -= dt
		a.fold = damp(a.fold, 1.0, 10.0, dt)
		a.amp = damp(a.amp, 0.0, 10.0, dt)
		a.sh0 = damp(a.sh0, sp.legs, 8.0, dt)
		a.pitch = damp(a.pitch, 0.0, 8.0, dt)
		a.bank = damp(a.bank, 0.0, 8.0, dt)
		if a.hop_t > 0.0:
			a.hop_t -= dt
			var k := 1.0 - a.hop_t / 0.22
			a.x += a.hvx * dt
			a.z += a.hvz * dt
			a.y = gnd(g, a, a.x, a.z) + stand_h(a) + sin(PI * clampf(k, 0.0, 1.0)) * 0.07 * a.size / 0.26
			a.fold = 0.55
			a.amp = 0.35
			a.phase += dt * sp.hz * TAU
		else:
			a.y = damp(a.y, gnd(g, a, a.x, a.z) + stand_h(a), 12.0, dt)
		if a.pk > 0.0:
			a.pk -= dt
			a.sh2 = damp(a.sh2, 1.2 if wader else 0.85, 22.0, dt)
			if wader:
				a.sh1 = damp(a.sh1, 0.45, 4.0, dt)
		else:
			a.sh2 = damp(a.sh2, a.look, 10.0, dt)
			if wader:
				a.sh1 = damp(a.sh1, sp.neck, 3.0, dt)
		if a.t <= 0.0:
			var r := rng.randf()
			if wader:   # waders: long feeding dips, slow steps
				if r < 0.45:
					a.pk = rnd(1.2, 3.0)
					a.t = a.pk + rnd(0.5, 2.0)
				elif r < 0.75:
					a.hop_t = 0.22
					a.yaw += rnd(-0.6, 0.6)
					a.hvx = sin(a.yaw) * 0.5
					a.hvz = cos(a.yaw) * 0.5
					a.t = rnd(0.8, 2.0)
				else:
					a.look = rnd(-0.35, 0.1)
					a.t = rnd(1.0, 3.0)
			elif r < 0.45:
				a.pk = 0.16
				a.t = rnd(0.25, 0.7)
			elif r < 0.75:
				a.hop_t = 0.22
				a.yaw += rnd(-0.9, 0.9)
				var v := rnd(0.6, 1.3) * a.size / 0.26
				a.hvx = sin(a.yaw) * v
				a.hvz = cos(a.yaw) * v
				a.t = rnd(0.3, 0.9)
			else:
				a.look = rnd(-0.45, 0.15)
				a.yaw += rnd(-1.2, 1.2)
				a.t = rnd(0.4, 1.4)
		return
	if a.delay > 0.0:
		a.delay -= dt
		return
	var gy := gnd(g, a, a.x, a.z)
	if a.state == FLEE:
		a.t -= dt
		a.vy = damp(a.vy, 2.5, 2.0, dt)
		a.x += a.vx * dt
		a.y += a.vy * dt
		a.z += a.vz * dt
		a.sh2 = damp(a.sh2, -0.2, 8.0, dt)
		if a.t <= 0.0:
			a.state = CIRCLE
		flap(a, 1.0)
		orient(a)
	elif a.state == CIRCLE:
		if a.dir == 0.0:
			a.dir = -1.0 if rng.randf() < 0.5 else 1.0
		a.ang += dt * (sp.speed / g.R) * a.dir * 0.8
		var tx := g.hx + sin(a.ang) * g.R
		var tz := g.hz + cos(a.ang) * g.R
		var ty := maxf(ground_q(a, tx, tz, 1.0), 0.0) + g.H + sin(time * 0.7 + a.phase) * 1.2
		steer(a, tx + w.x * 0.6, ty, tz + w.z * 0.6, sp.speed, 2.2)
		flap(a, clampf(a.vy / 3.0, 0.0, 1.0))
		orient(a)
	elif a.state == LAND:
		var ty := (g.crown_top if g.crown and (a.lx - g.spot_x) * (a.lx - g.spot_x) + (a.lz - g.spot_z) * (a.lz - g.spot_z) < g.crown_r * g.crown_r else ground_q(a, a.lx, a.lz, 0.05)) + stand_h(a)
		var d := sqrt((a.lx - a.x) * (a.lx - a.x) + (a.lz - a.z) * (a.lz - a.z))
		# approach: glide down along a slope, then a braking flare with the legs out
		var hy := ty + minf(d * 0.45, 8.0)
		var dist := steer(a, a.lx, hy, a.lz, sp.speed * 0.8, 3.0, 1.4)
		var flare := 1.0 - ss(0.4, 3.0, d)
		a.amp = damp(a.amp, sp.amp * 1.1 if flare > 0.1 else sp.g_amp, 8.0, dt)
		a.phase += dt * sp.hz * TAU * (1.4 if flare > 0.1 else 0.3)
		if a.phase > TAU:
			a.phase -= TAU
		a.fold = damp(a.fold, 0.0, 8.0, dt)
		a.sh0 = damp(a.sh0, sp.legs * flare, 8.0, dt)
		orient(a)
		a.pitch = damp(a.pitch, -0.5 * flare, 8.0, dt)
		if dist < 0.25 or (d < 0.3 and a.y < ty + 0.15):
			a.state = GROUND
			a.vx = 0.0; a.vy = 0.0; a.vz = 0.0
			a.t = rnd(0.2, 1.0)
			a.y = ty
	if a.y < gy + 0.2 and a.state != LAND:
		a.y = gy + 0.2


# ---- circling (gulls over the sea, eagles over the peak, crows against the sky) --------------------------------------
func circle_init(g: Group, sp: Sp, n0: float, n1: float, r0: float, r1: float, h0: float, h1: float) -> void:
	g.R = rnd(r0, r1)
	g.H = rnd(h0, h1)
	g.base = maxf(ground(g.x, g.z), 0.0)
	if not g.home_id.is_empty():
		g.base = g.spot_y
		g.H = 10.0 if g.home_id == "summit" else 6.4
		g.R = 15.0 if g.home_id == "summit" else 11.5
	var n := maxi(1, roundi(rnd(n0, n1) * maxf(0.6, tier)))
	for i in n:
		var a := bird_agent(sp, 0.0, 0.0, 0.0)
		a.ang = rnd(0.0, TAU)
		a.rr = g.R * rnd(0.7, 1.25)
		a.hh = g.H + rnd(-3.0, 3.0)
		a.dir = -1.0 if i % 3 == 2 else 1.0
		a.sh0 = 0.0
		a.x = g.x + sin(a.ang) * a.rr
		a.z = g.z + cos(a.ang) * a.rr
		a.y = g.base + a.hh
		a.vx = cos(a.ang) * sp.speed * a.dir
		a.vz = -sin(a.ang) * sp.speed * a.dir
		a.yaw = atan2(a.vx, a.vz)
		g.agents.append(a)


func circle_update(g: Group) -> void:
	var sp := g.sp
	var urg := threat(g.x, g.base + g.H, g.z, 14.0)
	g.lift = damp(g.lift, 8.0 if urg > 0.0 else 0.0, 1.5, dt)
	var w := wind_g(g, g.x, g.base + g.H, g.z)
	g.x += w.x * dt * 0.15   # thermals drift with the wind
	g.z += w.z * dt * 0.15
	if not g.home_id.is_empty():
		g.x = damp(g.x,g.spot_x,0.28,dt)
		g.z = damp(g.z,g.spot_z,0.28,dt)
	for a in g.agents:
		a.ang += dt * (sp.speed / a.rr) * a.dir
		var tx := g.x + sin(a.ang) * a.rr
		var tz := g.z + cos(a.ang) * a.rr
		var ty := maxf(ground_q(a, tx, tz, 1.0) + 9.0, g.base + a.hh + g.lift + sin(time * 0.3 + a.phase * 0.2) * 2.0)
		steer(a, tx, ty, tz, sp.speed, 1.6)
		flap(a, clampf(a.vy / 2.0, 0.0, 1.0))
		orient(a, 0.5)


# ---- swooping companions (swallows by day, bats at night) -------------------------------------------------------------
func swoop_init(g: Group, sp: Sp, n0: float, n1: float, h_min: float, h_max: float) -> void:
	g.h_min = h_min
	g.h_max = h_max
	g.cx = g.x
	g.cz = g.z
	var n := maxi(2, roundi(rnd(n0, n1) * maxf(0.5, tier)))
	for i in n:
		var a := bird_agent(sp, g.x + rnd(-8.0, 8.0), 0.0, g.z + rnd(-8.0, 8.0))
		a.y = ground(a.x, a.z) + rnd(h_min, h_max) + 4.0
		a.sh0 = 0.0
		a.f0 = rnd(0.25, 0.5); a.f1 = rnd(0.3, 0.6); a.f2 = rnd(0.2, 0.45); a.f3 = rnd(0.0, TAU); a.f4 = rnd(0.0, TAU)
		a.R = rnd(5.0, 13.0)
		g.agents.append(a)


func swoop_update(g: Group) -> void:
	var sp := g.sp
	# the centre drifts lazily after her (they hunt the insects she stirs up)
	g.cx = damp(g.cx, px, 0.25, dt)
	g.cz = damp(g.cz, pz, 0.25, dt)
	g.x = g.cx
	g.z = g.cz
	var bat := sp.name == "bat"
	var t := time
	for a in g.agents:
		var tx := g.cx + sin(t * a.f0 + a.f3) * a.R + (sin(t * 3.1 + a.f4) * 1.2 if bat else 0.0)
		var tz := g.cz + cos(t * a.f2 + a.f4) * a.R + (cos(t * 2.7 + a.f3) * 1.2 if bat else 0.0)
		var gy := maxf(ground_q(a, tx, tz, 0.5), 0.0)
		var ty := gy + g.h_min + (g.h_max - g.h_min) * (0.5 + 0.5 * sin(t * a.f1 + a.f3 * 2.0))
		# dodge her at close range
		var dx := a.x - px
		var dz := a.z - pz
		var dp := sqrt(dx * dx + dz * dz)
		var ox := 0.0
		var oz := 0.0
		if dp < 2.5:
			var q := dp if dp > 0.0 else 1.0
			ox = dx / q * 4.0
			oz = dz / q * 4.0
		steer(a, tx + ox, ty, tz + oz, sp.speed, 3.2 if bat else 1.8)
		if a.y < gy + 0.6:
			a.y = gy + 0.6
		flap(a, clampf(a.vy / 2.0, 0.0, 1.0))
		orient(a, 0.15 if bat else 0.35)


# ---- a skein of geese crossing the sky --------------------------------------------------------------------------------
func skein_init(g: Group, sp: Sp) -> void:
	var ahx := sin(pyaw)
	var ahz := cos(pyaw)
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var h := pyaw + side * rnd(1.2, 1.85)
	g.dx = sin(h)
	g.dz = cos(h)
	var lead := 96.0 if pfast else 58.0
	g.lx = px + ahx * lead - g.dx * 86.0
	g.lz = pz + ahz * lead - g.dz * 86.0
	var terrain := maxf(0.0, ground(g.lx, g.lz))
	g.ly = maxf(terrain + rnd(29.0, 45.0), py + rnd(7.0, 16.0))
	g.yaw = h
	g.age = 0.0
	var n := maxi(5, roundi(rnd(7.0, 11.0) * maxf(0.6, tier)))
	for i in n:
		var a := bird_agent(sp, g.lx, g.ly, g.lz)
		a.rank = ceilf(i / 2.0)
		a.side = 0.0 if i == 0 else (1.0 if i % 2 == 1 else -1.0)
		a.sh0 = 0.0
		a.fade_k = 0.35
		a.wob = rnd(0.0, TAU)
		g.agents.append(a)
	g.x = g.lx
	g.z = g.lz


func skein_update(g: Group) -> void:
	var sp := g.sp
	g.lx += g.dx * sp.speed * dt
	g.lz += g.dz * sp.speed * dt
	g.x = g.lx
	g.z = g.lz
	g.age += dt
	var ahead := ground(g.x + g.dx * 15.0, g.z + g.dz * 15.0)
	g.ly = damp(g.ly, maxf(g.ly, ahead + 16.0), 1.5, dt)
	var c := cos(g.yaw)
	var s := sin(g.yaw)
	for a in g.agents:
		var ox := a.side * a.rank * 1.8 + sin(time * 0.4 + a.wob) * 0.3
		var oz := -a.rank * 1.6
		a.x = g.lx + c * ox + s * oz
		a.z = g.lz - s * ox + c * oz
		a.y = g.ly + sin(time * 0.5 + a.wob) * 0.4 - a.rank * 0.15
		a.yaw = g.yaw
		a.pitch = 0.0
		a.bank = 0.0
		a.amp = sp.amp
		a.phase = fmod(time * sp.hz * TAU - a.rank * 0.7, TAU)
		a.fold = 0.0
	var ddx := g.lx - px
	var ddz := g.lz - pz
	if sqrt(ddx * ddx + ddz * ddz) > 265.0 or g.age > 45.0:
		g.leaving = true


# ---- insects -----------------------------------------------------------------------------------------------------------
func insect_init(g: Group, sp: Sp, n0: float, n1: float, how: int) -> void:
	g.how = how
	var n := maxi(2, roundi(rnd(n0, n1) * maxf(0.5, tier)))
	for i in n:
		var a := agent(INSECT, sp, g.x, 0.0, g.z)
		var wc: Color = sp.wings[rng.randi() % sp.wings.size()]
		a.pa = pack(sp.a)
		a.pb = pack(offset_hsl(wc, rnd(-0.02, 0.02), 0.0, rnd(-0.04, 0.04)))
		a.size = sp.size * rnd(0.85, 1.15)
		a.sh0 = sp.rest
		a.sh1 = sp.lag
		a.sh2 = rng.randf()
		a.sh3 = sp.stretch
		a.amp = sp.amp
		a.glow = sp.glow
		var r := rnd(0.4, 1.1) if how == H_ORBIT else (rnd(1.0, 4.0) if how == H_DART else rnd(0.5, 4.0))
		if not g.home_id.is_empty():
			r = minf(r,1.9)
		var an := rnd(0.0, TAU)
		a.ax = g.x + (0.0 if how == H_ORBIT else sin(an) * r)
		a.az = g.z + (0.0 if how == H_ORBIT else cos(an) * r)
		var base := g.spot_y if g.has_spot_y else ground(a.ax, a.az)
		a.ay = base + (rnd(-0.2, 0.4) if how == H_ORBIT else (rnd(0.2, 0.7) if how == H_BEE else (rnd(0.4, 1.2) if how == H_DART else rnd(0.4, 1.8))))
		a.r = r
		a.f0 = rnd(0.6, 1.4); a.f1 = rnd(0.8, 1.7); a.f2 = rnd(0.5, 1.2); a.f3 = rnd(0.0, TAU); a.f4 = rnd(0.0, TAU)
		a.x = a.ax; a.y = a.ay; a.z = a.az
		a.ang = rnd(0.0, TAU)
		a.fade_k = 1.5
		a.rest_t = rnd(3.0, 9.0)
		g.agents.append(a)


func insect_update(g: Group) -> void:
	var sp := g.sp
	var how := g.how
	var t := time
	var w := wind_g(g, g.x, (g.spot_y if g.has_spot_y else 0.0) + 1.0, g.z)
	var light_k := 0.5 if sp.kind <= 1 else 0.15
	for a in g.agents:
		# flee: she brushes past or a blast goes off
		var u := threat(a.x, a.y, a.z, 1.4 if how == H_ORBIT else 2.2)
		if u > 0.0:
			var dx := a.x - sx
			var dz := a.z - sz
			var d := sqrt(dx * dx + dz * dz)
			if d == 0.0:
				d = 1.0
			a.ox += dx / d * dt * 6.0 * u
			a.oz += dz / d * dt * 6.0 * u
			a.oy += dt * 2.0 * u
			a.resting = false
			a.rest_t = rnd(3.0, 8.0)
		a.ox = damp(a.ox, 0.0, 0.35, dt)
		a.oz = damp(a.oz, 0.0, 0.35, dt)
		a.oy = damp(a.oy, 0.0, 0.5, dt)
		var tx := 0.0
		var ty := 0.0
		var tz := 0.0
		var speed := 2.0
		var k := 3.0
		if how == H_ORBIT:            # moths round a lantern
			a.ang += dt * a.f0 * 2.4 * (1.0 if a.f3 > PI else -1.0)
			var r := a.r + sin(t * a.f1 * 2.0 + a.f4) * 0.3
			tx = a.ax + sin(a.ang) * r
			tz = a.az + cos(a.ang) * r
			ty = a.ay + sin(t * a.f2 * 3.0 + a.f3) * 0.35
			speed = 2.6
			k = 6.0
		elif how == H_DART or how == H_BEE:   # dragonflies and bees: hover, then dart to a new point
			a.d_t -= dt
			if a.d_t <= 0.0:
				a.d_t = rnd(0.3, 1.0) if how == H_BEE else rnd(0.6, 1.8)
				var an := rnd(0.0, TAU)
				var r := rnd(0.5, a.r + 1.0)
				a.tx = a.ax + sin(an) * r
				a.tz = a.az + cos(an) * r
				a.ty = a.ay + rnd(-0.25, 0.4)
				a.has_t = true
			tx = a.tx if a.has_t else a.ax
			ty = a.ty if a.has_t else a.ay
			tz = a.tz if a.has_t else a.az
			tx += sin(t * 9.0 + a.f3) * 0.03
			ty += sin(t * 11.0 + a.f4) * 0.03
			speed = 2.5 if how == H_BEE else 6.0
			k = 7.0 if how == H_BEE else 10.0
		else:                          # butterflies, glow-moths: wandering, bobbing flight; butterflies rest on flowers
			a.rest_t -= dt
			if sp.kind == 0 and a.rest_t <= 0.0:
				a.resting = not a.resting
				a.rest_t = rnd(2.0, 6.0) if a.resting else rnd(5.0, 12.0)
				if a.resting:
					a.rx = a.x + rnd(-0.6, 0.6)
					a.rz = a.z + rnd(-0.6, 0.6)
					a.ry = ground(a.rx, a.rz)
					if not g.home_id.is_empty():
						a.ry = maxf(a.ry,g.spot_y)
			if a.resting:
				tx = a.rx
				tz = a.rz
				ty = a.ry + 0.32
				speed = 1.0
				k = 4.0
			else:
				tx = a.ax + sin(t * a.f0 * 0.45 + a.f3) * a.r + sin(t * a.f1 * 1.3) * 0.5
				tz = a.az + cos(t * a.f2 * 0.45 + a.f4) * a.r + cos(t * a.f0 * 1.1) * 0.5
				ty = a.ay + sin(t * a.f1 * 1.7 + a.f3) * 0.4 + absf(sin(t * sp.hz * 0.5 + a.f4)) * 0.12
				speed = 0.9 if sp.glow > 0.0 else 1.6
				k = 2.5
		var d := steer(a, tx + a.ox + w.x * light_k, ty + a.oy, tz + a.oz + w.z * light_k, speed, k, 3.0)
		var gy := ground_a(a, a.x, a.z, 0.15)
		if not g.home_id.is_empty():
			# The islands float over sea level. The terrain alone would
			# put a resting insect a hundred metres below its spring.
			gy = maxf(gy,g.spot_y + (0.86 if g.home_id.begins_with("isle_") else 0.0))
		if a.y < gy + 0.12:
			a.y = gy + 0.12
		if how == H_DART and a.y < 0.15 and gy < 0.0:
			a.y = 0.15
		orient(a, 0.05)
		a.pitch *= 0.4
		# wings: resting butterflies hold them closed upright with a slow fan
		var rest := a.resting and d < 0.15
		a.sh0 = damp(a.sh0, 1.42 if rest else sp.rest, 6.0, dt)
		a.amp = damp(a.amp, 0.1 if rest else sp.amp, 6.0, dt)
		a.phase += dt * TAU * (0.6 if rest else sp.hz * (1.5 if a.ox * a.ox + a.oz * a.oz > 0.05 else 1.0))
		if a.phase > TAU:
			a.phase = fmod(a.phase, TAU)
		if sp.glow > 0.0:
			a.glow = sp.glow * (0.6 + 0.4 * sin(t * 1.3 + a.f3))


# ---- fish under the surface -------------------------------------------------------------------------------------------
func fish_init(g: Group, light: bool) -> void:
	var n := maxi(2, roundi(rnd(3.0, 6.0) * maxf(0.5, tier)))
	g.light = light
	g.rip_t = rnd(2.0, 5.0)
	for i in n:
		var a := agent(FISH, null, g.x + rnd(-3.0, 3.0), 0.0, g.z + rnd(-3.0, 3.0))
		a.size = rnd(0.35, 0.55) if light else rnd(0.45, 0.8)
		if light:
			a.col = Color(0.5, 1.7, 2.1) if rng.randf() < 0.5 else Color(2.0, 1.6, 0.6)
		else:
			a.col = Color("0d1b20").srgb_to_linear()
		a.sh0 = 1.0 if light else 0.0
		a.glow = 0.9 if light else 0.36
		a.v = rnd(0.4, 0.9)
		a.turn = 0.0
		a.fade_k = 0.8
		if ground(a.x, a.z) > -0.8:
			a.x = g.x
			a.z = g.z
		g.agents.append(a)


func fish_update(g: Group) -> void:
	var home_r := g.R if g.R > 0.0 else 10.0
	for a in g.agents:
		a.t -= dt
		if a.t <= 0.0:
			a.turn = rnd(-0.8, 0.8)
			a.t = rnd(0.8, 2.5)
			a.v_t = rnd(0.3, 1.0)
		var u := threat(a.x, 0.0, a.z, 3.5)
		if u > 0.0:
			var want := atan2(a.x - sx, a.z - sz)
			a.yaw += angle_difference(a.yaw, want) * minf(1.0, dt * 8.0)
			a.v_t = 4.5
			a.t = 0.8
		# stay in deep enough water and near home
		var fx := a.x + sin(a.yaw) * 1.6
		var fz := a.z + cos(a.yaw) * 1.6
		if ground_q(a, fx, fz, 0.3) > -0.7:
			a.yaw += 2.5 * dt * (1.0 if a.turn >= 0.0 else -1.0) + 0.02
		elif sqrt((a.x - g.x) * (a.x - g.x) + (a.z - g.z) * (a.z - g.z)) > home_r:
			a.yaw += angle_difference(a.yaw, atan2(g.x - a.x, g.z - a.z)) * dt
		else:
			a.yaw += a.turn * dt
		a.v = damp(a.v, a.v_t, 3.0, dt)
		a.x += sin(a.yaw) * a.v * dt
		a.z += cos(a.yaw) * a.v * dt
		a.y = surface(a.x, a.z) + 0.02
		a.amp = 0.5 + a.v * 0.35
		a.phase += dt * (5.0 + a.v * 7.0)
		if a.phase > TAU * 8.0:
			a.phase -= TAU * 8.0
		a.pitch = 0.0
		a.bank = 0.0
	# now and then one rises and breaks the surface
	g.rip_t -= dt
	if g.rip_t <= 0.0 and g.agents.size() > 0:
		g.rip_t = rnd(3.0, 8.0)
		var a: Agent = g.agents[rng.randi() % g.agents.size()]
		if a.s > 0.5:
			ripple(a.x, a.z, 0.22 if g.light else 0.18)


# ---- lantern-jellies drifting over the dark shore ---------------------------------------------------------------------
func jelly_init(g: Group) -> void:
	var n := maxi(2, roundi(rnd(3.0, 5.0) * maxf(0.5, tier)))
	for i in n:
		var a := agent(JELLY, null, g.x + rnd(-8.0, 8.0), 0.0, g.z + rnd(-8.0, 8.0))
		a.ay = maxf(ground(a.x, a.z), 0.0) + rnd(2.2, 7.0)
		a.y = a.ay
		a.size = rnd(0.55, 1.15)
		var blue := rng.randf() < 0.5
		a.col = Color(0.55, 1.5, 2.4) if blue else Color(1.7, 0.8, 2.3)
		a.col2 = Color(1.4, 2.2, 2.4) if blue else Color(2.3, 1.6, 2.2)
		a.ax = a.x
		a.az = a.z
		a.f0 = rnd(0.05, 0.12); a.f1 = rnd(0.05, 0.12); a.f2 = rnd(0.0, TAU); a.f3 = rnd(0.0, TAU)
		a.fade_k = 0.4
		a.glow = 0.6
		g.agents.append(a)


func jelly_update(g: Group) -> void:
	var t := time
	var w := wind_g(g, g.x, 4.0, g.z)
	for a in g.agents:
		a.phase += dt * (1.5 + sin(t * 0.1 + a.f2) * 0.3)
		if a.phase > TAU:
			a.phase -= TAU
		var u := threat(a.x, a.y, a.z, 3.0)
		if u > 0.0:
			a.ax += (a.x - sx) * dt * 0.5
			a.az += (a.z - sz) * dt * 0.5
		a.ax += w.x * dt * 0.15
		a.az += w.z * dt * 0.15
		var tx := a.ax + sin(t * a.f0 + a.f2) * 4.0
		var tz := a.az + cos(t * a.f1 + a.f3) * 4.0
		a.x = damp(a.x, tx, 0.4, dt)
		a.z = damp(a.z, tz, 0.4, dt)
		a.y = damp(a.y, a.ay + maxf(0.0, sin(a.phase)) * 0.35 + sin(t * 0.2 + a.f3) * 0.8, 1.2, dt)
		a.yaw += dt * 0.15
		a.pitch = sin(t * 0.3 + a.f2) * 0.08
		a.bank = cos(t * 0.27 + a.f3) * 0.08
		a.glow = 0.7 + 0.3 * sin(a.phase + 1.0)


# ---- frogs on the river banks -----------------------------------------------------------------------------------------
func frog_init(g: Group, sp: Sp) -> void:
	var n := maxi(1, roundi(rnd(2.0, 4.0) * maxf(0.5, tier)))
	for i in n:
		var a := agent(FROG, sp, g.x + rnd(-2.0, 2.0), 0.0, g.z + rnd(-2.0, 2.0))
		a.size = sp.size * rnd(0.85, 1.2)
		a.pa = pack(offset_hsl(sp.a, rnd(-0.03, 0.03), 0.0, rnd(-0.05, 0.05)))
		if g.home_id == "tarn":
			a.z = g.z + rnd(0.03,0.45)
		a.y = ground(a.x, a.z)
		if a.y < 0.02:
			a.x = g.x
			a.z = g.z
			a.y = ground(a.x, a.z)
		a.yaw = (g.wa if g.has_wa else 0.0) + rnd(-0.5, 0.5)
		a.state = SIT
		a.t = rnd(1.0, 5.0)
		a.fade_k = 2.0
		g.agents.append(a)


func frog_update(g: Group) -> void:
	for a in g.agents:
		if a.state == GONE:
			a.t -= dt
			if a.t <= 0.0 and sqrt((px - g.x) * (px - g.x) + (pz - g.z) * (pz - g.z)) > 9.0:
				a.x = g.x + rnd(-1.5, 1.5)
				a.z = g.z + (rnd(0.03,0.45) if g.home_id == "tarn" else rnd(-1.5,1.5))
				if ground(a.x, a.z) > 0.02:
					a.y = ground(a.x, a.z)
					a.state = SIT
					a.s_t = 1.0
					a.hide = false
					a.t = rnd(2.0, 5.0)
				else:
					a.t = 1.0
			continue
		if a.state == HOP:
			a.ht += dt
			var k := clampf(a.ht / a.hd, 0.0, 1.0)
			a.x = a.hx0 + (a.hx1 - a.hx0) * k
			a.z = a.hz0 + (a.hz1 - a.hz0) * k
			a.y = a.hy0 + (a.hy1 - a.hy0) * k + sin(PI * k) * a.h_h
			a.amp = sin(PI * minf(1.0, k * 1.6))
			a.pitch = -0.5 * (1.0 - 2.0 * k)
			if k >= 1.0:
				a.amp = 0.0
				a.pitch = 0.0
				if a.into:
					ripple(a.x, a.z, 0.3)
					a.state = GONE
					a.s_t = 0.0
					a.fade_k = 8.0
					a.t = rnd(12.0, 20.0)
				else:
					a.state = SIT
					a.t = rnd(2.0, 6.0)
			continue
		# sitting: throat pumping in bursts, now and then a small hop along the bank
		a.t -= dt
		a.fold = 0.5 + 0.5 * sin(time * 26.0) if a.croak > 0.0 else 0.0
		if a.croak > 0.0:
			a.croak -= dt
		var u := threat(a.x, a.y, a.z, 3.6)
		if u > 0.0 or a.t <= 0.0:
			var dir := a.yaw
			var len := rnd(0.3, 0.6)
			var into := false
			if u > 0.0:
				dir = g.wa if g.has_wa else atan2(a.x - sx, a.z - sz)
				len = rnd(1.4, 2.2)
				into = true
			elif rng.randf() < 0.5:
				a.croak = rnd(0.6, 1.4)
				a.t = rnd(2.0, 6.0)
				continue
			else:
				dir = a.yaw + rnd(-1.0, 1.0)
			a.state = HOP
			a.ht = 0.0
			a.hd = 0.42 if into else 0.3
			a.h_h = 0.35 if into else 0.12
			a.hx0 = a.x; a.hz0 = a.z; a.hy0 = a.y
			a.hx1 = a.x + sin(dir) * len
			a.hz1 = a.z + cos(dir) * len
			var gy := ground(a.hx1, a.hz1)
			if g.home_id == "tarn":
				# Small hops stay on land, a scare sends the frog back
				# into the shallows even after wandering up the beach.
				a.hx1 = clampf(a.hx1,g.x-2.36,g.x+2.36)
				a.hz1 = g.z-1.42 if into else clampf(a.hz1,g.z,g.z+0.93)
				gy = ground(a.hx1,a.hz1)
			a.into = into or gy < -0.05
			a.hy1 = gy
			if a.into:
				var level := g.spot_y if g.home_id == "tarn" else surface(a.hx1,a.hz1)
				a.hy1 = level - 0.05
			a.yaw = dir


# ---- the starling murmuration over open country -------------------------------------------------------------------------
func murmur_init(g: Group, sp: Sp) -> void:
	g.base = maxf(0.0, ground(g.x, g.z))
	g.H = rnd(26.0, 40.0)
	g.R = rnd(12.0, 18.0)
	g.cx = g.x
	g.cz = g.z
	g.gdir = rnd(0.0, TAU)
	g.spread = 1.0
	var n := maxi(10, roundi(rnd(30.0, 44.0) * maxf(0.35, tier)))
	for i in n:
		var a := bird_agent(sp, g.x, g.base + g.H, g.z)
		a.p1 = rnd(0.0, TAU); a.p2 = rnd(0.0, TAU); a.p3 = rnd(0.0, TAU); a.k1 = rnd(0.8, 1.2); a.rr = rnd(0.3, 1.0)
		g.agents.append(a)


func murmur_update(g: Group) -> void:
	var t := time
	var sp := g.sp
	var urg := threat(g.cx, g.base + g.H, g.cz, 26.0)
	g.spread = damp(g.spread, 1.9 if urg > 0.0 else 1.0, 2.0, dt)
	if urg > 0.0:
		var dx := g.cx - sx
		var dz := g.cz - sz
		var d := sqrt(dx * dx + dz * dz)
		if d == 0.0:
			d = 1.0
		g.gdir = atan2(dx, dz)
		g.cx += dx / d * dt * 6.0
		g.cz += dz / d * dt * 6.0
	g.gdir += dt * 0.12 * sin(t * 0.07 + g.x)
	g.cx += sin(g.gdir) * dt * 2.2
	g.cz += cos(g.gdir) * dt * 2.2
	g.x = g.cx
	g.z = g.cz
	var base := maxf(ground(g.cx, g.cz), g.base * 0.5) + g.H
	# one breathing, folding cloud: shared slow phases + individual offsets
	var s1 := sin(t * 0.37)
	var s2 := sin(t * 0.23 + 1.3)
	var s3 := cos(t * 0.31 + 0.4)
	for a in g.agents:
		var R := g.R * g.spread * (0.55 + 0.45 * a.rr)
		var ox := sin(t * 0.9 * a.k1 + a.p1) * R * (1.0 + 0.6 * s1) + s2 * R * 0.6
		var oy := sin(t * 0.7 * a.k1 + a.p2) * R * 0.35 * (1.0 + 0.5 * s3)
		var oz := cos(t * 0.8 * a.k1 + a.p3) * R * (1.0 - 0.4 * s1) + s3 * R * 0.5
		steer(a, g.cx + ox, base + oy, g.cz + oz, sp.speed, 3.2)
		flap(a, 0.5)
		orient(a, 0.6)


# ---- fish that leap out of the lake, the brooks and the sea now and then, with a splash ------------------------------
func leap_init(g: Group) -> void:
	var n := maxi(1, roundi(rnd(1.0, 2.6) * maxf(0.5, tier)))
	for i in n:
		var a := agent(LEAPER, null, g.x, -1.0, g.z)
		a.pa = pack(Color("6f8a86") if rng.randf() < 0.5 else Color("8a8f78"))
		a.pb = pack(Color("e8e6dc"))
		a.size = rnd(0.32, 0.5)
		a.hide = true
		a.state = UNDER
		a.t = rnd(1.0, 8.0)
		a.amp = 0.8
		g.agents.append(a)


func leap_update(g: Group) -> void:
	for a in g.agents:
		a.t -= dt
		if a.state == UNDER:
			a.hide = true
			if a.t <= 0.0:
				var an := rnd(0.0, TAU)
				var r := rnd(0.0, 7.0)
				var x := g.x + sin(an) * r
				var z := g.z + cos(an) * r
				if ground(x, z) > -0.9:
					a.t = 1.0
					continue
				var dir := rnd(0.0, TAU)
				var sp := rnd(1.2, 2.2)
				a.x = x; a.z = z; a.y = -0.15
				a.vx = sin(dir) * sp
				a.vz = cos(dir) * sp
				a.vy = rnd(3.2, 4.3)
				a.state = AIR
				a.hide = false
				a.s = 1.0
				a.yaw = dir
				ripple(x, z, 0.7)
		else:
			a.vy -= 9.8 * dt
			a.x += a.vx * dt
			a.y += a.vy * dt
			a.z += a.vz * dt
			a.pitch = -atan2(a.vy, sqrt(a.vx * a.vx + a.vz * a.vz))
			a.phase = fmod(a.phase + dt * 14.0, TAU * 8.0)
			if a.y < -0.2 and a.vy < 0.0:
				a.state = UNDER
				a.hide = true
				a.t = rnd(4.0, 11.0)
				ripple(a.x, a.z, 1.0)
				if Fx and Fx.has_method("burst"):
					Fx.burst("splash", Vector3(a.x, 0.05, a.z), _splash_o)
