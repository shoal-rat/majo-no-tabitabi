extends Node
## Off-screen captures for the trials / errands contact sheet, the same views as the web side (the view math is shared:
## camera from the subject's own data, so both engines frame the same spot). Saved as .tmp/shots/trials_<name>.png.
## Run (renders off-screen, nothing on the desktop):
##   tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1280x720 --play --trials-shots
## `--trials-shots=ring_rc_heart,ford` takes only those.

var only: Array = []
var P
var W
var D
var cam
var sv


func _ready() -> void:
	var v := str(G.params.get("trials-shots", ""))
	if v != "" and v != "1" and v != "true":
		only = Array(v.split(","))
	_run.call_deferred()


func _want(n: String) -> bool:
	return only.is_empty() or only.has(n)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _lift(c: Vector3, m := 1.2) -> Vector3:
	return Vector3(c.x, maxf(c.y, W.height_at(c.x, c.z) + m), c.z)


func _view(name: String, at: Vector3, look: Vector3, her: Vector3, ready = null) -> void:
	if not _want(name):
		return
	P.teleport(Vector3(her.x, W.height_at(her.x, her.z) + 0.1, her.z))
	W.settle(Vector3(her.x, 0, her.z))
	if ready is Callable:
		for i in 300:
			if ready.call():
				break
			await _frames(4)
	var c := _lift(at)
	for i in 4:
		cam.cinematic(c, look, 0.0)
		await _frames(20)
	cam.cinematic(c, look, 0.0)
	await _frames(2)
	D.capture("trials_" + name)


func _run() -> void:
	while G.mode != "play":
		await get_tree().process_frame
	P = G.sys("player")
	W = G.sys("world")
	D = G.sys("debug")
	cam = G.sys("camera")
	sv = G.sys("save")
	var T = G.sys("trials")
	var E = G.sys("errands")
	var ui = G.sys("ui")
	if ui and "layers" in ui and ui.layers.has("hud"):
		ui.layers.hud.visible = false
	var sky = G.sys("sky")
	if sky:
		sky.set_hour(15.5)
		sky.set_weather({"rain": 0.0, "cloud": 0.2})
	sv.state.abilities["broom"] = true
	sv.state.flags["majo_named"] = true
	var w = T.wstate()
	w.pages["pg_wind"] = "seen"
	w.pages["pg_fire"] = "open"
	w.pages["pg_ice"] = "open"
	T.pages.start()
	for id in ["rc_heart", "rc_coast"]:
		var r: Dictionary = T.rings.ring(id, 0)
		var n: Vector3 = r.normal
		var side := Vector3(n.z, 0, -n.x).normalized()
		var at: Vector3 = r.pos - n * 16.0 + side * 5.0 + Vector3.UP * 2.5
		await _view("ring_" + id, at, r.pos, at - n * 20.0)
	for id in ["pg_wind", "pg_fire", "pg_ice"]:
		var s: Dictionary = T.pages.get_site(id)
		var c: Vector3 = s.center
		var m: Vector3 = s.marker_pos
		var d := Vector3(m.x - c.x, 0, m.z - c.z).normalized()
		var side := Vector3(d.z, 0, -d.x)
		var at := m + d * 8.0 + Vector3.UP * 3.0 + side * 3.0
		await _view("page_" + id, at, (c + m) / 2.0 + Vector3.UP * 1.2, at + d * 25.0)
	var N = E.travellers
	for id in ["marta", "otto", "ilse"]:
		N.home(id)
		var nn = N.get_npc(id)
		var f := float(nn.def.get("face", 0.0))
		var fwd := Vector3(sin(f), 0, cos(f))
		var right := Vector3(-fwd.z, 0, fwd.x)
		var h: Vector3 = nn.home
		await _view("npc_" + id, h + fwd * 4.2 + Vector3.UP * 1.55 + right * 0.8, h + Vector3.UP * 1.1, h + fwd * 35.0,
			func(): return N.is_present(id))
	var F = E.ford
	if F.ok:
		F.freeze()
		var at: Vector3 = F.mid + F.u * 14.0 + Vector3.UP * 5.0
		await _view("ford", at, F.mid, at + F.u * 20.0, func(): return N.is_present("tomas"))
	if not E.stove.is_empty():
		ErrandProps.stove_light(E.stove.st, true)
		var ry: float = (E.stove.st.group as Node3D).rotation.y
		var fwd := Vector3(sin(ry), 0, cos(ry))
		var right := Vector3(-fwd.z, 0, fwd.x)
		var sp: Vector3 = E.stove.pos
		await _view("stove", sp + fwd * 3.4 + Vector3.UP * 1.3 + right * 1.0, sp + Vector3.UP * 0.7, sp + fwd * 30.0,
			func(): return N.is_present("hanna"))
	print("[trials-shots] done")
	get_tree().quit()
