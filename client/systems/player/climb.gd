class_name Climb
extends RefCounted
## Climbing, ledge vaults and climbing out of the water (web src/player/climb.js). Walls are found with physics rays
## against the world's colliders and the land: steeper than walkable, at her chest, in front of her. A collider opts out
## with metadata climb = false (trunks, posts), is a ladder with climb = "ladder", and a house wall under a roof carries
## eave = true (she hangs under the eaves instead of mantling). The player owns the state machine and calls these.

const UP := 1.5
const SIDE := 1.8
const DOWN := 2.4
const LADDER := 2.2
const GAP := 0.47          # her axis to the wall face while she clings
const REACH := 0.55        # a wall this far beyond her body is grabbed
const PUSH := 0.18         # seconds walking into a wall before she takes hold
const MIN_R := 0.9         # thinner cylinders are not walls
const CHEST := 1.0
const HANDS := 1.5
const VAULT := 2.1         # a ledge up to this above her feet is vaulted onto from a jump
const BANK := 1.3          # a bank up to this above the water is climbed out of
const JUMP := 2.0
const JUMP_T := 0.36
const REGRAB := 0.45
const MANTLE_T := 0.6
const WALK := 0.93         # = MOVE.SLIDE_SLOPE: steeper land is a wall
const R := 0.4

## probe result (shared; the next probe overwrites it)
static var wall := {"ok": false, "kind": "", "dist": 0.0, "nx": 0.0, "nz": 0.0, "col": null, "eave": false}
static var floor_hit := KinematicCollision3D.new()
static var ledge := Vector3.ZERO
static var lip := Vector3.ZERO


static func _meta(col: Object, key: String, def):
	return col.get_meta(key, def) if col and col.has_meta(key) else def


## Is there a wall in front of feet `p` along (dx, dz) at chest height (+dy) within reach? Fills `wall`.
static func probe(P, p: Vector3, dx: float, dz: float, reach: float = REACH, dy: float = CHEST) -> Dictionary:
	wall.ok = false
	wall.col = null
	var l := Vector2(dx, dz).length()
	if l < 1e-5:
		return wall
	dx /= l
	dz /= l
	var o := Vector3(p.x, p.y + dy, p.z)
	var hit: Dictionary = P.ray(o, o + Vector3(dx, 0, dz) * (R + reach), false)
	if hit.is_empty():
		return wall
	var col: Object = hit.collider
	var c = _meta(col, "climb", true)
	if c is bool and c == false:
		return wall
	var n: Vector3 = hit.normal
	var h := Vector2(n.x, n.z).length()
	if h < 0.3:
		return wall
	var terrain: bool = bool(_meta(col, "terrain", false)) or (col is Node and (col as Node).name == "terrain")
	# land that a hill merely rises past her chest is walked up, not climbed
	if acos(clampf(n.y, -1.0, 1.0)) < WALK + 0.02:
		return wall
	# thin cylinders (trunks, posts) are not walls
	var shp: RID = PhysicsServer3D.body_get_shape(hit.rid, hit.shape) if hit.rid.is_valid() else RID()
	if shp.is_valid() and PhysicsServer3D.shape_get_type(shp) == PhysicsServer3D.SHAPE_CYLINDER:
		var d = PhysicsServer3D.shape_get_data(shp)
		if d is Dictionary and float(d.get("radius", 9.0)) < MIN_R:
			return wall
	var nx := n.x / h
	var nz := n.z / h
	if -(nx * dx + nz * dz) < 0.45:
		return wall
	var dist := (hit.position as Vector3 - o).length()
	if dist < 0.05:
		return wall
	wall.ok = true
	wall.kind = "ladder" if c is String and c == "ladder" else ("terrain" if terrain else "collider")
	wall.dist = dist
	wall.nx = nx
	wall.nz = nz
	wall.col = col
	wall.eave = bool(_meta(col, "eave", false))
	return wall


## Where she would stand past a ledge: fills `ledge`, true when there is a floor within reach of her hands.
static func find_ledge(P, p: Vector3, nx: float, nz: float, dist: float, hands_y: float) -> bool:
	for k in 4:
		var s := dist + 0.45 + k * 0.25
		var x := p.x - nx * s
		var z := p.z - nz * s
		var hit: Dictionary = P.ray(Vector3(x, hands_y + 0.5, z), Vector3(x, p.y + 0.3, z), true)
		if hit.is_empty():
			continue
		var g: float = (hit.position as Vector3).y
		if g > hands_y + 0.45 or g < p.y + 0.35:
			continue
		if (hit.normal as Vector3).y < cos(WALK):
			continue
		# Test the whole capsule at the actual landing, including its
		# rounded feet. A thin bevel can look walkable to a single ray
		# even as the next face cuts into both knees.
		var t: Transform3D = P.body.global_transform
		t.origin = Vector3(x, g + 0.38, z)
		if P.body.test_move(t, Vector3.ZERO, null, 0.001, true):
			continue
		if not P.body.test_move(t, Vector3.DOWN * 0.46, floor_hit):
			continue
		var stand := t.origin + floor_hit.get_travel()
		if floor_hit.get_normal().y < cos(WALK) or stand.y > hands_y + 0.45:
			continue
		if _behind(P, p, stand, hands_y + 0.5):
			continue
		ledge = stand
		lip = Vector3(p.x - nx * dist, g, p.z - nz * dist)
		return true
	return false


## The face goes on up between her and that floor. A rock or a slope of stones that runs on inside a hill has a top there
## too, and she climbed into the hill onto it. (Over a railing the way is free as high as she reaches.)
static func _behind(P, p: Vector3, stand: Vector3, top: float) -> bool:
	for y: float in [stand.y + 0.6, top]:
		if P.ray(Vector3(p.x, y, p.z), Vector3(stand.x, y, stand.z), true).is_empty():
			return false
	return true


static func start_climb(P, w: Dictionary, how: String) -> bool:
	var C: Dictionary = P.climb
	C.nx = w.nx; C.nz = w.nz; C.kind = w.kind; C.col = w.col; C.eave = w.eave
	C.jump_t = 0.0; C.eave_told = false; C.t = 0.0
	var p: Vector3 = P.pos
	P.move_to(Vector3(p.x + w.nx * (GAP - w.dist), p.y, p.z + w.nz * (GAP - w.dist)))
	P.vel = Vector3.ZERO
	P.yaw = atan2(-w.nx, -w.nz)
	P.set_state("climb")
	P.air_jumps = 1; P.air_dodge = true; P.fall_max_vy = 0.0
	P.sfx("land", 0.35, 1.4)
	G.emit("player:climb", {"on": true, "kind": w.kind, "how": how})
	return true


static func stop_climb(P, why: String) -> void:
	if P.state != "climb":
		return
	P.climb_cd = REGRAB
	P.set_state("air")
	G.emit("player:climb", {"on": false, "why": why})


static func start_mantle(P, from: String) -> void:
	var M: Dictionary = P.mantle
	var p: Vector3 = P.pos
	M.t = 0.0; M.a = p; M.b = ledge
	M.edge = lip
	M.dur = MANTLE_T * clampf(0.55 + (ledge.y - p.y) / 2.4, 0.6, 1.25)
	P.vel = Vector3.ZERO
	P.yaw = atan2(ledge.x - p.x, ledge.z - p.z)
	P.set_state("climb")
	P.climb.kind = "mantle"
	P.act("climb", {"restart": true, "fade": 0.08})
	P.sfx("jump", 0.5, 0.85)
	G.emit("player:mantle", {"from": from, "rise": snappedf(ledge.y - p.y, 0.01)})


## A lower course of masonry or the convex base of a boulder can
## meet her shins before her chest. A straight collision would lose
## the upward part of every tick. Finish along the contacted plane,
## stopping at a ceiling or when the correction would reverse input.
static func _hug(P, goal: Vector3, vertical: float) -> void:
	var motion: Vector3 = goal - P.pos
	for i in 3:
		if motion.length_squared() <= 1e-10:
			return
		var hit: KinematicCollision3D = P.body.move_and_collide(motion)
		if not hit or absf(vertical) < 0.01:
			return
		var normal := hit.get_normal()
		if absf(normal.y) > 0.86:
			return
		var tangent := hit.get_remainder().slide(normal)
		if tangent.y * vertical <= 0.0:
			return
		# Do not convert an inward snap into a boost on a slanted face.
		motion = tangent.limit_length(absf(hit.get_remainder().y) * 1.15)


## One tick on a wall (or in a mantle).
static func step(dt: float, P, I: Dictionary) -> void:
	var C: Dictionary = P.climb
	var p: Vector3 = P.pos
	if C.kind == "mantle":
		var M: Dictionary = P.mantle
		M.t += dt
		var k := clampf(M.t / M.dur, 0.0, 1.0)
		# Pull up before crossing the lip. Hold the last part of the clip for the step.
		var ky := smoothstep(0.0, 0.70, k)
		var kx := smoothstep(0.13, 0.99, k)
		var a: Vector3 = M.a
		var b: Vector3 = M.b
		P.set_pos(Vector3(lerpf(a.x, b.x, kx), lerpf(a.y, b.y, ky), lerpf(a.z, b.z, kx)))
		if k >= 1.0:
			P.set_pos(b)
			P.set_state("ground")
			P.ground_y = b.y
			P.vel = Vector3.ZERO
			P.climb_cd = 0.2
			G.emit("player:climb", {"on": false, "why": "mantle"})
		return
	var st: Stamina = P.stam
	var ladder: bool = C.kind == "ladder"
	if I.down or I.dodge:
		stop_climb(P, "drop")
		P.vel = Vector3(C.nx * 1.2, 0, C.nz * 1.2)
		return
	if I.jump_p and C.jump_t <= 0.0:
		if I.my < -0.5:   # kick off backwards
			stop_climb(P, "kick")
			P.vel = Vector3(C.nx * 5.5, 6.0, C.nz * 5.5)
			P.yaw = atan2(C.nx, C.nz)
			P.act("jump", {"restart": true, "next": "fall"})
			G.emit("player:jump", {"air": false, "wall": true})
			return
		if ladder or st.spend(Stamina.CLIMB_JUMP):
			C.jump_t = JUMP_T
			var l := Vector2(I.mx, maxf(0.0, I.my)).length()
			if l < 1e-4:
				l = 1.0
			C.jx = I.mx / l if I.wish > 0.0 else 0.0
			C.jy = maxf(0.0, I.my) / l if I.wish > 0.0 else 1.0
			if C.jx == 0.0 and C.jy == 0.0:
				C.jy = 1.0
			P.fx("dust", p, {"scale": 0.4})
			P.sfx("jump", 0.6)
			G.emit("player:jump", {"air": false, "climb": true})
	if not ladder and (st.winded or st.value <= 0.0):
		stop_climb(P, "winded")
		return
	var rx: float = C.nz
	var rz: float = -C.nx
	var vu: float
	var vs: float
	if C.jump_t > 0.0:
		# Integrate the falling launch speed exactly, including its last fractional tick.
		var remain: float = maxf(0.0, C.jump_t - dt)
		var v: float = JUMP * (C.jump_t * C.jump_t - remain * remain) / (JUMP_T * JUMP_T * dt)
		vu = C.jy * v
		vs = C.jx * v
		C.jump_t = remain
	else:
		vu = I.my * ((LADDER if ladder else UP) if I.my > 0.0 else (LADDER if ladder else DOWN))
		vs = 0.0 if ladder else I.mx * SIDE
	var moving := absf(vu) + absf(vs) > 0.05
	if not ladder:
		var rain: float = Stamina.RAIN if C.kind == "terrain" and P.rain_at(p) > 0.48 else 1.0
		st.drain((Stamina.CLIMB if moving and C.jump_t <= 0.0 else Stamina.CLIMB_HOLD) * rain, dt)
	var o := p
	p = Vector3(p.x + rx * vs * dt, p.y + vu * dt, p.z + rz * vs * dt)
	# the top: her hands no longer find the wall while her chest still does
	if vu > 0.0 and not probe(P, p, -C.nx, -C.nz, REACH + 0.25, HANDS).ok and probe(P, p, -C.nx, -C.nz, REACH + 0.25, CHEST).ok:
		if find_ledge(P, p, C.nx, C.nz, GAP, p.y + HANDS + 0.6):
			P.set_pos(p)
			start_mantle(P, "wall")
			return
		if C.eave or wall.eave:
			if not C.eave_told:
				C.eave_told = true
				G.emit("player:eave", {"col": C.col})
			p.y = o.y   # nothing to stand on up there (a roof above the eaves): she hangs at the top
	# keep the wall in front of her (follows curves, corners and the land's bends)
	var w := probe(P, p, -C.nx, -C.nz, REACH + 0.25, CHEST)
	if w.ok:
		var nx := lerpf(C.nx, w.nx, 1.0 - exp(-10.0 * dt))
		var nz := lerpf(C.nz, w.nz, 1.0 - exp(-10.0 * dt))
		var nl := Vector2(nx, nz).length()
		C.nx = nx / nl
		C.nz = nz / nl
		p.x += w.nx * (GAP - w.dist)
		p.z += w.nz * (GAP - w.dist)
		if w.col != C.col:
			C.col = w.col
			C.kind = w.kind
			C.eave = w.eave
	else:
		# no wall at her chest any more: over the top, past an edge sideways (step back), or gone
		if vu > 0.0 and find_ledge(P, p, C.nx, C.nz, GAP - 0.1, p.y + HANDS + 0.3):
			P.set_pos(p)
			start_mantle(P, "top")
			return
		if absf(vs) > 0.05:
			p = Vector3(o.x, maxf(p.y, o.y), o.z)
		elif vu > 0.0:
			p.y = o.y
		else:
			stop_climb(P, "lost")
			return
	_hug(P, p, vu)
	p = P.pos
	C.t += dt
	var g: float = P.ground_below(p.x, p.z, p.y + 0.3)
	if p.y <= g + 0.04:
		var land_h: float = P.height_at(p.x, p.z)
		if vu <= 0.01 or (C.t > 0.4 and (g > land_h + 0.05 or P.ground_normal.y > cos(WALK))):
			P.set_pos(Vector3(p.x, g, p.z))
			P.set_state("ground")
			P.ground_y = g
			P.climb_cd = 0.35
			G.emit("player:climb", {"on": false, "why": "ground"})
			return
		if p.y < g:
			P.set_pos(Vector3(p.x, g, p.z))
	P.yaw = Broom.damp_angle(P.yaw, atan2(-C.nx, -C.nz), 12.0, dt)
	P.vel = Vector3(rx * vs, vu, rz * vs)


## Should she take hold of the wall ahead now? from = ground | air | glide | swim. True if she did (climb or mantle).
static func try_grab(P, I: Dictionary, dt: float, from: String) -> bool:
	if P.climb_cd > 0.0 or not P.control or P.guarding or P.dead or P.dodge_t > 0.0 or G.mode != "play":
		P.wall_push = 0.0
		return false
	var dx: float
	var dz: float
	if from == "ground":
		if I.wish <= 0.0:
			P.wall_push = 0.0
			return false
		dx = I.wx; dz = I.wz
	else:
		dx = I.wx if I.wish > 0.0 else P.vel.x
		dz = I.wz if I.wish > 0.0 else P.vel.z
		if Vector2(dx, dz).length() < 0.2:
			# With no input and a safe floor within reach, let a descending
			# player land. Facing the wall is not itself a grab request.
			# Keep the old reach for active jumps and high falls.
			if from == "air" and I.wish <= 0.0 and P.vel.y <= 0.0 and P.pos.y - P.ground_y <= HANDS:
				P.wall_push = 0.0
				return false
			dx = sin(P.yaw); dz = cos(P.yaw)
	var p: Vector3 = P.pos
	var fy: float = p.y - 0.75 if from == "swim" else p.y
	var fp := Vector3(p.x, fy, p.z)
	var w := probe(P, fp, dx, dz, 0.25 if from == "ground" else REACH)
	# a low wall (above a step, below her chest): only ever climbed over, never clung to
	var low := false
	if not w.ok and from == "ground":
		w = probe(P, fp, dx, dz, 0.25, CHEST - 0.5)
		low = w.ok
	if not w.ok:
		P.wall_push = 0.0
		return false
	var facing: float = -(w.nx * dx + w.nz * dz) / maxf(1e-4, Vector2(dx, dz).length())
	if facing < 0.55:
		P.wall_push = 0.0
		return false
	if from == "ground":
		P.wall_push += dt
		if P.wall_push < PUSH:
			return false
	var room: float = BANK if from == "swim" else (1.3 if from == "ground" else VAULT)
	if find_ledge(P, fp, w.nx, w.nz, w.dist, fy + room) and ledge.y - fy <= room + 0.05:
		if from != "swim" and from != "ground" and P.vel.y > 4.0:
			return false   # still rising: wait for the top of the jump
		P.wall_push = 0.0
		start_mantle(P, from)
		return true
	if low:
		# A face sloping away from her feet looks like a short step at
		# first. After sustained pressure and a failed vault, let the
		# hands reach a little farther over the lip. A railing with clear
		# air above it must still never become a hanging surface.
		var knee := Vector2(w.nx, w.nz)
		w = probe(P, fp, dx, dz, REACH)
		if not w.ok or knee.dot(Vector2(w.nx, w.nz)) < 0.86:
			return false
	if not P.stam.can() and w.kind != "ladder":
		if from == "ground" and not P.wind_told:
			P.wind_told = true
			G.emit("player:climb", {"on": false, "why": "winded"})
		return false
	P.wind_told = false
	P.wall_push = 0.0
	if from == "swim":
		# Start above the -0.30 m swim re-entry threshold, including on a high pool.
		P.set_pos(Vector3(p.x, P.water_surface_at(p.x, p.z) - 0.24, p.z))
	return start_climb(P, w, from)
