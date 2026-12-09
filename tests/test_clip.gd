extends RefCounted
## Clipping (穿模) on her body: after N frames of riding, walking, turning and gusts, nothing of the broom passes
## through her coat or skirt, no spring joint (hair, sleeves, coat) sits inside a body collider, and her hands rest on
## the skirt instead of in it. Measured on the skinned meshes (CPU skinning of the posed skeleton, the springs and the
## seat modifier included), so it sees what the camera sees.

var t
var g
var P
var I
var O := Vector3.ZERO
var _sk: Skeleton3D
var _cloth: Array = []     # [{mi, verts, idx, bones, weights, bind_bone, bind_pose, out}]
const CLOTH := ["elaina_overcoat", "elaina_turnback", "elaina_hemWelt", "traveller_coat", "traveller_skirt"]
var verbose := false


func run(t_) -> void:
	t = t_
	verbose = OS.get_cmdline_user_args().has("--clip-verbose")
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	I = g.sys("input")
	if P == null or I == null:
		t.fail("player and input systems")
		return
	g.mode = "play"
	g.params["broom"] = true
	O = P.use_arena()
	for outfit in ["elaina", "apprentice"]:
		await P.set_outfit(outfit, true)
		await _ticks(5)
		_bind()
		await _stand(outfit)
		await _cast(outfit)
		await _ride(outfit)
	await _people()
	I.sim_release_all()
	P.use_world()
	print("  [clip] spring joints inside a body collider they feel: %d at worst (%s)" % [_joint_worst, _joint_at])
	t.eq(_joint_worst, 0, "no spring joint sits inside a body collider (standing, walking, turning, a gust, riding)")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


## The cloth meshes of the current rig and their skins, read once per outfit.
func _bind() -> void:
	_cloth.clear()
	var a = P.actor
	_sk = a.skeleton
	_gp.clear()
	_sk.skeleton_updated.connect(_snap)
	_bind_springs(a)
	for mi in a.model.find_children("*", "MeshInstance3D", true, false):
		if not (mi.name in CLOTH or mi.name.contains("hat") or (verbose and mi.name == "akari_body")) or mi.skin == null:
			continue
		var m: Mesh = mi.mesh
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var e := {"mi": mi, "verts": arr[Mesh.ARRAY_VERTEX], "idx": arr[Mesh.ARRAY_INDEX], "bones": arr[Mesh.ARRAY_BONES],
				"weights": arr[Mesh.ARRAY_WEIGHTS], "out": PackedVector3Array()}
			if e.idx == null or (e.idx as PackedInt32Array).is_empty():
				var n := (e.verts as PackedVector3Array).size()
				var ii := PackedInt32Array()
				for i in n:
					ii.append(i)
				e.idx = ii
			var o := PackedVector3Array()
			o.resize((e.verts as PackedVector3Array).size())
			e.out = o
			var sk: Skin = mi.skin
			var bb := PackedInt32Array()
			var bp: Array[Transform3D] = []
			for b in sk.get_bind_count():
				var nm := sk.get_bind_name(b)
				bb.append(_sk.find_bone(nm) if nm != "" else sk.get_bind_bone(b))
				bp.append(sk.get_bind_pose(b))
			e.bind_bone = bb
			e.bind_pose = bp
			_cloth.append(e)


## Skinned vertices in skeleton space.
## The skeleton restores its animated pose after drawing, so the pose the skin was drawn with (springs and seat
## modifiers applied) is only readable inside skeleton_updated: copy it there.
var _gp: Array[Transform3D] = []

func _snap() -> void:
	_gp.resize(_sk.get_bone_count())
	for b in _sk.get_bone_count():
		_gp[b] = _sk.get_bone_global_pose(b)

func _skin_all() -> void:
	var gp := _gp
	if gp.size() != _sk.get_bone_count():
		_snap()
	for e in _cloth:
		var V: PackedVector3Array = e.verts
		var B: PackedInt32Array = e.bones
		var W: PackedFloat32Array = e.weights
		var out: PackedVector3Array = e.out
		var per := B.size() / maxi(1, V.size())
		var bb: PackedInt32Array = e.bind_bone
		var bp: Array = e.bind_pose
		for i in V.size():
			var p := Vector3.ZERO
			for k in per:
				var w := W[i * per + k]
				if w <= 0.0:
					continue
				var j := B[i * per + k]
				p += (gp[bb[j]] * (bp[j] as Transform3D) * V[i]) * w
			out[i] = p
		e.out = out


## Coat / skirt triangles the segment a-b (skeleton space) passes through.
func _crossings(a: Vector3, b: Vector3, hat := false) -> int:
	var n := 0
	for e in _cloth:
		if e.mi.name == "akari_body" or (e.mi.name as String).contains("hat") != hat:
			continue
		var out: PackedVector3Array = e.out
		var idx: PackedInt32Array = e.idx
		for k in range(0, idx.size(), 3):
			var hit = Geometry3D.segment_intersects_triangle(a, b, out[idx[k]], out[idx[k + 1]], out[idx[k + 2]])
			if hit != null:
				n += 1
				if verbose:
					var hp: Vector3 = _hinv * (hit as Vector3)
					print("    %s at z %.2f  tri bones %s" % [e.mi.name, hp.z, _tri_bones(e, idx[k])])
	return n


var _hinv := Transform3D.IDENTITY

## (verbose) the bones that carry a vertex, heaviest first
func _tri_bones(e: Dictionary, i: int) -> String:
	var B: PackedInt32Array = e.bones
	var W: PackedFloat32Array = e.weights
	var per := B.size() / maxi(1, (e.verts as PackedVector3Array).size())
	var s := ""
	for k in per:
		if W[i * per + k] > 0.05:
			s += "%s %.2f " % [_sk.get_bone_name((e.bind_bone as PackedInt32Array)[B[i * per + k]]).trim_prefix("J_Sec_").trim_prefix("J_Bip_"), W[i * per + k]]
	return s


## The broom's shaft axis and four lines through the twig bundle, in skeleton space: [[a, b, what], …]
func _broom_lines() -> Array:
	var hx: Transform3D = _sk.global_transform.affine_inverse() * P._broom_holder.global_transform.orthonormalized()
	_hinv = hx.affine_inverse()
	var L := [[hx * Vector3(0.006, -0.004, -0.45), hx * Vector3(0.006, -0.004, 0.7), "shaft"]]
	for o in [Vector2(0.02, 0.0), Vector2(-0.02, 0.0), Vector2(0.0, 0.02), Vector2(0.0, -0.02)]:   # its surface
		L.append([hx * Vector3(0.006 + o.x, -0.004 + o.y, -0.45), hx * Vector3(0.006 + o.x, -0.004 + o.y, 0.7), "shaft", o])
	for o in [Vector2(0.06, 0.04), Vector2(-0.06, 0.04), Vector2(0.0, 0.09), Vector2(0.0, -0.03)]:
		L.append([hx * Vector3(o.x * 0.4, o.y * 0.4, -0.5), hx * Vector3(o.x, o.y, -0.95), "twigs"])
	return L


func _ride(outfit: String) -> void:
	await _place(Vector3(O.x - 90.0, 0.0, O.z - 60.0), 0.6)
	I.sim_tap("broom")
	await _ticks(40)
	t.ok(P.on_broom, "%s: mounted" % outfit)
	I.sim_move(0, 1)
	var worst := {"shaft": 0, "twigs": 0}
	var at := {"shaft": "", "twigs": ""}
	var cam = g.sys("camera")
	for f in 300:
		await t.physics_frame
		P.mana = P.max_mana
		var phase := "cruise"
		if f >= 120 and f < 210:
			phase = "weave"
			if cam:
				cam.yaw = 0.6 + PI + 0.6 * sin(f * 0.07)
		elif f >= 210:
			phase = "boost"
			I.sim_down("sprint")
		if f % 15 != 14 or f < 45:
			continue
		await t.process_frame
		_skin_all()
		_joints_inside("%s %s f%d" % [outfit, phase, f])
		var c := {"shaft": 0, "twigs": 0}
		for l in _broom_lines():
			var nl := _crossings(l[0], l[1])
			c[l[2]] += nl
			if verbose and nl > 0 and l.size() > 3:
				print("    ^ shaft surface line at %s" % [l[3]])
		for k in c:
			if c[k] > worst[k]:
				worst[k] = c[k]
				at[k] = "%s f%d" % [phase, f]
		if verbose:
			print("  [clip] %s %s f%d shaft %d twigs %d" % [outfit, phase, f, c.shaft, c.twigs])
			if f == 119:
				_dump_chains()
				_body_report()
				_perf()
	I.sim_up("sprint")
	I.sim_move(0, 0)
	print("  [clip] %s riding: coat triangles crossed by the shaft %d (%s), by the twigs %d (%s)" % [outfit, worst.shaft, at.shaft, worst.twigs, at.twigs])
	t.eq(worst.shaft, 0, "%s riding: the shaft passes through no coat / skirt triangle" % outfit)
	t.eq(worst.twigs, 0, "%s riding: the twig bundle passes through no coat / skirt triangle" % outfit)
	P.dismount_broom("test")
	await _ticks(30)


## Spring joints and the body colliders each chain feels (not the broom, not her hands or a held prop: those are
## meant to be touched): [{"name", "joints": PackedInt32Array, "cols": [[bone, Transform3D offset, half, radius]]}]
var _chains_sp: Array = []
var _joint_worst := 0
var _joint_at := ""

func _bind_springs(a) -> void:
	_chains_sp.clear()
	var sp: SpringBoneSimulator3D = a.springs
	if sp == null:
		return
	var body: Array = []
	for c in sp.get_children():
		if c is SpringBoneCollisionCapsule3D and not (str(c.name).begins_with("col_prop") or str(c.name).begins_with("broom")):
			body.append(c)
	for i in sp.setting_count:
		var ex := {}
		for k in sp.get_exclude_collision_count(i):
			ex[str(sp.get_exclude_collision_path(i, k))] = true
		var cols: Array = []
		for c in body:
			if not ex.has(str(c.name)) and _sk.find_bone(c.bone_name) >= 0:
				cols.append([_sk.find_bone(c.bone_name), Transform3D(Basis(c.rotation_offset), c.position_offset), c.mid_height * 0.5, c.radius])
		var joints := PackedInt32Array()
		var b := _sk.find_bone(sp.get_root_bone_name(i))
		var e := _sk.find_bone(sp.get_end_bone_name(i))
		var chain := PackedInt32Array()
		while b >= 0:
			chain.append(b)
			if b == e:
				break
			var nx := -1
			for ch in _sk.get_bone_children(b):
				nx = ch
				break
			b = nx
		for k in range(1, chain.size()):   # the root is the bone's own joint on the body: not simulated
			joints.append(chain[k])
		_chains_sp.append({"name": sp.get_root_bone_name(i), "joints": joints, "cols": cols})
	if verbose:
		var nj := 0
		var nc := 0
		for ch in _chains_sp:
			nj += (ch.joints as PackedInt32Array).size()
			nc += (ch.joints as PackedInt32Array).size() * (ch.cols as Array).size()
		print("  [clip] springs: %d chains, %d joints, %d joint-collider pairs checked" % [_chains_sp.size(), nj, nc])


## spring joints deeper than 1.5 cm inside a body collider they feel, this frame
func _joints_inside(where: String) -> int:
	var n := 0
	for ch in _chains_sp:
		for j in (ch.joints as PackedInt32Array):
			var p: Vector3 = _gp[j].origin
			for c in ch.cols:
				var x: Transform3D = _gp[c[0]] * (c[1] as Transform3D)
				var ax := x.basis.y.normalized() * float(c[2])
				var q := Geometry3D.get_closest_point_to_segment(p, x.origin - ax, x.origin + ax)
				if p.distance_to(q) < float(c[3]) - 0.015:
					n += 1
					if verbose:
						print("    joint %s inside a collider on %s (%.3f < %.3f) %s" % [_sk.get_bone_name(j), _sk.get_bone_name(c[0]), p.distance_to(q), c[3], where])
					break
	if n > _joint_worst:
		_joint_worst = n
		_joint_at = where
	return n


## Standing (the clasp: hands together in front, the wand in the right) and walking with turns: her hands (wrist to
## finger tips) and the wand pass through no coat / skirt triangle.
func _stand(outfit: String) -> void:
	await _place(Vector3(O.x - 90.0, 0.0, O.z - 60.0), 0.6)
	var worst := {"hands": 0, "wand": 0}
	var at := {"hands": "", "wand": ""}
	var cam = g.sys("camera")
	var wand: Node3D = P.actor.find_child("wand", true, false)
	var hr := _sk.find_bone("J_Bip_R_Hand")
	var hl := _sk.find_bone("J_Bip_L_Hand")
	var fr := _sk.find_bone("J_Bip_R_LowerArm")
	var fl := _sk.find_bone("J_Bip_L_LowerArm")
	for f in 330:
		await t.physics_frame
		var phase := "idle"
		if f >= 150 and f < 270:
			phase = "walk"
			I.sim_move(0, 1)
			if cam:
				cam.yaw = 0.6 + PI + 0.9 * sin(f * 0.05)
		elif f >= 270:
			phase = "stop + gust"
			I.sim_move(0, 0)
			if f == 270 and g.sys("fx"):
				g.sys("fx").gust(P.pos + Vector3(0.6, 0.2, 0.4), Vector3(-0.6, 0.8, -0.4).normalized(), 12.0, 1.0, 3.5)
		if f % 15 != 14 or f < 75:
			continue
		await t.process_frame
		_skin_all()
		_joints_inside("%s %s f%d" % [outfit, phase, f])
		var c := {"hands": 0, "wand": 0}
		# each line also 2 cm toward her (the hand's half thickness; the wand's radius and a little)
		var hip: Vector3 = _gp[_sk.find_bone("J_Bip_C_Hips")].origin
		for pr in [[hr, fr], [hl, fl]]:
			var h: Vector3 = _gp[pr[0]].origin
			var d: Vector3 = (h - _gp[pr[1]].origin).normalized()
			var n := Vector3(h.x - hip.x, 0.0, h.z - hip.z).normalized() * 0.02
			c.hands += _crossings(h, h + d * 0.09) + _crossings(h - n, h + d * 0.09 - n)
			if verbose and phase == "stop":
				print("    hand %s at %s from the hips, pointing %s" % [_sk.get_bone_name(pr[0]), h - hip, d])
		if wand:
			var wx: Transform3D = _sk.global_transform.affine_inverse() * wand.global_transform
			var a := wx * Vector3(0, -0.025, 0)
			var b := wx * Vector3(0, 0.265, 0)
			var n := Vector3(a.x - hip.x, 0.0, a.z - hip.z).normalized() * 0.015
			c.wand += _crossings(a, b) + _crossings(a - n, b - n)
			if verbose and f == 134:
				print("    wand in hips space: butt %s tip %s" % [a - hip, b - hip])
		for k in c:
			if c[k] > worst[k]:
				worst[k] = c[k]
				at[k] = "%s f%d" % [phase, f]
		if verbose:
			print("  [clip] %s %s f%d hands %d wand %d" % [outfit, phase, f, c.hands, c.wand])
	I.sim_move(0, 0)
	print("  [clip] %s standing / walking: coat triangles crossed by her hands %d (%s), by the wand %d (%s)" % [outfit, worst.hands, at.hands, worst.wand, at.wand])
	t.eq(worst.hands, 0, "%s standing / walking: her hands pass through no coat / skirt triangle" % outfit)
	t.eq(worst.wand, 0, "%s standing / walking: the wand passes through no coat / skirt triangle" % outfit)


## Spells with the wand up (raise, channel, summon, sun, moon, throw): the wand and her hands pass through no triangle
## of her hat (its brim).
func _cast(outfit: String) -> void:
	await _place(Vector3(O.x - 90.0, 0.0, O.z - 60.0), 0.6)
	var wand: Node3D = P.actor.find_child("wand", true, false)
	var hr := _sk.find_bone("J_Bip_R_Hand")
	var hl := _sk.find_bone("J_Bip_L_Hand")
	var fr := _sk.find_bone("J_Bip_R_LowerArm")
	var fl := _sk.find_bone("J_Bip_L_LowerArm")
	var worst := 0
	var at := ""
	for clip in ["cast_raise", "cast_channel", "cast_summon", "cast_sun", "cast_moon", "cast_throw", "cast_wind", "cast_thunder"]:
		if not P.actor.play(clip, {"restart": true}):
			continue
		for f in 60:
			await t.physics_frame
			if f % 6 != 5:
				continue
			await t.process_frame
			_skin_all()
			var n := 0
			for pr in [[hr, fr], [hl, fl]]:
				var h: Vector3 = _gp[pr[0]].origin
				var d: Vector3 = (h - _gp[pr[1]].origin).normalized()
				n += _crossings(_gp[pr[1]].origin, h + d * 0.09, true)
			if wand:
				var wx: Transform3D = _sk.global_transform.affine_inverse() * wand.global_transform
				n += _crossings(wx * Vector3(0, -0.025, 0), wx * Vector3(0, 0.265, 0), true)
			if n > worst:
				worst = n
				at = "%s f%d" % [clip, f]
		P.actor.play("idle")
		await _ticks(20)
	print("  [clip] %s casting: hat triangles crossed by her forearms, hands and the wand %d (%s)" % [outfit, worst, at])
	t.eq(worst, 0, "%s casting: forearms, hands and wand pass through no part of her hat" % outfit)


## Two story people put on the same spot next to her (a walk or two anchors too close): they are drawn apart, from
## her and from each other.
func _people() -> void:
	var C = g.sys("cast")
	if C == null:
		return
	await _place(Vector3(O.x - 90.0, 0.0, O.z - 60.0), 0.6)
	var ids := ["mother", "father"]
	var spot: Vector3 = P.pos + Vector3(0.25, 0.0, 0.1)
	C.stage(true)   # the story's placing for now; then ours (the story ticks the cast only in a started journey: here we do)
	for id in ids:
		var n = C.get_npc(id)
		if n == null:
			t.fail("cast person %s" % id)
			return
		n.anchor = "test"
		n.pos = spot
		n.walking = true
	var ok := false
	for f in 900:
		await t.process_frame
		C.tick(1.0 / 60.0)
		if C.actor("mother") != null and C.actor("father") != null:
			ok = true
			break
	if not ok:
		t.fail("cast people did not load")
		return
	for f in 90:
		await t.process_frame
		C.tick(1.0 / 60.0)
	var a: Vector3 = C.get_npc("mother").holder.global_position
	var b: Vector3 = C.get_npc("father").holder.global_position
	var hp: Vector3 = P.pos
	var dab := Vector2(a.x - b.x, a.z - b.z).length()
	var dah := minf(Vector2(a.x - hp.x, a.z - hp.z).length(), Vector2(b.x - hp.x, b.z - hp.z).length())
	print("  [clip] two people on one spot by her: %.2f m apart, %.2f m from her" % [dab, dah])
	t.ok(dab > 0.45 and dah > 0.65, "people put on one spot next to her are drawn apart (%.2f m, %.2f m from her)" % [dab, dah])
	for id in ids:
		C.get_npc(id).walking = false
	C.stage(true)


## (verbose) main-thread cost of the GDScript pose layers on her, riding at cruise: each run 300 times in place
func _perf() -> void:
	var a = P.actor
	var mods := [["pose", a.pose], ["seat_lift", P._seat_lift], ["seat_drape", P._seat_drape]]
	for m in mods:
		if m[1] == null:
			continue
		var t0 := Time.get_ticks_usec()
		for i in 300:
			m[1]._process_modification_with_delta(1.0 / 60.0)
		print("  [clip] perf %s: %.3f ms a frame" % [m[0], (Time.get_ticks_usec() - t0) / 300.0 / 1000.0])
	var sp: SpringBoneSimulator3D = a.springs
	var nc := 0
	for c in sp.get_children():
		if c is SpringBoneCollision3D:
			nc += 1
	print("  [clip] springs: %d settings, %d colliders" % [sp.setting_count, nc])


## (verbose) how her body sits on the shaft: body triangles the shaft crosses, and her lowest point over it
func _body_report() -> void:
	for e in _cloth:
		if e.mi.name != "akari_body":
			continue
		var hx: Transform3D = _sk.global_transform.affine_inverse() * P._broom_holder.global_transform.orthonormalized()
		var inv := hx.affine_inverse()
		var out: PackedVector3Array = e.out
		var idx: PackedInt32Array = e.idx
		var n := 0
		var a := hx * Vector3(0.006, -0.004, -0.45)
		var b := hx * Vector3(0.006, -0.004, 0.7)
		for k in range(0, idx.size(), 3):
			var hit = Geometry3D.segment_intersects_triangle(a, b, out[idx[k]], out[idx[k + 1]], out[idx[k + 2]])
			if hit != null:
				n += 1
				print("    body at z %.2f  %s" % [(inv * (hit as Vector3)).z, _tri_bones(e, idx[k])])
		var low := 9.0
		var lz := 0.0
		for v in out:
			var h := inv * v
			if absf(h.x - 0.006) < 0.03 and h.z > -0.3 and h.z < 0.3 and h.y > -0.2 and h.y < low:
				low = h.y
				lz = h.z
		print("    body: shaft crosses %d triangles; lowest point over the shaft y %.3f at z %.2f" % [n, low, lz])


## (verbose) every coat / skirt chain joint in the broom's frame: x her right(-)/left(+), y up from the shaft axis,
## z along the shaft (+ ahead).
func _dump_chains() -> void:
	var hx: Transform3D = _sk.global_transform.affine_inverse() * P._broom_holder.global_transform.orthonormalized()
	var inv := hx.affine_inverse()
	for b in _sk.get_bone_count():
		var nm := _sk.get_bone_name(b)
		if nm.find("Hakama") >= 0 or nm.find("Skirt") >= 0 or nm.find("SashTail") >= 0 or nm == "J_Bip_C_Hips" or nm.find("UpperLeg") >= 0 or nm.find("LowerLeg") >= 0:
			var p := inv * _gp[b].origin
			print("    %-24s x%6.3f y%6.3f z%6.3f" % [nm, p.x, p.y, p.z])


func _place(p: Vector3, yaw: float) -> void:
	I.sim_release_all()
	await _ticks(2)
	P.teleport(Vector3(p.x, P.ground_y_at(p.x, p.z, 1000.0), p.z))
	P.vel = Vector3.ZERO
	P.yaw = yaw
	var cam = g.sys("camera")
	if cam:
		cam.set_behind(yaw)
		cam.snap()
	await _ticks(20)
