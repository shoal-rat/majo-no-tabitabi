extends RefCounted
## Clipping (穿模) on her body: after N frames of riding, walking, turning and gusts, nothing of the broom passes
## through her coat or skirt, no spring joint (hair, sleeves, coat) sits inside a body collider, and her hands rest on
## the skirt instead of in it; standing, hers and the cast's hands rest on the body (hands together, on the hips, arms
## folded, the dialogue gestures) instead of in it or in each other. Measured on the skinned meshes (CPU skinning of
## the posed skeleton, the springs and the seat modifier included), so it sees what the camera sees.

var t
var g
var P
var I
var O := Vector3.ZERO
var _sk: Skeleton3D
var _cloth: Array = []     # [{mi, verts, idx, bones, weights, bind_bone, bind_pose, out}]
const CLOTH := ["elaina_overcoat", "elaina_turnback", "elaina_hemWelt", "traveller_coat", "traveller_skirt",
		"akari_beach_shirt", "akari_skirt", "akari_swim_neckline", "akari_swim_waist", "GarmentRelief",
		"voile_pleats", "voile_linen", "voile_ruffle", "voile_ribbon", "voile_piping", "voile_sheen"]
const Lap := preload("res://actors/lap_drape.gd")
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
	for outfit in ["swim_a", "swim_b", "elaina", "apprentice", "voile"]:
		await P.set_outfit(outfit, true)
		await _ticks(5)
		_bind(outfit == "swim_a")
		# Measure empty hands as well as a visible shaft. Keep enemies
		# from moving the actor in the middle of a skin sample.
		var combat = g.sys("combat")
		var live: bool = combat.is_physics_processing()
		var prior: bool = combat.in_combat
		combat.set_physics_process(false)
		combat.in_combat = false
		await _stand(outfit + " (travel)", false)
		await _hands_on(P.actor, "her (%s)" % outfit, true)
		combat.in_combat = true
		await _stand(outfit + " (combat)", true)
		combat.in_combat = prior
		combat.set_physics_process(live)
		if outfit in ["elaina", "apprentice", "voile"]:
			await _cast(outfit)
		await _ride(outfit)
		if outfit == "voile":
			await _running_hem()
	# After the flight test, bring the player and camera to a standstill.
	await _place(O, 0.0)
	for id in ["fran", "elaina_mother", "elaina_father", "saya"]:
		var a := Actor.create("char_" + id, "res://assets/web/models/journey/" + id + ".glb")
		if a == null:
			t.fail("cast model %s" % id)
			continue
		var h := Node3D.new()
		t.root.add_child(h)
		h.add_child(a)
		h.global_position = P.pos + Vector3(3.0, 0.0, 0.0)
		await _ticks(10)
		await _hands_on(a, id, false)
		h.queue_free()
		await _ticks(2)
	await _people()
	I.sim_release_all()
	P.use_world()
	await t.settle_crowds()
	print("  [clip] spring joints inside a body collider they feel: %d at worst (%s)" % [_joint_worst, _joint_at])
	t.eq(_joint_worst, 0, "no spring joint sits inside a body collider (standing, walking, turning, a gust, riding)")


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


## The cloth meshes of the current rig and their skins, read once per outfit.
func _bind(check_shirt: bool) -> void:
	_cloth.clear()
	var a = P.actor
	_sk = a.skeleton
	_gp.clear()
	_sk.skeleton_updated.connect(_snap)
	_bind_springs(a)
	for mi in a.model.find_children("*", "MeshInstance3D", true, false):
		if not (mi.name in CLOTH or mi.name.contains("hat") or ((verbose or check_shirt) and mi.name == "akari_body")) or mi.skin == null:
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
			e.surface = s
			e.seat = (e.verts as PackedVector3Array).size()      # where the skirt's lining begins (lap_drape.gd): the cloth she sits on
			if mi.name == &"traveller_skirt" and s == 0:
				var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
				while e.seat > 0 and absf(uv[e.seat - 1].y - Lap.DARK.y) < 0.0001 and uv[e.seat - 1].x < 0.05:
					e.seat -= 1
			e.tuck = mi.find_blend_shape_by_name(&"seatTuck")
			if e.tuck >= 0:
				e.fold = m.surface_get_blend_shape_arrays(s)[e.tuck][Mesh.ARRAY_VERTEX]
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
		# Sample the actual seat key before skinning, including the raised binding.
		var amount: float = e.mi.get_blend_shape_value(e.tuck) if e.tuck >= 0 else 0.0
		for i in V.size():
			var local := V[i].lerp(e.fold[i], amount) if amount > 0 else V[i]
			var p := Vector3.ZERO
			for k in per:
				var w := W[i * per + k]
				if w <= 0.0:
					continue
				var j := B[i * per + k]
				p += (gp[bb[j]] * (bp[j] as Transform3D) * local) * w
			out[i] = p
		e.out = out


## Coat / skirt triangles the segment a-b (skeleton space) passes through; pressed: without the cloth she sits on.
func _crossings(a: Vector3, b: Vector3, hat := false, pressed := false) -> int:
	var n := 0
	for e in _cloth:
		if e.mi.name == "akari_body" or (e.mi.name as String).contains("hat") != hat:
			continue
		var out: PackedVector3Array = e.out
		var idx: PackedInt32Array = e.idx
		for k in range(0, idx.size(), 3):
			if pressed and idx[k] >= int(e.seat):
				continue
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
	var wrists := 0
	var shirt_clear := true
	var lap_samples := 0
	var missed := 0
	for panel in P.actor._seat_panels:
		t.ok(panel.get_blend_shape_value(panel.find_blend_shape_by_name(&"seatTuck")) > 0.99,
				"seat modifier has tucked " + str(panel.name))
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
		if outfit == "swim_a" and not _shirt_clear():
			shirt_clear = false
			print("  [clip] festival shirt touches the rider at ", phase, " f", f)
		for side in ["L", "R"]:
			var wrist := _gp[_sk.find_bone("J_Bip_" + side + "_Hand")].origin
			var fore := _gp[_sk.find_bone("J_Bip_" + side + "_LowerArm")].origin
			var hips := _gp[_sk.find_bone("J_Bip_C_Hips")].origin
			var along := (wrist - fore).normalized()
			var inward := ((hips - wrist) * Vector3(1, 0, 1)).normalized()
			for offset: float in [0.0, 0.02]:
				var p := wrist + inward * offset
				wrists += _crossings(p - along * 0.04, p + along * 0.08)
			if outfit != "swim_b":
				lap_samples += 1
				if not _over_lap(side, outfit == "swim_a"):
					missed += 1
		var c := {"shaft": 0, "twigs": 0}
		for l in _broom_lines():
			# She sits on the branch, with the lining of her skirt between them since it has one: the branch presses into that cloth
			# from below as it does into her thighs. Its heart and its underside are out in the open.
			var nl := _crossings(l[0], l[1], false, l.size() > 3 and l[3].y >= 0.0)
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
	if outfit == "swim_a":
		t.ok(shirt_clear, "the riding shirt clears the upper arm and the seat")
	t.eq(wrists, 0, outfit + " riding: the wrist and the inner edge of the grip clear the panels")
	t.eq(worst.shaft, 0, "%s riding: the shaft passes through no coat / skirt triangle" % outfit)
	t.eq(worst.twigs, 0, "%s riding: the twig bundle passes through no coat / skirt triangle" % outfit)
	P.dismount_broom("test")
	await _ticks(30)
	for panel in P.actor._seat_panels:
		t.ok(panel.get_blend_shape_value(panel.find_blend_shape_by_name(&"seatTuck")) < 0.01,
				"dismount has released " + str(panel.name))
	if outfit != "swim_b":
		print("  [lap] ", outfit, " missed ", missed, " of ", lap_samples)
		t.ok(lap_samples >= 30 and missed == 0, outfit + " skirt covers both thighs through the turn")


## A clear shaft still leaves room for a sleeve to cut into the arm.
## Test the folded edges against the actual skinned body at this frame.
func _shirt_clear() -> bool:
	var body := TriangleMesh.new()
	var found := false
	for e in _cloth:
		if e.mi.name != &"akari_body":
			continue
		var faces := PackedVector3Array()
		for i in e.idx:
			faces.append(e.out[i])
		body.create_from_faces(faces)
		found = not faces.is_empty()
		break
	if not found:
		return false
	var panels := 0
	for e in _cloth:
		if e.mi.name != &"akari_beach_shirt":
			continue
		panels += 1
		var idx: PackedInt32Array = e.idx
		var v: PackedVector3Array = e.out
		for j in idx.size():
			var a := v[idx[j]]
			var b := v[idx[j - 2 if j % 3 == 2 else j + 1]]
			var hit = body.intersect_segment(a, b)
			if hit != null and not hit.is_empty():
				return false
	return panels == 6


## A skirt can miss every shaft line by collapsing sideways into the rider.
## Cast upwards from each posed thigh, outside the leg and below the belt.
## Check the actual pleat surface, excluding the belt, lining and trim.
func _over_lap(side: String, festival: bool) -> bool:
	var start := _gp[_sk.find_bone("J_Bip_" + side + "_UpperLeg")].origin
	var end := _gp[_sk.find_bone("J_Bip_" + side + "_LowerLeg")].origin
	var up := _gp[_sk.find_bone("J_Bip_C_Hips")].basis.y.normalized()
	var p := start.lerp(end, 0.40 if festival else 0.62)
	for e in _cloth:
		if e.mi.name != "voile_pleats" and (e.mi.name != ("akari_skirt" if festival else "traveller_skirt") or e.surface != (0 if festival else 1)):
			continue
		var v: PackedVector3Array = e.out
		var idx: PackedInt32Array = e.idx
		var a := p + up * 0.066
		var b := p + up * 0.165
		for i in range(0, idx.size(), 3):
			if Geometry3D.segment_intersects_triangle(a, b, v[idx[i]], v[idx[i + 1]], v[idx[i + 2]]) != null:
				return true
	return false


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


## Standing and walking with turns, with and without the wand: her hands (wrist to
## finger tips) and the wand pass through no coat / skirt triangle.
func _stand(outfit: String, held: bool) -> void:
	var seen := 0
	await _place(Vector3(O.x - 90.0, 0.0, O.z - 60.0), 0.6)
	if held:
		# Enter combat readiness via the same channel as normal play.
		P.play_action("cast_channel", {"face_aim": false})
		await _ticks(16)
		P.actor.stop("upper", 0.1, "cast_channel")
		await _ticks(22)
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
		# A swinging jacket corner can brush either wrist for only
		# two frames. Cover the whole turn, including the first stop.
		var turn := outfit == "elaina (travel)" and f >= 150 and f <= 288
		if not turn and (f % 15 != 14 or f < 75):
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
		if wand and wand.is_visible_in_tree():
			seen += 1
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
	t.ok(seen >= 12 if held else seen == 0, outfit + " samples the intended hand state")
	if held:
		t.eq(worst.wand, 0, "%s standing / walking: the wand passes through no coat / skirt triangle" % outfit)


## A second of a sprint (the bent trailing calf), then a climb (the raised knee) in the nightdress: no shin comes through either skirt.
func _running_hem() -> void:
	# far enough from the arena's house (18 m north of its middle): a slow frame rate samples up to 20 m of the sprint
	await _place(O + Vector3(0.0, 0.0, -14.0), 0.0)
	var dress := _sk.get_node_or_null("voile_drape")
	t.ok(dress != null and dress._rows.size() == 13, "all nightdress supports bound")
	I.sim_move(0, 1)
	I.sim_down("sprint")
	await _ticks(54)
	var hits := 0
	var lift := 0.0
	var ran := true
	for frame in 60:
		await t.physics_frame
		await t.process_frame
		_skin_all()
		ran = ran and P.state == "ground"
		hits += _shins()
		lift = maxf(lift, absf(_gp[_sk.find_bone("J_Bip_L_Foot")].origin.y - _gp[_sk.find_bone("J_Bip_R_Foot")].origin.y))
	print("  [hem] running: 600 rays, %d intersections, peak heel difference %.3f m" % [hits, lift])
	t.ok(ran and lift > 0.2, "sample an actual sprint with a lifted heel")
	t.eq(hits, 0, "shins clear both skirts and the embroidery through the sprint")
	# the arena's 6 m wall
	await _place(O + Vector3(23.2, 0.0, 0.0), PI / 2)
	I.sim_move(0, 1)
	for i in 180:
		if P.state == "climb":
			break
		await t.physics_frame
	await _ticks(24)
	hits = 0
	var hung := 0
	for frame in 40:
		await t.physics_frame
		await t.process_frame
		if P.state != "climb":
			break
		_skin_all()
		hits += _shins()
		hung += 1
	I.sim_release_all()
	await _ticks(5)
	print("  [hem] on the wall: %d rays, %d intersections" % [hung * 10, hits])
	t.ok(hung == 40, "sample an actual climb")
	t.eq(hits, 0, "shins clear both skirts on a wall")


## How often ten lines, five down each shin, pass through her clothes.
func _shins() -> int:
	var hits := 0
	for side in ["L", "R"]:
		var knee := _gp[_sk.find_bone("J_Bip_" + side + "_LowerLeg")].origin
		var foot := _gp[_sk.find_bone("J_Bip_" + side + "_Foot")].origin
		var axis := (foot - knee).normalized()
		for d in [Vector3.ZERO, Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
			var offset: Vector3 = d.slide(axis).normalized() * 0.039
			hits += _crossings(knee + offset, knee.lerp(foot, 0.87) + offset)
	return hits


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
			if wand and wand.is_visible_in_tree():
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


# ---- hands on the body (r19) ------------------------------------------------------------------------------------------

const HAND_STATES := ["idle", "huff", "fold_arms", "listen", "shy", "think", "talk", "talk_b"]
const HERO_NOT := ["fold_arms"]   # a full-body loop her controller ends the next frame (nothing asks it of her)
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]
var _hm: Array = []        # every skinned mesh of the actor: {name, V, idx, B, W, per, bb, bp, tag (1 left arm, 2 right), out}
var _hsk: Skeleton3D
var _hgp: Array[Transform3D] = []
var _hst := ""

func _hsnap() -> void:
	_hgp.resize(_hsk.get_bone_count())
	for b in _hsk.get_bone_count():
		_hgp[b] = _hsk.get_bone_global_pose(b)


## The clasp touches a moving joint. Sample the way out and back as
## well as full reach, using the final body and coat skin at each stop.
func _fasten(a: Actor) -> void:
	var motion := preload("res://systems/story/client/star_clasp.gd").new()
	var joint := _hsk.find_bone("Journey_Brooch")
	if joint < 0:
		t.fail("missing brooch on the travel coat")
		return
	await _place(O, -1.32)
	var before := _hsk.get_bone_pose_scale(joint)
	_hsk.set_bone_pose_scale(joint, Vector3.ONE)
	if not motion.prepare(a):
		_hsk.set_bone_pose_scale(joint, before)
		t.fail("cannot reach the brooch")
		return
	_hst = "fastening"
	var crossings := 0
	var nearest := 1.0
	for frame in 112:
		motion.gesture(1.0 / 60.0)
		await t.process_frame
		if frame % 4 != 2:
			continue
		_hskin()
		crossings += _finger_hits()
		if frame >= 44 and frame < 60:
			var tip: Vector3 = _finger_lines("R")[5][1]
			var bezel: Vector3 = _hgp[joint] * motion._socket
			nearest = minf(nearest, tip.distance_to(bezel))
	motion.clear()
	_hsk.set_bone_pose_scale(joint, before)
	t.eq(crossings, 0, "fingers clear of coat and bag on both arcs")
	t.ok(nearest < 0.026, "index reaches the brooch during contact (%.1f mm)" % (1000.0 * nearest))
	t.ok(a.pose.lapel.is_empty() and a.pose.partner_lean == Vector3.ZERO, "clasp releases arm and spine")


## Standing in each state (her hands crossed in front holding the wand, Huff's hands on the hips, folded arms (the
## cast's), listening, shy, thinking, talking; hers as the game plays them on her): no finger bone line (joints to the
## tip) passes through a triangle of the body, the clothes or the other hand, the two hands' bones stay a finger's
## thickness apart, and her wand (its shaft, and the same line its thickness nearer her) passes through no triangle
## but the hand holding it.
func _hands_on(a, who: String, hero: bool) -> void:
	_hsk = a.skeleton
	_hsk.skeleton_updated.connect(_hsnap)
	_hm.clear()
	for mi in a.model.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or not mi.visible:
			continue
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx = arr[Mesh.ARRAY_INDEX]
			if idx == null or (idx as PackedInt32Array).is_empty():
				idx = PackedInt32Array(range(V.size()))
			var bb := PackedInt32Array()
			var bp: Array[Transform3D] = []
			for b in mi.skin.get_bind_count():
				var nm: String = mi.skin.get_bind_name(b)
				bb.append(_hsk.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(b))
				bp.append(mi.skin.get_bind_pose(b))
			var B: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var W: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := B.size() / maxi(1, V.size())
			var tag := PackedByteArray()
			tag.resize(V.size())
			for i in V.size():
				for k in per:
					if W[i * per + k] >= 0.05:
						var nm := _hsk.get_bone_name(bb[B[i * per + k]])
						var arm := _armish(nm)
						if arm and nm.contains("_L_"):
							tag[i] |= 1
						elif arm and nm.contains("_R_"):
							tag[i] |= 2
			var o := PackedVector3Array()
			o.resize(V.size())
			_hm.append({"name": str(mi.name), "V": V, "idx": idx, "B": B, "W": W, "per": per, "bb": bb, "bp": bp, "tag": tag, "out": o})
	if hero and a.asset_id == "char_elaina":
		await _fasten(a)
	var worst := 0
	var at := ""
	var gap := 9.0
	var gap_at := ""
	var wand: Node3D = a.find_child("wand", true, false) if hero else null
	var wand_samples := 0
	var ww := 0
	var ww_at := ""
	var states := HAND_STATES.duplicate()
	if hero:
		states.append("cast_channel")
	for st in states:
		if not a.has(st) or (hero and st in HERO_NOT):
			continue
		a.stop("upper", 0.1)
		a.play("idle")
		await _ticks(30)
		if hero and st == "listen":
			a.play(st, {"restart": true, "layer": "upper"})          # as the dialogue plays it on her
		else:
			a.play(st, {"restart": true})
		_hst = st
		for f in 100:
			await t.physics_frame
			if f % 10 != 9:
				continue
			await t.process_frame
			_hskin()
			var n := _finger_hits()
			if n > worst:
				worst = n
				at = "%s f%d" % [st, f]
			var gp := _hand_gap()
			if gp < gap:
				gap = gp
				gap_at = "%s f%d" % [st, f]
			if wand and wand.is_visible_in_tree():
				wand_samples += 1
				var wx: Transform3D = _hsk.global_transform.affine_inverse() * wand.global_transform
				var w0 := wx * Vector3(0, -0.025, 0)
				var w1 := wx * Vector3(0, 0.265, 0)
				var hip: Vector3 = _hgp[_hsk.find_bone("J_Bip_C_Hips")].origin
				var nn := Vector3(w1.x - hip.x, 0.0, w1.z - hip.z).normalized() * 0.012
				var c := _line_hits(w0, w1, 2, "wand") + _line_hits(w0 - nn, w1 - nn, 2, "wand (nearer her)")
				if c > ww:
					ww = c
					ww_at = "%s f%d" % [st, f]
	if verbose:
		for st in ["idle", "shy"]:
			a.play(st, {"restart": true})
			await _ticks(40)
			var t0 := Time.get_ticks_usec()
			for i in 300:
				a.pose._process_modification_with_delta(1.0 / 60.0)
			print("  [clip] perf pose (%s, %s): %.3f ms a frame" % [who, st, (Time.get_ticks_usec() - t0) / 300.0 / 1000.0])
	if not hero:
		await _conversation_feet(a, who)
	a.stop("upper", 0.1)
	a.play("idle")
	_hsk.skeleton_updated.disconnect(_hsnap)
	print("  [clip] %s hands: body / cloth / other-hand triangles crossed by her fingers %d at worst (%s); hands %.3f m apart at least (%s)" % [who, worst, at, gap, gap_at])
	t.eq(worst, 0, "%s: standing (hands crossed in front, on the hips, arms folded, gestures) no finger passes into the body, the clothes or the other hand" % who)
	t.ok(gap >= 0.012, "%s: the two hands' bones stay a finger's thickness apart (%.3f m)" % [who, gap])
	if hero:
		print("  [clip] %s wand: triangles crossed (body, clothes, the other hand) %d at worst (%s)" % [who, ww, ww_at])
		t.ok(wand_samples >= 5, "%s holds the wand during magic" % who)
		t.eq(ww, 0, "%s: the wand held in front (and in the gestures) passes through no body, cloth or other-hand triangle" % who)


## In an actual conversation, an idle villager should neither brace like a
## fighter nor slide the feet when a speaking gesture replaces listening.
func _conversation_feet(a: Actor, id: String) -> void:
	var previous: String = g.mode
	g.mode = "talk"
	a.stop("upper", 0.1)
	a.play("idle")
	await _ticks(35)
	var b := a.pose._b
	var left: Vector3 = _hgp[b.footL].origin
	var right: Vector3 = _hgp[b.footR].origin
	var gap := Vector2(left.x - right.x, left.z - right.z).length()
	var drift := 0.0
	a.play("talk", {"restart": true, "layer": "upper"})
	for i in 36:
		await t.physics_frame
		drift = maxf(drift, maxf(left.distance_to(_hgp[b.footL].origin), right.distance_to(_hgp[b.footR].origin)))
	print("  [clip] %s speaking stance %.3f m, ankle drift %.4f m" % [id, gap, drift])
	t.ok(gap > 0.16 and gap < 0.28, id + " has relaxed footing in dialogue")
	t.ok(drift < 0.015, id + " keeps both feet planted through a change of speaker")
	g.mode = previous


static func _armish(nm: String) -> bool:
	for p in ["LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little", "Sleeve"]:
		if nm.contains(p):
			return true
	return false


func _hskin() -> void:
	if _hgp.size() != _hsk.get_bone_count():
		_hsnap()
	for e in _hm:
		var V: PackedVector3Array = e.V
		var B: PackedInt32Array = e.B
		var W: PackedFloat32Array = e.W
		var out: PackedVector3Array = e.out
		var bb: PackedInt32Array = e.bb
		var bp: Array = e.bp
		var per: int = e.per
		for i in V.size():
			var p := Vector3.ZERO
			for k in per:
				var w := W[i * per + k]
				if w > 0.0:
					var j := B[i * per + k]
					p += (_hgp[bb[j]] * (bp[j] as Transform3D) * V[i]) * w
			out[i] = p
		e.out = out


## the bone lines of a hand's fingers (joint 1 to 2, 2 to 3, 3 to the tip) and across its knuckles
func _finger_lines(side: String) -> Array:
	var L := []
	for fn in FINGERS:
		var b1 := _hsk.find_bone("J_Bip_%s_%s1" % [side, fn])
		var b2 := _hsk.find_bone("J_Bip_%s_%s2" % [side, fn])
		var b3 := _hsk.find_bone("J_Bip_%s_%s3" % [side, fn])
		if b1 < 0 or b2 < 0 or b3 < 0:
			continue
		var p3: Vector3 = _hgp[b3].origin
		L.append([_hgp[b1].origin, _hgp[b2].origin])
		L.append([_hgp[b2].origin, p3])
		L.append([p3, p3 + (p3 - _hgp[b2].origin) * 0.8])
	var i1 := _hsk.find_bone("J_Bip_%s_Index1" % side)
	var l1 := _hsk.find_bone("J_Bip_%s_Little1" % side)
	if i1 >= 0 and l1 >= 0:
		L.append([_hgp[i1].origin, _hgp[l1].origin])
	return L


## finger lines of each hand through triangles that are not that hand's arm (body, clothes, the other hand and sleeve)
func _finger_hits() -> int:
	var n := 0
	for side in ["L", "R"]:
		var lines := _finger_lines(side)
		for i in lines.size():
			n += _line_hits(lines[i][0], lines[i][1], 1 if side == "L" else 2, "%s line %d" % [side, i])
	return n


## triangles (skinned, near the line) not carried by arm `mine` (1 left, 2 right) that the line a-b passes through
func _line_hits(a: Vector3, b: Vector3, mine: int, what: String) -> int:
	var n := 0
	var m := (a + b) * 0.5
	var r2 := pow(a.distance_to(b) * 0.5 + 0.1, 2.0)
	for e in _hm:
		var out: PackedVector3Array = e.out
		var idx: PackedInt32Array = e.idx
		var tag: PackedByteArray = e.tag
		for k in range(0, idx.size(), 3):
			var a0 := out[idx[k]]
			if a0.distance_squared_to(m) > r2 or (tag[idx[k]] | tag[idx[k + 1]] | tag[idx[k + 2]]) & mine:
				continue
			var hit = Geometry3D.segment_intersects_triangle(a, b, a0, out[idx[k + 1]], out[idx[k + 2]])
			if hit != null:
				n += 1
				if verbose:
					var hip: Vector3 = _hgp[_hsk.find_bone("J_Bip_C_Hips")].origin
					var bn := ""
					var B: PackedInt32Array = e.B
					var W: PackedFloat32Array = e.W
					var bb: PackedInt32Array = e.bb
					for q in e.per:
						if W[idx[k] * e.per + q] > 0.1:
							bn += "%s %.2f " % [_hsk.get_bone_name(bb[B[idx[k] * e.per + q]]), W[idx[k] * e.per + q]]
					print("    %s %s through %s at %s from the hips (%s)" % [_hst, what, e.name, (hit as Vector3) - hip, bn])
	return n


## the closest the two hands' finger lines come
func _hand_gap() -> float:
	var d := 9.0
	var R := _finger_lines("R")
	for a in _finger_lines("L"):
		for b in R:
			var c := Geometry3D.get_closest_points_between_segments(a[0], a[1], b[0], b[1])
			d = minf(d, (c[0] as Vector3).distance_to(c[1]))
	return d

