extends RefCounted
## Toby, the travelling pedlar (data/shops.json "pedlar", words client.pedlar.*). One wagon, one horse, six waysides:
## he stands at stop (day mod 6) of the main road, so whoever listens to him knows where he is tomorrow. Nobody sees the
## wagon go or come out of thin air: it stays while she could see it (DROP), and if she is at the next stop before him, as
## he tells his customers to be, it comes when she looks away or, if she stands waiting, in a short blackout (_arrive).
## His stock follows the day and the place: something fresh (the horse eats it too), the place's own dish, a cup, one
## trinket (the first level of an upgrade she does not have yet) and the news of the road, which marks stars and places on
## her map. Who feeds the horse gets the day's news for nothing.
##
##   here -> Dictionary (the stop he stands at) · open -> bool · wares() -> rows of shop.gd · remark() · tell() · treat()
##   talk() · feed() · npc(id) / name_of(id) (systems/cast asks for people it does not know) · place(i) (tests)
## Saved in state.shop: met, fed (day), talked {chat: 1}, told {landmark: 1}.

const Cart := preload("res://systems/collect/pedlar_cart.gd")
const ID := "tobias"
const BUILD := 230.0          # the wagon is built this far out …
const DROP := 280.0           # … and let go beyond this; only then can he be on his way
const WAIT := Vector2(40.0, 3.0)          # who stands this near his next stop (m) for this long (s) is waiting for him
const FRONT := Vector3(-1.3, 0, 3.3)       # where a customer stands
const LOOK := 0.5              # s between two looks at what is still for sale
const HORSE := "res://assets/web/models/creatures/ani_horse.glb"
const HAT := "folk_hat_straw"
const STAND := Vector3(-1.95, 0, 1.10)     # his place, on the wagon's ground plan
const HORSE_AT := Vector3(3.6, 0, 0.3)
const HAT_SEAT := Transform3D(Vector3(1.28, 0, 0), Vector3(0, 1.21, 0.42), Vector3(0, -0.42, 1.21), Vector3(-0.01, 1.985, 0.83))
const MAN := {"asset": "char_elaina_father", "tint": [["coat", 0xb5683f], ["blouse|collar", 0xf3e2bd], ["skirt", 0x5b6b52],
	["Hair", 0x9a5b34], ["leather", 0x7a4a2c]]}
const COAT := {"Main": "d8b478", "Main_Dark": "a87f4c", "Main_Light": "f3e2bb", "Hair": "6b4630", "Muzzle": "8d6a5a", "Hooves": "5a4a42"}

var C                          # the collect system
var D: Dictionary
var here: Dictionary = {}
var at := Vector3.ZERO
var yaw := 0.0
var heard := ""                # what the last news said
var scene: Node3D
var cart: MeshInstance3D
var travellers: ErrandTravellers
var _i := -1                   # the stop he stands at
var _laid := ""                # what the counter shows
var _kit: RefCounted           # the wagon on the bench …
var _task := -1                # … of a worker
var _look := 0.0
var _lamp: OmniLight3D
var _horse: AnimationPlayer
static var _coat: ArrayMesh    # the horse in two surfaces (_groom)
static var _models: Array = [] # the horse and his hat, null while they are on their way
var _chew := 0.0
var _ring := 0.0
var _busy := false
var _awaited := false          # she was at the stop before him …
var _stood := 0.0              # … and has stood there for so long
var _shown := false            # the grass and the map know that he is there
var _game := 0                 # counts start()


## what systems/cast hands to the dialogue
class Guest:
	extends RefCounted
	var o
	var actor:
		get: return o.travellers.actor(ID)
	func pos_of():
		return o.travellers.pos_of(ID) if o.open else null


var _guest: Guest


func _init(collect) -> void:
	C = collect
	D = C.shop.D.get("pedlar", {})
	_guest = Guest.new()
	_guest.o = self
	travellers = ErrandTravellers.new(G.world_root, {ID: MAN}, func(_l, _r): return null, func(_id): return open, func(_id): return _ground(STAND))
	travellers.get_npc(ID).props.append({"on_spawn": _hat, "on_erase": func(_a): pass})
	var cast = G.sys("cast")
	if cast and "hosts" in cast:
		cast.hosts.append(self)
	var I = G.sys("interact")
	if I:
		I.add({"get_pos": func(_o): return _ground(STAND) + Vector3(0, 0.9, 0) if open else null, "radius": 2.8, "priority": 3, "broom": true,
			"enabled": _free, "prompt": func(): return G.t("gameplay.errands.prompt.talk", {"name": G.t("client.pedlar.name")}),
			"on_interact": func(): talk()})
		I.add({"get_pos": func(_o): return _ground(HORSE_AT + Vector3(-0.6, 0, 0.5)) + Vector3(0, 0.9, 0) if open else null, "radius": 2.3, "priority": 2,
			"enabled": func(): return _free() and _snack() != "" and int(C.shop.state().get("fed", -1)) != C.shop.day(),
			"prompt": func(): return G.t("client.pedlar.feed", {"item": G.t("gameplay.item.%s.name" % _snack())}),
			"on_interact": func(): feed()})
	var L = G.sys("wilds")
	if L:
		L.add_marker_source(_markers)


var open: bool:
	get:
		return not here.is_empty() and not _awaited and _on_road()


## He sets out once she has read the book at home.
func _on_road() -> bool:
	var Q = G.sys("quests")
	return Q != null and Q.passed(str(D.after[0]), str(D.after[1]))


func _free() -> bool:
	var S = G.sys("story")
	return open and not _busy and G.mode == "play" and not (S != null and S.busy)


func npc(id: String):
	return _guest if id == ID else null


func name_of(id: String):
	return G.t("client.pedlar.name") if id == ID else null


# ---- the round ----------------------------------------------------------------------------------------------------------

## A game begins or is loaded: he stands where that day has him.
func start() -> void:
	_game += 1
	_let_go()
	here = {}
	_i = -1
	_busy = false
	_awaited = false


func stop(day: int) -> Dictionary:
	var all: Array = D.get("stops", [])
	return all[posmod(day, all.size())] if not all.is_empty() else {}


## A point of the wagon's ground plan, on the grass.
func _ground(p: Vector3) -> Vector3:
	var q := at + Basis(Vector3.UP, yaw) * Vector3(p.x, 0, p.z)
	var W = G.sys("world")
	return Vector3(q.x, W.height_at(q.x, q.z) if W else at.y, q.z)


func place(i: int, early := false) -> void:
	_i = i
	_awaited = early
	_shown = false
	here = stop(i)
	yaw = float(here.yaw)
	var W = G.sys("world")
	at = Vector3(float(here.x), 0, float(here.z))
	at.y = W.height_at(at.x, at.z) if W else 0.0
	_let_go()
	travellers.place(ID, _ground(STAND), yaw + 0.25)
	travellers.set_face(ID, yaw + 0.25)


## The grass gives way to the wheels and the map shows the wagon, once he is there.
func _settle() -> void:
	_shown = true
	var W = G.sys("world")
	if W and W.has_method("set_grass_zone"):
		var c := _ground(Vector3(0.5, 0, 0.35))
		W.set_grass_zone("pedlar", {"kind": "paved", "x": c.x, "z": c.z, "r": 2.7, "band": [-0.6, 1.5], "inside": 0.3})
	var L = G.sys("wilds")
	if L:
		L.markers_dirty = true


func update(dt: float) -> void:
	var P = G.sys("player")
	if P == null or D.is_empty() or not C.shop.settled:
		return
	if _coat == null:
		_fetch()
	var i := posmod(C.shop.day(), (D.stops as Array).size())
	var d := Vector2(P.pos.x - at.x, P.pos.z - at.z).length()
	if i != _i and (not open or (scene == null and d > BUILD)):
		var to := stop(i)
		d = Vector2(P.pos.x - float(to.x), P.pos.z - float(to.z)).length()
		place(i, _i >= 0 and d < BUILD)
	if not _on_road():
		_awaited = d < BUILD
	elif _awaited:
		_arrive(dt, d, P)
	travellers.update(dt)
	if not open:
		_let_go()
		return
	if not _shown:
		_settle()
	if scene == null and d < BUILD:
		_build()
	elif scene != null and d > DROP:
		_let_go()
	if scene == null:
		return
	_look -= dt
	if _task >= 0 or (_look <= 0.0 and G.mode == "play"):
		_look = LOOK
		_lay()
	if _horse == null:
		_stable()
	var w = G.sys("weather")
	var dark: float = maxf(float(w.state.night), 0.55 * float(w.state.rain)) if w else 0.0
	_lamp.visible = dark > 0.08
	_lamp.light_energy = 2.1 * dark * (1.0 + 0.05 * sin(Time.get_ticks_msec() * 0.006))
	if _chew > 0.0:
		_chew -= dt
		if _chew <= 0.0:
			_graze()
	_ring -= dt
	if _ring <= 0.0 and d < 55.0:
		# the glass bells along the eave; livelier in a wind
		var wind: float = float(w.state.wind) if w else 0.4
		_ring = randf_range(2.6, 7.0) / clampf(0.5 + wind, 0.5, 1.6)
		C._sfx("wind_chime", {"pos": _ground(Vector3(0, 0, 1.5)) + Vector3(0, 1.9, 0), "vol": 0.22 + 0.25 * wind})


## He is due where she already is. Behind her back he simply comes; before her eyes he waits until she stands still for
## him, and the screen goes dark for as long as it takes to draw up and hang out the bells.
func _arrive(dt: float, d: float, P) -> void:
	var cam: Camera3D = C.get_viewport().get_camera_3d()
	if d > BUILD or (d > 9.0 and not (cam and cam.is_position_in_frustum(at + Vector3(0, 1.2, 0)))):
		_awaited = false
		return
	var S = G.sys("story")
	var cb = G.sys("combat")
	if _busy:
		return
	if d > WAIT.x or G.mode != "play" or P.dead or not P.control or not P.grounded or P.on_broom or P.speed > 0.3 \
			or (cb and cb.in_combat) or (S and S.busy):
		_stood = 0.0
		return
	_stood += dt
	if _stood < WAIT.y:
		return
	_stood = 0.0
	_busy = true
	var game := _game
	var ui = G.sys("ui")
	P.set_control(false)
	if ui:
		ui.fade(1.0, 0.5, Color.BLACK)
	C._sfx("wind_chime", {"pos": at + Vector3(0, 1.9, 0), "vol": 0.6})
	await C.get_tree().create_timer(0.55, false).timeout
	if _still(game):
		_awaited = false
		var q := Basis(Vector3.UP, yaw).transposed() * (P.pos - at) as Vector3
		if q.x > -3.6 and q.x < 5.4 and q.z > -2.0 and q.z < 3.2:      # she stood where the wheels are now
			P.teleport(_ground(FRONT))
			P.yaw = yaw + PI
			var eye = G.sys("camera")
			if eye:
				eye.set_behind(P.yaw)
		for n in 40:
			await C.get_tree().create_timer(0.05, false).timeout
			if not _still(game) or (_task < 0 and _horse != null and travellers.actor(ID) != null):
				break
	if not _still(game):
		return
	_busy = false
	if G.mode == "play":
		P.set_control(true)
	if ui:
		ui.fade(0.0, 0.9, Color.BLACK)
		ui.toast(G.t("client.pedlar.came"), {"icon": "cart", "dur": 3.6})


## Nobody has loaded a game or gone back to the title since.
func _still(game: int) -> bool:
	return game == _game and is_instance_valid(C) and C.is_inside_tree()


# ---- the wagon ----------------------------------------------------------------------------------------------------------

func _let_go() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_kit = null
	if is_instance_valid(scene):
		scene.queue_free()
	scene = null
	cart = null
	_horse = null
	_laid = ""


func _build() -> void:
	scene = Node3D.new()
	scene.name = "Pedlar"
	G.world_root.add_child(scene)
	# the wheels stand on the slope
	var hs := [_ground(Vector3(-0.86, 0, 0.8)).y, _ground(Vector3(0.9, 0, 0.8)).y, _ground(Vector3(-0.86, 0, -0.8)).y, _ground(Vector3(0.9, 0, -0.8)).y]
	var up := Vector3((hs[0] + hs[2] - hs[1] - hs[3]) * 0.5 / 1.76, 1.0, (hs[2] + hs[3] - hs[0] - hs[1]) * 0.5 / 1.6).normalized()
	var tilt := Basis(Quaternion(Vector3.UP, up))
	scene.transform = Transform3D(Basis(Vector3.UP, yaw) * tilt, Vector3(at.x, (hs[0] + hs[1] + hs[2] + hs[3]) * 0.25, at.z))
	cart = MeshInstance3D.new()
	cart.name = "Wagon"
	var details = G.sys("world").details if G.sys("world") and "details" in G.sys("world") else null
	if details:
		cart.material_override = details.material()
	cart.extra_cull_margin = 0.5
	scene.add_child(cart)
	_lay()
	var b := StaticBody3D.new()
	b.name = "WagonBody"
	b.set_meta("climb", false)
	scene.add_child(b)
	for r in [[Vector3(0, 1.02, 0), Vector3(2.76, 0.94, 1.52), 0.0], [Vector3(0, 2.18, -0.28), Vector3(2.96, 0.95, 1.05), 0.0],
			[Vector3(0, 0.92, 1.0), Vector3(2.46, 0.28, 0.56), 0.0], [Vector3(0, 2.02, 1.16), Vector3(3.0, 0.05, 0.95), 0.21],
			[Vector3(0, 0.40, 0), Vector3(2.7, 0.8, 1.7), 0.0], [Vector3(2.3, 0.24, 0), Vector3(1.9, 0.4, 0.8), 0.0]]:
		var shape := BoxShape3D.new()
		shape.size = r[1]
		var s := CollisionShape3D.new()
		s.shape = shape
		s.position = r[0]
		s.rotation.x = r[2]
		b.add_child(s)
	var spots := _yard()
	for i in spots.size():
		var size: Array = Cart.YARD[i][3]
		if size.is_empty():
			continue
		var s := CollisionShape3D.new()
		if size[0] is Vector2:
			s.shape = BoxShape3D.new()
			s.shape.size = Vector3(size[0].x * 2.0, size[1], size[0].y * 2.0)
		else:
			s.shape = CylinderShape3D.new()
			s.shape.radius = size[0]
			s.shape.height = size[1]
		s.transform = spots[i].translated_local(Vector3(0, float(size[1]) * 0.5, 0))
		b.add_child(s)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color("ffb765")
	_lamp.omni_range = 8.5
	_lamp.shadow_enabled = false
	_lamp.position = Vector3(-1.45, 1.72, 1.72)
	scene.add_child(_lamp)
	_stable()


## Where the things about the wagon stand: each on its own bit of grass, seen from the wagon.
func _yard() -> Array[Transform3D]:
	var home := scene.transform.affine_inverse()
	var out: Array[Transform3D] = []
	for row in Cart.YARD:
		out.append(home * Transform3D(Basis(Vector3.UP, yaw + float(row[2])), _ground(row[1]) + Vector3(0, row[1].y - 0.02, 0)))
	return out


## The counter shows what he still has. A worker cuts the mesh; the wagon that stands there stays until the new one is done.
func _lay() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		cart.mesh = _kit.build()
		_kit = null
	var w := []
	for r in C.shop.stock("pedlar"):
		if not C.shop.view("pedlar", r).get("out", false):
			w.append(str(r.key))
	var key := ",".join(w)
	if key == _laid:
		return
	_laid = key
	_kit = Cart.new()
	_task = WorkerThreadPool.add_task(_kit.lay_out.bind(w, _yard()), false, "pedlar's wagon")


## The horse: a straw hat with holes for the ears (the carriage horses of Provence and Sicily wear them).
func _stable() -> void:
	if _coat == null or scene.has_node("Horse"):
		return
	var h: Node3D = (_models[0] as PackedScene).instantiate()
	h.name = "Horse"
	var skin: MeshInstance3D = h.find_children("*", "MeshInstance3D", true, false)[0]
	skin.mesh = _coat
	Look.apply(h, "ani_horse", {"creature": true})
	var ink := (skin.get_active_material(0) as ShaderMaterial).next_pass as ShaderMaterial
	if ink:
		ink.set_shader_parameter("albedo", Color(COAT.Main))
	scene.add_child(h)
	var q := _ground(HORSE_AT)
	h.global_transform = Transform3D(Basis(Vector3.UP, yaw - 0.95), q)
	_horse = h.find_child("AnimationPlayer", true, false)
	if _horse:
		for a in ["Eating", "Idle_Headlow", "Idle", "Idle_2"]:
			if _horse.has_animation(a):
				_horse.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	var sk: Skeleton3D = h.find_child("Skeleton3D", true, false)
	if sk and sk.find_bone("Head") >= 0:
		var on := BoneAttachment3D.new()
		on.bone_name = "Head"
		sk.add_child(on)
		var hat := TrialSculpt.make(HAT, {"cast": false})
		if hat:
			# the skeleton is 42 times her size: take its scale out, then seat the hat behind the brow, tipped forward
			var rest := h.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_rest(sk.find_bone("Head"))
			on.add_child(hat)
			hat.name = "HorseHat"
			hat.transform = rest.affine_inverse() * HAT_SEAT
	var body := StaticBody3D.new()
	body.name = "HorseBody"
	body.set_meta("climb", false)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 2.1
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.rotation.x = PI * 0.5
	cs.position = Vector3(0, 1.0, 0)
	body.add_child(cs)
	h.add_child(body)
	_graze()


## The horse and his hat load in the background as soon as the game is up. Reading the mesh back to groom it takes a frame
## or two: nobody misses them under the title.
static func _fetch() -> void:
	var paths := [HORSE, TrialSculpt.DIR + HAT + ".glb"]
	if _models.is_empty():
		for p in paths:
			if not ResourceLoader.exists(p):
				return
		for p in paths:
			ResourceLoader.load_threaded_request(p)
		_models = [null, null]
	for i in 2:
		if _models[i] == null and ResourceLoader.load_threaded_get_status(paths[i]) == ResourceLoader.THREAD_LOAD_LOADED:
			_models[i] = ResourceLoader.load_threaded_get(paths[i])
	if _models[0] == null or _models[1] == null:
		return
	var h: Node = (_models[0] as PackedScene).instantiate()
	_coat = _groom((h.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh)
	h.free()


## One surface for the coat and one for the eyes, the colours in the vertices: the file has eight, and a surface is drawn
## some six times a frame (itself, its depth, its ink, the shadows). The facets it is cut in run into one another.
static func _groom(src: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for eyes in [false, true]:
		var pos := PackedVector3Array()
		var nrm := PackedVector3Array()
		var col := PackedColorArray()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		var tri := PackedInt32Array()
		for s in src.get_surface_count():
			var m := src.surface_get_material(s) as BaseMaterial3D
			if m == null or m.resource_name.begins_with("Eye") != eyes:
				continue
			var a := src.surface_get_arrays(s)
			var from := pos.size()
			pos.append_array(a[Mesh.ARRAY_VERTEX])
			nrm.append_array(a[Mesh.ARRAY_NORMAL])
			bones.append_array(a[Mesh.ARRAY_BONES])
			weights.append_array(a[Mesh.ARRAY_WEIGHTS])
			var tint := PackedColorArray()
			tint.resize(pos.size() - from)
			tint.fill((Color(COAT[m.resource_name]) if COAT.has(m.resource_name) else m.albedo_color).srgb_to_linear())
			col.append_array(tint)
			for i: int in a[Mesh.ARRAY_INDEX]:
				tri.append(from + i)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = _soften(pos, nrm)
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_BONES] = bones
		arr[Mesh.ARRAY_WEIGHTS] = weights
		arr[Mesh.ARRAY_INDEX] = tri
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var skin := StandardMaterial3D.new()
		skin.resource_name = "Eye" if eyes else "Coat"
		skin.vertex_color_use_as_albedo = true
		out.surface_set_material(out.get_surface_count() - 1, skin)
	return out


## Each corner takes the mean of the facets that meet there, but for those across a sharp edge (ears, hooves).
static func _soften(pos: PackedVector3Array, nrm: PackedVector3Array) -> PackedVector3Array:
	var meet := {}
	for i in pos.size():
		if not meet.has(pos[i]):
			meet[pos[i]] = []
		meet[pos[i]].append(i)
	var out := nrm.duplicate()
	for ids: Array in meet.values():
		for i: int in ids:
			var n := Vector3.ZERO
			for j: int in ids:
				if nrm[i].dot(nrm[j]) > 0.2:
					n += nrm[j]
			out[i] = n.normalized()
	return out


func _graze() -> void:
	if _horse and _horse.has_animation("Idle_Headlow"):
		_horse.play("Idle_Headlow", 0.5)
		_horse.seek(randf() * 2.0)


func _hat(a: Actor) -> void:
	var hat := TrialSculpt.make("hat_felt", {"cast": false})
	if hat:
		a.attach(hat, "head", Vector3(0, 0.15, -0.01), Vector3(-0.1, 0, 0))
		hat.scale = Vector3.ONE * 0.62


# ---- stock ----------------------------------------------------------------------------------------------------------------

func wares() -> Array:
	if here.is_empty():
		return []
	var day: int = C.shop.day()
	var out: Array = []
	var pick := func(list: Array): return list[posmod(day, list.size())]
	out.append({"item": pick.call(D.fresh), "n": 6})
	out.append({"item": here.meal, "n": 3})
	var cup := {"item": pick.call(D.cups), "n": 2}
	if _raining():
		cup["price"] = roundi(float(C.shop.D.prices.get(cup.item, 20)) * float(D.rain))
	out.append(cup)
	var up := _trinket(day)
	if up != "":
		out.append({"up": up, "to": 1, "n": 1})
	if not _lead().is_empty() or C.shop.state().sold.has("pedlar.news"):
		out.append({"news": "news", "n": 1, "price": int(D.news)})
	return out


## The day's trinket: one she bought today stays on the list as gone; else the next upgrade she has no level of.
func _trinket(day: int) -> String:
	var sold: Dictionary = C.shop.state().sold
	var left: Array = []
	for k in D.trinkets:
		if sold.has("pedlar.up_" + str(k)):
			return str(k)
		if C.level(k) < 1:
			left.append(str(k))
	return left[posmod(day, left.size())] if not left.is_empty() else ""


func _raining() -> bool:
	var w = G.sys("weather")
	return w != null and w.rain_at(at) > 0.2


## What he could tell today: the stars nearest to his stop that she neither has nor knows of, else a place never seen.
func _lead() -> Dictionary:
	var L = G.sys("wilds")
	if L == null or here.is_empty():
		return {}
	var w: Dictionary = L.wstate()
	var near: Array = []
	for s in L.star_list:
		var d := Vector2(s.pos.x - at.x, s.pos.z - at.z).length()
		if d < float(D.reach) and not w.stars.has(s.id) and not w.sighted.has(s.id):
			near.append([d, s])
	if not near.is_empty():
		near.sort_custom(func(a, b): return a[0] < b[0])
		# the ones he saw stand together: the nearest, and its neighbours
		var first = near[0][1]
		var ids := []
		for r in near:
			if ids.size() < 3 and Vector2(r[1].pos.x - first.pos.x, r[1].pos.z - first.pos.z).length() < 420.0:
				ids.append(r[1].id)
		return {"stars": ids, "pos": first.pos, "lm": str(first.lm)}
	var told: Dictionary = C.shop.state().get("told", {})
	var best := {}
	var bd := 1500.0
	for e in L.lms:
		var d := Vector2(float(e.l.x) - at.x, float(e.l.z) - at.z).length()
		if d < bd and not w.lm.has(e.l.id) and not told.has(e.l.id):
			bd = d
			best = {"place": str(e.l.id), "pos": Vector3(float(e.l.x), 0, float(e.l.z)), "lm": str(e.l.id)}
	return best


func treat() -> bool:
	return int(C.shop.state().get("fed", -1)) == C.shop.day()


func tell() -> bool:
	var lead := _lead()
	if lead.is_empty():
		return false
	var L = G.sys("wilds")
	var ui = G.sys("ui")
	var v := {"dir": _dir(lead.pos), "place": L.lm_name(lead.lm)}
	if lead.has("stars"):
		for id in lead.stars:
			L.wstate().sighted[id] = 1
		v["n"] = lead.stars.size()
		heard = G.t("client.pedlar.news.stars" if v.n > 1 else "client.pedlar.news.star", v)
		if ui:
			ui.toast(G.t("client.pedlar.marked", {"n": v.n}), {"icon": "map", "dur": 3.4})
	else:
		var s: Dictionary = C.shop.state()
		if not (s.get("told") is Dictionary):
			s["told"] = {}
		s.told[lead.place] = 1
		heard = G.t("client.pedlar.news.place", v)
		if ui:
			ui.toast(G.t("client.pedlar.markedPlace"), {"icon": "map", "dur": 3.4})
	L.markers_dirty = true
	return true


## North is −z on the map.
func _dir(to: Vector3) -> String:
	var names = G.raw("client.pedlar.dir")
	var a := atan2(to.x - at.x, -(to.z - at.z))
	return str(names[posmod(roundi(a / (TAU / 8.0)), 8)]) if names is Array else ""


func remark() -> String:
	if C.shop.purse() < 3:
		return G.t("client.pedlar.say.poor")
	if treat():
		return G.t("client.pedlar.say.fed")
	if _raining():
		return G.t("client.pedlar.say.rain")
	return G.t("client.pedlar.say.tomorrow", {"next": _name(1), "after": _name(2)})


func _name(ahead: int) -> String:
	return G.t("gameplay.travelNotes.%s.title" % str(stop(C.shop.day() + ahead).get("id", "mill")))


func _markers(out: Array) -> void:
	var s: Dictionary = C.shop.state()
	if open and s.get("met", false):
		out.append({"x": at.x, "z": at.z, "icon": "cart", "label": G.t("client.pedlar.shop"), "kind": "npc", "color": "#e8b878"})
	var L = G.sys("wilds")
	for id in s.get("told", {}):
		if L and L.LM.has(id) and not L.is_found(id):
			out.append({"x": float(L.LM[id].x), "z": float(L.LM[id].z), "icon": "rumour", "label": L.lm_name(id), "kind": "place", "color": "#d8c08a"})


# ---- talk -----------------------------------------------------------------------------------------------------------------

func talk() -> void:
	var S = G.sys("story")
	if not _free() or S == null or S.dialogue == null:
		return
	_busy = true
	var s: Dictionary = C.shop.state()
	var v := {"next": _name(1)}
	var P = G.sys("player")
	if P and P.on_broom:
		P.dismount_broom()
	if not s.get("met", false):
		var r: Dictionary = await S.dialogue.play(G.raw("client.pedlar.first"), {"npc": ID, "id": "pedlar_first", "vars": v})
		if not r.get("aborted", false):
			s = C.shop.state()
			s["met"] = true
			G.sys("wilds").markers_dirty = true
			var sv = G.sys("save")
			if sv:
				sv.write(true)
			if int(r.choice if r.choice != null else 1) == 0:
				await C.shop.open("pedlar")
		_busy = false
		return
	var ways := ["shop", "talk", "leave"]
	var K = G.sys("knots")
	if K and K.owned() > 0:
		ways.insert(2, "knots")
	var line := {"who": ID, "text": G.t("client.pedlar.hello." + _greeting()), "choices": ways.map(func(w): return {"text": G.t("client.pedlar.opt." + w)})}
	var r2: Dictionary = await S.dialogue.play([line], {"npc": ID, "id": "pedlar", "vars": v})
	match ways[int(r2.choice)] if r2.get("choice") != null and not r2.get("aborted", false) else "leave":
		"shop":
			await C.shop.open("pedlar")
		"talk":
			await S.dialogue.play(G.raw("client.pedlar.chat." + _chat()), {"npc": ID, "id": "pedlar_chat", "vars": v})
		"knots":
			await K.open()
	_busy = false


func _night() -> bool:
	var w = G.sys("weather")
	return w != null and float(w.state.night) > 0.6


func _greeting() -> String:
	var w = G.sys("weather")
	if _raining():
		return "rain"
	if _night():
		return "night"
	if w and float(w.state.cover) > 0.62:
		return "clouds"
	return "day%d" % posmod(C.shop.day(), 3)


## What he has to say here and now: the rain, the night, the place, each once a round; then where he is tomorrow.
func _chat() -> String:
	var s: Dictionary = C.shop.state()
	if not (s.get("talked") is Dictionary):
		s["talked"] = {}
	var opts: Array = []
	if _raining():
		opts.append("rain")
	if _night():
		opts.append("night")
	opts.append(str(here.id))
	for k in opts:
		if int(s.talked.get(k, -99)) < C.shop.day() - 5:
			s.talked[k] = C.shop.day()
			return k
	return "tomorrow"


# ---- the horse ------------------------------------------------------------------------------------------------------------

## What he would take from her bag: a carrot, else an apple.
func _snack() -> String:
	var sv = G.sys("save")
	for id in ["carrot", "apple"]:
		if sv and int(sv.item_count(id)) > 0:
			return id
	return ""


func feed() -> void:
	var item := _snack()
	var sv = G.sys("save")
	if item == "" or sv == null or not _free():
		return
	sv.add_item(item, -1)
	C._offer()
	var s: Dictionary = C.shop.state()
	s["fed"] = C.shop.day()
	sv.write(true)
	if _horse and _horse.has_animation("Eating"):
		_horse.play("Eating", 0.3)
		_chew = 5.0
	C._burst("heal", _ground(Cart.YARD[0][1]) + Vector3(0, 1.5, 0), {"scale": 0.35})
	G.emit("pedlar:fed", {"item": item})
	var S = G.sys("story")
	if not s.get("treated", false) and S and S.dialogue:
		s["treated"] = true
		_busy = true
		await S.dialogue.play(G.raw("client.pedlar.ate"), {"npc": ID, "id": "pedlar_ate", "vars": {"item": G.t("gameplay.item.%s.name" % item)}})
		_busy = false
	else:
		var ui = G.sys("ui")
		if ui:
			ui.toast(G.t("client.pedlar.fed"), {"icon": item, "dur": 2.8})


func dispose() -> void:
	travellers.dispose()
	travellers = null           # its questions hold this stall
	_let_go()
