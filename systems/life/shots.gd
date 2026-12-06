extends Node
## Staged off-screen captures of world life and weather (never part of play). life.gd adds this node when the run
## passes `--life-shots=a,b,…`:
##   tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1600x900 --life-shots=vat
## Each scene is a Callable(shots) that sets the stage and returns; then the frame is saved as
## G.sys("debug").capture("life_<scene>") (.tmp/shots/). Scenes come from here (vat) and from every life module and
## the weather system that has `shots() -> {name: Callable}`. The run quits when the list is done.
## Helpers for scenes: place(x, z, yaw, hour), view(from, to), hour(h), wait(frames), L (the life system).

const Vat := preload("res://systems/life/vat.gd")

var L
var P
var cam
var scenes: Dictionary = {}
var _probe: Node3D


func run(life) -> void:
	L = life
	if not G.booted_ok:
		await G.booted
	P = G.sys("player")
	cam = G.sys("camera")
	G.params["god"] = "1"
	while G.mode != "play":
		await get_tree().process_frame
	await wait(30)
	scenes["vat"] = _vat
	for m in L.modules.values():
		if m.has_method("shots"):
			scenes.merge(m.shots())
	var w = G.sys("weather")
	if w and w.has_method("shots"):
		scenes.merge(w.shots())
	for n in str(G.params.get("life-shots", "vat")).split(",", false):
		if not scenes.has(n):
			push_warning("[life] no shot scene " + n)
			continue
		await scenes[n].call(self)
		await wait(2)
		G.sys("debug").capture("life_" + n)
		print("[life] shot %s: %s" % [n, JSON.stringify(L.stats())])
		if w and w.has_method("stats"):
			print("[weather] shot %s: %s" % [n, JSON.stringify(w.stats())])
		if cam and cam.has_method("release"):
			cam.release()
	get_tree().quit()


func wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Her at (x, z) facing yaw on the ground, at hour h (sky clock), the camera behind her; the world streams in.
func place(x: float, z: float, yaw := 0.0, h := -1.0, settle := 90) -> void:
	var W = G.sys("world")
	var y: float = W.height_at(x, z) if W else 0.0
	if P:
		P.teleport(Vector3(x, y + 0.05, z))
		P.vel = Vector3.ZERO
		P.yaw = yaw
	if cam:
		cam.set_behind(yaw)
		cam.snap()
	if h >= 0.0:
		hour(h)
	await wait(settle)


func hour(h: float) -> void:
	var sky = G.sys("sky")
	if sky:
		sky.set_hour(h)


## A fixed camera from `from` looking at `to` (held until the next scene).
func view(from: Vector3, to: Vector3, settle := 20) -> void:
	if cam and cam.has_method("cinematic"):
		cam.cinematic(from, to, 0.0)
	await wait(settle)


## Probe: a deer herd and a row of townsfolk baked with Vat and drawn as two MultiMesh draws in front of her.
func _vat(_s) -> void:
	await place(-455.0, 150.0, 0.0, 15.0, 60)
	var base: Vector3 = P.pos if P else Vector3.ZERO
	_probe = Node3D.new()
	_probe.name = "vat_probe"
	G.world_root.add_child(_probe)
	var deer := _bake_glb("res://assets/web/models/refined/ani_deer.glb", {"idle": ["Idle", 15], "walk": ["Walk", 24], "eat": ["Eating", 15]})
	var folk := _bake_actor("char_innkeeper", "res://assets/web/models/journey/innkeeper.glb", {"idle": ["Idle", 15], "walk": ["Walk", 24], "wave": ["Wave", 20]})
	print("[life] vat probe: deer %s · folk %s" % [_info(deer), _info(folk)])
	var W = G.sys("world")
	for b in [deer, folk]:
		if b.is_empty():
			continue
		var pool := Vat.Pool.new(b, 8, "probe")
		_probe.add_child(pool.node)
		pool.begin()
		var states: Array = b.clips.keys()
		for i in 6:
			var x: float = base.x - 5.0 + i * 2.0
			var z: float = base.z - (7.0 if b == deer else 11.0)
			var y: float = W.height_at(x, z) if W else base.y
			var st: String = states[i % states.size()]
			pool.put(Transform3D(Basis(Vector3.UP, PI * 0.5 + i * 0.4), Vector3(x, y, z)), Vat.frame(b.clips[st], i * 0.37), Vat.pack_tint(Color(1.0, 0.9 + 0.05 * i, 0.9)))
		pool.commit()
	await view(base + Vector3(0, 2.2, 2.0), base + Vector3(0, 0.6, -9.0))


func _info(b: Dictionary) -> String:
	if b.is_empty():
		return "-"
	return "%d tris, %d bones, %d rows, %s" % [b.tris, b.n_bones, b.rows, ",".join(b.clips.keys())]


func _bake_glb(path: String, clips: Dictionary) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var m: Node3D = (load(path) as PackedScene).instantiate()
	add_child(m)
	var b := Vat.bake(m, null, clips)
	m.queue_free()
	return b


func _bake_actor(id: String, path: String, clips: Dictionary) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var m: Node3D = (load(path) as PackedScene).instantiate()
	add_child(m)
	var skel: Skeleton3D = m.find_child("Skeleton3D", true, false)
	var ap := AnimationPlayer.new()
	m.add_child(ap)
	ap.root_node = NodePath("..")
	var lib := ClipLib.library_for(id, skel, str(m.get_path_to(skel)), Actor.clips())
	ap.add_animation_library("", lib)
	var b := Vat.bake(m, ap, clips)
	m.queue_free()
	return b
