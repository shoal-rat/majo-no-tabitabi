extends Node
## Off-screen craft captures next to the web trailer's group C stills (majo-trailer shots/C): the thread swing on the
## trial lake, knots, a raft run, a felled tree, a meadow fire, and the 溯光 on the burn, a crater, the tree and a broken
## crate. Saved as .tmp/shots/craft_<name>.png. Run (renders off-screen, nothing on the desktop):
##   tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=1280x720 --play --craft-shots
## `--craft-shots=fell,rewind_tree` takes only those (scene names below). The fire, scorch and crater are magic's
## (elements: ground fire, burns, carve) when it is there, else craft's stand-in (stand_in.gd).

const TREE := Vector2(-532.3, 377.8)     # a lone birch on the west rim of the flower valley (web c01 / c07 felled a maple
                                         # at (-545.3, 382.5) in the web of Nov 24; at the pinned web the valley's
                                         # rim is its ring of nine birches, countryside-scatter.js flowerValley)
const BURN := Vector2(-452.0, 364.0)     # the burn's centre (web c06)
const HERO := Vector2(-452.8, 373.6)     # she stands 9.6 m south of it, facing north
const CRATER := Vector2(-468.0, 352.0)
const CRATE := Vector2(-441.2, 344.5)    # web c09
const CRATE_HER := Vector2(-440.0, 352.0)

var C
var P
var W
var D
var cam
var sky
var only: Array = []
var S := Vector3.ZERO      # her spot on the lake's north shore
var U := Vector3.ZERO      # from her out over the water


func _ready() -> void:
	var v := str(G.params.get("craft-shots", ""))
	if v != "" and v != "1":
		only = Array(v.split(","))
	_run.call_deferred()


func _want(n: String) -> bool:
	return only.is_empty() or only.has(n)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Wait until f() is true (the capture renders slower than real time, so animations are timed by their own clocks).
func _until(f: Callable, max_frames := 900) -> void:
	for i in max_frames:
		if f.call():
			return
		await get_tree().process_frame


## The running rewind has reached k of its run (or ended).
func _rewind_at(k: float) -> void:
	await _until(func(): return C.rewind.run.is_empty() or float(C.rewind.run.t) / float(C.rewind.run.dur) >= k)


func _shot(n: String) -> void:
	D.capture("craft_" + n)


func _cam(pos: Vector3, look: Vector3) -> void:
	cam.cinematic(pos, look, 0.0)


## magic's elements when the rewind reads them (real ground fire, burns and carve), else null (craft's stand-in)
func _E():
	var e = G.sys("elements")
	return e if e and e.has_method("ignite_ground") and C.rewind._src() != C.stand_in else null


func _gy(x: float, z: float) -> float:
	return W.height_at(x, z)


func _place(x: float, z: float, yaw: float) -> void:
	P.teleport(Vector3(x, _gy(x, z) + 0.1, z))
	P.yaw = yaw
	P.face_yaw = yaw
	W.settle(Vector3(x, 0, z))


func _run() -> void:
	while G.mode != "play":
		await get_tree().process_frame
	C = G.sys("craft")
	P = G.sys("player")
	W = G.sys("world")
	D = G.sys("debug")
	cam = G.sys("camera")
	sky = G.sys("sky")
	var ui = G.sys("ui")
	if ui and "layers" in ui and ui.layers.has("hud"):
		ui.layers.hud.visible = false
	if sky:
		sky.set_hour(16.0)
		sky.set_weather({"rain": 0.0, "cloud": 0.2})
	C.learn("thread", true)
	C.learn("rewind", true)
	if _want("swing") or _want("knots") or _want("raft_run"):
		await _lake()
	if _want("fell") or _want("rewind_tree"):
		await _tree()
	if _want("fire") or _want("rewind_burn"):
		await _burn()
	if _want("rewind_crater"):
		await _crater()
	if _want("prop_reform"):
		await _prop()
	print("[craft-shots] done")
	get_tree().quit()


# ---- the trial lake: thread swing, knots, raft run (web c02, c03, c04) -----------------------------------------------

## Her spot on the trial lake's north shore (S, on the sand) and the way out over the water (U); floods the lake.
func _shore() -> void:
	W.set_flooded(true)
	var o := Vector3(1725, 0, -48)
	var out := Vector3(1690 - 1725, 0, -205 + 48).normalized()
	var r := 0.0
	while r < 300.0 and _gy(o.x + out.x * r, o.z + out.z * r) <= 0.3:
		r += 0.5
	S = o + out * (r + 2.6)
	U = -out


func _lake() -> void:
	_shore()
	_place(S.x, S.z, atan2(U.x, U.z))
	S.y = _gy(S.x, S.z)
	await _frames(120)
	var l := Vector3(U.z, 0, -U.x)          # her left as she faces the water
	var t := U.rotated(Vector3.UP, -0.4)    # the raft sits a little right of straight out
	var raft: Dictionary = C.build_raft(S + t * 10.0 + Vector3(0, 0.15, 0), 3, atan2(t.x, t.z), true)
	var dl := U.rotated(Vector3.UP, 0.55)
	var lg: CraftPart = C.spawn("log", S + dl * 6.0 + Vector3(0, 0.1, 0), {"yaw": atan2(dl.x, dl.z) + PI / 2})
	await _ticks(180)
	if _want("swing") or _want("knots"):
		C.mode = "aim"
		C.set_aim(lg.global_position, lg)
		C.grab(lg)
		var h: Vector3 = C.hand()
		# lift and swing across in front of her, from her left toward the raft on her right
		var a0 := atan2(dl.x, dl.z)
		var a1 := atan2(t.x, t.z) + 0.25
		for i in 150:
			var k := i / 150.0
			var e := k * k * (3.0 - 2.0 * k)
			var a := lerp_angle(a0, a1, e)
			var lift := sin(k * PI) * 3.4 + 0.6
			C.set_aim(h + Vector3(sin(a) * 6.5, lift - 0.4, cos(a) * 6.5))
			_cam(S + U * 7.4 + l * -9.6 + Vector3(0, 1.1 + 0.5 * k, 0), S + U * 3.6 + l * 0.6 + Vector3(0, 1.6, 0))
			await get_tree().physics_frame
			if i == 70 and _want("swing"):
				_shot("swing")
		C.release(false)
		C.drop()
		await _ticks(30)
		C.remove_part(lg)
		# the next log of the raft, laid at its slot and held there on the thread: the magnet's knots show where it would
		# tie (an aimed placement by hand would end the same way; this keeps the shot exact)
		var a: CraftPart = raft.logs[raft.logs.size() - 2]
		var m: CraftPart = raft.logs[raft.logs.size() - 1]
		var slot: Vector3 = m.global_position + (m.global_position - a.global_position).normalized() * 0.56
		var nl: CraftPart = C.spawn("log", slot + Vector3(0, 0.02, 0), {"basis": m.global_basis})
		await _ticks(2)
		C.mode = "aim"
		C.set_aim(nl.global_position, nl)
		C.grab(nl)
		var sail_up: Vector3 = (raft.sail as CraftPart).global_position
		var away: Vector3 = (slot - S)
		away.y = 0.0
		away = away.normalized()
		for i in 60:
			C.set_aim(slot + Vector3(0, 0.12, 0))
			_cam(slot + away.rotated(Vector3.UP, 0.9) * 2.8 + Vector3(0, 1.1, 0), (slot + sail_up) * 0.5 - Vector3(0, 0.3, 0))
			await get_tree().physics_frame
		if _want("knots"):
			_shot("knots")
		C.release(true)
		await _ticks(30)
		C.drop()
		C.clear_aim()
	for p in C.parts.duplicate():
		C.remove_part(p)
	if _want("raft_run"):
		var c := S + U * 16.0 + Vector3(0, 0.15, 0)
		var dir := U.rotated(Vector3.UP, 0.5)
		var R: Dictionary = C.build_raft(c, 6, atan2(dir.x, dir.z), true)
		await _ticks(200)
		var sail: CraftPart = R.sail
		C.gust(sail.global_position - dir * 6.0, dir, true)
		var side := Vector3(dir.z, 0, -dir.x)
		for i in 80:
			var mid: Vector3 = R.logs[2].global_position
			_cam(mid - side * 4.6 + dir * 2.2 + Vector3(0, 0.8, 0), mid + dir * 0.6 + Vector3(0, 0.9, 0))
			await get_tree().physics_frame
		_shot("raft_run")
		for p in C.parts.duplicate():
			C.remove_part(p)
	W.set_flooded(false)


# ---- the flower valley: a tree falls and stands up again (web c01, c07) ----------------------------------------------

func _tree() -> void:
	_place(TREE.x - 12.0, TREE.y, PI / 2)
	await _frames(150)
	var td: Dictionary = C.trees.find(Vector3(TREE.x, 0, TREE.y), 3.0)
	if td.is_empty():
		push_warning("[craft-shots] no tree at %s" % TREE)
		return
	var tp := Vector3(td.x, td.y, td.z)
	var d := Vector3(1, 0, 0)               # her facing (she stands west of it)
	var rt := Vector3(-d.z, 0, d.x)         # her right
	_place(tp.x - d.x * 12.0, tp.z - d.z * 12.0, atan2(d.x, d.z))
	await _frames(60)
	var H := float(td.h)
	_cam(Vector3(tp.x - rt.x * 2.5 - d.x * 15.0, 0, tp.z - rt.z * 2.5 - d.z * 15.0) + Vector3(0, _gy(tp.x - d.x * 15.0, tp.z - d.z * 15.0) + 2.2, 0),
		tp + rt * 3.5 + Vector3(0, 3.0, 0))
	await _frames(20)
	C.fell_tree(tp, (rt + d * 0.15).normalized())
	var rec: Dictionary = C.trees.wrecks.get(td.id, {})
	await _until(func():
		for a in C.trees._anims:
			if a.rec == rec and a.type == "fell":
				return float(a.t) / float(a.dur) >= 0.6
		return true)
	if _want("fell"):
		_shot("fell")
	await _frames(150)
	P.mana = P.max_mana
	C.rewind.toggle(true)
	C.set_aim(tp)
	var pos := Vector3(tp.x - d.x * 7.6 + rt.x * 1.2, 0, tp.z - d.z * 7.6 + rt.z * 1.2)
	pos.y = _gy(pos.x, pos.z) + 1.35
	_cam(pos, tp + Vector3(0, 2.0, 0))
	await _frames(20)
	C.rewind.restore_at(tp + rt * 1.0)
	await _rewind_at(0.16)
	_cam(pos, tp + rt * 2.0 + Vector3(0, H * 0.3, 0))
	await _frames(2)
	if _want("rewind_tree"):
		_shot("rewind_tree")
	await _frames(90)
	C.rewind.toggle(false)
	C.clear_aim()


# ---- the meadow fire and the hero rewind (web c05, c06) --------------------------------------------------------------

func _burn() -> void:
	_place(HERO.x, HERO.y, PI)
	await _frames(120)
	var gy := _gy(BURN.x, BURN.y)
	var at := Vector3(BURN.x, gy, BURN.y)
	var E = _E()
	var b: Dictionary = {}
	if E:
		E.ignite_ground(at, 4.3, 1.0)
	else:
		b = C.stand_in.burn(at, 4.3, 1.0, 999.0)
	_cam(Vector3(BURN.x + 13.5, gy + 3.4, BURN.y - 2.5), Vector3(BURN.x - 1.0, gy + 0.8, BURN.y - 3.0))
	await _frames(60)
	if _want("fire"):
		_shot("fire")
	# put out: the scorch stays
	if E:
		E.extinguish_ground(at, 40.0)
		await _until(func(): return E.fire.cells.is_empty(), 300)
		await _frames(90)
	else:
		b.flame = 0.0
		await _frames(30)
	P.mana = P.max_mana
	C.rewind.toggle(true)
	C.set_aim(at)
	var h := Vector3(HERO.x, P.pos.y, HERO.y)
	_cam(h + Vector3(1.7, 2.4, 4.4), (h + Vector3(0, 1.2, 0)).lerp(at, 0.55))
	await _frames(20)
	C.rewind.restore_at(at)
	await _rewind_at(0.3)
	var e := 0.35
	_cam(h + Vector3(1.7 + 0.9 * e, 2.4 + 4.0 * e, 4.4 - 1.8 * e), (h + Vector3(0, 1.2, 0)).lerp(at, 0.55 + 0.3 * e))
	await _frames(2)
	if _want("rewind_burn"):
		_shot("rewind_burn")
	await _frames(120)
	C.rewind.toggle(false)
	C.clear_aim()


# ---- a crater runs back (web c08b) -----------------------------------------------------------------------------------
# On the trial lake's sand: in the meadow the grass does not sink over magic's craters yet (look), so the pit is hidden.

func _crater() -> void:
	if S == Vector3.ZERO:
		_shore()
	# the sand is a 3 m strip under a steep bank: the crater sits on it and she looks along the beach
	var out := -U
	var l := Vector3(U.z, 0, -U.x)
	var at := S + out * 1.6
	var h := at - l * 10.0
	_place(h.x, h.z, atan2(l.x, l.z))
	await _frames(120)
	at.y = _gy(at.x, at.z)
	var E = _E()
	if E:
		if E.destruction.carve(at.x, at.z, 3.0, -1.5).is_empty():
			push_warning("[craft-shots] the crater was refused at %s" % at)
		E.destruction.scorch_star(at.x, at.z, 2.6, 3.4, 9, 1.0)
	else:
		C.stand_in.crater(at, 3.4, 1.5)
		C.stand_in.burn(at, 6.0, 1.0, 0.0)
	P.mana = P.max_mana
	C.rewind.toggle(true)
	C.set_aim(at)
	h = P.pos
	_cam(h - l * 5.6 + U * 2.0 + Vector3(0, 3.6, 0), at)
	await _frames(30)
	C.rewind.restore_at(at)
	await _rewind_at(0.4)
	_cam(h - l * 7.0 + U * 3.0 + Vector3(0, 5.2, 0), at + Vector3(0, 0.2, 0))
	await _frames(2)
	_shot("rewind_crater")
	await _frames(120)
	C.stand_in.clear()
	C.rewind.toggle(false)
	C.clear_aim()


# ---- a broken crate gathers itself (web c09) -------------------------------------------------------------------------

func _prop() -> void:
	_place(CRATE_HER.x, CRATE_HER.y, PI)
	await _frames(120)
	var gy := _gy(CRATE.x, CRATE.y)
	var crate: CraftPart = C.spawn("crate", Vector3(CRATE.x, gy + 0.5, CRATE.y), {"yaw": 0.35})
	C.spawn("barrel", Vector3(CRATE.x - 2.9, _gy(CRATE.x - 2.9, CRATE.y - 0.6) + 0.6, CRATE.y - 0.6))
	await _ticks(90)
	var at := crate.global_position
	crate.break_apart({"by": "shots"})
	await _frames(40)
	P.mana = P.max_mana
	C.rewind.toggle(true)
	C.set_aim(at)
	await _frames(10)
	C.rewind.restore_at(at)
	await _rewind_at(0.5)
	var e := 0.5
	_cam(Vector3(CRATE.x + 4.2 - 1.2 * e, gy + 1.45 - 0.2 * e, CRATE.y - 2.2 + 0.6 * e), Vector3(CRATE.x - 0.4, gy + 0.6, CRATE.y + 0.6))
	await _frames(2)
	_shot("prop_reform")
	await _frames(100)
	C.rewind.toggle(false)
	C.clear_aim()
