extends RefCounted
## timber — the long squared beams and broad planks of the broken bridge, parts for her star thread like the craft's own
## (systems/craft): their specs are put beside the craft's catalog, their bodies are plain CraftParts. pile() lays the
## baker's timber out, bridge() lays a sound one across, again() what a loaded journey had built, peg() hammers down what
## lies across, way() is where a wheel would run from edge to edge, top() the board under one point.

const Props := preload("res://systems/byways/props.gd")
const Places := preload("res://systems/byways/places.gd")
const SIZES := {"bw_beam": Vector3(0.36, 0.28, 10.4), "bw_deck": Vector3(1.7, 0.09, 0.62)}
const LAYER := 16
const REACH := 30.0                 # m round a mark: what lies there lies on it
const PINE := Color("dcb67e")       # freshly sawn

static var _rq := PhysicsRayQueryParameters3D.new()


static func ready() -> void:
	if CraftModels._specs.has("bw_beam"):
		return
	for t in SIZES:
		var row := {"shape": "box", "shrink": 1.0, "phys": "wood", "el": "wood", "hp": 400, "fragile": 60, "debris": "plank", "debrisN": 3, "fx": "wood_break", "sfx": "wood_break"}
		CraftData.CATALOG[t] = row
		CraftData.PARTS[t] = {}
		var s: Dictionary = CraftModels._shaped(t, row, SIZES[t])
		s["size"] = SIZES[t]
		s["build"] = _view.bind(t)
		CraftModels._specs[t] = s


static func _view(t: String) -> Node3D:
	var size: Vector3 = SIZES[t]
	return Props.node(t, func(k):
		if t == "bw_beam":
			k.block(Vector3.ZERO, size, PINE, Basis.IDENTITY, Props.WOOD)
			for z in [-1.0, 1.0]:
				k.block(Vector3(0, 0, z * (size.z * 0.5 - 0.05)), Vector3(size.x + 0.03, size.y + 0.03, 0.07), k.IRON)
				k.block(Vector3(0, 0, z * (size.z * 0.5 + 0.002)), Vector3(size.x * 0.9, size.y * 0.9, 0.012), Color("e6bd86"))
			k.block(Vector3(0, size.y * 0.5 + 0.004, 0), Vector3(0.05, 0.008, size.z * 0.9), Color("b98a5c"))
		else:
			for i in 3:
				k.block(Vector3(0, 0, (i - 1) * size.z / 3.0), Vector3(size.x - 0.02 * i, size.y, size.z / 3.0 - 0.02), PINE.lightened(0.05 * i), Basis.IDENTITY, Props.WOOD)
			for x in [-1.0, 1.0]:
				k.block(Vector3(x * size.x * 0.36, size.y * 0.5 + 0.012, 0), Vector3(0.10, 0.03, size.z), Props.BEAM, Basis.IDENTITY, Props.WOOD), 220.0)


## Spawn one part; it belongs to the run and goes with it.
static func part(run, t: String, at: Vector3, basis: Basis) -> CraftPart:
	ready()
	var C = G.sys("craft")
	if C == null:
		return null
	var p: CraftPart = C.spawn(t, at, {"basis": basis, "persistent": true})
	run.things.append(p)
	if not run.B.marks.stands(at):
		hold([p], at)
	return p


## The quays come and go with her distance (marks.gd). While they are gone the timber hangs where it lay, out of the
## craft's hands; when they are back the craft lets go of it within a second.
static func hold(things: Array, at: Vector3, on := true) -> void:
	for p in things:
		if is_instance_valid(p) and not p.held and Places.flat(p.global_position, at) < REACH:
			p.group = "fixed" if on else "prop"
			if on:
				p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
				p.freeze = true


static func pile(run, at: Vector3, yaw: float, gone := 0) -> void:
	var b := Basis(Vector3.UP, yaw)
	for i in range(gone, 2):
		part(run, "bw_beam", at + b * Vector3(-0.55 + i * 0.6, 0.18, 0), b)
	for i in 6:
		part(run, "bw_deck", at + b * Vector3(1.15, 0.08 + i * 0.105, -1.2), b * Basis(Vector3.UP, 0.05 * sin(i * 2.0)))


## A part that is no more (a plank flung against the quay by a beam breaks) falls onto the pile again: two beams, six
## planks. From above whatever lies there: parts that begin inside each other fly apart.
static func refill(run, at: Vector3, yaw: float) -> void:
	run.things = run.things.filter(func(p): return is_instance_valid(p))
	var beams: int = run.things.filter(func(p): return p.type == "bw_beam").size()
	var b := Basis(Vector3.UP, yaw)
	for i in 2 - beams:
		part(run, "bw_beam", at + b * Vector3(-0.55 + i * 0.6, 1.3, 0), b)
	for i in 8 - run.things.size():
		part(run, "bw_deck", at + b * Vector3(1.15, 1.3 + i * 0.16, -1.2), b * Basis(Vector3.UP, 0.05 * sin(i * 2.0)))


## A journey loaded after she had built: {a, b, pile, broad (the variable that says how)}. The broad way, or the one beam
## and the rest of the timber where it was.
static func again(run, d: Dictionary) -> void:
	var a := Places.at(d.a, run)
	var z := Places.at(d.b, run)
	if float(run.vars.get(str(d.broad), 0.0)) > 0.0:
		bridge(run, a, z)
	else:
		part(run, "bw_beam", (a + z) * 0.5 + Vector3(0, 0.15, 0), Basis(Vector3.UP, atan2(z.x - a.x, z.z - a.z)))
		pile(run, Places.at(d.pile, run), Places.yaw(d.pile, float(d.pile.get("face", 0.0))), 1)
	peg(run, a, z)


## Two beams side by side and six planks across, tied: what a good bridge looks like.
static func bridge(run, a: Vector3, z: Vector3) -> void:
	var C = G.sys("craft")
	var way := z - a
	var yaw := atan2(way.x, way.z)
	var b := Basis(Vector3.UP, yaw)
	var mid := (a + z) * 0.5
	var beams: Array = []
	for s in [-1.0, 1.0]:
		beams.append(part(run, "bw_beam", mid + b * Vector3(s * 0.45, 0.15, 0), b))
	if beams[0] == null:
		return
	for i in 6:
		var at := mid + b * Vector3(0, 0.345, (i - 2.5) * 1.45)
		var p := part(run, "bw_deck", at, b)
		for k in 2:
			C.tie(beams[k], p, at + b * Vector3((k * 2 - 1) * 0.45, -0.05, 0))


## Hammered down: whatever lies across from a to b stays where it lies when she walks over it.
static func peg(run, a: Vector3, z: Vector3) -> void:
	var way := Vector3(z.x - a.x, 0, z.z - a.z)
	var u := way.normalized()
	var n := 0
	for p in run.things:
		if not is_instance_valid(p) or p.held or p.has_node("Pegs"):
			continue
		var v: Vector3 = p.global_position - a
		var along := v.dot(u)
		if along < 0.2 or along > way.length() - 0.2 or absf(v.dot(u.cross(Vector3.UP))) > 1.8 or absf(v.y) > 1.5:
			continue
		var size: Vector3 = SIZES.get(p.type, Vector3.ONE)
		var long := Vector3(0, 0, size.z) if size.z > size.x else Vector3(size.x, 0, 0)
		var pegs := Node3D.new()
		pegs.name = "Pegs"
		p.add_child(pegs)
		for s in [-0.47, 0.47]:
			var j := PinJoint3D.new()
			j.position = long * s
			pegs.add_child(j)
			j.node_a = j.get_path_to(p)
		if p.type == "bw_beam":
			pegs.add_child(Props.node("bw_stakes", func(k):
				for x in [-1.0, 1.0]:
					for e in [-1.0, 1.0]:
						k.beam(Vector3(x * (size.x * 0.5 + 0.035), -0.42, e * (size.z * 0.5 - 0.22)), Vector3(x * (size.x * 0.5 + 0.025), size.y * 0.5 + 0.10, e * (size.z * 0.5 - 0.22)), 0.055, PINE.darkened(0.12), Props.WOOD), 60.0))
		n += 1
	for i in mini(3, n):
		run.B.sfx("hit_wood", {"pos": a if i % 2 else z, "vol": 0.7, "pitch": 0.9 + 0.1 * i, "delay": 0.18 * i})


static func unpeg(p: Node3D) -> void:
	var pegs := p.get_node_or_null("Pegs")
	if pegs:
		p.remove_child(pegs)
		pegs.free()


## The top of what lies over (x, z) between y-lo and y+hi: {y, body} or {}.
static func top(x: float, z: float, y: float, hi := 1.3, lo := 1.3) -> Dictionary:
	var W = G.sys("world")
	if W == null or not W.root.is_inside_tree():
		return {}
	_rq.from = Vector3(x, y + hi, z)
	_rq.to = Vector3(x, y - lo, z)
	_rq.collision_mask = LAYER | 1
	var hit: Dictionary = W.root.get_world_3d().direct_space_state.intersect_ray(_rq)
	return {"y": float(hit.position.y), "body": hit.collider} if hit else {}


## The line from a to b in steps of 0.45 m: [{o (metres to the side where the timber is), w (its width there), y}], one
## row per step; o is INF where there is nothing. Beside each other lying beams count together in `n` (rays that hit).
static func way(a: Vector3, b: Vector3, spacing := 0.3) -> Array:
	var out: Array = []
	var n := maxi(2, int(a.distance_to(b) / 0.45))
	var side := (b - a).cross(Vector3.UP).normalized()
	var m := int(0.9 / spacing + 0.01)
	var last := 0.0
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var runs: Array = []     # [first, last, y sum, n]
		var hits := 0
		for j in range(-m, m + 1):
			var o := j * spacing
			var hit := top(p.x + side.x * o, p.z + side.z * o, p.y, 0.9, 1.05)
			if hit.is_empty() or (hit.body is CraftPart and hit.body.linear_velocity.length() > 0.35):
				continue
			hits += 1
			if runs.size() and absf(runs.back()[1] - (o - spacing)) < 0.01 and absf(runs.back()[2] / runs.back()[3] - hit.y) < 0.25:
				runs.back()[1] = o
				runs.back()[2] += hit.y
				runs.back()[3] += 1
			else:
				runs.append([o, o, float(hit.y), 1])
		var best: Array = []
		for r in runs:
			if best.is_empty() or absf((r[0] + r[1]) * 0.5 - last) < absf((best[0] + best[1]) * 0.5 - last):
				best = r
		if best.is_empty():
			out.append({"o": INF, "w": 0.0, "y": p.y, "n": 0})
		else:
			last = (best[0] + best[1]) * 0.5
			out.append({"o": last, "w": best[1] - best[0] + spacing, "y": best[2] / best[3], "n": hits})
	return out
