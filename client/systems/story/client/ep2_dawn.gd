extends RefCounted
## ep2-11 · 黎明的屋顶 — a clue she sees with her own eyes (docs/story/scripts/ep2-11.md).
##   c_e2_dawnRoof   the stage cuts to her room before first light (calendar card: day 3); up the inn's ladder and out
##                   on the roof: a figure flies clean, fast laps of yesterday's lesson course (the four bends, no
##                   awning touched). She follows on her broom and watches from 9–30 m (closer and she would be seen);
##                   enough watching earns the board card e2_alone; the figure glides home to the inn's back balcony.
##   c_e2_breakfast  downstairs, Saya with two bowls: mention the figure or not (ledger ep2_said: said | quiet).

const X = preload("res://systems/story/client/ep2_lib.gd")

## the figure's laps: the lesson's four bends (ep2-10), corners rounded
const LOOP := ["c_e2_bend1", "c_e2_bend2", "c_e2_bend3", "c_e2_bend4"]
const FILLET := 5.0          # m before and after a corner where the line curves
const SPEED := 11.5          # m/s
const LOOK_DOT := 0.94       # her view within ≈ 20° of the figure
const NEAR := 9.0            # m: closer and she would be seen (does not count)
const FAR := 30.0            # m: farther and she cannot make it out (does not count)
const LOOK_NEED := 6.0       # s of watching
const LOOK_GIVE := 45.0      # s up there: the figure turns for home anyway (fail forward)


static func play(S, step: Dictionary, ok: Callable) -> void:
	match str(step.get("id", "")):
		"c_e2_dawnRoof":
			await _roof(S, ok)
		"c_e2_breakfast":
			await _breakfast(S, ok)


static func _roof(S, ok: Callable) -> void:
	var stg = X.stage()
	var C = G.sys("cast")
	await X.say("c_e2_dawn_a")
	if not ok.call():
		return
	# up the ladder and out through the hatch
	var top: Vector3 = S.anchor("innRoof")
	await X.cut(top + Vector3(1.2, 0.3, 0.0), PI * 0.5, 0.3)
	if not ok.call():
		return
	if stg:
		stg.hold["saya"] = true
	X.coach("dawn.look", {}, 6.0)
	var line := _loop(S)
	var total := 0.0
	for i in line.size():
		total += line[i].distance_to(line[(i + 1) % line.size()])
	var st := {"t": 0.0, "look": 0.0, "out": -1.0, "near_t": 0.0}
	var land: Vector3 = S.anchor("c_e2_backBalcony")
	var p: Vector3 = line[0]
	while ok.call():
		var dt := G.get_process_delta_time()
		st.t = float(st.t) + dt
		if float(st.out) < 0.0:
			var q := _along(line, fmod(float(st.t) * SPEED, total))
			var yaw: float = atan2(q.x - p.x, q.z - p.z) if q.distance_to(p) > 0.01 else 0.0
			p = q
			if C:
				C.air_pose("saya", p, yaw, true)
			var P = X.player()
			var d: float = P.pos.distance_to(p) if P else 999.0
			if d < NEAR:
				st.near_t = float(st.near_t) - dt
				if float(st.near_t) <= 0.0:
					st.near_t = 6.0
					X.coach("dawn.near", {}, 3.0)
			elif d <= FAR and _looking(p):
				st.look = float(st.look) + dt
			if float(st.look) >= LOOK_NEED or float(st.t) >= LOOK_GIVE:
				st.out = float(st.t)
		else:
			# home to the back balcony in a long glide, down, gone in
			var k := clampf((float(st.t) - float(st.out)) / 3.2, 0.0, 1.0)
			var q := p.lerp(land, k * k * (3.0 - 2.0 * k))
			q.y += sin(k * PI) * 2.0
			if C:
				C.air_pose("saya", q, atan2(land.x - p.x, land.z - p.z), k < 1.0)
			if k >= 1.0:
				break
		await G.frame
	if not ok.call():
		return
	X.card("e2_alone")
	await X.say("c_e2_dawn_b")
	if stg:
		stg.hold.erase("saya")
	if not ok.call():
		return
	# down the ladder for breakfast
	await X.cut(S.anchor("c_e2_innLadder") + Vector3(0.6, 0.0, 0.8), PI, 0.3)


## The two of them over their porridge at her small table (Saya's stool: ep2_stage.gd _people).
static func _breakfast(S, ok: Callable) -> void:
	var table: Vector3 = S.anchor("c_e2_myTable")
	var bowls: Array = []
	for x in [-0.22, 0.22]:
		bowls.append(X.cyl(0.09, 0.055, 0.07, 14, "plaster", table + Vector3(x, 0.815, 0.0), X.root()))
		bowls.append(X.cyl(0.08, 0.08, 0.012, 14, "paper", table + Vector3(x, 0.842, 0.0), X.root()))
	await X.seated(ok, "c_e2_table", func(): await _porridge(ok))
	for b in bowls:
		b.queue_free()


static func _porridge(ok: Callable) -> void:
	var r := await X.say("c_e2_dawn_c", {"npc": "saya", "narration": func(): return X.TABLE_VIEW})
	if not ok.call():
		return
	var ch := X.choice(r)
	X.lset("said", "said" if ch == 0 else "quiet")
	await X.say("c_e2_dawn_said" if ch == 0 else "c_e2_dawn_quiet", {"npc": "saya"})
	if not ok.call():
		return
	await X.say("c_e2_dawn_d", {"npc": "saya"})


## The laps' line: the bends in order, each corner rounded by a quadratic curve FILLET m either side (built once).
static func _loop(S) -> PackedVector3Array:
	var c: Array = []
	for id in LOOP:
		c.append(S.anchor(id))
	var out := PackedVector3Array()
	for i in c.size():
		var a: Vector3 = c[(i - 1 + c.size()) % c.size()]
		var b: Vector3 = c[i]
		var n: Vector3 = c[(i + 1) % c.size()]
		var p0 := b + (a - b).normalized() * FILLET
		var p2 := b + (n - b).normalized() * FILLET
		for k in 7:
			var t := k / 6.0
			out.append(p0.lerp(b, t).lerp(b.lerp(p2, t), t))
	return out


## The point s m along the closed line.
static func _along(line: PackedVector3Array, s: float) -> Vector3:
	var n := line.size()
	for i in n:
		var a := line[i]
		var b := line[(i + 1) % n]
		var l := a.distance_to(b)
		if s <= l:
			return a.lerp(b, s / maxf(l, 0.001))
		s -= l
	return line[0]


## Her view (the camera) is on p.
static func _looking(p: Vector3) -> bool:
	var vp = G.get_tree().root.get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp else null
	if cam == null:
		return false
	var f := -cam.global_basis.z
	var d := (p - cam.global_position).normalized()
	return f.dot(d) >= LOOK_DOT
