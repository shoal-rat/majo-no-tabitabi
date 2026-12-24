extends RefCounted
## Craft in the journey (web src/craft/lessons.js):
##   learning — LEARN rules teach the star thread after Fran's chores and the back-light after the roof tiles are
##              mended (G.sys("quests").passed(quest, step)); a save already past the beat learns quietly.
##   beats    — first-use cards on the journal's notes (G.sys("onboarding").add): catch, tie, sail, rewind; each waits
##              for its moment (a part / a sail / damage near her) and is ticked off by the craft event that proves it.
##   sites    — SITES: a woodpile by Fran's cottage for the first lesson, broken lantern posts along the road to mend
##              with the back-light (each gives a stamina level and stardust). State: story state `craft.sites`.
## Every other system is optional: nothing here runs until quests / onboarding / story exist.

var C
var _learn_t := 0.0
var _near_t := 0.0
var _site_t := 0.0
var _beats_added := false
var _resynced := false
var near := {"part": false, "sail": false, "damage": false}
var _spawned := {}                # woodpile id -> the parts it has laid out
var _broken := {}
var _told := {}
var _local := {"sites": {}}       # craft state when no story state exists (tests, free runs)
var _stones: Array = []
var _block: StaticBody3D


func _init(c) -> void:
	C = c
	G.on("craft:restored", _on_restored)


## The saved craft state ({sites: {id: 1}}), in the story's state when there is one.
func state() -> Dictionary:
	var st = G.sys("story")
	if st and st.has_method("state"):
		var s = st.state()
		if s is Dictionary:
			if not (s.get("craft") is Dictionary):
				s["craft"] = {"sites": {}}
			if not (s.craft.get("sites") is Dictionary):
				s.craft["sites"] = {}
			return s.craft
	return _local


# ---- learning -------------------------------------------------------------------------------------------------------

func _check_learn(quiet: bool) -> void:
	var Q = G.sys("quests")
	if Q == null or not Q.has_method("passed"):
		return
	for r in CraftData.LEARN:
		var art := str(r.art)
		if C.knows(art) or not Q.passed(str(r.after.quest), str(r.after.step)):
			continue
		C.learn(art, true)
		var ui = G.sys("ui")
		if ui == null:
			continue
		var name := G.t("craft.art.%s.name" % art)
		if quiet:
			# a save already past the beat (loaded): no ceremony, a line saying so; the beats teach it when she is free
			ui.toast(G.t("craft.learned", {"name": name}), {"dur": 3.0})
		else:
			# the story's own banner, not a modal: the story goes straight on to its next beat
			if ui.has_method("banner"):
				ui.banner(G.t("craft.banner"), name)
			ui.toast(G.t("craft.art.%s.desc" % art), {"dur": 6.0})


# ---- first-use beats ------------------------------------------------------------------------------------------------

func _add_beats() -> void:
	var O = G.sys("onboarding")
	if O == null or not O.has_method("add"):
		return
	_beats_added = true
	var ctx := {
		"catch": func(_s = null): return C.knows("thread") and near.part and not C.busy,
		"tie": func(_s = null): return C.holding,
		"sail": func(_s = null): return C.knows("thread") and near.sail,
		"rewind": func(_s = null): return C.knows("rewind") and near.damage and not C.busy,
	}
	for b in CraftData.BEATS:
		var after := []
		for x in b.get("after", []):
			after.append("craft_" + str(x))
		var row := {"id": "craft_" + str(b.id), "ctx": ctx.get(str(b.id), func(_s = null): return false), "ev": str(b.ev),
			"max": float(b.max), "calm": true, "key": "craft.tips." + str(b.id)}
		if not after.is_empty():
			row["after"] = after
		O.add(row)


func _scan_near() -> void:
	var P = G.sys("player")
	if P == null:
		return
	near.part = false
	near.sail = false
	for p in C.parts_near(P.pos, 14.0):
		if p.type == "sail":
			near.sail = true
		elif p.is_part:
			near.part = true
	var dmg: bool = C.trees != null and not C.trees.wrecks_near(P.pos.x, P.pos.z, 25.0).is_empty()
	if not dmg and C.rewind:
		for r in C.rewind.sites:
			if Vector2(float(r.x) - P.pos.x, float(r.z) - P.pos.z).length() < 25.0:
				dmg = true
				break
	near.damage = dmg


# ---- sites ----------------------------------------------------------------------------------------------------------

## A site's spot: off the water (the web also steps off roads and colliders; the client has no road distance yet).
func _spot(s: Dictionary) -> Vector3:
	var W = G.sys("world")
	var x := float(s.x)
	var z := float(s.z)
	if W:
		for k in 12:
			if W.water_level_at(x, z) < W.height_at(x, z):
				break
			var a := k * 2.4
			x = float(s.x) + cos(a) * (2 + k)
			z = float(s.z) + sin(a) * (2 + k)
	return Vector3(x, W.height_at(x, z) if W else 0.0, z)


func _update_sites(dt: float) -> void:
	var P = G.sys("player")
	_site_t -= dt
	if P == null or _site_t > 0.0:
		return
	_site_t = 1.0
	var done: Dictionary = state().sites
	for s in CraftData.SITES:
		var id := str(s.id)
		var d := Vector2(P.pos.x - float(s.x), P.pos.z - float(s.z)).length()
		if s.kind == "woodpile":
			# The chopping block belongs to the meadow, even before the
			# thread lesson. The loose pieces below remain fully dynamic.
			if d < 84.0 and not is_instance_valid(_block):
				var world = G.sys("world")
				if world:
					_block = preload("res://systems/craft/splitting_block.gd").new().stand(C.root, _spot(s), world)
			elif d > 132.0 and is_instance_valid(_block):
				_block.queue_free()
				_block = null
			# the parts appear while she is near and the thread is hers (nothing is saved: logs are physics)
			if d < 70.0 and C.knows("thread") and not _spawned.has(id):
				var laid: Array = []
				_spawned[id] = laid
				var at := _spot(s)
				var W = G.sys("world")
				for row in s.parts:
					var x: float = at.x + float(row[1])
					var z: float = at.z + float(row[2])
					laid.append(C.spawn(str(row[0]), Vector3(x, (W.height_at(x, z) if W else at.y) + 0.45, z), {"yaw": float(row[3]), "sleep": true}))
			elif d > 160.0 and _spawned.has(id):
				# The next visit lays out new ones. These go, except what she carries, has tied to something or has put down near her.
				for p in _spawned[id]:
					if is_instance_valid(p) and not p.held and C.assembly_of(p).size() == 1 and p.global_position.distance_to(P.pos) > 100.0:
						C.remove_part(p)
				_spawned.erase(id)
		elif s.kind == "mend":
			if done.has(id):
				continue
			# a broken post the back-light can find: a remembered break at its foot, with a few stones lying about
			if d < 120.0 and not _broken.has(id) and C.rewind:
				var at := _spot(s)
				var rec = C.rewind.remember({"type": str(s.type), "x": at.x, "y": at.y + 1.1, "z": at.z, "quat": null, "site": id})
				if rec:
					_broken[id] = rec
					_stones.append(_rubble(at))
			if d < 22.0 and not _told.has(id):
				_told[id] = true
				var ui = G.sys("ui")
				if ui:
					ui.toast(G.t("craft.site.mend"), {"dur": 3.0})


## A few stones where the post stood (cleared when it is mended).
func _rubble(at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = "site_rubble"
	var mat := CraftModels.mat(Color("8f8a84"), "stone")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2(at.x, at.z))
	for i in 5:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(0.09, 0.2)
		sm.height = sm.radius * 1.3
		sm.radial_segments = 6
		sm.rings = 3
		mi.mesh = sm
		mi.material_override = mat
		var a := rng.randf() * TAU
		mi.position = Vector3(cos(a) * rng.randf_range(0.2, 0.9), 0.04, sin(a) * rng.randf_range(0.2, 0.9))
		n.add_child(mi)
	C.root.add_child(n)
	n.global_position = at
	n.set_meta("site_at", at)
	return n


func _on_restored(e) -> void:
	var rec = e.get("rec") if e is Dictionary else null
	if not (rec is Dictionary) or not rec.has("site"):
		return
	var id := str(rec.site)
	var c := state()
	if c.sites.has(id):
		return
	c.sites[id] = 1
	_broken.erase(id)
	for n in _stones.duplicate():
		if is_instance_valid(n) and (n.get_meta("site_at") as Vector3).distance_to(Vector3(rec.x, n.get_meta("site_at").y, rec.z)) < 1.5:
			n.queue_free()
			_stones.erase(n)
	var reward: Dictionary = {}
	for s in CraftData.SITES:
		if str(s.id) == id:
			reward = s.get("reward", {})
	# the reward (web gameplay.applyUpgrade + save addItem)
	var unpaid := {}
	if reward.has("stamina") and not _apply_upgrade("stamina", int(reward.stamina)):
		unpaid["stamina"] = reward.stamina
	if reward.has("stardust"):
		var sv = G.sys("save")
		if sv and sv.has_method("add_item"):
			sv.add_item("stardust", int(reward.stardust))
		else:
			unpaid["stardust"] = reward.stardust
	reward = unpaid
	var ui = G.sys("ui")
	if ui:
		ui.toast(G.t("craft.site.mended"), {"dur": 3.5})
	G.emit("craft:site", {"id": id, "unpaid": reward})


## web gameplay.applyUpgrade(k, n): raise an upgrade by n, capped by UPGRADES[k].max; false if nothing changed.
func _apply_upgrade(k: String, n: int) -> bool:
	var sv = G.sys("save")
	if sv == null or not ("state" in sv) or not (sv.state is Dictionary):
		return false
	var defs = G.data("items", {}).get("UPGRADES", {})
	var cap := int(defs.get(k, {}).get("max", 5)) if defs is Dictionary else 5
	if not (sv.state.get("upgrades") is Dictionary):
		sv.state["upgrades"] = {}
	var before := int(sv.state.upgrades.get(k, 0))
	var lv := mini(cap, before + n)
	if lv == before:
		return false
	sv.state.upgrades[k] = lv
	var P = G.sys("player")
	if P and P.has_method("recalc_stats"):
		P.recalc_stats()
	C._sfx("levelup", P.pos if P else Vector3.ZERO, 1.0)
	G.emit("upgrade", {"id": k, "level": lv})
	return true


## Once a save is in place (load / new game): old saves past a beat learn quietly.
func resync() -> void:
	_broken.clear()
	_told.clear()
	_check_learn(true)


func update(dt: float) -> void:
	if not _resynced and G.mode == "play":
		_resynced = true
		resync()
	if not _beats_added:
		_add_beats()
	_learn_t -= dt
	if _learn_t <= 0.0:
		_learn_t = 1.0
		_check_learn(false)
	_near_t -= dt
	if _near_t <= 0.0:
		_near_t = 0.5
		_scan_near()
	_update_sites(dt)
