extends RefCounted
## Nobody looks under her hems. In every motion of hers, from every place the game's camera can take round her, no line of sight
## reaches the upper legs under the skirt: her own cloth, boots and legs are always in the way. Measured on the drawn pose (the skinned
## meshes with springs, pleats and seat), without a picture. On the ground the camera stays over the ground, on the water over the
## water, in the air it may hang as far below her as camera.gd lets it (PITCH), on a wall as far as its short arm falls behind her
## (WALL) and never beside the wall. Under the nightdress there is no body between the shins and the belt, so nothing to count.

const Lens := preload("res://systems/camera/camera.gd")
const PITCH := 1.05            # rad: how far below her the orbit goes (camera.gd _orbit)
const WALL := 0.70             # rad: … behind a climber; the arm hangs 0.7 m under the pivot, which lags in a leap
const LENS := 0.22             # m: the lowest the lens comes over the ground
const FAR := 2.6               # m: from her hips to the lens
const TURNS := 12              # places round her at each height
const COVER := 0.15            # m of the leg under the hip joint nobody ever sees
const SLACK := 0.004           # share of the lines that may graze a hem

const Lap := preload("res://actors/lap_drape.gd")
const Air := preload("res://systems/winds/air.gd")

var t
var g
var P
var I
var O := Vector3.ZERO
var sk: Skeleton3D
var gp: Array[Transform3D] = []
var parts: Array = []
var marks := []                # [part, vertex]: the points nobody may see
var board := false
var seen_at := []              # [part, vertex] of what was seen in the last look
var eyes := {}                 # … and from where, how many lines
var _air := []                 # the winds of a column, until the next motion


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	g.mode = "play"
	g.params["broom"] = true
	P = g.sys("player")
	I = g.sys("input")
	O = P.use_arena()
	var combat = g.sys("combat")
	combat.set_physics_process(false)
	var only := PackedStringArray()          # --hems=fall,broom: these motions only
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hems="):
			only = arg.trim_prefix("--hems=").split(",")
	for outfit in ["elaina", "apprentice", "voile"]:
		await P.set_outfit(outfit, true)
		await _ticks(5)
		_bind()
		for motion in _motions():
			if only and not str(motion[0]) in only:
				continue
			await _watch(outfit, motion)
		sk.skeleton_updated.disconnect(_snap)
	I.sim_release_all()
	combat.set_physics_process(true)
	P.use_world()
	parts.clear()
	marks.clear()
	gp.clear()
	await t.settle_crowds()


## name, what starts it, when it is looked at (s after the start), where she begins (m in the arena, her heading)
func _motions() -> Array:
	return [
		["stand", func(): pass, [0.5]],
		["walk", func(): I.sim_move(0, 0.25), [0.9, 1.05, 1.2, 1.35, 1.5, 1.65]],
		["run", func(): I.sim_move(0, 1), [1.0, 1.08, 1.16, 1.24, 1.32, 1.40]],
		["sprint", func():
			I.sim_move(0, 1)
			I.sim_down("sprint"), [1.2, 1.27, 1.34, 1.41, 1.48]],
		["jump", func(): _hold("jump", 0.35), [0.10, 0.2, 0.3, 0.42, 0.55, 0.66, 0.75]],
		["runjump", func():
			I.sim_move(0, 1)
			await _ticks(40)
			_hold("jump", 0.35), [0.10, 0.2, 0.3, 0.42, 0.55, 0.66, 0.75]],
		["fall", func(): P.teleport(P.pos + Vector3.UP * 9.0, false), [0.3, 0.6, 0.9, 1.2]],
		["dodge", func(): _dodge(0.0), [0.03, 0.08, 0.2, 0.34, 0.42, 0.5, 0.6]],
		["dodge_l", func(): _dodge(PI / 2), [0.03, 0.08, 0.2, 0.34, 0.42, 0.5, 0.6]],
		["dodge_r", func(): _dodge(-PI / 2), [0.03, 0.08, 0.2, 0.34, 0.42, 0.5, 0.6]],
		["dodge_b", func(): _dodge(PI), [0.03, 0.08, 0.2, 0.34, 0.42, 0.5, 0.6]],
		["hit", func(): P.actor.play("hit", {"restart": true}), [0.06, 0.15, 0.25]],
		["hit_heavy", func(): P.actor.play("hit_heavy", {"restart": true}), [0.1, 0.25, 0.45, 0.65, 0.8]],
		["death", func(): P.actor.play("death", {"restart": true}), [0.3, 0.7, 1.1, 1.6, 2.1]],
		["revive", func(): P.actor.play("revive", {"restart": true}), [0.1, 0.4, 0.8, 1.2]],
		["land_hard", func(): P.actor.play("land_hard", {"restart": true}), [0.1, 0.3, 0.6]],
		["grass", func(): P.stage_seat(P.pos, P.yaw, true), [1.6]],
		["bench", func(): P.stage_seat(P.pos + Vector3(0, 0.064, 0), P.yaw, false), [1.6]],
		["broom", func():
			P.teleport(P.pos + Vector3.UP * 9.0, false)
			P.mount_broom()
			I.sim_move(0, 1), [0.15, 0.4, 0.7, 1.6, 2.2]],
		["boost", func():
			P.teleport(P.pos + Vector3.UP * 9.0, false)
			P.mount_broom()
			I.sim_move(0, 1)
			I.sim_down("sprint"), [1.6, 2.2, 2.8]],
		["dismount", func():
			P.mount_broom()
			await _ticks(60)
			P.dismount_broom("test"), [0.1, 0.25, 0.4, 0.6]],
		["glide", func():
			P.teleport(P.pos + Vector3.UP * 14.0, false)
			await _ticks(6)
			P.set_state("glide")
			I.sim_move(0, 1), [0.3, 0.8, 1.3, 1.8]],
		["slide", func(): P.actor.play("slide"), [0.3, 0.8]],
		["lawn", func(): P.act("sit_ground"), [0.3, 0.9, 1.6]],                     # as the regions seat her, without a mark
		["kneel", func(): P.act("kneel"), [0.3, 0.9, 1.6]],
		["climb", func():
			I.sim_move(0, 1)
			await _hands_on(), [0.05, 0.15, 0.25, 0.35, 0.45, 0.55], Vector3(23.2, 2.0, 0.0), PI / 2],
		["climb_side", func():
			I.sim_move(0, 1)
			await _hands_on()
			I.sim_move(1, 0), [0.15, 0.3, 0.45, 0.6], Vector3(23.2, 2.0, -1.5), PI / 2],
		["climb_down", func():
			I.sim_move(0, 1)
			await _hands_on()
			await _ticks(50)
			I.sim_move(0, -1), [0.1, 0.2, 0.3, 0.4], Vector3(23.2, 2.0, 0.0), PI / 2],
		["climb_hang", func():
			I.sim_move(0, 1)
			await _hands_on()
			await _ticks(30)
			I.sim_move(0, 0), [0.3, 0.9], Vector3(23.2, 2.0, 0.0), PI / 2],
		["climb_leap", func():
			I.sim_move(0, 1)
			await _hands_on()
			_hold("jump", 0.1), [0.05, 0.12, 0.2, 0.3, 0.42], Vector3(23.2, 2.0, 0.0), PI / 2],
		["mantle", func():
			I.sim_move(0, 1)
			await _hands_on("mantle"), [0.05, 0.2, 0.35, 0.5, 0.65, 0.8], Vector3(23.2, 2.0, 0.0), PI / 2],
		["ladder", func():
			I.sim_move(0, 1)
			await _hands_on(), [0.05, 0.2, 0.35, 0.5, 0.65], Vector3(-12.0, 2.0, 13.9), PI],
		["swim", func(): I.sim_move(0, 1), [0.6, 0.85, 1.1, 1.35, 1.6], Vector3(-45.0, 0.0, 0.0), -PI / 2],
		["swim_fast", func():
			I.sim_move(0, 1)
			I.sim_down("sprint"), [0.8, 1.0, 1.2, 1.4], Vector3(-45.0, 0.0, 0.0), -PI / 2],
		["swim_idle", func(): pass, [0.5, 1.2, 1.9], Vector3(-45.0, 0.0, 0.0), -PI / 2],
		["updraft", func():
			_column()
			P.teleport(P.pos + Vector3.UP * 14.0, false)
			await _ticks(6)
			P.set_state("glide")
			I.sim_move(0.4, 0.3), [0.4, 0.8, 1.2, 1.6, 2.0]],
		["updraft_br", func():
			_column()
			P.teleport(P.pos + Vector3.UP * 9.0, false)
			P.mount_broom()
			I.sim_move(0.4, 0.3), [0.7, 1.2, 1.7, 2.2]],
	]


## Until she holds the wall, or is on her way over its edge.
func _hands_on(kind := "") -> void:
	for i in 500:
		await t.physics_frame
		if P.state == "climb" and (kind == "" or P.climb.kind == kind):
			break
	if kind == "":
		await _ticks(20)


## The air of a column at its best, round where she is.
func _column() -> void:
	_air.append(g.sys("elements").add_wind({"kind": "updraft", "pos": P.pos, "radius": 16.0, "height": 90.0, "strength": Air.CORE, "swirl": Air.SWIRL}))


func _dodge(way: float) -> void:
	P.dodge_dir = Vector3(sin(P.yaw + way), 0, cos(P.yaw + way))
	P.dodge_t = P.DODGE_TIME
	P.act("dodge", {"restart": true, "speed": 1.75, "way": Vector3(sin(way), 0, cos(way))})


func _hold(key: String, s: float) -> void:
	I.sim_down(key)
	t.create_timer(s).timeout.connect(func(): I.sim_up(key))


func _watch(outfit: String, motion: Array) -> void:
	var name: String = motion[0]
	var spot: Vector3 = motion[3] if motion.size() > 3 else Vector3(-60.0, 0.0, -60.0)
	var heading: float = motion[4] if motion.size() > 4 else 0.6
	I.sim_release_all()
	for f in _air:
		f.dead = true
		f.duration = 0.0
	_air.clear()
	if P.on_broom:
		P.dismount_broom("test")
	P.stage_seat()
	P.actor.stop("upper", 0.0)
	P.actor.play("idle", {"restart": true, "fade": 0.0})
	P.stam.fill()
	P.teleport(O + spot)
	P.vel = Vector3.ZERO
	P.yaw = heading
	g.sys("camera").set_behind(heading)
	g.sys("camera").snap()
	await _ticks(40)
	board = name == "bench"
	await (motion[1] as Callable).call()
	var f := 0
	var most := 0.0
	var said := ""
	for at: float in motion[2]:
		while f < roundi(at * 60.0):
			await t.physics_frame
			f += 1
		await t.process_frame
		var seen := _look()
		said += " %.2f:%.1f%%%s" % [at, seen[0] * 100.0, ("(" + seen[1] + ")" if seen[0] > SLACK else "")]
		most = maxf(most, seen[0])
	print("[hems] %-10s %-10s%s" % [outfit, name, said])
	t.ok(most <= SLACK, "%s, %s: nobody looks under the hem (%.1f %% of the lines of sight)" % [outfit, name, most * 100.0])


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


func _snap() -> void:
	gp.resize(sk.get_bone_count())
	for b in gp.size():
		gp[b] = sk.get_bone_global_pose(b)


func _bind() -> void:
	parts.clear()
	marks.clear()
	gp.clear()
	sk = P.actor.skeleton
	sk.skeleton_updated.connect(_snap)
	var hip := sk.get_bone_global_rest(sk.find_bone("J_Bip_L_UpperLeg")).origin.y
	for mi: MeshInstance3D in P.actor.model.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or not mi.mesh is ArrayMesh or str(mi.name).contains("hair") or not mi.visible:
			continue
		var binds := []
		var legs := PackedByteArray()
		for b in mi.skin.get_bind_count():
			var nm := mi.skin.get_bind_name(b)
			var at := sk.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(b)
			nm = sk.get_bone_name(at) if at >= 0 else ""
			binds.append([at, mi.skin.get_bind_pose(b)])
			legs.append(int(nm.contains("UpperLeg") or nm.contains("Hips")))
		var m := mi.mesh as ArrayMesh
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if a[Mesh.ARRAY_BONES] == null or v.is_empty():
				continue
			var part := {"mi": mi, "s": s, "v": v, "n": a[Mesh.ARRAY_NORMAL], "i": a[Mesh.ARRAY_INDEX], "b": a[Mesh.ARRAY_BONES], "w": a[Mesh.ARRAY_WEIGHTS],
				"binds": binds, "keys": m.surface_get_blend_shape_arrays(s) if m.get_blend_shape_count() else [], "p": PackedVector3Array()}
			if part.i == null or (part.i as PackedInt32Array).is_empty():
				part.i = PackedInt32Array(range(v.size()))
			parts.append(part)
			# under the skirt: the body and the shorts, from the hip joint down
			if mi.name != &"akari_body" and not (mi.name == &"traveller_skirt" and s == 0):
				continue
			var per: int = (part.b as PackedInt32Array).size() / v.size()
			var step := maxi(1, v.size() / 2600)
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			for i in range(0, v.size(), step):
				if v[i].y < hip - COVER or v[i].y > hip + 0.02:
					continue
				if mi.name == &"traveller_skirt" and absf(uv[i].y - Lap.DARK.y) < 0.0001 and uv[i].x < 0.05:      # the lining, which covers them
					continue
				var most := 0
				for k in per:
					if part.w[i * per + k] > part.w[i * per + most]:
						most = k
				if legs[part.b[i * per + most]]:
					marks.append([parts.size() - 1, i])
	print("[hems] %s: %d parts, %d points under the skirt" % [P.outfit if "outfit" in P else "", parts.size(), marks.size()])


## The share of the lines of sight that end under her skirt, and where from.
func _look() -> Array:
	var faces := PackedVector3Array()
	for part in parts:
		_skin(part)
		var p: PackedVector3Array = part.p
		for i in (part.i as PackedInt32Array):
			faces.append(p[i])
	if board:                            # the plank she sits on, as the benches of this world are made
		var hip := gp[sk.find_bone("J_Bip_C_Hips")].origin
		var corner := [Vector3(-0.6, 0, -0.30), Vector3(0.6, 0, -0.30), Vector3(0.6, 0, 0.13), Vector3(-0.6, 0, 0.13)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			faces.append(Vector3(hip.x, hip.y - Lap.SEAT - 0.004, hip.z) + corner[i])
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	var at: Vector3 = gp[sk.find_bone("J_Bip_C_Hips")].origin
	var up := sk.global_basis.y.normalized()
	var root := sk.global_transform
	var ground: float = P.ground_y_at(P.pos.x, P.pos.z, P.pos.y + 1.0)
	var steps := [0.35, 0.12, -0.18]
	var wall: bool = P.state == "climb" and P.climb.kind != "mantle"
	if wall:
		steps.push_front(WALL)
	elif P.state in ["air", "glide", "broom"] and P.pos.y - ground > 1.2:
		steps = [PITCH, 0.70, 0.35, 0.12, -0.18]
	var seen := 0
	var all := 0
	seen_at.clear()
	eyes.clear()
	var inv := root.affine_inverse()
	for k in TURNS:
		var yaw := TAU * k / TURNS
		if wall and absf(angle_difference(atan2(P.climb.nx, P.climb.nz), yaw)) > Lens.CLIMB_ARC:
			continue
		for pitch: float in steps:
			var eye := root * at + Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * FAR
			var floor_y: float = P.ground_y_at(eye.x, eye.z, P.pos.y + 1.0)
			if P.world_is_water(eye.x, eye.z):
				floor_y = maxf(floor_y, P.water_surface_at(eye.x, eye.z))
			eye.y = maxf(eye.y, floor_y + LENS)
			var lens := inv * eye
			for mark in marks:
				var part: Dictionary = parts[mark[0]]
				var p: Vector3 = part.p[mark[1]]
				all += 1
				var way := (lens - p).normalized()
				if tm.intersect_segment(p + way * 0.004, lens).is_empty():
					seen += 1
					seen_at.append(mark)
					var key := "%d°%s" % [roundi(rad_to_deg(wrapf(yaw - atan2(root.basis.z.x, root.basis.z.z), -PI, PI))), " low" if pitch > 0.5 else ""]
					eyes[key] = eyes.get(key, 0) + 1
	var best := ""
	for key in eyes:
		if best == "" or eyes[key] > eyes[best]:
			best = key
	return [float(seen) / maxf(all, 1.0), "%s %d" % [best, eyes.get(best, 0)]]


func _skin(part: Dictionary) -> void:
	var v: PackedVector3Array = part.v
	var out := PackedVector3Array()
	out.resize(v.size())
	var mats: Array[Transform3D] = []
	for bind in part.binds:
		mats.append(gp[bind[0]] * (bind[1] as Transform3D) if bind[0] >= 0 else Transform3D.IDENTITY)
	var keys := []
	for k in (part.keys as Array).size():
		var w: float = part.mi.get_blend_shape_value(k)
		if absf(w) > 0.001:
			keys.append([part.keys[k][Mesh.ARRAY_VERTEX], w])
	var b: PackedInt32Array = part.b
	var wt: PackedFloat32Array = part.w
	var per := b.size() / v.size()
	for i in v.size():
		var q := v[i]
		for key in keys:
			q += ((key[0] as PackedVector3Array)[i] - v[i]) * float(key[1])
		var p := Vector3.ZERO
		for k in per:
			var w := wt[i * per + k]
			if w > 0.0:
				p += (mats[b[i * per + k]] * q) * w
		out[i] = p
	part.p = out
