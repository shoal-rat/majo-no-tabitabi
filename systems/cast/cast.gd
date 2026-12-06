extends Node
## cast — the journey's story people (web src/story/episode-cast.js, G.npcs): her father and mother, the examining
## witch, Fran, Saya and the innkeeper. Each stands at an anchor the current story step picks (homes(step)); a person
## loads (threaded) when she comes within 140 m and is let go beyond 165 m, faces her within 7 m, and Saya / Fran ride a
## broom when a scene puts them in the air (air_pose). Accessories are joints of the models: the brooch on her, the
## apprentice hat on Saya. The story system ticks this (S update order: cast first). docs/systems/story.md "Cast".
##
##   var C = G.sys("cast")
##   C.get_npc(id) → {id, pos, anchor, air, yaw, actor …} · C.actor(id) · C.is_present(id) · C.pos_of(id) → Vector3 | null
##   C.stage(force) · C.air_pose(id, pos, yaw, airborne) · C.stand_point(id, anchor) · C.gesture(id, state)
##   C.accessories() · C.homes(step_id) · C.list

const DIR := "res://assets/web/models/journey/"
const ASSETS := {
	"father": ["char_elaina_father", "elaina_father.glb"],
	"mother": ["char_elaina_mother", "elaina_mother.glb"],
	"exam": ["char_exam_witch", "exam_witch.glb"],
	"fran": ["char_fran", "fran.glb"],
	"saya": ["char_saya", "saya.glb"],
	"innkeeper": ["char_innkeeper", "innkeeper.glb"],
}
const SPAWN_R := 140.0
const ERASE_R := 165.0
const FACE_R := 7.0
const ENROLLED := ["invitation", "storm", "honest", "practice", "duel", "invest"]
const SAYA_AT := {"collision": "roof", "repair": "roof", "inquire": "innDesk", "lodge": "innDesk", "teach": "practice",
	"course": "practice", "praise": "practice", "clue": "innRoom", "return": "innRoom", "hat": "innRoom", "depart": "gate"}

var list: Array = []
var by_id: Dictionary = {}
var _last_tag := ""
var _faces: Dictionary = {}
var _hold: Dictionary = {}     # path -> PackedScene (keeps finished threaded loads in the cache)
var _root: Node3D


class Npc:
	extends RefCounted
	var id := ""
	var asset := ""
	var path := ""
	var pos := Vector3.ZERO
	var anchor = null          # String or null (not placed)
	var air := false
	var yaw := 0.0
	var actor: Actor = null
	var holder: Node3D = null  # the node in the world: the actor and her broom
	var broom: Node3D = null
	var loading := false
	var cur_yaw := 0.0


func setup() -> void:
	for id in ASSETS:
		var n := Npc.new()
		n.id = id
		n.asset = ASSETS[id][0]
		n.path = DIR + ASSETS[id][1]
		list.append(n)
		by_id[id] = n
	var raw = _json("res://assets/world/anchors.json")
	if raw is Dictionary and raw.get("anchors") is Dictionary:
		for k in raw.anchors:
			_faces[k] = float(raw.anchors[k].get("face", 0.0))


static func _json(path: String):
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _S():
	return G.sys("story")


## Where everyone stands at a step (web homes()).
func homes(step: String) -> Dictionary:
	var Q = G.sys("quests")
	var active = Q.tracked_id() if Q else null
	var S = _S()
	var memory: bool = S != null and S.spar != null and S.spar.memory
	var fran := "franDoor"
	if memory or step == "promise":
		fran = "franTrial"
	elif active == "apprentice" and ENROLLED.has(step):
		fran = "franLesson" if step == "invitation" else "franTrial"
	var saya = null
	if active != "apprentice":
		saya = SAYA_AT.get(step, null if active != null else "gate")
	return {
		"mother": "farewell" if step == "promise" else "home",
		"father": "farewell" if step == "promise" else "home",
		"exam": "townWitch",
		"fran": fran,
		"innkeeper": "shop",
		"saya": saya,
	}


## Where a person stands at an anchor. A point moved aside from the anchor is set down on the surface under it.
func stand_point(id: String, anchor_name: String) -> Vector3:
	var S = _S()
	var a: Vector3 = S.anchor(anchor_name) if S else Vector3.ZERO
	var out := a
	if id == "father":
		out.x += 2.3 if anchor_name == "home" else 1.75
		out.z -= 0.65
	if id == "mother" and anchor_name == "home":
		out.x -= 2.5
		out.z += 0.9
	if id == "saya" and anchor_name == "innDesk":
		out.x += 1.0
	# on the flat ridge of the accident roof, north of the broken patch, looking down at it
	if id == "saya" and anchor_name == "roof":
		out.z -= 2.3
	if id == "fran" and anchor_name == "franTrial":
		out.x += 3.0
		out.z -= 1.0
	if (out.x != a.x or out.z != a.z) and S:
		out.y = S.ground(out.x, out.z, a.y + 0.75)
	return out


func _locate(n: Npc, anchor_name) -> void:
	n.anchor = anchor_name
	n.air = false
	if anchor_name == null:
		return
	n.pos = stand_point(n.id, str(anchor_name))


func stage(force := false) -> void:
	var S = _S()
	var Q = G.sys("quests")
	var step: String = S.current_id() if S else ""
	if step == "":
		step = "free"
	var tracked = Q.tracked_id() if Q else null
	var tag := "%s/%s" % [tracked if tracked != null else "free", step]
	if force or tag != _last_tag:
		_last_tag = tag
		var spots := homes(step)
		for n in list:
			_locate(n, spots.get(n.id))


func air_pose(id: String, place: Vector3, yaw: float, airborne: bool) -> void:
	var n: Npc = by_id.get(id)
	if n == null or n.anchor == null:
		return
	n.pos = place
	n.yaw = yaw
	n.air = airborne


func _world_root() -> Node3D:
	if _root == null or not is_instance_valid(_root):
		_root = Node3D.new()
		_root.name = "story_cast"
		(G.world_root if G.world_root else self).add_child(_root)
	return _root


func _spawn(n: Npc) -> void:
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
			push_warning("[cast] could not load " + n.path)
			return
		_hold[n.path] = ResourceLoader.load_threaded_get(n.path)
	var a := Actor.create(n.asset, n.path)
	if a == null:
		return
	n.actor = a
	n.holder = Node3D.new()
	n.holder.name = "cast_" + n.id
	_world_root().add_child(n.holder)
	n.holder.add_child(a)
	n.holder.global_position = n.pos
	a.fidgets = true
	a.play("idle")
	if n.id == "fran":
		a.attach(PlayerProps.wand(), "handR", Vector3(-0.075, -0.025, 0), Vector3(PI / 2, 0, -0.25))
	if n.id == "saya" or n.id == "fran":
		n.broom = PlayerProps.broom()
		n.broom.position = Broom.SEAT
		n.broom.visible = false
		n.holder.add_child(n.broom)
	n.cur_yaw = _faces.get(n.anchor, 0.0) if n.anchor != null else 0.0
	accessories()


func _erase(n: Npc) -> void:
	if n.holder and is_instance_valid(n.holder):
		n.holder.queue_free()
	n.holder = null
	n.actor = null
	n.broom = null


## Each frame, from the story system.
func tick(dt: float) -> void:
	stage()
	var P = G.sys("player")
	if P == null:
		return
	var p: Vector3 = P.pos
	for n in list:
		var distance := Vector2(n.pos.x - p.x, n.pos.z - p.z).length()
		if n.anchor == null or distance > ERASE_R:
			_erase(n)
			continue
		if distance < SPAWN_R and n.actor == null:
			_spawn(n)
		var a: Actor = n.actor
		if a == null:
			continue
		var airborne: bool = n.air
		if n.broom and n.broom.visible != airborne:
			n.broom.visible = airborne
			a.play("sit_broom" if airborne else "idle")
		n.holder.global_position = n.pos
		var yaw: float = n.yaw if airborne else (atan2(p.x - n.pos.x, p.z - n.pos.z) if distance < FACE_R else float(_faces.get(n.anchor, 0.0)))
		n.cur_yaw += wrapf(yaw - n.cur_yaw, -PI, PI) * minf(1.0, dt * 8.0)
		n.holder.rotation = Vector3(0, n.cur_yaw, 0)


# ---- queries --------------------------------------------------------------------------------------------------------------

func get_npc(id: String):
	return by_id.get(id)


func actor(id: String):
	var n: Npc = by_id.get(id)
	if n:
		return n.actor
	var e = G.sys("errands")
	if e and e.has_method("npc"):
		var x = e.npc(id)
		return x.get("actor") if x else null
	return null


func is_present(id: String) -> bool:
	return actor(id) != null


func pos_of(id: String):
	var n: Npc = by_id.get(id)
	if n:
		return n.pos if n.anchor != null else null
	var e = G.sys("errands")
	if e and e.has_method("npc"):
		var x = e.npc(id)
		if x and x.has_method("pos_of"):
			return x.pos_of()
	return null


## Roadside travellers (errands) name themselves; the story cast's names come from story.name.*.
func name_of(id: String):
	if by_id.has(id):
		return null
	var e = G.sys("errands")
	return e.name_of(id) if e and e.has_method("name_of") else null


func gesture(id: String, state: String) -> void:
	var a = actor(id)
	if a and a.has_method("has") and a.has(state):
		a.play(state, {"restart": true})


# ---- accessories (joints of the models) -----------------------------------------------------------------------------------

func accessories() -> void:
	var sv = G.sys("save")
	var fl: Dictionary = sv.flags() if sv else {}
	var P = G.sys("player")
	if P and P.actor is Actor:
		set_accessory(P.actor, "Journey_Brooch", bool(fl.get("majo_brooch", false)))
	var saya: Npc = by_id.get("saya")
	if saya and saya.actor:
		set_accessory(saya.actor, "Journey_ApprenticeHat", bool(fl.get("majo_saya_hat", false)))


## Show / hide an accessory: a skeleton joint scaled to 1 or to almost nothing (the web scales the joint node), or a node
## of that name in the model.
static func set_accessory(a: Actor, joint: String, on: bool) -> void:
	var k := 1.0 if on else 0.00001
	if a.skeleton:
		var b := a.skeleton.find_bone(joint)
		if b >= 0:
			a.skeleton.set_bone_pose_scale(b, Vector3.ONE * k)
			return
	if a.model:
		var nd := a.model.find_child(joint, true, false)
		if nd is Node3D:
			nd.scale = Vector3.ONE * k


## The accessory's scale (tests): 1 shown, ~0 hidden, -1 when the model has no such joint.
static func accessory_scale(a, joint: String) -> float:
	if a == null:
		return -1.0
	if a.skeleton:
		var b: int = a.skeleton.find_bone(joint)
		if b >= 0:
			return a.skeleton.get_bone_pose_scale(b).x
	if a.model:
		var nd = a.model.find_child(joint, true, false)
		if nd is Node3D:
			return nd.scale.x
	return -1.0
