extends "res://tests/test_clip.gd"
## Calibrate against the three garment meshes using the final, post-IK
## positions of the hips and knees. The riding shaft and fingers are
## covered separately by test_clip. Use the same CPU skinning there.
class DrawProbe extends Node:
	var actor
	var sk: Skeleton3D
	var bone := -1
	var angle := 0.0
	var seen := 0
	var raised := 0
	var incomplete := 0

	func pose_ready() -> void:
		angle = sk.get_bone_pose_rotation(bone).x

	func _process(_dt: float) -> void:
		if seen < 3:
			seen += 1
			return
		# This is the point at which the trailer and offscreen camera
		# may submit the frame, before deferred notifications.
		var fold: float = actor.lap._fold[0]
		if fold > 0.18:
			raised += 1
			if absf(angle) < 0.03:
				incomplete += 1


const STYLES := ["elaina", "apprentice", "swim_a"]


func run(suite) -> void:
	t = suite
	await t.boot()
	g = t.root.get_node("G")
	g.mode = "play"
	P = g.sys("player")
	I = g.sys("input")
	O = P.use_arena()
	for style in STYLES:
		await _stride(style)
	I.sim_release_all()
	_cloth.clear()
	_gp.clear()
	P.use_world()
	await t.settle_crowds()


func _stride(style: String) -> void:
	await P.set_outfit(style, true)
	await _place(O + Vector3(-90.0, 0.0, -60.0), 0.6)
	_bind(false)
	var cam = g.sys("camera")
	for i in range(_cloth.size()-1, -1, -1):
		var panel: Dictionary = _cloth[i]
		if panel.mi.name == &"traveller_skirt" and panel.surface in [1,2]:
			continue
		if panel.mi.name == &"akari_skirt" and panel.surface == 0:
			continue
		_cloth.remove_at(i)
	t.eq(_cloth.size(), 1 if style == "swim_a" else 2, style + " has the expected moving panels")
	var ids := PackedInt32Array()
	for side in ["L","R"]:
		ids.append(_sk.find_bone("J_Bip_" + side + "_UpperLeg"))
		ids.append(_sk.find_bone("J_Bip_" + side + "_LowerLeg"))
	var probe := DrawProbe.new()
	probe.actor = P.actor
	probe.sk = _sk
	probe.bone = P.actor.lap._bones[0]
	probe.process_priority = 999998
	_sk.skeleton_updated.connect(probe.pose_ready)
	t.root.add_child(probe)
	var worst := INF
	var at := 0
	var airborne := false
	var fast := false
	for f in 316:
		await t.physics_frame
		var strength := 0.0 if f < 17 or f >= 252 else (0.25 if f < 60 else (0.71 if f < 160 else 1.0))
		I.sim_move(0, strength)
		match f:
			99: I.sim_down("jump")
			119: I.sim_up("jump")
			167: I.sim_down("sprint")
			241: I.sim_up("sprint")
			254: g.sys("fx").gust(P.pos + Vector3(0.6, 0.2, 0.4), Vector3(-0.6, 0.8, -0.4).normalized(), 12.0, 1.0, 3.5)
		cam.yaw = 0.6 + PI + (0.89 * sin((f-160)*0.064) if f >= 160 and f < 252 else 0.0)
		await t.process_frame
		airborne = airborne or (f > 99 and P.state == "air")
		fast = fast or P.speed > 7.0
		_skin_all()
		for j in [0,2]:
			var a := _gp[ids[j]].origin
			var b := _gp[ids[j+1]].origin
			var gap := _clearance(a, (b-a).normalized())
			if gap < worst:
				worst = gap
				at = f
	print("[hem] %s minimum clearance %.1f mm f%d" % [style, worst*1000.0, at])
	t.ok(airborne and fast, style + " samples running, jumping and turning at a sprint")
	t.ok(worst > 0.0 and worst < 0.12, style + " pleats and lining stay clear of both legs")
	t.ok(probe.raised > 40 and probe.incomplete == 0, style + " render sees the last substep, including all post modifiers")
	_sk.skeleton_updated.disconnect(probe.pose_ready)
	probe.queue_free()
	_sk.skeleton_updated.disconnect(_snap)
	I.sim_release_all()


## Conservative inner section of the upper leg (63 mm tapering to 43).
## Test the actual moving hems and the interior of every triangle. Leave
## out the first 12 mm at the pelvis where the cloth and belt are joined.
func _clearance(a: Vector3, dir: Vector3) -> float:
	var gap := INF
	for panel in _cloth:
		var v: PackedVector3Array = panel.out
		var ix: PackedInt32Array = panel.idx
		for p in v:
			gap = minf(gap, _margin(p-a, dir))
		for k in range(0, ix.size(), 3):
			var centre := (v[ix[k]] + v[ix[k+1]] + v[ix[k+2]]) / 3.0
			gap = minf(gap, _margin(centre-a, dir))
	return gap


static func _margin(p: Vector3, dir: Vector3) -> float:
	var along := p.dot(dir)
	if along < 0.012 or along > 0.335:
		return INF
	return (p - dir*along).length() - lerpf(0.063,0.043,along/0.335)
