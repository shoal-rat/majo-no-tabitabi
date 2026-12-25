extends Node
## cast — the journey's story people (web src/story/episode-cast.js @079f11a, G.npcs): her father and mother, the
## examining witch, Fran, Saya and the innkeeper; episode two's people of the City of Magic (gate guard, jeweller, the
## grand inn's clerk, the old witch, three residents, a roof neighbour); episode three's (the flower girl, the two guards of
## 塔冠之国, the young one again out of uniform, the walker in the rain, the bookseller); and any person the client's story
## layer adds (data/story/cast.json). Most reuse a journey body recoloured per material slot (CAST_TINT multiplies,
## CAST_HAIR / CAST_SET set a colour outright). Each stands at an anchor the current story step picks (homes(step)); a
## person loads (threaded) within 140 m and is let go beyond 165 m, faces her within 7 m, and the flyers ride a broom when
## a scene puts them in the air (air_pose). Accessories are joints of the models: the brooch on her, the apprentice hat on
## Saya. The story system ticks this (S update order: cast first). docs/systems/story.md "Cast".
##
##   var C = G.sys("cast")
##   C.get_npc(id) → Npc {id, pos, anchor, air, yaw, actor, pose, still, age …} · C.actor(id) · C.is_present(id)
##   C.pos_of(id) → Vector3 | null · C.stage(force) · C.air_pose(id, pos, yaw, airborne) · C.walk_pose(id, pos, yaw)
##   C.set_pose(id, pose) · C.respawn(id) · C.saya_hat() · C.stand_point(id, anchor) · C.gesture(id, state)
##   C.accessories() · C.homes(step_id) · C.list · static C.set_colour(actor, regex, hex)

const DIR := "res://assets/web/models/journey/"
const Travellers = preload("res://systems/errands/travellers.gd")
const StoryLayer = preload("res://systems/story/layer.gd")
## the web's cast when data/gen is absent (episode one's people)
const ASSETS := {
	"father": "char_elaina_father", "mother": "char_elaina_mother", "exam": "char_exam_witch", "fran": "char_fran",
	"saya": "char_saya", "innkeeper": "char_innkeeper",
}
## episode three's steps at 塔冠之国 and of the grey return (web CROWN_STEPS / GREY_STEPS)
const CROWN_STEPS := ["crown", "stopped", "contraband", "tour", "inn", "dawnGate"]
const GREY_STEPS := ["grey", "field", "rain", "paper"]
## whole-episode poses of the episode-three cast (the girl and her brother sit in the flowers; the walker carries)
const POSE_ALL := {"flowerGirl": "sit_ground", "brother": "sit_ground", "walker": "carry"}
## Saya through episode two (step → anchor) and her sitting poses per step
const SAYA := {"collision": "roof", "repair": "roof", "heal": "roof",
	"inquire": "innDesk", "jeweller": "innDesk", "grandInn": "innDesk", "roofWindow": "innDesk", "lodge": "innDesk",
	"search": "roof", "searchEnd": "roof", "room": "innRoom",
	"teach": "practice", "course": "practice", "stopStart": "practice", "letGo": "practice", "praise": "practice",
	"bottle": "practice", "wrists": "practice", "residents": "innDesk", "clue": "innDesk",
	"return": "innRoom", "hat": "innRoom", "lastNight": "innRoom", "depart": "gate"}
const POSES := {"saya": {"room": "sit", "return": "sit", "hat": "sit", "lastNight": "sit", "teach": "sit_ground"}}
## on the edge of the bed in Elaina's room (the cheap inn's east bed, its top ~0.8 m)
const SAYA_BED := Vector2(-2115.55, -522.2)
const SPAWN_R := 140.0
const ERASE_R := 165.0
const FACE_R := 7.0
## two people standing closer than this (centres, m; SEP_HERO from the heroine) are drawn apart: shoulders, a coat or
## skirt each side. Anchors and story walks put people on top of each other or of her (the mother at the door, the old
## couple at the well); each is moved by its share of the overlap, eased, never seated people or flyers in the air.
const SEP_R := 0.58
const SEP_HERO := 0.8      # m: from the heroine, whose long coat flares out to ~0.4 m round her
const SEP_H := 1.2         # m: only people standing at about the same height
const BenchCloth := preload("res://actors/bench_cloth.gd")
const Faces := preload("res://actors/faces.gd")
const BROOM_IN := 0.2      # s: a flyer's broom shows this long after the seated pose starts fading in (0.25 s)
const ENROLLED := ["invitation", "storm", "honest", "practice", "duel", "invest"]

var street := preload("res://systems/cast/inn_street.gd").new()
var list: Array = []
var by_id: Dictionary = {}
var hosts: Array = []      # systems with people of their own: npc(id) -> {actor, pos_of()} | null, name_of(id) -> String | null
var _last_tag := ""
var _faces: Dictionary = {}
var _pending := {}
var _hold: Dictionary = {}     # path -> PackedScene (keeps finished threaded loads in the cache)
var _root: Node3D
var tint: Dictionary = {}      # id -> [[regex, hex]] multiplied (web CAST_TINT)
var hair: Dictionary = {}      # id -> hex set outright on /Hair/ (web CAST_HAIR)
var paint_set: Dictionary = {} # id -> [[regex, hex]] set outright (web CAST_SET)
var flyers: Array = ["saya", "fran", "roofFlyer"]
var client_homes: Dictionary = {}   # id -> {quest.step | quest | "*": anchor} from the story layer (data/story/cast.json)
## web people placed at client steps: id -> {"quest.step": anchor}, from rows in data/story/<epN>/cast.json whose id the
## web cast already has (only their exact "quest.step" homes are read; every chapter folder adds its own)
var step_homes: Dictionary = {}


class Npc:
	extends RefCounted
	var id := ""
	var asset := ""
	var path := ""
	var pos := Vector3.ZERO
	var anchor = null          # String or null (not placed)
	var air := false
	var walking := false       # moved by the story (walk_pose): faces where it walks
	var yaw := 0.0
	var pose = null            # the step's full-body loop (sit, sit_ground, carry …) or null (idle)
	var posed = null           # the loop the actor plays now
	var still := false         # the grey field's girl and her brother: no turning to her (flowers_beats dress)
	var age := 0.0
	var actor: Actor = null
	var holder: Node3D = null  # the node in the world: the actor and her broom
	var wand: Node3D = null
	var folds: BenchCloth
	var broom: Node3D = null
	var cur_yaw := 0.0
	var mounted := false       # on the broom (the pose); the broom itself shows once the seated pose is mostly in
	var flight
	var broom_in := 0.0
	var paired := false        # finite shoulder marks during an authored embrace
	var sep := Vector3.ZERO    # drawn offset that keeps her out of the heroine and the others (eased; pos untouched)
	var bare := Vector3.INF    # set down here while the houses were out: once more when they are in, if she has not moved


func setup() -> void:
	var jc = G.data("journey-cast", {})
	var assets: Dictionary = jc.get("CAST_ASSETS", ASSETS) if jc is Dictionary and jc.get("CAST_ASSETS") is Dictionary else ASSETS
	if jc is Dictionary:
		# copies: the layer's people are added below and must not write into the web table G.data hands out
		tint = jc.CAST_TINT.duplicate() if jc.get("CAST_TINT") is Dictionary else {}
		hair = jc.CAST_HAIR.duplicate() if jc.get("CAST_HAIR") is Dictionary else {}
		paint_set = jc.CAST_SET.duplicate() if jc.get("CAST_SET") is Dictionary else {}
		if jc.get("CAST_FLYERS") is Array:
			flyers = jc.CAST_FLYERS.duplicate()
	for id in assets:
		_add(str(id), str(assets[id]))
	# the client's own people (story layer, data/story/cast.json + each chapter folder's cast.json):
	# {id: {asset, tint, hair, set, flyer, homes}}
	var own = StoryLayer._data("cast")
	if own is Dictionary:
		for id in own:
			var d = own[id]
			if not (d is Dictionary) or by_id.has(id):
				continue
			_add(str(id), str(d.get("asset", "char_innkeeper")))
			if d.get("tint") is Array:
				tint[id] = d.tint
			if d.get("hair") != null:
				hair[id] = d.hair
			if d.get("set") is Array:
				paint_set[id] = d.set
			if d.get("flyer", false):
				flyers.append(id)
			if d.get("homes") is Dictionary:
				client_homes[id] = d.homes
	for dir in StoryLayer.chapter_dirs():
		var rows = G.data("story/%s/cast" % dir, null)
		if not (rows is Dictionary):
			continue
		for id in rows:
			var r = rows[id]
			if not (r is Dictionary) or not (r.get("homes") is Dictionary) or not by_id.has(id) or client_homes.has(id):
				continue
			var h: Dictionary = step_homes.get(id, {})
			for k in r.homes:
				if str(k).contains(".") and r.homes[k] != null:
					h[str(k)] = r.homes[k]
			step_homes[id] = h
	# our own colours after each person's portrait (data/cast_colours.json: id -> [[material, "#rrggbb"], …]), over the web's
	var ours = G.data("cast_colours", {})
	if ours is Dictionary:
		for id in ours:
			var rows: Array = paint_set.get(id, []).duplicate()
			for r: Array in ours[id]:
				rows.append([r[0], Color.html(r[1]).to_rgba32() >> 8])
			paint_set[id] = rows
	G.on("dialogue:end", func(_e): end_talk())
	var raw = _json("res://assets/world/anchors.json")
	if raw is Dictionary and raw.get("anchors") is Dictionary:
		for k in raw.anchors:
			_faces[k] = float(raw.anchors[k].get("face", 0.0))
	# the story layer's own places (data/story[/<epN>]/places.json {x, z, y?, face?}) face their way too
	var places = StoryLayer._data("places")
	if places is Dictionary:
		for k in places:
			var r = places[k]
			if r is Dictionary and r.get("face") != null and not _faces.has(k):
				_faces[k] = float(r.face)
	street.setup(self)


func _add(id: String, asset: String) -> void:
	var n := Npc.new()
	n.id = id
	n.asset = asset
	n.path = DIR + asset.trim_prefix("char_") + ".glb"
	list.append(n)
	by_id[id] = n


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
	var city: bool = Q != null and Q.is_done("apprentice")
	var ep3: bool = active == "flowers"
	var ep3_done: bool = Q != null and Q.is_done("flowers")
	var fl = S.flowers if S else null
	var guard_left: bool = fl != null and bool(fl.get("guard_left"))
	# after episode two she stays in her city, by the gate (episode three included)
	var saya = null
	if active == "mages":
		saya = SAYA.get(step, null)
	elif active != "apprentice":
		saya = "gate"
	var out := {
		"mother": "farewell" if step == "promise" else "home",
		"father": "farewell" if step == "promise" else "home",
		"exam": "townWitch",
		"fran": fran,
		"innkeeper": "shop",
		"saya": saya,
		# the people of the City of Magic in episode two (they stay in town afterwards)
		"gateGuard": "gateGuard" if city else null,
		"jeweller": "jeweller" if city else null,
		"clerk": "grandInn" if city else null,
		"oldWitch": "oldWitch" if city else null,
		"resident1": "resident1" if city else null,
		"resident2": "resident2" if city else null,
		"resident3": "resident3" if city else null,
		"roofFlyer": "market" if active == "mages" and step == "roofs" else null,
		# episode three: the girl sits in the flower sea all through it; the guards at 塔冠之国's north gate (the young
		# one walks off mid-scene and is gone the next day); the young one again beside her in the grey field; the walker
		# in the rain; half a year on, a bookstall (it stays, like the senior guard)
		"flowerGirl": "flowerGirl" if ep3 else null,
		"youngGuard": "youngGuard" if ep3 and (step == "crown" or (step == "stopped" and not guard_left)) else null,
		"seniorGuard": "seniorGuard" if (ep3 and CROWN_STEPS.has(step)) or ep3_done else null,
		"brother": "brother" if ep3 and GREY_STEPS.has(step) else null,
		"walker": "walker" if ep3 and step == "rain" else null,
		"bookseller": "bookstall" if (ep3 and step == "paper") or ep3_done else null,
	}
	# the client layer's people: {"quest.step": anchor} wins over {"quest": anchor} over {"*": anchor}
	for id in client_homes:
		var h: Dictionary = client_homes[id]
		var k := "%s.%s" % [active, step]
		out[id] = h.get(k, h.get(str(active), h.get("*", null)))
	# web people at client steps: only an exact "quest.step" match moves them; the anchor "none" sends them away
	var sk := "%s.%s" % [active, step]
	for id in step_homes:
		if step_homes[id].has(sk):
			var a = step_homes[id][sk]
			out[id] = null if str(a) == "none" else a
	return out


## Where a person stands at an anchor. A point moved aside from the anchor is set down on the surface under it.
func stand_point(id: String, anchor_name: String) -> Vector3:
	var S = _S()
	var a: Vector3 = S.anchor(anchor_name) if S else Vector3.ZERO
	var out := a
	if id == "father" and anchor_name != "c_e1_yardFather":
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
	var n: Npc = by_id.get(id)
	var seated: bool = id == "saya" and anchor_name == "innRoom" and n != null and n.pose == "sit"
	if seated:
		out.x = SAYA_BED.x
		out.z = SAYA_BED.y
	if (out.x != a.x or out.z != a.z) and S:
		out.y = S.ground(out.x, out.z, a.y + 0.75)
	if seated:
		out.y += 0.36
	return out


func _locate(n: Npc, anchor_name) -> void:
	n.paired = false
	n.anchor = anchor_name
	n.air = false
	n.flight = null
	n.walking = false
	if anchor_name == null:
		return
	_set_down(n)


func _set_down(n: Npc) -> void:
	n.pos = stand_point(n.id, str(n.anchor))
	n.bare = Vector3.INF if _solid_there(n.pos) else n.pos


func _solid_there(at: Vector3) -> bool:
	var W = G.sys("world")
	return W == null or not W.has_method("ground_ready") or W.ground_ready(at.x, at.z)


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
		var st = S.current() if S else null
		var lesson: bool = st is Dictionary and st.get("flight_lesson",false)
		for n in list:
			if street.people.has(n.id):
				continue
			var poses: Dictionary = POSES.get(n.id, {})
			n.pose = poses.get(step, POSE_ALL.get(n.id) if POSE_ALL.has(n.id) and spots.get(n.id) != null else null)
			# The cast updates before the path. On the handover frame the
			# new home must not interrupt a mounted loop, restart the fade
			# or put the instructor on the ground until the path runs.
			# The pupil who flew behind her stays on her broom for the words of the last lesson (scenes.gd brings her up).
			var pupil: bool = n.id == "saya" and step == "letGo"
			var carry: bool = n.air and n.mounted and (pupil or lesson and st.get("npc") == n.id)
			var hover: Vector3 = n.pos
			_locate(n, spots.get(n.id))
			if carry and n.anchor != null and (pupil or hover.distance_squared_to(n.pos) < 6.25):
				n.air = true
				n.pos = hover


func air_pose(id: String, place: Vector3, yaw: float, airborne: bool, flight = null) -> void:
	var n: Npc = by_id.get(id)
	if n == null or n.anchor == null:
		return
	n.pos = place
	n.yaw = yaw
	n.air = airborne
	n.flight = flight


## A walking member of the cast (episode three's walker, the young guard leaving): the story moves them, the actor keeps
## its loop (its pose, e.g. carry / walk).
func walk_pose(id: String, place: Vector3, yaw: float) -> void:
	var n: Npc = by_id.get(id)
	if n == null or n.anchor == null:
		return
	n.pos = place
	n.yaw = yaw
	n.walking = true


## Dialogue hook 'pose:who=pose' (mages_beats): a full-body loop for the rest of the scene ("" / null: the step's).
func set_pose(id: String, pose) -> void:
	var n: Npc = by_id.get(id)
	if n == null:
		return
	var want: String = str(pose) if pose != null and str(pose) != "" else (str(n.pose) if n.pose != null else "idle")
	if n.actor == null:
		if pose != null and str(pose) != "":
			n.pose = str(pose)
		return
	n.actor.play(want, {"restart": true})
	n.posed = want


## Drop a member's model now; the next tick builds it again (dressed for the current step: flowers_beats dress()).
func respawn(id: String) -> void:
	var n: Npc = by_id.get(id)
	if n:
		_erase(n)


## The hat scene puts the spare hat on Saya mid-scene (the flag itself comes with the step's grant).
func saya_hat() -> void:
	var n: Npc = by_id.get("saya")
	if n and n.actor:
		set_accessory(n.actor, "Journey_ApprenticeHat", true)


## After a scene the people in it go back to the step's pose (a kneel in a dialogue does not stick).
func end_talk() -> void:
	for n in list:
		n.posed = null


func _world_root() -> Node3D:
	if _root == null or not is_instance_valid(_root):
		_root = Node3D.new()
		_root.name = "story_cast"
		(G.world_root if G.world_root else self).add_child(_root)
	return _root


## A returning pupil can reach the trial before the threaded request
## finishes. Share that request with combat instead of creating a second
## body. A missing resource may still use the combat fallback.
func preparing(id: String) -> bool:
	var n: Npc = by_id.get(id)
	if not n or n.actor or n.anchor == null:
		return false
	_spawn(n)
	return n.actor == null and _pending.has(n.path)


func _spawn(n: Npc) -> void:
	if n.actor or not ResourceLoader.exists(n.path):
		return
	# Multiple residents can share a model. Join the same request by path and
	# collect it once. The dummy renderer has no thread-safe mesh storage.
	if not _hold.has(n.path) and DisplayServer.get_name() == "headless":
		_hold[n.path] = load(n.path)
	if not _hold.has(n.path):
		if not _pending.has(n.path):
			_pending[n.path] = true
			ResourceLoader.load_threaded_request(n.path)
			return
		var st := ResourceLoader.load_threaded_get_status(n.path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_pending.erase(n.path)
		if st != ResourceLoader.THREAD_LOAD_LOADED:
			push_warning("[cast] could not load " + n.path)
			return
		_hold[n.path] = ResourceLoader.load_threaded_get(n.path)
	var a := Actor.create(n.asset, n.path, preload("res://actors/groom.gd").OWN.get(n.id, ""))
	if a == null:
		return
	Faces.wear(a, n.id)
	a.use_pose_palette()
	n.actor = a
	n.holder = Node3D.new()
	n.holder.name = "cast_" + n.id
	_world_root().add_child(n.holder)
	n.holder.add_child(a)
	n.holder.global_position = n.pos
	a.fidgets = true
	n.posed = null
	n.still = false
	n.age = 0.0
	a.play(str(n.pose) if n.pose != null else "idle")
	if n.id == "fran":
		n.wand = a.stage_prop()
	if flyers.has(n.id):
		n.broom = PlayerProps.broom()
		n.broom.position = Broom.SEAT
		n.broom.visible = false
		n.holder.add_child(n.broom)
		if a.pose and n.id == "fran":
			a.pose.passenger = preload("res://actors/ride_pose.gd").new()
			a.pose.passenger.holder = n.broom
	if tint.has(n.id):
		var own := {}
		for m in Travellers.paint(a, tint[n.id]):
			own[m] = true
		a.set_meta("cast_own", own)
	if hair.get(n.id) != null:
		set_colour(a, "Hair", int(hair[n.id]))
	for r in paint_set.get(n.id, []):
		set_colour(a, str(r[0]), int(r[1]))
	n.cur_yaw = _faces.get(n.anchor, 0.0) if n.anchor != null else 0.0
	accessories()
	if n.id == "flowerGirl":
		set_accessory(a, "Journey_ApprenticeHat", false)
	var S = _S()
	if S and S.flowers and S.flowers.has_method("dress"):
		S.flowers.dress(n, func(re: String, hex: int): set_colour(a, re, hex))


func _erase(n: Npc) -> void:
	if n.holder and is_instance_valid(n.holder):
		n.holder.queue_free()
	n.holder = null
	n.actor = null
	n.broom = null
	n.wand = null
	n.folds = null
	n.mounted = false
	n.sep = Vector3.ZERO


## Each frame, from the story system.
func tick(dt: float) -> void:
	stage()
	var P = G.sys("player")
	if P == null:
		return
	var p: Vector3 = P.pos
	street.tick(dt, p)
	for n in list:
		var distance := Vector2(n.pos.x - p.x, n.pos.z - p.z).length()
		if n.anchor == null or distance > ERASE_R:
			_erase(n)
			continue
		if n.pos == n.bare and _solid_there(n.pos):
			_set_down(n)
		if distance < SPAWN_R and n.actor == null:
			_spawn(n)
		var a: Actor = n.actor
		if a == null:
			continue
		var airborne: bool = n.air
		var loop: String = str(n.pose) if n.pose != null else "idle"
		var training: bool = n.flight is Dictionary and n.flight.has("pace")
		if training and not airborne:
			loop = n.flight.footing
		# The baker side-steps a fixed counter. A forward walking cycle
		# underneath the hand and foot contacts would drive her away from it.
		if n.id == "loaves" and n.walking:
			loop = "idle"
		# the seated pose fades in over 0.25 s: the broom shows only once she is mostly seated (it used to show at once,
		# its shaft through the hips of someone still standing), and goes at once when she gets off
		if n.broom and n.mounted != airborne:
			n.mounted = airborne
			n.broom_in = BROOM_IN if airborne else 0.0
			if not airborne:
				n.broom.visible = false
			a.play("sit_broom" if airborne else loop)
			n.posed = "sit_broom" if airborne else loop
		if n.broom and n.mounted and not n.broom.visible:
			n.broom_in -= dt
			n.broom.visible = n.broom_in <= 0.0
		if n.mounted and a.current != "sit_broom" and not a.busy:
			a.play("sit_broom")   # whatever else stood them up on the broom, back to the seat
		if not airborne and n.posed != loop and not _talking():
			n.posed = loop
			a.play(loop)
		if training and not airborne and loop == "move" and not a.busy:
			a.move(n.flight.pace, n.flight.back)
		if a.pose and a.pose.stage_wand:
			a.pose.stage_wand.cross_step = n.flight.cross if training and not airborne else 0.0
		# on the bed's edge she faces the room; to kneel or bow she gets down onto the floor in front of the bed
		# An anchored seat does not swivel as the player walks past.
		# Listening still turns the neck and eyes independently.
		var yard_seat: bool = n.anchor == "c_e1_yardMother" or n.anchor == "c_e1_yardFather"
		var bench: bool = n.pose == "sit" and (yard_seat or n.anchor == "c_e1_tableFran" or n.anchor == "c_e1_porch")
		var meadow: bool = n.pose == "sit_ground" and n.anchor in ["c_e1_franLie", "c_e1_nightFran"]
		var seated: bool = n.pose == "sit" and (bench or n.anchor == "innRoom" or n.id == "porter")
		var off_bed: bool = seated and n.anchor == "innRoom" and (a.current == "kneel" or a.current == "bow")
		var at: Vector3 = n.pos
		if off_bed:
			at.x -= 0.72   # the floor in front of the bed (she sits facing -x)
			at.y -= 0.36
		# The sparring partner's measured position is already clear. A
		# second visual-only offset would leave her hit volume behind.
		if not airborne and not training and not seated and not meadow and not n.paired:
			var push := _apart(n, p, not P.on_broom)
			if push.length_squared() > 1e-8:
				n.sep += push * minf(1.0, dt * 6.0)
			else:
				n.sep = n.sep.move_toward(Vector3.ZERO, dt * 0.25)   # back to the anchor, slowly, once clear
		else:
			n.sep = Vector3.ZERO
		var resting: bool = not airborne and (a.current == "sit" or a.current == "sit_ground")
		if resting and (n.wand or yard_seat or n.asset == "char_saya") and not n.folds:
			n.folds = BenchCloth.new()
			n.folds.install(a)
		if n.folds:
			at.y += n.folds.tick(a, dt)
		at += n.sep
		n.holder.global_position = at
		var yaw: float
		if airborne or n.walking or training:
			yaw = n.yaw
		elif n.still or bench or meadow:
			yaw = float(_faces.get(n.anchor, 0.0))
		elif seated and not off_bed:
			yaw = n.yaw if n.id == "porter" else -PI / 2
		elif a.pose and a.pose.attention.is_finite():
			yaw = atan2(a.pose.attention.x - at.x, a.pose.attention.z - at.z)
		elif distance < FACE_R:
			yaw = atan2(p.x - n.pos.x, p.z - n.pos.z)
		else:
			yaw = float(_faces.get(n.anchor, 0.0))
		if bench:
			n.cur_yaw = yaw
		elif a.pose and a.pose.attention.is_finite() and not airborne and not n.walking and not n.still and not seated and n.pose != "sit_ground":
			n.cur_yaw = a.pose.follow_yaw(n.cur_yaw, yaw, dt)
		else:
			n.cur_yaw += wrapf(yaw - n.cur_yaw, -PI, PI) * minf(1.0, dt * 8.0)
		if a.pose and a.pose.passenger:
			var ride = a.pose.passenger
			ride.intent = n.flight.gaze if n.flight else 0.0
			ride.dip = n.flight.dip if n.flight else 0.0
			ride.brake = n.flight.stop if n.flight else 0.0
			a.air_velocity = n.flight.air if n.flight else Vector3.ZERO
		if airborne and n.flight:
			var pivot := Broom.SEAT
			var tilt := Basis(Vector3.RIGHT,n.flight.pitch)*Basis(Vector3.BACK,n.flight.bank)
			var facing := Basis(Vector3.UP,n.cur_yaw)
			n.holder.basis = facing*tilt
			n.holder.global_position += facing*(pivot-tilt*pivot)
		elif meadow and n.folds:
			n.holder.basis = n.folds.on_hill(G.sys("world"), n.pos, n.cur_yaw)
		else:
			n.holder.rotation = Vector3(0, n.cur_yaw, 0)


## How much further to draw n aside this frame, from where she is drawn now: all of her overlap with the heroine at
## p (when she is on foot), half of each with another standing person (who moves the other half).
func _apart(n: Npc, p: Vector3, hero: bool) -> Vector3:
	var a := n.pos + n.sep
	var out := Vector3.ZERO
	if hero:
		out += _overlap(a, p, 1.0, 1.0, SEP_HERO)
	for m in list:
		if m != n and m.actor != null and not m.air and m.anchor != null:
			out += _overlap(a, m.pos + m.sep, 0.5, 1.0 if n.id < m.id else -1.0, SEP_R)
	return out


## a's share of its overlap with b, pushed away from b (on one spot: along x, the two ways by tie)
static func _overlap(a: Vector3, b: Vector3, share: float, tie: float, r: float) -> Vector3:
	if absf(a.y - b.y) > SEP_H:
		return Vector3.ZERO
	var d := Vector2(a.x - b.x, a.z - b.z)
	var l := d.length()
	if l >= r:
		return Vector3.ZERO
	var u := d / l if l > 1e-3 else Vector2(tie, 0.0)
	return Vector3(u.x, 0.0, u.y) * (r - l) * share


func _talking() -> bool:
	var S = _S()
	return S != null and S.dialogue != null and S.dialogue.active


# ---- queries --------------------------------------------------------------------------------------------------------------

func get_npc(id: String):
	return by_id.get(id)


## Sample the nearby cast only for a new camera cut, using the drawn
## positions after spacing and steps. No scene-tree scan or per-frame list.
func bystanders(voices: Array, a: Vector3, b: Vector3) -> Array:
	var visible_people: Array = []
	for n: Npc in list:
		if not n.actor or n.id in voices or not n.actor.is_visible_in_tree():
			continue
		var point := n.holder.global_position
		if point.distance_squared_to(a) < 64.0 or (b.is_finite() and point.distance_squared_to(b) < 64.0):
			visible_people.append(n)
	return visible_people


func actor(id: String):
	var n: Npc = by_id.get(id)
	if n:
		return n.actor
	var x = _guest(id)
	return x.get("actor") if x else null


## Someone another system brought along (the pedlar, the errands' travellers): {actor, pos_of()} or null.
func _guest(id: String):
	for h in hosts:
		var x = h.npc(id)
		if x:
			return x
	var e = G.sys("errands")
	return e.npc(id) if e and e.has_method("npc") else null


func is_present(id: String) -> bool:
	return actor(id) != null


func pos_of(id: String):
	var n: Npc = by_id.get(id)
	if n:
		return n.pos if n.anchor != null else null
	var x = _guest(id)
	return x.pos_of() if x and x.has_method("pos_of") else null


## Roadside travellers (errands) name themselves; the story cast's names come from story.name.*.
func name_of(id: String):
	if by_id.has(id):
		return null
	for h in hosts:
		var nm = h.name_of(id)
		if nm:
			return nm
	var e = G.sys("errands")
	return e.name_of(id) if e and e.has_method("name_of") else null


func gesture(id: String, state: String) -> void:
	var a = actor(id)
	if a and a.has_method("has") and a.has(state):
		# A full-body nod dismounts a rider or drives a seated actor's legs through the boards.
		var n: Npc = by_id.get(id)
		var supported: bool = n != null and (n.mounted or n.pose == "sit" or n.pose == "sit_ground")
		a.play(state, {"restart": true, "layer": "upper"} if supported else {"restart": true})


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


## Set a colour outright on the material slots whose names match `re` (web episode-cast hair(): a tint only multiplies,
## the old witch's grey cannot come from red). The actor gets its own copies of those materials.
static func set_colour(a: Actor, re: String, hex: int) -> void:
	if a == null or a.model == null:
		return
	var rx := RegEx.new()
	if rx.compile(re) != OK:
		return
	var col := Color.hex((hex << 8) | 0xff)
	for mi: MeshInstance3D in a.model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var cur := mi.get_active_material(i)
			if not (cur is ShaderMaterial):
				continue
			var src: Material = mi.mesh.surface_get_material(i)
			var nm := src.resource_name if src else cur.resource_name
			if not rx.search(nm):
				continue
			# the look's converted materials are shared by every actor of the asset: change only this actor's own copies
			var mine: Dictionary = a.get_meta("cast_own", {})
			var own: ShaderMaterial = cur if mine.has(cur) else (cur as ShaderMaterial).duplicate()
			mine[own] = true
			a.set_meta("cast_own", mine)
			var c = own.get_shader_parameter("albedo")
			own.set_shader_parameter("albedo", Color(col.r, col.g, col.b, c.a if c is Color else 1.0))
			mi.set_surface_override_material(i, own)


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
