class_name Wardrobe
extends RefCounted
## Her five outfits (web src/data/outfits.js + src/player/wardrobe.js). Until both episodes are done the story chooses:
## everyday clothes in episode one, the witch's travelling clothes from her naming (flag majo_named) on. After the
## credits (majo_finished) her own choice is kept. The swimsuits unlock only after majo_finished.
##
##   G.sys("player").outfit            the worn id
##   await G.sys("player").set_outfit(id)  -> bool (the story may dress her in any outfit; the 衣装 page checks unlocks)
##   Wardrobe.story_outfit(flags) / journey_outfit(flags, saved) / unlocked(id, flags)
## A change keeps the clip, its time and the face, never shows a frame without her, and emits "player:outfit" {id}.

const DEFAULT_OUTFIT := "apprentice"
const OUTFITS := [
	{"id": "apprentice", "asset": "char_elaina_apprentice", "file": "journey/elaina_apprentice.glb", "unlock": "majo_named"},
	{"id": "elaina", "asset": "char_elaina", "file": "journey/elaina.glb", "unlock": "majo_named"},
	{"id": "swim_a", "asset": "char_elaina_swim_a", "file": "journey/elaina_swim_a.glb", "unlock": "majo_finished"},
	{"id": "swim_b", "asset": "char_elaina_swim_b", "file": "journey/elaina_swim_b.glb", "unlock": "majo_finished"},
	{"id": "voile", "asset": "char_elaina_voile", "file": "journey/elaina_voile.glb", "unlock": "majo_finished"},
]

var outfit := ""
var swaps := 0
var P


func _init(player) -> void:
	P = player


static func by_id(id: String) -> Dictionary:
	for o in OUTFITS:
		if o.id == id:
			return o
	return {}


static func unlocked(id: String, flags: Dictionary) -> bool:
	var o := by_id(id)
	return not o.is_empty() and (not o.has("unlock") or bool(flags.get(o.unlock, false)))


## The outfit the story puts her in, or "" once both episodes are done and the choice is the player's.
static func story_outfit(flags: Dictionary) -> String:
	if flags.get("majo_finished", false):
		return ""
	return "elaina" if flags.get("majo_named", false) else "apprentice"


## What she wears when a save is loaded: the story's outfit, else her saved choice if it is unlocked, else the witch's.
static func journey_outfit(flags: Dictionary, saved: String) -> String:
	var s := story_outfit(flags)
	if s != "":
		return s
	return saved if unlocked(saved, flags) else "elaina"


static func _flags() -> Dictionary:
	var st = G.sys("save")
	if st and st.has_method("flags"):
		return st.flags()
	return {}


static func _saved() -> String:
	var st = G.sys("save")
	if st and st.has_method("get_value"):
		return str(st.get_value("outfit", ""))
	return ""


## First dress: ?outfit= (developer) wins over the save.
func start(param: String) -> void:
	var want := param if not by_id(param).is_empty() else journey_outfit(_flags(), _saved())
	await set_outfit(want, true)


func set_outfit(id: String, quiet: bool = false) -> bool:
	var o := by_id(id)
	if o.is_empty():
		return false
	if id == outfit and P.actor:
		return true
	var a := Actor.create(o.asset, "res://assets/web/models/" + o.file)
	if a == null:
		push_warning("[wardrobe] outfit model missing: " + o.file)
		return false
	a.use_pose_palette()
	if a.pose:
		a.pose.motion = preload("res://actors/travel_motion.gd").new()
	var old: Node3D = P.actor
	if old and is_instance_valid(old):
		a.adopt(old)
	PlayerProps.equip_wand(a)
	P.set_actor(a)
	if a.pose and a.pose.motion:
		a.pose.motion.focus.bind(a.pose)
	outfit = id
	swaps += 1
	var st = G.sys("save")
	if st and st.has_method("set_value"):
		st.set_value("outfit", id)
	G.emit("player:outfit", {"id": id, "quiet": quiet})
	return true
