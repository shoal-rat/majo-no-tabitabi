class_name ErrandTravellers
extends RefCounted
## The roadside travellers of the errands (web src/gameplay/errands-npc.js): journey-cast bodies (the innkeeper, her
## mother and father, the examining witch) as full Actors, recoloured per material slot (data ERRAND_NPCS tint: [regex
## source, hex] multiplies the albedo of every material whose name matches; [regex, hex, true] is the colour itself: the
## first slot that matches takes it, the others keep their relation to that one) so the innkeeper's body becomes a farmer
## in a blue skirt and the father's a painter in a grey coat. A traveller loads (threaded) within NPC_NEAR 140 m and is let
## go beyond NPC_FAR 165 m, faces her within 7 m (not while sitting or walking), and speaks through the story's
## dialogue (systems/cast asks G.sys("errands").npc(id) for ids it does not know).
##
##   var NPC := ErrandTravellers.new(root, resolve: Callable(lm, rec) -> Vector3, present: Callable(id) -> bool,
##                                   place_of: Callable(id) -> Vector3 | null)
##   NPC.update(dt) · NPC.get_npc(id) · NPC.home(id) · NPC.pos_of(id) · NPC.is_present(id) · NPC.walk_to(id, pts, v, done, clip)
##   NPC.place(id, pos, yaw) · NPC.set_face(id, yaw) · NPC.list

const DIR := "res://assets/web/models/journey/"
const FILES := {"char_innkeeper": "innkeeper.glb", "char_elaina_mother": "elaina_mother.glb",
	"char_elaina_father": "elaina_father.glb", "char_exam_witch": "exam_witch.glb"}
const FACE_R := 7.0
const Faces := preload("res://actors/faces.gd")

var list: Array = []
var by_id: Dictionary = {}
var near_r := 140.0
var far_r := 165.0
var _root: Node3D
var _resolve: Callable
var _present: Callable
var _place_of: Callable
var _hold: Dictionary = {}     # path -> PackedScene (keeps finished threaded loads)


class Traveller:
	extends RefCounted
	var id := ""
	var def: Dictionary = {}
	var asset := ""
	var path := ""
	var pos := Vector3.ZERO
	var home := Vector3.ZERO
	var yaw := 0.0
	var face := 0.0
	var cur_yaw := 0.0
	var homed := false
	var on := false
	var loading := false
	var actor: Actor
	var holder: Node3D
	var walk = null             # {pts, i, v, done, clip} while walking
	var pose := "idle"
	var props: Array = []       # [{on_spawn: Callable(actor), on_erase: Callable(actor)}]
	var painted: Array = []


func _init(root: Node3D, npcs: Dictionary, resolve: Callable, present: Callable, place_of: Callable) -> void:
	_root = root
	_resolve = resolve
	_present = present
	_place_of = place_of
	for id in npcs:
		var d: Dictionary = npcs[id]
		var n := Traveller.new()
		n.id = str(id)
		n.def = d
		n.asset = str(d.get("asset", ""))
		n.path = DIR + str(FILES.get(n.asset, ""))
		n.yaw = float(d.get("face", 0.0))
		n.face = n.yaw
		n.cur_yaw = n.yaw
		n.pose = str(d.get("pose", "idle"))
		list.append(n)
		by_id[n.id] = n


## Resolve (once) and report whether a traveller has a home spot.
func home(id: String) -> bool:
	var n: Traveller = by_id.get(id)
	return _home(n) if n else false


func _home(n: Traveller) -> bool:
	if n.homed:
		return true
	if n.def.get("at") is Dictionary:
		var at: Dictionary = n.def.at
		var p = _resolve.call(str(at.get("lm", "")), at)
		if not (p is Vector3) or (p as Vector3).y < -900.0:
			return false
		n.home = p
	else:
		var p = _place_of.call(n.id) if _place_of.is_valid() else null
		if not (p is Vector3):
			return false
		n.home = p
	n.pos = n.home
	n.homed = true
	return true


func get_npc(id: String) -> Traveller:
	return by_id.get(id)


func actor(id: String) -> Actor:
	var n: Traveller = by_id.get(id)
	return n.actor if n else null


func is_present(id: String) -> bool:
	var n: Traveller = by_id.get(id)
	return n != null and n.actor != null


## Where she stands now (out and homed), else null.
func pos_of(id: String):
	var n: Traveller = by_id.get(id)
	return n.pos if n and n.on and n.homed else null


## Teleport a traveller (state restore): new home + position.
func place(id: String, p: Vector3, yaw = null) -> void:
	var n: Traveller = by_id.get(id)
	if n == null:
		return
	n.home = p
	n.pos = p
	n.homed = true
	if yaw != null:
		n.yaw = float(yaw)
	n.walk = null
	if n.holder:
		n.holder.global_position = p


func set_face(id: String, yaw: float) -> void:
	var n: Traveller = by_id.get(id)
	if n:
		n.face = yaw


## Walk a traveller along points at speed v (m/s); done() when there. Goes on while she is away too.
func walk_to(id: String, pts: Array, v := 1.3, done = null, clip := "walk") -> void:
	var n: Traveller = by_id.get(id)
	if n:
		n.walk = {"pts": pts.duplicate(), "i": 0, "v": v, "done": done, "clip": clip}


func update(dt: float) -> void:
	var P = G.sys("player")
	if P == null:
		return
	var p: Vector3 = P.pos
	var W = G.sys("world")
	for n: Traveller in list:
		var want: bool = bool(_present.call(n.id)) and _home(n)
		if not want:
			if n.on:
				n.on = false
				_erase(n)
			continue
		n.on = true
		var d := Vector2(n.pos.x - p.x, n.pos.z - p.z).length()
		if d > far_r:
			_erase(n)
		elif d < near_r and n.actor == null:
			_spawn(n)
		var a := n.actor
		# walking (the carter crossing the ice): goes on while she is away too
		if n.walk != null:
			var w: Dictionary = n.walk
			var t: Vector3 = w.pts[w.i]
			var dx := t.x - n.pos.x
			var dz := t.z - n.pos.z
			var dl := sqrt(dx * dx + dz * dz)
			if dl < 0.15:
				w.i += 1
				if w.i >= w.pts.size():
					var cb = w.done
					n.walk = null
					if a:
						a.play("sit" if n.pose == "sit" else "idle")
					n.home = n.pos
					if cb is Callable and cb.is_valid():
						cb.call()
			else:
				var s := minf(dl, float(w.v) * dt)
				n.pos.x += dx / dl * s
				n.pos.z += dz / dl * s
				n.pos.y = maxf(W.height_at(n.pos.x, n.pos.z) if W else n.pos.y, t.y if absf(t.y) < 1e5 else -INF)
				n.yaw = atan2(dx, dz)
				if a:
					if str(w.clip) == "push" and a.has("push"):
						if a.current != "push":
							a.play("push")
					else:
						a.move(float(w.v))
		if a == null or n.holder == null:
			continue
		n.holder.global_position = n.pos
		var near := d < FACE_R and n.walk == null and n.pose != "sit"
		var yaw: float = n.yaw if n.walk != null else (atan2(p.x - n.pos.x, p.z - n.pos.z) if near else n.face)
		n.cur_yaw += wrapf(yaw - n.cur_yaw, -PI, PI) * minf(1.0, dt * 6.0)
		n.holder.rotation = Vector3(0, n.cur_yaw, 0)


func _spawn(n: Traveller) -> void:
	if n.actor or not ResourceLoader.exists(n.path):
		return
	if not _hold.has(n.path):
		if not n.loading:
			n.loading = true
			ResourceLoader.load_threaded_request(n.path)
			return
		var st := ResourceLoader.load_threaded_get_status(n.path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		n.loading = false
		if st != ResourceLoader.THREAD_LOAD_LOADED:
			push_warning("[errands] could not load " + n.path)
			return
		_hold[n.path] = ResourceLoader.load_threaded_get(n.path)
	var a := Actor.create(n.asset, n.path, preload("res://actors/groom.gd").OWN.get(n.id, ""))
	if a == null:
		return
	Faces.wear(a, Faces.passer(n.asset, n.id))
	a.use_pose_palette()
	n.actor = a
	n.holder = Node3D.new()
	n.holder.name = "errand_" + n.id
	_root.add_child(n.holder)
	n.holder.add_child(a)
	n.holder.global_position = n.pos
	n.holder.rotation = Vector3(0, n.cur_yaw, 0)
	n.painted = paint(a, n.def.get("tint", []))
	a.fidgets = n.pose == "idle"
	a.play("sit" if n.pose == "sit" and a.has("sit") else "idle")
	for pr in n.props:
		var f = pr.get("on_spawn")
		if f is Callable and f.is_valid():
			f.call(a)


func _erase(n: Traveller) -> void:
	if n.actor:
		for pr in n.props:
			var f = pr.get("on_erase")
			if f is Callable and f.is_valid():
				f.call(n.actor)
	if n.holder and is_instance_valid(n.holder):
		n.holder.queue_free()
	n.holder = null
	n.actor = null
	n.painted = []


func dispose() -> void:
	for n in list:
		_erase(n)


## Multiply material colours by name (rules: [[regex source, hex int], …], web paintActor): own copies of the matching
## materials (Look caches converted materials per source, shared by every actor of the asset). Returns the copies.
static func paint(a: Actor, rules) -> Array:
	if a == null or a.model == null or not (rules is Array) or (rules as Array).is_empty():
		return []
	var res: Array = []
	for r in rules:
		var re := RegEx.new()
		if re.compile(str(r[0])) == OK:
			res.append([re, Color.hex((int(r[1]) << 8) | 0xff), r.size() > 2 and r[2]])
	var done := {}
	for mi: MeshInstance3D in a.model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var cur := mi.get_active_material(i)
			if not (cur is ShaderMaterial):
				continue
			var src: Material = mi.mesh.surface_get_material(i)
			var nm := src.resource_name if src else cur.resource_name
			if done.has(cur):
				if done[cur] != cur:
					mi.set_surface_override_material(i, done[cur])
				continue
			var hit = null
			for h in res:
				if (h[0] as RegEx).search(nm):
					hit = h
					break
			if hit == null:
				done[cur] = cur
				continue
			var own := (cur as ShaderMaterial).duplicate() as ShaderMaterial
			var c = own.get_shader_parameter("albedo")
			var k: Color = hit[1]
			if c is Color:
				if hit[2]:
					hit[1] = Color(k.r / maxf(c.r, 0.02), k.g / maxf(c.g, 0.02), k.b / maxf(c.b, 0.02))
					hit[2] = false
					k = hit[1]
				own.set_shader_parameter("albedo", Color(minf(c.r * k.r, 1.0), minf(c.g * k.g, 1.0), minf(c.b * k.b, 1.0), c.a))
			# the ink outline pass stays shared (it only reads the base's thickness)
			done[cur] = own
			mi.set_surface_override_material(i, own)
	var out: Array = []
	for k in done:
		if done[k] != k:
			out.append(done[k])
	return out
