extends "res://tools/audit/wander.gd"
## Six hurried lines over the island and one through every region, low over the ground: what comes or goes before her eyes, and
## where the land does not carry. Headless, nothing is saved.
##
##   tools/godot.sh --headless --fixed-fps 60 --path . -s res://tools/audit/boost.gd -- --nosave --god --island=1 --out=<file.jsonl> [--only=<regex>]
##
## Rows (everything drawn that is added, taken away, shown or hidden while it is in the picture and not behind a hill or a wall,
## nearer than 60 m or a tenth of the picture wide): {kind: pop | gone, f: frame, by: path, at, size, d: m from the lens, wide: size / d}
## and {kind: hole}: nothing solid under her. A pop and a gone of the same place within a few frames are a change of detail: `swap`.

const LINES := {"lane_north": [Vector2(-2250, -520), Vector2(2100, -480)], "lane_middle": [Vector2(2250, 10), Vector2(-1650, 60)], "lane_south": [Vector2(-1500, 470), Vector2(2000, 420)],
	"cross_west": [Vector2(-1250, 700), Vector2(-1250, -1350)], "cross_middle": [Vector2(20, -900), Vector2(20, 760)], "cross_east": [Vector2(1080, 760), Vector2(1080, -1150)]}
const NEAR := 60.0
const WIDE := 0.10
const NOT := ["Player", "Actor", "Cast", "/Fx", "Birds", "Petal", "Particles", "Trail", "Sky", "Grass", "Water", "Rain", "Cloud", "Critter", "Crowd", "Npc"]

var events: Array = []
var _new: Array = []
var _frame := 0
var _live := false
var _slow: Array = []


func _island(_seconds: float) -> void:
	for n in g.world_root.find_children("*", "GeometryInstance3D", true, false):
		_mind(n)
	node_added.connect(func(n: Node): if n is GeometryInstance3D: _mind(n); _new.append(n))
	var re := RegEx.create_from_string(str(opts.get("only", ".")))
	var ways := LINES.duplicate()
	for row: Dictionary in g.sys("regions").rows:
		var c := Vector2(row.centre[0], row.centre[1])
		var d := (Vector2.ZERO - c).normalized() if c.length() > 1.0 else Vector2.RIGHT
		ways["region_" + str(row.id)] = [c + d * (row.r + 170.0), c - d * row.r * 0.8]
	for id: String in ways:
		if re.search(id) == null:
			continue
		label = id
		var a: Vector2 = ways[id][0].clamp(Vector2(-2480, -2480), Vector2(2480, 2480))
		await _set_down(Vector3(a.x, maxf(W.height_at(a.x, a.y), 0.5), a.y))
		await ticks(60)
		await _line(ways[id][1])
		_put_down()


func _line(to: Vector2) -> void:
	inp.sim_tap("broom")
	await ticks(40)
	inp.sim_down("sprint")
	inp.sim_move(0.0, 1.0)
	cam.yaw = atan2(P.pos.x - to.x, P.pos.z - to.y)
	await ticks(90)
	var t := 0.0
	var far := Vector2(P.pos.x, P.pos.z).distance_to(to)
	var over := 0.0             # m higher than usual, for a while after a house stood in the way
	while t < far / 9.0 and P.on_broom and Vector2(P.pos.x, P.pos.z).distance_to(to) > 25.0:
		var d := (to - Vector2(P.pos.x, P.pos.z)).normalized()
		cam.yaw = atan2(-d.x, -d.y)
		cam.pitch = -0.16
		var want := 0.0
		for k: float in [0.0, 14.0, 30.0]:
			want = maxf(want, W.height_at(P.pos.x + d.x * k, P.pos.z + d.y * k))
		over = 40.0 if P.speed < 5.0 else maxf(0.0, over - DT * 6.0)
		_hold("jump", P.pos.y < want + 12.0 + over)
		_hold("descend", P.pos.y > want + 19.0 + over)
		var t0 := Time.get_ticks_usec()
		await process_frame
		var took := (Time.get_ticks_usec() - t0) / 1000.0
		if took < 16.0:
			OS.delay_usec(int((16.0 - took) * 1000.0))        # the loaders work in real time: the game must not run ahead of them
		elif took > 60.0:
			_slow.append([label, _frame, snappedf(took, 0.1), snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1), _new.size()])
		t += DT
		_frame += 1
		for n in _new:
			if is_instance_valid(n) and n.is_inside_tree():
				_saw("pop", n)
		_new.clear()
		_live = t > 3.0         # what the start itself brings does not count
		if _frame % 15 == 0 and not P.world_is_water(P.pos.x, P.pos.z):
			var land: float = W.height_at(P.pos.x, P.pos.z)
			if P.ray(Vector3(P.pos.x, land + 1.5, P.pos.z), Vector3(P.pos.x, land - 2.0, P.pos.z)).is_empty():
				events.append({"kind": "hole", "f": _frame, "way": label, "at": [snappedf(P.pos.x, 0.1), snappedf(land, 0.1), snappedf(P.pos.z, 0.1)]})
	_live = false
	keys_up()


func _mind(n: GeometryInstance3D) -> void:
	n.visibility_changed.connect(func(): if n.is_inside_tree(): _saw("pop" if n.is_visible_in_tree() else "gone", n))
	n.tree_exiting.connect(func(): if n.is_visible_in_tree(): _saw("gone", n))


func _saw(kind: String, n: GeometryInstance3D) -> void:
	if not _live or (kind == "pop" and not n.is_visible_in_tree()):
		return
	var box: AABB = n.global_transform * n.get_aabb()
	var lens: Camera3D = cam.cam
	var eye := lens.global_position
	var at := box.get_center()
	var size := box.size.length()
	var near := eye.clamp(box.position, box.end)
	var d := maxf(eye.distance_to(near), 0.5)
	if size < 0.1 or not (d < NEAR and size / d > 0.03 or d < 500.0 and minf(size, 120.0) / d > WIDE):
		return
	if n.visibility_range_begin > 0.0 and eye.distance_to(at) < n.visibility_range_begin or n.visibility_range_end > 0.0 and eye.distance_to(at) > n.visibility_range_end:
		return
	var seen := lens.is_position_in_frustum(at)
	for i in 8:
		seen = seen or lens.is_position_in_frustum(box.get_endpoint(i))
	if not seen:
		return
	var path := str(g.world_root.get_path_to(n)) if n.is_inside_tree() else str(n.name)
	for w in NOT:
		if path.contains(w):
			return
	var hit: Dictionary = P.ray(eye, at)
	if not hit.is_empty() and eye.distance_to(hit.position) < eye.distance_to(at) - size * 0.5 - 1.0:
		return
	events.append({"kind": kind, "f": _frame, "way": label, "by": path, "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1), snappedf(at.z, 0.1)],
		"size": snappedf(size, 0.1), "d": snappedf(d, 0.1), "wide": snappedf(size / d, 0.01)})


func _put_down() -> void:
	if out == "":
		return
	var f := FileAccess.open(out.get_basename() + "_events.jsonl", FileAccess.WRITE)
	for e in events:
		f.store_line(JSON.stringify(e))
	for s in _slow:
		f.store_line(JSON.stringify({"kind": "slow", "row": s}))
	f.store_line(JSON.stringify({"kind": "line", "way": label, "f": _frame}))
	f.close()
