extends RefCounted
## city_flyers — witches of the Land of Mages on brooms (web src/world/life/city-flyers.js), and the shared state of
## the city module (plan, keep-out zones, the heroine, the traffic focus) that the crowds read.
##   hop      take off from a balcony, a short arc across the street canyon, land on another balcony, stand and chat /
##            lean on the rail / step inside for a while, hop on again (delivery witches carry parcels)
##   lane     streams along the sky lanes, at several heights, both ways (loopers throw a loop-the-loop)
##   local    the sky round the heroine; fly-bys that cross her path      circle   laps round spires and tower tips
##   commute  in and out over the walls and through the gate arch        trio     a V of apprentices over the field
## Flight: arc-length Catmull-Rom paths (<= 160 samples, rebuilt per leg), lifted over the roofs, bank from yaw rate,
## pitch from climb / dive. The heroine: they wave within 18 m, give way inside 10 m, scatter from threats, one falls in
## beside her after 3 s of fast straight flight; a balcony she lands on is hers for 4 s. Nobody stands or flies inside
## an active story keep-out zone. Purely visual.

const Bodies := preload("res://systems/life/city_bodies.gd")
## the module's own dice: the global randf() stream stays the game's (seeded tests, combat, spar)
static var rng := RandomNumberGenerator.new()
const Plan := preload("res://systems/life/city_plan.gd")

const SEAT := 0.45      # model origin below the broom seat while riding
const MAXP := 160       # path samples per flyer
const PERCH_CLIPS := [Bodies.IDLE, Bodies.TALK, Bodies.RAIL, Bodies.RAIL, Bodies.LISTEN]
const AFTER_WAVE := [Bodies.IDLE, Bodies.TALK, Bodies.RAIL]
const ROLES := [["local", 40], ["lane", 28], ["looper", 2], ["hop", 22], ["delivery", 3], ["circle", 8], ["commute", 10]]

# modes
const M_FLY := 0
const M_PERCH := 1
const M_TAKEOFF := 2
const M_LAND := 3
const M_INSIDE := 4
const M_GONE := 5
const M_ESCORT := 6
const MODE_NAMES := ["fly", "perch", "takeoff", "land", "inside", "gone", "escort"]
# legs
const L_NONE := 0
const L_LANE := 1
const L_FLYBY := 2
const L_LOCAL := 3
const L_CIRCLE := 4
const L_SWOOP := 5
const L_LOOP := 6
const L_OUT := 7
const L_IN := 8
const L_TRIO := 9
const L_HOP := 10
const L_PERCH := 11
# roles
const R_LOCAL := 0
const R_LANE := 1
const R_LOOPER := 2
const R_HOP := 3
const R_DELIVERY := 4
const R_CIRCLE := 5
const R_COMMUTE := 6
const R_TRIO := 7

# ---- costumes (web LOOKS; hex sRGB -> linear) -----------------------------------------------------------------------
const HAIR_HEX := ["#2b2320", "#4a3326", "#7a5232", "#b88a52", "#d9c08a", "#8c3b2a", "#3a3f52", "#5b4a6e", "#e8e1d6"]
const ELDER_HAIR_HEX := ["#cfcac2", "#e8e4dc", "#9c968f", "#b7b0a6"]
const LOOKS := {
	"apprentice": {"body": 0, "robe": ["#1c1d24", "#23212b", "#1f2533", "#2a2026"], "trim": ["#c9a24f", "#a33a35", "#e7e0d0", "#5a7fb5"]},
	"traveller": {"body": 1, "robe": ["#4b2e6b", "#2f3f73", "#6b2638", "#2f5a48", "#5c4f86", "#7a5a2e", "#e3ddd0"], "trim": ["#d6b35f", "#eee6d2", "#b9473c", "#5d8fc2"]},
	"elder": {"body": 2, "robe": ["#202a4a", "#3b2a4f", "#2b3a3a", "#4a2b2b"], "trim": ["#d8b866", "#c8c2d8"], "elder": true},
}


class Flyer:
	extends Bodies.Agent
	var role := R_LOCAL
	var look := "traveller"
	var trim := Color(1, 1, 1)
	var mode := M_FLY
	var leg := L_NONE
	var t := 0.0
	var v := 12.0
	var v_t := 12.0
	var sp := 0.0
	var path := PackedFloat32Array()
	var cum := PackedFloat32Array()
	var np := 0
	var plen := 0.0
	var seg := 0
	var path_loop := false
	var ox := 0.0
	var oy := 0.0
	var oz := 0.0
	var perch: Plan.Perch = null
	var target: Plan.Perch = null
	var slot_k := 0
	var wave_cd := 5.0
	var yaw_rate := 0.0
	var looping := false
	var loop_yaw := 0.0
	var hidden := false
	var hide_t := 0.0
	var lane_off := Vector3.ZERO
	var escort_t := 0.0
	var side := 1.0
	var lead = null          # Flyer (formation leader)
	var slot := 0.0
	var fly_speed := 12.0
	var trusted := false
	var gate := false
	var base_y := 0.0
	var land_y0 := 0.0


var life                    # the life system
var plan: Plan
var pool: Bodies.Pool
var tier := 1.0
var dens := 1.0
var flyers: Array = []      # Flyer
var keep: Array = []        # active Plan.Zone list (refreshed twice a second)
var step_override := ""     # tests: a story step instead of the tracked one ("-" = none)
var time := 0.0
var escorts := 0
var escort_cd := 4.0
var straight_t := 0.0
var last_yaw := 0.0
var keep_t := 0.0
var frame := 0
var next_id := 0            # palette rows handed out (shared with the crowds)
# the heroine this frame
var hx := 0.0
var hy := 0.0
var hz := 0.0
var hyaw := 0.0
var hbroom := false
var hspeed := 0.0
var play := true
var hv := Vector3.ZERO
var _last := Vector3.ZERO
var _has_last := false
# the focus of the traffic (where she is while in or near the city, else the centre) and where the camera looks
var fx := 0.0
var fz := 0.0
var fy := 70.0
var fyaw := 0.0
var fspeed := 0.0
var cyaw := 0.0

var _sc := PackedFloat32Array()   # control points (flat xyz), reused
var _nsc := 0
var _hair: Array = []
var _elder_hair: Array = []
var _looks: Dictionary = {}


func _init() -> void:
	_sc.resize(3 * 160)
	_hair = _lin_list(HAIR_HEX)
	_elder_hair = _lin_list(ELDER_HAIR_HEX)
	for k in LOOKS:
		var L: Dictionary = LOOKS[k]
		_looks[k] = {"body": L.body, "robe": _lin_list(L.robe), "trim": _lin_list(L.trim), "hair": _elder_hair if L.get("elder", false) else _hair}


static func lin(hex: String) -> Color:
	return Color.html(hex).srgb_to_linear()


static func _lin_list(a: Array) -> Array:
	var out: Array = []
	for h in a:
		out.append(lin(h))
	return out


static func rnd(a: float, b: float) -> float:
	return a + rng.randf() * (b - a)


static func pick(arr: Array):
	return arr[rng.randi() % arr.size()] if arr.size() > 0 else null


static func ang_diff(a: float, b: float) -> float:
	var d := fmod(b - a, TAU)
	if d > PI:
		d -= TAU
	if d < -PI:
		d += TAU
	return d


## Role counts for a density (web N(k) = max(1, round(k · dens))).
static func role_counts(d: float) -> Dictionary:
	var out := {}
	for r in ROLES:
		out[r[0]] = maxi(1, int(round(r[1] * d)))
	return out


func setup(p_life, p_plan: Plan, p_pool: Bodies.Pool, p_tier: float, p_dens: float) -> void:
	life = p_life
	plan = p_plan
	pool = p_pool
	tier = p_tier
	dens = p_dens
	fx = plan.cx
	fz = plan.cz
	fy = plan.ground + 40.0
	var pi_: Dictionary = life.player_info
	if pi_.valid and Vector2(pi_.x - plan.cx, pi_.z - plan.cz).length() < plan.R + 500.0:
		fx = pi_.x
		fz = pi_.z
	refresh_keep()
	spawn()


func current_step() -> String:
	if step_override != "":
		return "" if step_override == "-" else step_override
	var S = G.sys("story")
	return S.current_id() if S and S.has_method("current_id") else ""


func refresh_keep() -> void:
	plan.refresh_keep(current_step(), keep)


func new_id() -> int:
	next_id += 1
	return next_id - 1


func costume(a: Flyer) -> void:
	var L: Dictionary = _looks[a.look]
	var robe: Color = pick(L.robe)
	var hat: Color = Color(robe.r * rnd(0.85, 1.1), robe.g * rnd(0.85, 1.1), robe.b * rnd(0.85, 1.1)) if rng.randf() < 0.8 else pick(L.robe)
	var hair: Color = pick(L.hair)
	a.trim = pick(L.trim)
	pool.set_palette(a.id, robe, hat, hair, a.trim)


# ---- flyers ------------------------------------------------------------------------------------------------------
func new_flyer(role: int, kind := "") -> Flyer:
	var a := Flyer.new()
	a.id = new_id()
	a.role = role
	var r := rng.randf()
	var look := kind if kind != "" else ("apprentice" if r < 0.36 else ("traveller" if r < 0.86 else "elder"))
	if not pool.has_body(_looks[look].body):
		look = "apprentice" if pool.has_body(0) else ("traveller" if pool.has_body(1) else "elder")
	a.look = look
	a.body = _looks[look].body
	costume(a)
	a.flags = 1 if rng.randf() < 0.12 else 0
	a.scale = rnd(0.96, 1.04)
	a.clip = Bodies.RIDE
	a.clip_t = rnd(0.0, 3.0)
	a.wave_cd = rnd(2.0, 10.0)
	a.lane_off = Vector3(rnd(-4, 4), rnd(-3, 3), rnd(-4, 4))
	a.fly_speed = rnd(11.0, 16.0)
	a.path.resize(MAXP * 3)
	a.cum.resize(MAXP)
	if role == R_DELIVERY:
		a.flags |= 2
		a.fly_speed = rnd(14.0, 17.0)
	flyers.append(a)
	return a


func spawn() -> void:
	var counts := role_counts(dens)
	var role_ids := {"local": R_LOCAL, "lane": R_LANE, "looper": R_LOOPER, "hop": R_HOP, "delivery": R_DELIVERY, "circle": R_CIRCLE, "commute": R_COMMUTE}
	for rr in ROLES:
		var role: int = role_ids[rr[0]]
		for i in int(counts[rr[0]]):
			var a := new_flyer(role, "elder" if role == R_CIRCLE and rng.randf() < 0.4 else "")
			if (role == R_HOP or role == R_DELIVERY) and plan.perches.size() > 0:
				var p := free_perch(a, false)
				if p:
					place_perched(a, p)
					a.t = rnd(0.0, 14.0)
					continue
			# start mid-air somewhere sensible
			var lane: Plan.Lane = pick(plan.lanes)
			var q := lane.pts[rng.randi() % lane.pts.size()]
			for k in 6:
				if _df(q.x, q.z) <= 200.0:
					break
				lane = pick(plan.lanes)
				q = lane.pts[rng.randi() % lane.pts.size()]
			a.x = q.x + a.lane_off.x
			a.y = q.y + a.lane_off.y
			a.z = q.z + a.lane_off.z
			a.yaw = rnd(0.0, TAU)
			if role == R_COMMUTE and rng.randf() < 0.5:
				a.hidden = true
				a.hide_t = rnd(0.0, 20.0)
				a.mode = M_GONE
				continue
			next_leg(a)
	# the trio over the practice field
	if pool.has_body(0):
		var lead := new_flyer(R_TRIO, "apprentice")
		lead.fly_speed = 11.0
		for k in 2:
			var f := new_flyer(R_TRIO, "apprentice")
			f.lead = lead
			f.slot = 1.0 if k else -1.0
			f.fly_speed = 11.0
		lead.x = plan.practice.x
		lead.y = plan.practice.y + 24.0
		lead.z = plan.practice.z
		leg_trio(lead)
		for f in flyers:
			if f.lead == lead:
				f.x = lead.x
				f.y = lead.y
				f.z = lead.z


# ---- paths ------------------------------------------------------------------------------------------------------
func _ctrl_start(a: Flyer, ahead: float) -> void:
	_nsc = 0
	var hx_ := sin(a.yaw) * cos(a.pitch)
	var hz_ := cos(a.yaw) * cos(a.pitch)
	var hy_ := -sin(a.pitch)
	_add(a.x, a.y, a.z)
	_add(a.x + hx_ * ahead, a.y + hy_ * ahead * 0.5, a.z + hz_ * ahead)


func _add(x: float, y: float, z: float) -> void:
	if _nsc >= 160:
		return
	_sc[_nsc * 3] = x
	_sc[_nsc * 3 + 1] = y
	_sc[_nsc * 3 + 2] = z
	_nsc += 1


func _cp(i: int, o: int, loop: bool, n: int) -> float:
	if loop:
		i = posmod(i, n)
	else:
		i = clampi(i, 0, n - 1)
	return _sc[i * 3 + o]


## Catmull-Rom through the control points into the flyer's path buffer (arc length in cum).
func _commit(a: Flyer, loop := false) -> void:
	var n := _nsc
	var P := a.path
	var k := 0
	var segs := n if loop else n - 1
	var budget := MAXP - 2
	for i in segs:
		if k >= MAXP - 1:
			break
		var dx := _cp(i + 1, 0, loop, n) - _cp(i, 0, loop, n)
		var dy := _cp(i + 1, 1, loop, n) - _cp(i, 1, loop, n)
		var dz := _cp(i + 1, 2, loop, n) - _cp(i, 2, loop, n)
		var L := sqrt(dx * dx + dy * dy + dz * dz)
		var left := segs - i
		var m := maxi(1, mini(mini(10, ceili(L / 5.0)), floori(float(budget) / left)))
		for s in m:
			if k >= MAXP - 1:
				break
			var t := float(s) / m
			var t2 := t * t
			var t3 := t2 * t
			for o in 3:
				var p0 := _cp(i - 1, o, loop, n)
				var p1 := _cp(i, o, loop, n)
				var p2 := _cp(i + 1, o, loop, n)
				var p3 := _cp(i + 2, o, loop, n)
				P[k * 3 + o] = 0.5 * (2.0 * p1 + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			k += 1
			budget -= 1
	var last := 0 if loop else n - 1
	P[k * 3] = _cp(last, 0, loop, n)
	P[k * 3 + 1] = _cp(last, 1, loop, n)
	P[k * 3 + 2] = _cp(last, 2, loop, n)
	k += 1
	a.np = k
	_recum(a)
	a.sp = 0.0
	a.seg = 0
	a.path_loop = loop
	_lift_path(a)


func _recum(a: Flyer) -> void:
	var P := a.path
	a.cum[0] = 0.0
	for i in range(1, a.np):
		var dx := P[i * 3] - P[i * 3 - 3]
		var dy := P[i * 3 + 1] - P[i * 3 - 2]
		var dz := P[i * 3 + 2] - P[i * 3 - 1]
		a.cum[i] = a.cum[i - 1] + sqrt(dx * dx + dy * dy + dz * dz)
	a.plen = a.cum[a.np - 1]


## Raise path samples that would scrape a roof / tower (not the last metres into a balcony, not inside the gate arch).
func _lift_path(a: Flyer) -> void:
	var A := a.path
	var n := a.np
	var end_keep := 9.0 if a.leg == L_HOP else 0.0
	var start_keep := 4.0 if a.mode == M_PERCH or a.mode == M_TAKEOFF else 0.0
	var gx: float = plan.gate.x
	var gz: float = plan.gate.z
	var gd: float = plan.gate.depth + 30.0
	var moved := false
	for i in n:
		if a.cum[i] < start_keep or a.cum[i] > a.plen - end_keep:
			continue
		var x := A[i * 3]
		var z := A[i * 3 + 2]
		if a.gate and Vector2(x - gx, z - gz).length() < gd:
			continue
		var need := plan.raw_top(x, z) + 2.0 if a.trusted and a.leg == L_LANE else plan.sky_at(x, z) + 4.5
		if A[i * 3 + 1] < need:
			A[i * 3 + 1] = need
			moved = true
	if not moved:
		return
	# smooth the lifted bumps (two passes of a 3-tap max-preserving blur)
	for pass_ in 2:
		for i in range(1, n - 1):
			if a.cum[i] < start_keep or a.cum[i] > a.plen - end_keep:
				continue
			var m := (A[i * 3 - 2] + A[i * 3 + 1] * 2.0 + A[i * 3 + 4]) / 4.0
			if m > A[i * 3 + 1]:
				A[i * 3 + 1] = m
	_recum(a)


func _at(a: Flyer, s: float) -> Vector3:
	var n := a.np
	if n < 2:
		return Vector3(a.x, a.y, a.z)
	if a.path_loop:
		s = fposmod(s, a.plen)
	else:
		s = clampf(s, 0.0, a.plen)
	var i := a.seg
	if a.cum[i] > s:
		i = 0
	while i < n - 2 and a.cum[i + 1] < s:
		i += 1
	var L := a.cum[i + 1] - a.cum[i]
	if L == 0.0:
		L = 1.0
	var f := (s - a.cum[i]) / L
	var P := a.path
	return Vector3(P[i * 3] + (P[i * 3 + 3] - P[i * 3]) * f, P[i * 3 + 1] + (P[i * 3 + 4] - P[i * 3 + 1]) * f, P[i * 3 + 2] + (P[i * 3 + 5] - P[i * 3 + 2]) * f)


func _seg_advance(a: Flyer) -> void:
	var n := a.np
	var s := fposmod(a.sp, a.plen) if a.path_loop else a.sp
	if a.cum[a.seg] > s:
		a.seg = 0
	while a.seg < n - 2 and a.cum[a.seg + 1] < s:
		a.seg += 1


## A height above the roofs near (x, z).
func _air_y(x: float, z: float, want: float) -> float:
	return maxf(want, plan.sky_at(x, z) + 6.0)


func _lift_over(ax: float, ay: float, az: float, bx: float, by: float, bz: float) -> float:
	var m := plan.clearance(ax, ay, az, bx, by, bz, 0.18, 0.82)
	return m + 3.0 if m > -3.0 else 0.0


# ---- legs ---------------------------------------------------------------------------------------------------------
func _df(x: float, z: float) -> float:
	return Vector2(x - fx, z - fz).length()


func _far_off(a: Flyer) -> bool:
	return _df(a.x, a.z) > 230.0


func next_leg(a: Flyer) -> void:
	a.looping = false
	a.gate = false
	var r := rng.randf()
	match a.role:
		R_HOP, R_DELIVERY:
			if plan.perches.size() > 0 and r < 0.88 and leg_hop(a):
				return
			leg_lane(a)
		R_CIRCLE:
			if plan.spires.size() > 0 and r < 0.65:
				leg_circle(a)
				return
			leg_lane(a)
		R_COMMUTE:
			if a.leg == L_IN:
				if plan.perches.size() > 0 and r < 0.5 and leg_hop(a):
					return
				leg_lane(a)
				return
			leg_out(a)
		R_LOOPER:
			if r < 0.45 and leg_loop(a):
				return
			leg_lane(a)
		R_TRIO:
			if a.lead == null:
				leg_trio(a)
		R_LOCAL:
			if r < 0.12 and plan.perches.size() > 0 and leg_hop(a):
				return
			leg_local(a)
		_:
			if r < 0.08 and plan.spires.size() > 0:
				leg_circle(a)
				return
			if r < 0.16 and leg_swoop(a):
				return
			if r < 0.24 and plan.perches.size() > 0 and leg_hop(a):
				return
			leg_lane(a)


## The lane nearest ahead of her, joined at its closest point, flown for 200-450 m (closed lanes: up to a lap).
func leg_lane(a: Flyer) -> void:
	if plan.lanes.is_empty():
		leg_circle(a)
		return
	var best: Plan.Lane = null
	var bi := 0
	var bd := 1e18
	var far := _far_off(a)
	var gate_shut := Plan.has_zone(keep, "gate")
	var sy := sin(a.yaw)
	var cy := cos(a.yaw)
	for l in plan.lanes:
		var ln: Plan.Lane = l
		if ln.gate and gate_shut:
			continue
		for i in ln.pts.size():
			var p := ln.pts[i]
			var dx := p.x - a.x
			var dz := p.z - a.z
			var dyy := p.y - a.y
			var d := dx * dx + dz * dz + dyy * dyy * 4.0
			var ahead := dx * sy + dz * cy
			var dfp := _df(p.x, p.z)
			var hy_ := (p.y - fy) * 4.0
			var sc := (dfp * dfp * 3.0 + d * 0.3 if far else d * (2.5 if ahead < 0.0 else 1.0) + dfp * dfp * 0.15) * rnd(0.6, 1.4) + hy_ * hy_
			if sc < bd and d > 100.0:
				bd = sc
				best = ln
				bi = i
	if best == null:
		best = pick(plan.lanes)
	var n := best.pts.size() - 1 if best.closed else best.pts.size()
	var dir := 1 if rng.randf() < 0.5 else -1
	if not best.closed:
		dir = 1 if bi < n / 2.0 else -1
	_ctrl_start(a, 10.0)
	# spread across the lane's width (both ways, a little above / below its height)
	var w := minf(1.0, best.width / 10.0)
	var o := a.lane_off
	var cap := rnd(200.0, 450.0)
	var run := 0.0
	var px := a.x
	var pz := a.z
	var i := bi
	for k in n * 2:
		if run >= cap:
			break
		if not best.closed and (i < 0 or i >= n):
			break
		var p := best.pts[posmod(i, n)]
		var x := p.x + o.x * w * 0.8
		var z := p.z + o.z * w * 0.8
		_add(x, p.y + o.y * w * 0.6 if best.trusted else maxf(p.y + o.y, plan.sky_at(x, z) + 5.0), z)
		run += Vector2(x - px, z - pz).length()
		px = x
		pz = z
		i += dir
	a.leg = L_LANE
	a.v_t = minf(a.fly_speed, 12.0) if best.trusted and best.width < 12.0 else a.fly_speed
	a.mode = M_FLY
	a.trusted = best.trusted
	a.gate = best.gate
	_commit(a)


## The sky round the heroine: a few waypoints within ~130 m of her about her height (clear of the roofs), and now and
## then a fly-by that crosses her path 12-45 m ahead.
func leg_local(a: Flyer) -> void:
	var lead := minf(120.0, fspeed * 5.0) if fspeed > 4.0 else 0.0
	var look := 55.0 if rng.randf() < 0.75 else 0.0
	var fx0 := fx + sin(fyaw) * lead + sin(cyaw) * look
	var fz0 := fz + cos(fyaw) * lead + cos(cyaw) * look
	var ccx := fx0 + (plan.cx - fx0) * 0.25
	var ccz := fz0 + (plan.cz - fz0) * 0.25
	var hy_ := maxf(plan.ground + 22.0, fy)
	_ctrl_start(a, 10.0)
	if rng.randf() < 0.3 and Vector2(a.x - fx, a.z - fz).length() > 50.0 and Plan.in_keep(keep, fx, fy, fz, 25.0) == null:
		var ffx := sin(fyaw)
		var ffz := cos(fyaw)
		var ahead := rnd(25.0, 45.0) if fspeed > 3.0 else rnd(12.0, 20.0)
		var px := fx + ffx * ahead
		var pz := fz + ffz * ahead
		var py := maxf(plan.sky_at(px, pz) + 5.0, fy + rnd(-3.0, 5.0))
		# in from her side, across, out the other side
		var sx := a.x - px
		var sz := a.z - pz
		var sl := Vector2(sx, sz).length()
		if sl == 0.0:
			sl = 1.0
		var ux := sx / sl
		var uz := sz / sl
		_add(px + ux * 30.0, _air_y(px + ux * 30.0, pz + uz * 30.0, py + 3.0), pz + uz * 30.0)
		_add(px, py, pz)
		_add(px - ux * 70.0, _air_y(px - ux * 70.0, pz - uz * 70.0, py + rnd(-4.0, 8.0)), pz - uz * 70.0)
		a.leg = L_FLYBY
		a.v_t = a.fly_speed * 1.15
	else:
		var k := 2 + rng.randi() % 3
		for i in k:
			var ang := rnd(0.0, TAU)
			var r := rnd(15.0, 95.0)
			var x := ccx + sin(ang) * r
			var z := ccz + cos(ang) * r
			var dc := Vector2(x - plan.cx, z - plan.cz).length()
			if dc > plan.R * 0.92:
				x = plan.cx + (x - plan.cx) * plan.R * 0.92 / dc
				z = plan.cz + (z - plan.cz) * plan.R * 0.92 / dc
			# never through a story zone: push the waypoint out of it
			var y := _air_y(x, z, hy_ + rnd(-8.0, 26.0))
			var kz := Plan.in_keep(keep, x, y, z, 10.0)
			if kz:
				var dx := x - kz.x
				var dz := z - kz.z
				var dl := Vector2(dx, dz).length()
				if dl == 0.0:
					dl = 1.0
				x = kz.x + dx / dl * (kz.r + 14.0)
				z = kz.z + dz / dl * (kz.r + 14.0)
			_add(x, _air_y(x, z, y), z)
		a.leg = L_LOCAL
		a.v_t = a.fly_speed
	a.mode = M_FLY
	_commit(a)


func leg_circle(a: Flyer) -> void:
	var sp: Vector4 = pick(plan.spires) if plan.spires.size() > 0 else Vector4(plan.cx, plan.cz, plan.ground + 50.0, 6.0)
	for k in 4:
		if plan.spires.is_empty() or _df(sp.x, sp.y) <= 200.0:
			break
		sp = pick(plan.spires)
	var rad := sp.w + rnd(7.0, 16.0)
	var y0 := sp.z + rnd(-8.0, 5.0)
	var dir := 1.0 if rng.randf() < 0.5 else -1.0
	var laps := rnd(1.0, 2.4)
	var a0 := atan2(a.x - sp.x, a.z - sp.y)
	_ctrl_start(a, 8.0)
	var k := ceili(laps * 10.0)
	for i in range(1, k + 1):
		var ang := a0 + dir * (i / 10.0) * TAU
		var y := y0 + sin(i * 0.7) * 2.5
		var x := sp.x + sin(ang) * rad
		var z := sp.y + cos(ang) * rad
		_add(x, _air_y(x, z, y), z)
	a.leg = L_CIRCLE
	a.v_t = a.fly_speed * 0.8
	a.mode = M_FLY
	_commit(a)


func leg_swoop(a: Flyer) -> bool:
	if plan.squares.is_empty():
		return false
	var sq: Vector3 = pick(plan.squares)
	var g := plan._h(sq.x, sq.y)
	var dx := sq.x - a.x
	var dz := sq.y - a.z
	var d := Vector2(dx, dz).length()
	if d < 30.0 or d > 220.0:
		return false
	var ux := dx / d
	var uz := dz / d
	_ctrl_start(a, 10.0)
	_add(sq.x - ux * 30.0, _air_y(sq.x - ux * 30.0, sq.y - uz * 30.0, g + 16.0), sq.y - uz * 30.0)
	_add(sq.x, maxf(g + 6.0, plan.sky_at(sq.x, sq.y) + 3.0), sq.y)
	_add(sq.x + ux * 30.0, _air_y(sq.x + ux * 30.0, sq.y + uz * 30.0, g + 18.0), sq.y + uz * 30.0)
	_add(sq.x + ux * 60.0, _air_y(sq.x + ux * 60.0, sq.y + uz * 60.0, g + 34.0), sq.y + uz * 60.0)
	a.leg = L_SWOOP
	a.v_t = a.fly_speed * 1.1
	a.mode = M_FLY
	_commit(a)
	return true


func leg_loop(a: Flyer) -> bool:
	var hx_ := sin(a.yaw)
	var hz_ := cos(a.yaw)
	var R := 7.0
	var lcx := a.x + hx_ * 26.0
	var lcz := a.z + hz_ * 26.0
	var lcy := a.y + R
	if plan.clearance(a.x, a.y - 2.0, a.z, a.x + hx_ * 50.0, a.y - 2.0, a.z + hz_ * 50.0) > -6.0:
		return false
	_nsc = 0
	_add(a.x, a.y, a.z)
	_add(a.x + hx_ * 14.0, a.y, a.z + hz_ * 14.0)
	for i in 9:
		var t := (i / 8.0) * TAU
		_add(lcx + hx_ * sin(t) * R, lcy - cos(t) * R, lcz + hz_ * sin(t) * R)
	_add(a.x + hx_ * 40.0, a.y, a.z + hz_ * 40.0)
	_add(a.x + hx_ * 56.0, a.y + 1.0, a.z + hz_ * 56.0)
	a.leg = L_LOOP
	a.looping = true
	a.loop_yaw = a.yaw
	a.v_t = a.fly_speed
	a.mode = M_FLY
	_commit(a)
	return true


func leg_out(a: Flyer) -> void:
	var ang := atan2(a.x - plan.cx, a.z - plan.cz) + rnd(-0.6, 0.6)
	var far := plan.R + rnd(260.0, 420.0)
	_ctrl_start(a, 12.0)
	var wx := plan.cx + sin(ang) * (plan.R + 10.0)
	var wz := plan.cz + cos(ang) * (plan.R + 10.0)
	_add(wx, _air_y(wx, wz, a.y + 8.0), wz)
	_add(plan.cx + sin(ang) * far, plan.ground + rnd(45.0, 90.0), plan.cz + cos(ang) * far)
	a.leg = L_OUT
	a.v_t = a.fly_speed * 1.15
	a.mode = M_FLY
	_commit(a)


func leg_in(a: Flyer) -> void:
	var g: Dictionary = plan.gate
	costume(a)
	a.flags = 1 if rng.randf() < 0.12 else 0
	var via_gate := rng.randf() < 0.45 and Plan.in_keep(keep, g.x, g.y + 5.0, g.z, 30.0) == null
	_nsc = 0
	if via_gate:
		# in from the road side, low and steady through the middle of the arch, then up into the lanes
		var gfx := sin(float(g.face))
		var gfz := cos(float(g.face))
		var hy_: float = g.y + minf(g.h * 0.5, maxf(3.0, g.h - 4.0))
		_add(g.x + gfx * 330.0, g.y + 30.0, g.z + gfz * 330.0)
		_add(g.x + gfx * 120.0, hy_ + 8.0, g.z + gfz * 120.0)
		_add(g.x + gfx * (g.depth + 18.0), hy_, g.z + gfz * (g.depth + 18.0))
		_add(g.x + gfx * (g.depth * 0.5), hy_, g.z + gfz * (g.depth * 0.5))
		_add(g.x - gfx * (g.depth + 14.0), hy_ + 1.0, g.z - gfz * (g.depth + 14.0))
		var ix: float = g.x - gfx * (g.depth + 60.0)
		var iz: float = g.z - gfz * (g.depth + 60.0)
		_add(ix, _air_y(ix, iz, hy_ + 18.0), iz)
		a.leg = L_IN
		a.v_t = 9.0
		a.gate = true
	else:
		# when she is out on the approach, half the commuters come in past her (alongside, a little apart)
		var hd := Vector2(fx - plan.cx, fz - plan.cz).length()
		var h_ang := atan2(fx - plan.cx, fz - plan.cz)
		var along := hd > plan.R and rng.randf() < 0.6
		var ang := h_ang + rnd(-0.35, 0.35) if along else rnd(0.0, TAU)
		var far := maxf(plan.R + 200.0, hd + rnd(-60.0, 200.0)) if along else plan.R + rnd(300.0, 420.0)
		_add(plan.cx + sin(ang) * far, plan.ground + rnd(50.0, 95.0), plan.cz + cos(ang) * far)
		var wx := plan.cx + sin(ang) * (plan.R + 20.0)
		var wz := plan.cz + cos(ang) * (plan.R + 20.0)
		_add(wx, _air_y(wx, wz, plan.ground + rnd(35.0, 60.0)), wz)
		var ix := plan.cx + sin(ang) * plan.R * 0.5
		var iz := plan.cz + cos(ang) * plan.R * 0.5
		_add(ix, _air_y(ix, iz, plan.ground + rnd(30.0, 50.0)), iz)
		a.leg = L_IN
		a.v_t = a.fly_speed * 1.1
		a.gate = false
	a.x = _sc[0]
	a.y = _sc[1]
	a.z = _sc[2]
	a.yaw = atan2(_sc[3] - _sc[0], _sc[5] - _sc[2])
	a.pitch = 0.0
	a.bank = 0.0
	a.mode = M_FLY
	a.hidden = false
	a.s = 0.0
	_commit(a)


func leg_trio(a: Flyer) -> void:
	var c: Dictionary = plan.practice
	var y: float = c.y + 24.0
	_nsc = 0
	# a lazy figure-eight over the field
	for i in 16:
		var t := (i / 16.0) * TAU
		_add(c.x + sin(t) * 34.0, y + sin(t * 2.0) * 3.0, c.z + sin(t) * cos(t) * 26.0)
	a.leg = L_TRIO
	a.v_t = 11.0
	a.mode = M_FLY
	_commit(a, true)
	a.sp = 0.0


# ---- perches (balconies) ------------------------------------------------------------------------------------------
func perch_ok(p: Plan.Perch, a: Flyer) -> bool:
	if p.busy >= (3 if p.kind == "pad" else 2) or p.claim > time:
		return false
	if Plan.in_keep(keep, p.x, p.y, p.z, 6.0):
		return false
	if a and p == a.perch:
		return false
	return true


func free_perch(a: Flyer, from_ok: bool, from_x := 0.0, from_z := 0.0) -> Plan.Perch:
	var far := from_ok and _far_off(a)
	for k in 40:
		var p: Plan.Perch = pick(plan.perches)
		if not perch_ok(p, a):
			continue
		if far:
			if _df(p.x, p.z) > 170.0 and k < 32:
				continue
		elif from_ok:
			var d := Vector2(p.x - from_x, p.z - from_z).length()
			var lo := 40.0 if a.role == R_DELIVERY else 14.0
			var hi := 200.0 if a.role == R_DELIVERY else 110.0
			if d < lo or d > hi:
				continue
			if k < 24 and _df(p.x, p.z) > 160.0 and rng.randf() < 0.7:
				continue   # hop towards her part of town
		return p
	return null


## Standing spot `slot` (0 middle, 1 / 2 to the sides) on a perch, 0.35 m in from the rail.
static func slot_pos(p: Plan.Perch, slot: int) -> Vector2:
	var off := 0.0 if slot == 0 else (0.95 if slot == 1 else -0.95)
	var k := minf(1.0, p.w / 2.4)
	return Vector2(p.x - sin(p.face) * 0.35 + cos(p.face) * off * k, p.z - cos(p.face) * 0.35 - sin(p.face) * off * k)


func stand_at(a: Flyer, p: Plan.Perch) -> void:
	var q := slot_pos(p, a.slot_k)
	a.x = q.x
	a.z = q.y
	a.y = p.y
	a.yaw = p.face + rnd(-0.5, 0.5)
	a.pitch = 0.0
	a.bank = 0.0
	a.mode = M_PERCH
	a.t = rnd(6.0, 20.0)
	a.leg = L_PERCH
	a.ox = 0.0
	a.oy = 0.0
	a.oz = 0.0
	p.last_witch = a
	a.set_clip(pick(PERCH_CLIPS))


func place_perched(a: Flyer, p: Plan.Perch) -> void:
	a.perch = p
	a.slot_k = mini(2, p.busy)
	p.busy += 1
	stand_at(a, p)


func leg_hop(a: Flyer) -> bool:
	var from_perch := a.mode == M_PERCH and a.perch != null
	var from_x := a.perch.x if from_perch else a.x
	var from_z := a.perch.z if from_perch else a.z
	var p := free_perch(a, true, from_x, from_z)
	if p == null:
		return false
	var pfx := sin(p.face)
	var pfz := cos(p.face)
	# approach: out over the canyon in front of the balcony, then glide in and hover above the floor
	var ex := p.x + pfx * 7.0
	var ez := p.z + pfz * 7.0
	var ey := p.y + SEAT + 2.4
	var ax := p.x + pfx * 1.6
	var az := p.z + pfz * 1.6
	var ay := p.y + SEAT + 0.55
	var perched := a.mode == M_PERCH
	if perched and a.perch:
		a.yaw = a.perch.face
	var lift := SEAT + 0.1 if perched else 0.0
	a.base_y = a.y
	a.y += lift
	_ctrl_start(a, 5.0 if perched else 10.0)
	a.y -= lift
	var slot := mini(2, p.busy)
	var q := slot_pos(p, slot)
	var sx := _sc[3]
	var sy := _sc[4]
	var sz := _sc[5]
	var mx := (sx + ex) / 2.0
	var mz := (sz + ez) / 2.0
	var d := Vector2(ex - sx, ez - sz).length()
	var my := maxf(sy, ey) + 2.0 + d * 0.1
	my += _lift_over(sx, my, sz, ex, my, ez)
	_add(mx, my, mz)
	_add(ex, ey, ez)
	_add(ax, ay, az)
	_add(q.x, p.y + SEAT + 0.42, q.y)
	if a.perch:
		a.perch.busy = maxi(0, a.perch.busy - 1)
		a.perch = null
	a.target = p
	a.slot_k = slot
	p.busy += 1
	a.leg = L_HOP
	a.v_t = a.fly_speed if a.role == R_DELIVERY else rnd(9.0, 12.0)
	a.mode = M_TAKEOFF if perched else M_FLY
	a.t = 0.0
	_commit(a)
	if a.mode == M_TAKEOFF:
		a.set_clip(Bodies.MOUNT)
	return true


func abort_hop(a: Flyer) -> void:
	if a.target:
		a.target.busy = maxi(0, a.target.busy - 1)
		a.target = null
	a.mode = M_FLY
	if not leg_hop(a):
		leg_lane(a)


# ---- per frame ----------------------------------------------------------------------------------------------------
func step_flyer(a: Flyer, dt: float) -> void:
	if a.mode == M_GONE:
		a.hide_t -= dt
		if a.hide_t <= 0.0:
			if a.role == R_COMMUTE and a.perch == null:
				leg_in(a)
			elif a.perch:
				if a.perch.claim > time or Plan.in_keep(keep, a.perch.x, a.perch.y, a.perch.z, 4.0):
					a.hide_t = 5.0
					return
				stand_at(a, a.perch)
				a.hidden = false
				a.s = 0.0
			else:
				a.hidden = false
				next_leg(a)
		return
	a.wave_cd -= dt
	var ddx := a.x - hx
	var ddy := a.y - hy
	var ddz := a.z - hz
	var hd := sqrt(ddx * ddx + ddy * ddy + ddz * ddz)
	a.dist = hd
	if a.mode == M_PERCH:
		a.t -= dt
		# the heroine landing here: make room
		var p := a.perch
		if p and p.claim > time and hd < 9.0:
			a.t = 0.0
		if hd < 16.0 and a.wave_cd <= 0.0 and play:
			a.set_clip(Bodies.WAVE)
			a.wave_cd = rnd(20.0, 35.0)
			a.t = maxf(a.t, 2.0)
		if a.clip == Bodies.WAVE and a.clip_t > 1.6:
			a.set_clip(pick(AFTER_WAVE))
		if hd < 18.0:
			a.yaw += ang_diff(a.yaw, atan2(hx - a.x, hz - a.z)) * minf(1.0, dt * 1.5) * 0.6
		if a.t <= 0.0:
			if p and p.claim <= time and rng.randf() < 0.3 and p.kind != "roof":
				# step inside for a while
				a.mode = M_INSIDE
				a.t = 1.6
				a.set_clip(Bodies.WALK)
				a.yaw = p.face + PI
			elif not leg_hop(a):
				a.t = rnd(4.0, 9.0)
		return
	if a.mode == M_INSIDE:
		a.t -= dt
		a.x += sin(a.yaw) * 0.8 * dt
		a.z += cos(a.yaw) * 0.8 * dt
		a.s_t = 0.0
		if a.t <= 0.0 and a.s < 0.02:
			a.mode = M_GONE
			a.hidden = true
			a.hide_t = rnd(10.0, 30.0)
		return
	if a.mode == M_TAKEOFF:
		a.t += dt
		a.y = a.base_y + minf(SEAT + 0.1, a.t * 0.8)
		if a.t > 0.7:
			a.mode = M_FLY
			a.set_clip(Bodies.RIDE)
			a.v = 3.0
		a.yaw += ang_diff(a.yaw, atan2(a.path[6] - a.path[0], a.path[8] - a.path[2])) * minf(1.0, dt * 3.0)
		return
	if a.mode == M_LAND:
		a.t += dt
		var tp := a.target
		var k := minf(1.0, a.t / 0.7)
		a.y = tp.y + (a.land_y0 - tp.y) * (1.0 - k * k * (3.0 - 2.0 * k))
		a.pitch *= 0.9
		a.bank *= 0.9
		if a.t > 0.75:
			a.target = null
			a.perch = tp
			stand_at(a, tp)
		return
	if a.mode == M_ESCORT:
		_step_escort(a, dt)
		return
	# ---- flying along the path
	if a.lead != null:
		# formation slot: behind and to the side of the leader, in the leader's frame
		var ld: Flyer = a.lead
		var lfx := sin(ld.yaw)
		var lfz := cos(ld.yaw)
		var tx_ := ld.x - lfz * a.slot * 3.4 - lfx * 3.2
		var tz_ := ld.z + lfx * a.slot * 3.4 - lfz * 3.2
		var ty_ := ld.y - 0.8 + sin(time * 1.3 + a.slot) * 0.25
		var kk := minf(1.0, dt * 4.0)
		a.x += (tx_ - a.x) * kk
		a.y += (ty_ - a.y) * kk
		a.z += (tz_ - a.z) * kk
		a.yaw += ang_diff(a.yaw, ld.yaw) * minf(1.0, dt * 5.0)
		a.pitch = ld.pitch
		a.bank += (ld.bank - a.bank) * minf(1.0, dt * 4.0)
		a.v = ld.v
		a.flutter = ld.flutter
		if a.clip != Bodies.RWAVE:
			a.set_clip(Bodies.RIDE)
		return
	a.v += (a.v_t - a.v) * minf(1.0, dt * 1.2)
	# slow down into a balcony
	if a.leg == L_HOP and a.plen - a.sp < 14.0:
		a.v = maxf(2.2, minf(a.v, (a.plen - a.sp) * 0.8 + 1.5))
	if a.leg == L_IN and a.gate:
		a.v = minf(a.v, 10.0)
	a.sp += a.v * dt
	_seg_advance(a)
	var p0 := _at(a, a.sp)
	var p1 := _at(a, a.sp + maxf(2.5, a.v * 0.4))
	# give way: never through the heroine (or a blast); the offset springs back afterwards. Measured from where the
	# flyer is (path + offset), so once she is pushed to one side the push does not flip as the path point passes her
	# (web: from the path point, which can swing the offset through zero when she sits right on the path)
	var tx := 0.0
	var ty := 0.0
	var tz := 0.0
	var dx := p0.x + a.ox - hx
	var dy := p0.y + a.oy - hy
	var dz := p0.z + a.oz - hz
	var d := sqrt(dx * dx + dy * dy + dz * dz)
	if d < 10.0 and d > 0.01:
		var kg := (10.0 - d) * 0.9 / d
		tx = dx * kg
		ty = dy * kg * 1.6 + (1.0 if dy >= 0.0 else -1.0) * (10.0 - d) * 0.3
		tz = dz * kg
	for th in life.threats:
		var ex: float = p0.x - th.x
		var ey: float = p0.y - th.y
		var ez: float = p0.z - th.z
		var e := sqrt(ex * ex + ey * ey + ez * ez)
		var rr: float = th.r * 1.5 + 6.0
		if e < rr and e > 0.01:
			var kt := (rr - e) / e
			tx += ex * kt
			ty += absf(ey * kt) + 2.0
			tz += ez * kt
	var ks := minf(1.0, dt * 2.5)
	a.ox += (tx - a.ox) * ks
	a.oy += (ty - a.oy) * ks
	a.oz += (tz - a.oz) * ks
	a.x = p0.x + a.ox
	a.y = p0.y + a.oy
	a.z = p0.z + a.oz
	# attitude
	var vx := p1.x - p0.x
	var vy := p1.y - p0.y
	var vz := p1.z - p0.z
	var hzl := Vector2(vx, vz).length()
	if a.looping:
		a.yaw = a.loop_yaw
		var fwd := vx * sin(a.loop_yaw) + vz * cos(a.loop_yaw)
		a.pitch = -atan2(vy, fwd)
		a.bank *= 0.9
	else:
		var yaw_t := atan2(vx, vz) if hzl > 0.05 else a.yaw
		var dy0 := ang_diff(a.yaw, yaw_t) * minf(1.0, dt * 4.0)
		a.yaw += dy0
		var yr := dy0 / maxf(dt, 1e-3)
		a.yaw_rate += (yr - a.yaw_rate) * minf(1.0, dt * 4.0)
		var bank_t := clampf(-a.yaw_rate * a.v * 0.075, -0.85, 0.85)
		a.bank += (bank_t - a.bank) * minf(1.0, dt * 3.0)
		var pitch_t := clampf(-atan2(vy, maxf(0.3, hzl)) * 0.8, -0.6, 0.6)
		a.pitch += (pitch_t - a.pitch) * minf(1.0, dt * 3.0)
	a.flutter = minf(1.0, a.v / 14.0)
	# clip
	if a.clip == Bodies.RWAVE and a.clip_t > 1.65:
		a.set_clip(Bodies.RIDE)
	if a.clip != Bodies.RWAVE and a.clip != Bodies.MOUNT:
		a.set_clip(Bodies.BOOST if a.v > 17.0 else Bodies.RIDE)
	if a.clip == Bodies.MOUNT and a.clip_t > 0.75:
		a.set_clip(Bodies.RIDE)
	# greet the heroine when she flies close
	if hd < 18.0 and a.wave_cd <= 0.0 and hbroom and play and a.leg != L_LOOP:
		a.set_clip(Bodies.RWAVE)
		a.wave_cd = rnd(22.0, 40.0)
	# fall in beside her for a few seconds
	if hbroom and hspeed > 7.0 and hd < 26.0 and escorts < (2 if tier >= 1.0 else 1) and escort_cd <= 0.0 \
			and (a.leg == L_LANE or a.leg == L_IN or a.leg == L_CIRCLE or a.leg == L_LOCAL) and play:
		if absf(ang_diff(a.yaw, hyaw)) < 0.9 and rng.randf() < 0.35:
			_start_escort(a, rnd(5.0, 8.0))
			escort_cd = rnd(12.0, 22.0)
			return
		escort_cd = 1.5
	# hop: the balcony was taken (the heroine is landing there): go elsewhere
	if a.leg == L_HOP and a.target and (a.target.claim > time or Plan.in_keep(keep, a.target.x, a.target.y, a.target.z, 4.0)) and a.plen - a.sp > 3.0:
		abort_hop(a)
		return
	# end of the path
	if not a.path_loop and a.sp >= a.plen - 0.05:
		if a.leg == L_HOP and a.target:
			a.mode = M_LAND
			a.t = 0.0
			a.land_y0 = a.y - a.oy
			a.x -= a.ox
			a.z -= a.oz
			a.ox = 0.0
			a.oy = 0.0
			a.oz = 0.0
			a.set_clip(Bodies.DISMOUNT)
			return
		if a.leg == L_OUT:
			a.mode = M_GONE
			a.hidden = true
			a.hide_t = rnd(4.0, 18.0)
			return
		next_leg(a)
	if a.leg == L_TRIO and a.sp > a.plen:
		a.sp -= a.plen
		a.seg = 0


func _start_escort(a: Flyer, dur: float) -> void:
	a.mode = M_ESCORT
	a.escort_t = dur
	escorts += 1
	var rx := -cos(hyaw)
	var rz := sin(hyaw)
	a.side = 1.0 if (a.x - hx) * rx + (a.z - hz) * rz >= 0.0 else -1.0
	a.set_clip(Bodies.RWAVE)
	a.wave_cd = 30.0


func _step_escort(a: Flyer, dt: float) -> void:
	a.escort_t -= dt
	var efx := sin(hyaw)
	var efz := cos(hyaw)
	var tx := hx - efz * a.side * 4.3 - efx * 1.0
	var tz := hz + efx * a.side * 4.3 - efz * 1.0
	var ty := hy + 0.4 + sin(time * 1.7) * 0.3
	# ride along with her; close the gap at most ~10 m/s faster than she flies (a joiner swoops in, it does not teleport)
	var k := minf(1.0, dt * 2.2)
	var c := Vector3(tx - a.x, ty - a.y, tz - a.z) * k
	var cl := c.length()
	var cm := 10.0 * dt
	if cl > cm:
		c *= cm / cl
	a.x += hv.x * dt + c.x
	a.y += hv.y * dt + c.y
	a.z += hv.z * dt + c.z
	var yd := ang_diff(a.yaw, hyaw) * minf(1.0, dt * 3.0)
	a.yaw += yd
	a.yaw_rate += (yd / maxf(dt, 1e-3) - a.yaw_rate) * minf(1.0, dt * 4.0)
	a.v = Vector2(hv.x, hv.z).length()
	a.bank += (clampf(-a.yaw_rate * a.v * 0.075, -0.8, 0.8) - a.bank) * minf(1.0, dt * 3.0)
	a.pitch += (clampf(-atan2(hv.y, maxf(1.0, a.v)), -0.5, 0.5) - a.pitch) * minf(1.0, dt * 3.0)
	a.flutter = minf(1.0, a.v / 14.0)
	if a.clip == Bodies.RWAVE and a.clip_t > 1.65:
		a.set_clip(Bodies.RIDE)
	if a.clip != Bodies.RWAVE:
		a.set_clip(Bodies.BOOST if a.v > 17.0 else Bodies.RIDE)
	var too_far := Vector2(a.x - hx, a.z - hz).length() > 90.0
	if a.escort_t <= 0.0 or not hbroom or too_far or not play or plan.sky_at(a.x, a.z) > a.y - 1.0:
		# peel off: bank away from her, then back to the lanes
		escorts = maxi(0, escorts - 1)
		a.mode = M_FLY
		a.yaw += a.side * 0.5
		a.v = maxf(8.0, a.v)
		a.ox = 0.0
		a.oy = 0.0
		a.oz = 0.0
		leg_lane(a)


## The heroine, the traffic focus, the keep-out refresh, the escort trigger, every flyer's step. cam_fwd: the camera's
## forward (for where she looks).
func update(dt: float, cam_fwd: Vector3) -> void:
	time += dt
	var pi_: Dictionary = life.player_info
	hx = pi_.x
	hy = pi_.y
	hz = pi_.z
	hbroom = pi_.broom
	play = G.mode == "play"
	var now := Vector3(hx, hy, hz)
	if _has_last and dt > 0.0:
		var k := minf(1.0, dt * 6.0)
		hv += ((now - _last) / dt - hv) * k
		if hv.length_squared() > 3600.0:
			hv = hv.normalized() * 60.0   # teleports
	_last = now
	_has_last = true
	hspeed = Vector2(hv.x, hv.z).length()
	var dfc := Vector2(hx - plan.cx, hz - plan.cz).length()
	if dfc < plan.R + 500.0:
		fx = hx
		fz = hz
		fy = hy
	else:
		fx = plan.cx
		fz = plan.cz
		fy = plan.ground + 40.0
	hyaw = atan2(hv.x, hv.z) if hspeed > 2.0 else float(pi_.yaw)
	fyaw = hyaw
	fspeed = hspeed
	if cam_fwd.length_squared() > 0.0:
		cyaw = atan2(cam_fwd.x, cam_fwd.z)
	escort_cd -= dt
	# fast and straight for a while: a witch nearby swoops in to fly beside her for a few seconds
	straight_t = straight_t + dt if hbroom and hspeed > 8.0 and absf(ang_diff(last_yaw, hyaw)) < 0.02 else 0.0
	last_yaw = hyaw
	if straight_t > 3.0 and escort_cd <= 0.0 and escorts < (2 if tier >= 1.0 else 1) and play:
		var best: Flyer = null
		var bd := 70.0
		for f in flyers:
			var a: Flyer = f
			if a.mode != M_FLY or a.lead != null or a.role == R_TRIO or a.looping or a.s < 0.9 or not (a.leg == L_LOCAL or a.leg == L_LANE or a.leg == L_FLYBY):
				continue
			var d := Vector3(a.x - hx, a.y - hy, a.z - hz).length()
			if d < bd and d > 8.0:
				bd = d
				best = a
		if best:
			_start_escort(best, rnd(6.0, 9.0))
			escort_cd = rnd(14.0, 24.0)
			straight_t = 0.0
		else:
			escort_cd = 2.0
	keep_t -= dt
	if keep_t <= 0.0:
		keep_t = 0.5
		refresh_keep()
		# balconies the heroine is coming down onto (or standing on) are hers
		var top := 14.0 if hbroom else 3.0
		for pp in plan.perches:
			var p: Plan.Perch = pp
			if absf(p.x - hx) < 8.0 and absf(p.z - hz) < 8.0 and Vector2(p.x - hx, p.z - hz).length() < 8.0 and hy > p.y - 2.0 and hy < p.y + top:
				p.claim = time + 4.0
	frame += 1
	for f in flyers:
		var a: Flyer = f
		# away from her: out of sight step every 4th frame, far in sight every 2nd (staggered), with the time
		# gathered meanwhile; drawn in between at x + v * acc
		a.acc += dt
		if a.dist > 40.0 and a.mode != M_ESCORT and a.role != R_TRIO:
			var every := 1 if a.vis and a.dist < 120.0 else (2 if a.vis else 4)
			if ((frame + a.id) & (every - 1)) != 0:
				continue
		var sdt := a.acc
		a.acc = 0.0
		var px := a.x
		var py := a.y
		var pz := a.z
		step_flyer(a, sdt)
		if sdt > 0.0:
			a.vx = clampf((a.x - px) / sdt, -60.0, 60.0)
			a.vy = clampf((a.y - py) / sdt, -60.0, 60.0)
			a.vz = clampf((a.z - pz) / sdt, -60.0, 60.0)
		# visibility: story zones, hidden agents
		var st := 0.0 if a.hidden or a.mode == M_GONE or a.mode == M_INSIDE else 1.0
		if st > 0.0 and Plan.in_keep(keep, a.x, a.y, a.z, 3.0):
			st = 0.0
		if a.leg == L_IN or a.leg == L_OUT:
			var r := Vector2(a.x - plan.cx, a.z - plan.cz).length() - plan.R
			if r > 220.0:
				st = minf(st, maxf(0.0, 1.0 - (r - 220.0) / 120.0))
		a.s_t = st
		a.s += signf(a.s_t - a.s) * minf(absf(a.s_t - a.s), sdt * 1.6)
		# animation clocks (one-shots hold their last frame)
		a.clip_t += sdt
		a.prev_t += sdt
		if a.fade < 1.0:
			a.fade = minf(1.0, a.fade + sdt * 4.0)
		if a.clip == Bodies.RWAVE or a.clip == Bodies.MOUNT or a.clip == Bodies.DISMOUNT or a.clip == Bodies.WAVE:
			var b: Dictionary = pool.bodies[a.body]
			a.clip_t = minf(a.clip_t, (b.dur as PackedFloat32Array)[a.clip] - 0.01)


func stats() -> Dictionary:
	var by := {}
	var vis := 0
	for f in flyers:
		var a: Flyer = f
		var m: String = MODE_NAMES[a.mode]
		by[m] = int(by.get(m, 0)) + 1
		if a.s > 0.01:
			vis += 1
	var ids: Array = []
	for k in keep:
		ids.append((k as Plan.Zone).id)
	return {"flyers": flyers.size(), "visible": vis, "modes": by, "escorts": escorts, "keepOut": ids}
