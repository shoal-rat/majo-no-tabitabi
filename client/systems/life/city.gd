extends RefCounted
## life module `city` — the City of Magic's people (web life/city-flyers.js, city-crowds.js, builders/mage-folk.js;
## docs/systems/life-city.md): witches on brooms over the town, townsfolk on balconies / streets / shop fronts, the
## gate and market residents. Purely visual.
##   files: city_plan.gd (the exported layout + keep-out zones) · city_bodies.gd (five baked bodies, LODs, the draw
##   pool) · city_flyers.gd (flyers + the shared state) · city_crowds.gd (townsfolk + residents) · city_trails.gd
## Lifecycle: `wait` until she comes within 1.5 km of the city, then `loading` (the plan, then one body per frame or
## so), then `live`. Beyond 1.5 km everything is hidden and nothing steps. `--nocity` skips the module (life.gd).
## Draws: <= 15 body draws (5 bodies x 3 LODs) + 1 trail draw; agents culled on the CPU (distance, frustum beyond 20 m).
##   phase · plan · flyers (Flyers: .flyers, .keep, .step_override) · crowds (.folk, .residents) · pool
##   load_now() (tests: start loading wherever she is; await it) · force_lod (tests: -1 = by distance)

const Bodies := preload("res://systems/life/city_bodies.gd")
const Plan := preload("res://systems/life/city_plan.gd")
const Flyers := preload("res://systems/life/city_flyers.gd")
const Crowds := preload("res://systems/life/city_crowds.gd")
const Trails := preload("res://systems/life/city_trails.gd")

const CITY := Vector3(-2160, 30, -520)   # web journey-map CITY
const NEAR := 1500.0                     # bake / draw within this of the city
const AFAR := 800.0                      # from here on (some 400 m outside the walls) every BEAT-th frame does
const BEAT := 8
const FAR_FLY := 700.0                   # flyers not drawn beyond (m)
const FAR_BALCONY := 280.0
const FAR_STREET := 150.0
const FAR_RESIDENT := 88.0

var life
var root: Node3D
var phase := "wait"     # wait | loading | live | off
var err := ""
var _owed := 0.0        # time not yet lived through, and the frames it is made of
var _beats := 0
var plan: Plan
var bodies: Array = []
var neighbours = preload("res://systems/life/neighbours.gd").new()
var pool: Bodies.Pool
var flyers: Flyers
var crowds: Crowds
var trails: Trails
var dens := 1.0
var ms := 0.0
var ms_parts := Vector3.ZERO   # flyers, crowds, draw (ms, smoothed)
var ms_last := 0.0             # the last frame's update (ms, raw)
var force_lod := -1
var shown := false
var _cam := Vector3.ZERO
var _cfwd := Vector3.FORWARD
var _pl := [Plane(), Plane(), Plane(), Plane(), Plane(), Plane()]
var _have_cam := false


func _notification(what: int) -> void:
	# Keep partners and occupied perches across ordinary visibility changes.
	# The last links are mutual, so sever them with the city module.
	if what == NOTIFICATION_PREDELETE:
		if crowds:
			for resident in crowds.folk:
				resident.partner = null
		if plan:
			for perch in plan.perches:
				perch.last_witch = null


func setup(l) -> void:
	life = l
	dens = life.tier * (0.7 if life.tier < 0.5 else 1.0)
	root = Node3D.new()
	root.name = "city"
	life.root.add_child(root)


## Plan + bodies + agents. Safe to call twice (the second call waits for the first).
func load_now() -> void:
	if phase == "loading":
		while phase == "loading":
			await root.get_tree().process_frame
		return
	if phase != "wait":
		return
	phase = "loading"
	var d = G.data("life_city", {})
	plan = Plan.new()
	if not (d is Dictionary) or not plan.load_from(d):
		phase = "off"
		err = "no data/life_city.json plan"
		return
	for i in Bodies.IDS.size():
		bodies.append(await Bodies.bake(i, root))
		await root.get_tree().process_frame
	if bodies[0].is_empty() and bodies[1].is_empty() and bodies[2].is_empty():
		phase = "off"
		err = "no witch bodies baked"
		return
	pool = Bodies.Pool.new(root, bodies, life.tier, 512, 1.0, "city")
	trails = Trails.new(root, 120)
	flyers = Flyers.new()
	flyers.setup(life, plan, pool, life.tier, dens)
	crowds = Crowds.new()
	crowds.setup(flyers, dens, life.tier)
	neighbours.setup(pool, flyers.next_id, life.tier, false)
	phase = "live"
	shown = true


func update(dt: float) -> void:
	if phase == "off" or phase == "loading":
		return
	var pi_: Dictionary = life.player_info
	if not pi_.valid:
		return
	var dc := Vector2(pi_.x - CITY.x, pi_.z - CITY.z).length()
	if phase == "wait":
		if dc < NEAR:
			load_now()
		return
	if dc > NEAR:
		if shown:
			clear()
		return
	_owed += dt
	_beats += 1
	if dc > AFAR and shown and _beats < BEAT:
		return
	dt = minf(_owed, 0.25)
	_owed = 0.0
	_beats = 0
	var t0 := Time.get_ticks_usec()
	_read_camera()
	flyers.update(dt, _cfwd)
	var t1 := Time.get_ticks_usec()
	crowds.update(dt, _cam)
	var t2 := Time.get_ticks_usec()
	_draw(dt)
	var t3 := Time.get_ticks_usec()
	shown = true
	ms_last = float(t3 - t0) / 1000.0
	ms = lerpf(ms, ms_last, 0.05)
	ms_parts.x = lerpf(ms_parts.x, float(t1 - t0) / 1000.0, 0.05)
	ms_parts.y = lerpf(ms_parts.y, float(t2 - t1) / 1000.0, 0.05)
	ms_parts.z = lerpf(ms_parts.z, float(t3 - t2) / 1000.0, 0.05)


func _read_camera() -> void:
	var cam := root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	_have_cam = cam != null
	if cam == null:
		_cam = Vector3(life.player_info.x, life.player_info.y + 2.0, life.player_info.z)
		_cfwd = Vector3(sin(life.player_info.yaw), 0.0, cos(life.player_info.yaw))
		return
	var xf := cam.global_transform
	_cam = xf.origin
	_cfwd = -xf.basis.z
	var vp := cam.get_camera_projection() * Projection(xf.affine_inverse())
	for i in 6:
		_pl[i] = vp.get_projection_plane(i)


## Inside the camera's frustum (sphere at p, radius r).
func in_view(p: Vector3, r: float) -> bool:
	if not _have_cam:
		return true
	for i in 6:
		if (_pl[i] as Plane).distance_to(p) > r:
			return false
	return true


func _lod(d: float) -> int:
	return force_lod if force_lod >= 0 else pool.lod_of(d)


func _draw(dt: float) -> void:
	pool.begin()
	var nt := 0
	for f in flyers.flyers:
		var a: Flyers.Flyer = f
		a.vis = false
		if a.s <= 0.002:
			continue
		var d := Vector3(a.x, a.y, a.z).distance_to(_cam)
		if d > FAR_FLY or (d >= 25.0 and not in_view(Vector3(a.x, a.y + 0.8, a.z), 2.2)):
			continue
		# readability at distance: a witch in the air 100-300 m out is drawn up to 1.8x larger
		var air := a.mode == Flyers.M_FLY or a.mode == Flyers.M_ESCORT
		var far := clampf((d - 90.0) / 230.0, 0.0, 1.0) if air else 0.0
		a.boost = 1.0 + 0.8 * far * far * (3.0 - 2.0 * far)
		a.vis = pool.put(a, _lod(d))
		# trail from the brush end
		if air and a.v > 6.0 and nt < trails.cap and d < 320.0:
			var fx := sin(a.yaw) * cos(a.pitch)
			var fy := -sin(a.pitch)
			var fz := cos(a.yaw) * cos(a.pitch)
			trails.set_trail(nt, a.x + a.vx * a.acc - fx * 0.95, a.y + a.vy * a.acc + 0.4 - fy * 0.95,
				a.z + a.vz * a.acc - fz * 0.95, -fx, -fy, -fz,
				minf(8.0, a.v * 0.36), 0.32 * a.s * minf(1.0, (a.v - 6.0) / 6.0), a.trim)
			nt += 1
	for f in crowds.folk:
		var a: Crowds.Folk = f
		a.vis = false
		if a.s <= 0.002:
			continue
		var d := Vector3(a.x, a.y, a.z).distance_to(_cam)
		if d > (FAR_BALCONY if a.mode == Crowds.M_BALCONY else FAR_STREET):
			continue
		if d > 20.0 and not in_view(Vector3(a.x, a.y + 0.9, a.z), 2.2):
			continue
		a.vis = pool.put(a, _lod(d))
	for r in crowds.residents:
		var a: Crowds.Resident = r
		if a.s <= 0.002 or a.dist > FAR_RESIDENT:
			continue
		if a.dist > 20.0 and not in_view(Vector3(a.x, a.y + 0.9, a.z), 2.2):
			continue
		pool.put(a, _lod(a.dist))
	neighbours.draw(pool, _cam, life.player_info, dt, self)
	pool.end()
	trails.commit(nt)


func clear() -> void:
	shown = false
	if pool:
		pool.hide()
	if trails:
		trails.commit(0)


func draws() -> int:
	return (pool.draws if pool else 0) + (1 if trails and trails.n > 0 else 0)


func stats() -> Dictionary:
	if phase != "live":
		return {"phase": phase, "err": err if err != "" else null}
	var out := flyers.stats()
	out["phase"] = phase
	out["perches"] = plan.perches.size()
	out["lanes"] = plan.lanes.size()
	out["spires"] = plan.spires.size()
	out["streets"] = plan.streets.size()
	out["crowd"] = crowds.stats()
	out["draws"] = draws()
	out["tris"] = pool.tris
	out["ms"] = snappedf(ms, 0.001)
	out["ms_parts"] = [snappedf(ms_parts.x, 0.001), snappedf(ms_parts.y, 0.001), snappedf(ms_parts.z, 0.001)]
	out["lod"] = [snappedf(pool.lod0, 0.1), snappedf(pool.lod1, 0.1)]
	var bt: Array = []
	for b in bodies:
		bt.append(Array(b.tris) if b is Dictionary and b.has("tris") else [])
	out["body_tris"] = bt
	return out


# ---- staged captures (systems/life/shots.gd) ----------------------------------------------------------------------
func shots() -> Dictionary:
	return {"city_flyers": _shot_flyers, "city_street": _shot_street, "city_market": _shot_market}


func _stage(s, x: float, z: float, yaw: float, hour: float, settle_s: float) -> void:
	await s.place(x, z, yaw, hour, 30)
	await load_now()
	# let the traffic settle round her (legs start near her, folk move to the balconies she looks at)
	for i in int(settle_s * 60.0):
		await s.wait(1)


## Shots only (never in play). Of the candidate cameras [from, dir] the one that sees most of `pts` (inside the
## horizontal cone cos >= hcos and pitch -0.45..0.75 rad, 4..far m away, nothing solid between) -> [from, to, n seen];
## `to` is the weighted middle of what it sees, its pitch held to lo..hi.
static func best_view(space: PhysicsDirectSpaceState3D, cands: Array, pts: Array, far: float, hcos := 0.82,
		lo := -0.5, hi := 0.5, exclude: Array[RID] = []) -> Array:
	var best := -1.0
	var out := []
	var q := PhysicsRayQueryParameters3D.new()
	q.exclude = exclude
	for c in cands:
		var from: Vector3 = c[0]
		var dir: Vector3 = c[1]
		# the camera itself must stand in the open: nothing between it and a point 6 m ahead
		q.from = from + dir * 6.0
		q.to = from
		if space and not space.intersect_ray(q).is_empty():
			continue
		var sc := 0.0
		var mid := Vector3.ZERO
		var seen := 0
		for p in pts:
			var v: Vector3 = p - from
			var dxz := Vector2(v.x, v.z).length()
			var d := v.length()
			if d < 4.0 or d > far or dxz < 0.5:
				continue
			if (v.x * dir.x + v.z * dir.z) / dxz < hcos:
				continue
			var el := atan2(v.y, dxz)
			if el < -0.45 or el > 0.75:
				continue
			q.from = from
			q.to = p
			if space:
				var h := space.intersect_ray(q)
				if not h.is_empty() and (h.position as Vector3).distance_to(p) > 1.0:
					continue
			var k := 1.0 / (1.0 + d / 18.0)
			sc += k
			mid += p * k
			seen += 1
		if sc > best and seen > 0:
			best = sc
			var to := mid / sc
			var tv := to - from
			var txz := Vector2(tv.x, tv.z).length()
			var pitch := clampf(atan2(tv.y, txz), lo, hi)
			to = from + Vector3(tv.x, 0.0, tv.z).normalized() * 20.0 + Vector3(0.0, tan(pitch) * 20.0, 0.0)
			out = [from, to, seen]
	return out


static func _space_of(s) -> PhysicsDirectSpaceState3D:
	var w: World3D = (s as Node).get_viewport().find_world_3d()
	return w.direct_space_state if w else null


static func _her_rids(s) -> Array[RID]:
	var out: Array[RID] = []
	if s.P:
		for n in (s.P as Node).find_children("*", "CollisionObject3D", true, false):
			out.append((n as CollisionObject3D).get_rid())
	return out


## The sky over the town at broom height: a camera a few metres over the roofs near her, turned to where most witches
## are flying (positions a moment ahead), the roofs below and the sky above.
func _shot_flyers(s) -> void:
	await _stage(s, -2160.0, -520.0, PI, 16.0, 6.0)
	var pts := []
	for f in flyers.flyers:
		var a: Flyers.Flyer = f
		if (a.mode == Flyers.M_FLY or a.mode == Flyers.M_ESCORT) and a.s > 0.6:
			pts.append(Vector3(a.x + a.vx * 0.6, a.y + a.vy * 0.6 + 0.8, a.z + a.vz * 0.6))
	var cands := []
	for r: float in [0.0, 45.0, 90.0]:
		for k in (1 if r == 0.0 else 8):
			var ang := TAU * k / 8.0
			var x := -2160.0 + sin(ang) * r
			var z := -520.0 + cos(ang) * r
			var y := maxf(plan.sky_at(x, z), plan.ground + 18.0) + 4.0
			for h in 12:
				var yaw := TAU * h / 12.0
				cands.append([Vector3(x, y, z), Vector3(sin(yaw), 0.0, cos(yaw))])
	var v := best_view(_space_of(s), cands, pts, 170.0, 0.8, -0.22, 0.12, _her_rids(s))
	if v.is_empty():
		v = [Vector3(-2148, 78, -452), Vector3(-2165, 62, -600), 0]
	print("[city] shot city_flyers: camera %s -> %s, %d witches in the cone" % v)
	await s.view(v[0], v[1], 12)


## A street canyon with balcony folk: a camera over a street at first-floor height, looking along it to where the
## most townsfolk stand on balconies.
func _shot_street(s) -> void:
	await _stage(s, -2262.0, -497.0, PI * 0.5, 15.5, 5.0)
	var pts := []
	for f in crowds.folk:
		var a: Crowds.Folk = f
		if a.mode == Crowds.M_BALCONY and a.s > 0.6:
			pts.append(Vector3(a.x, a.y + 1.1, a.z))
	var W = G.sys("world")
	var cands := []
	for sl in plan.streets:
		var line: PackedVector2Array = sl
		for i in line.size() - 1:
			var a2 := line[i]
			var b2 := line[i + 1]
			var seg := (b2 - a2).length()
			if seg < 1.0:
				continue
			var u := (b2 - a2) / seg
			var steps := maxi(1, int(seg / 6.0))
			for k in steps:
				var p2 := a2 + u * (seg * (k + 0.5) / steps)
				if Vector2(p2.x - -2262.0, p2.y - -497.0).length() > 140.0 or plan.blocked(p2.x, p2.y):
					continue
				var gy: float = W.height_at(p2.x, p2.y) if W else plan.ground
				for sg: float in [1.0, -1.0]:
					cands.append([Vector3(p2.x, gy + 6.5, p2.y), Vector3(u.x * sg, 0.0, u.y * sg)])
	var v := best_view(_space_of(s), cands, pts, 55.0, 0.86, -0.1, 0.32, _her_rids(s))
	if v.is_empty():
		v = [Vector3(-2268, 33.2, -495.5), Vector3(-2200, 44, -504), 0]
	print("[city] shot city_street: camera %s -> %s, %d balcony folk in the cone" % v)
	await s.view(v[0], v[1], 30)


## The market square with browsers: a camera at the square's edge, a little over head height, turned to where most
## shop-front folk, walkers and residents are.
func _shot_market(s) -> void:
	await _stage(s, -2152.0, -512.0, -2.4, 15.0, 4.0)
	var pts := []
	for f in crowds.folk:
		var a: Crowds.Folk = f
		if a.mode != Crowds.M_BALCONY and a.s > 0.6:
			pts.append(Vector3(a.x, a.y + 1.0, a.z))
	for r in crowds.residents:
		var a: Crowds.Resident = r
		if a.s > 0.6:
			pts.append(Vector3(a.x, a.y + 1.0, a.z))
	var W = G.sys("world")
	var cands := []
	for rr: float in [10.0, 16.0, 24.0]:
		for k in 18:
			var ang := TAU * k / 18.0
			var x := -2152.0 + sin(ang) * rr
			var z := -514.0 + cos(ang) * rr
			if plan.blocked(x, z):
				continue
			var gy: float = W.height_at(x, z) if W else plan.ground
			for h: float in [2.4, 4.5]:
				for t: float in [-0.5, 0.0, 0.5]:
					var yaw := ang + PI + t
					cands.append([Vector3(x, gy + h, z), Vector3(sin(yaw), 0.0, cos(yaw))])
	var v := best_view(_space_of(s), cands, pts, 45.0, 0.8, -0.3, 0.05, _her_rids(s))
	if v.is_empty():
		v = [Vector3(-2143, 37.5, -490), Vector3(-2165, 31, -518), 0]
	print("[city] shot city_market: camera %s -> %s, %d folk in the cone" % v)
	await s.view(v[0], v[1], 30)
