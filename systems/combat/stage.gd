extends Node
## Staged off-screen captures of combat for docs and contact sheets (never part of play). combat.gd adds this node only
## when the run passes `--combat-stage[=pack,clash,guardian]`, e.g.
##   tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --combat-stage=pack,clash,guardian
## Each scene is set up at the web trailer's spot, played for a moment and saved with
## G.sys("debug").capture("combat_<scene>") (.tmp/shots/). The run quits when the list is done.

var C
var P
var cam


func run(c) -> void:
	C = c
	if not G.booted_ok:
		await G.booted
	P = G.sys("player")
	cam = G.sys("camera")
	if P == null or G.sys("debug") == null:
		get_tree().quit(1)
		return
	G.params["god"] = "1"
	while G.mode != "play":      # the save flow starts a new journey for --offscreen runs
		await get_tree().process_frame
	await _frames(60)
	var list := str(G.params.get("combat-stage", "1")).split(",", false)
	if list.size() == 1 and list[0] == "1":
		list = PackedStringArray(["pack", "clash", "guardian"])
	for n in list:
		match n:
			"pack": await _pack()
			"clash": await _clash()
			"guardian": await _guardian()
		C.clear()
		await _frames(20)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	G.sys("debug").capture("combat_" + name)


## Her at world (px, pz) facing yaw, the camera behind her (pitch/dist for the framing). The spots are the web
## trailer's (majo-trailer shots A01 / A02 / A09), so the frames sit next to its stills.
func _place(px: float, pz: float, yaw: float, pitch := -0.18, dist := 5.2) -> void:
	P.teleport(Vector3(px, C.ground_at(px, pz, C.land_at(px, pz) + 60.0), pz))
	P.vel = Vector3.ZERO
	P.yaw = yaw
	if cam:
		cam.set_behind(yaw)
		cam.pitch = pitch
		cam.dist = dist
		cam.snap()
	await _frames(90)        # the world streams in round the new spot
	P.set("invuln", 0.0)


## A point `ahead` metres in front of her and `side` to her right, on the ground.
func _front(ahead: float, side := 0.0) -> Vector3:
	var f := Vector3(sin(P.yaw), 0.0, cos(P.yaw))
	var r := Vector3(-f.z, 0.0, f.x)
	var p: Vector3 = P.pos + f * ahead + r * side
	return Vector3(p.x, NAN, p.z)


## A wolf pack circling her on the old road over the high pass (web a09: four wolves 9 m round her, rallied); two
## charm hits pop the damage text just before the shot.
func _pack() -> void:
	await _place(-1420.0, -349.0, 0.0, -0.32, 8.0)
	var wolves: Array = []
	for i in 4:
		var a := i / 4.0 * TAU + 0.3
		var e = C.spawn("wolf", Vector3(P.pos.x + sin(a) * 9.0, NAN, P.pos.z + cos(a) * 9.0), {"aggro": true, "yaw": a + PI})
		if e:
			e.rallied = true
			e.ignore_calm = true   # a new journey's story scenes keep combat calm
			wolves.append(e)
	await _frames(150)
	if wolves.size() > 0 and not wolves[0].dead:
		C.hit(wolves[0], {"amount": 14.0, "element": "wind", "source": P, "kind": "charm"})
	if wolves.size() > 1 and not wolves[1].dead:
		C.hit(wolves[1], {"amount": 9.0, "element": "wind", "source": P, "kind": "charm"})
	await _frames(12)
	_shot("pack")


## She guards into a golem's beam: the struggle (对波) starts; a few mashes push the gold beam forward.
func _clash() -> void:
	await _place(-1420.0, -330.0, PI, -0.1, 6.0)
	var e = C.spawn("golem", _front(11.0, 1.2))
	if e == null:
		return
	e.ignore_calm = true
	e.speed_mul = 0.0          # it stands its ground while the beams meet
	await _frames(4)
	var org: Vector3 = e.pos + Vector3(0, 2, 0)
	C.beam_start({"caster": e, "team": "enemy", "origin": org, "dir": (P.pos + Vector3(0, 1, 0) - org).normalized(),
		"target": P, "power": 0.35, "duration": 10.0, "strength": 1.0})
	var sv = G.sys("save")       # a fresh journey has not learned the guard yet (off-screen runs never write the save)
	if sv and sv.get("state") is Dictionary:
		if not (sv.state.get("abilities") is Dictionary):
			sv.state["abilities"] = {}
		sv.state.abilities["guard"] = true
	var inp = G.sys("input")
	if inp and inp.has_method("sim_down"):
		inp.sim_down("guard")    # held, like a player: whoever runs her guard (magic or the story's stand-ins) raises it
	P.guarding = true
	for i in 70:
		if i % 3 == 0:
			C.beam_mash()
		await get_tree().physics_frame
	print("[stage] clash: struggle %s, guarding %s" % [C.struggle != null, P.guarding])
	_shot("clash")
	if inp and inp.has_method("sim_up"):
		inp.sim_up("guard")
	P.guarding = false


## A page guardian wakes in front of her at its own site (web a01: pg_fire, her 9 m out along the site's face, turned
## to it): the entrance (burst, motes, banner), then the guardian at bay.
func _guardian() -> void:
	if not C.has_method("wake_guardian"):
		return
	var id := str(G.params.get("combat-site", "pg_fire"))
	var site := {}
	for row in G.data("wilds").get("PAGE_SITES", []):
		if row.get("id", "") == id:
			site = row
	if site.is_empty():
		return
	var face := float(site.get("face", 0.0))
	var cx := float(site.x)
	var cz := float(site.z)
	await _place(cx + sin(face) * 9.0, cz + cos(face) * 9.0, face + PI, -0.12, 6.5)
	var e = C.wake_guardian(id, Vector3.INF)     # INF: it rises at the web's rise point by the seal
	if e == null:
		return
	e.ignore_calm = true
	await _frames(40)
	_shot("guardian_wake")
	await _frames(70)
	_shot("guardian")
