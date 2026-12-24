extends RefCounted
## places — a place written in the byways' data becomes a world position.
##   {lm, x, z}      metres in a landmark's own frame (the heading it was baked with)
##   {way, x, z}     metres in a wayside's frame (data/gen/waysides.json: eastFold, standingStones …)
##   {p: [x, z]}     world metres; {p: [x, y, z]} is taken as it is
##   {npc}           where that person stands · {var, run?} a position the run (or that quest's) keeps · {from: place, x, z} beside another place
## Height: the ground there + `y` (default 0); `top: true` measures from the highest collider, `abs: true` makes y absolute, `on: [x, z]`
## takes the ground of another spot (a window of a house that stands there).
##   {by: "way", wood: place, quarry: place}  one of several, by a variable of the run
##   {shore: [x, z], to: [x, z], back = 1.5}  the last dry step on the way from a spot on land to one in the water
## A place that cannot be found is Vector3.INF.

const INF_AT := Vector3.INF
static var _ways: Dictionary = {}
static var unsure = null       # the last place asked for on top of something whose walls are not in the world yet (null: none).
                               # Who keeps a height sets it to null first, looks afterwards, and asks again once sure() says so


static func at(ref, run = null) -> Vector3:
	if ref is Vector3:
		return ref
	if ref is Array:
		return _world(ref, {})
	if not (ref is Dictionary):
		return Vector3.INF
	if ref.has("by"):
		return at(ref.get(str(run.vars.get(str(ref.by), ""))), run) if run else INF_AT
	if ref.has("var"):
		if ref.has("run"):
			run = G.sys("byways").runs.get(str(ref.run))
		var v = run.vars.get(str(ref["var"])) if run else null
		return Vector3(float(v[0]), float(v[1]), float(v[2])) if v is Array and v.size() == 3 else Vector3.INF
	if ref.has("npc"):
		var B = G.sys("byways")
		var p = B.people.pos_of(str(ref.npc)) if B and B.people else null
		return p if p is Vector3 else Vector3.INF
	if ref.has("from"):
		var o := at(ref.from, run)
		return o if o == Vector3.INF else _world([o.x + float(ref.get("x", 0.0)), o.z + float(ref.get("z", 0.0))], ref)
	if ref.has("p"):
		return _world(ref.p, ref)
	if ref.get("shore") is Array:
		return _shore(ref)
	var f := frame(ref)
	if f.is_empty():
		return Vector3.INF
	var c := cos(float(f.rot))
	var s := sin(float(f.rot))
	var lx := float(ref.get("x", 0.0))
	var lz := float(ref.get("z", 0.0))
	return _world([float(f.x) + lx * c + lz * s, float(f.z) - lx * s + lz * c], ref)


## {x, z, rot} of the landmark or wayside a place hangs on, {} for world places.
static func frame(ref) -> Dictionary:
	if not (ref is Dictionary):
		return {}
	if ref.has("from"):
		return frame(ref.from)
	if ref.has("lm"):
		var W = G.sys("wilds")
		var id := str(ref.lm)
		var l = W.LM.get(id) if W else null
		if not (l is Dictionary):
			return {}
		return {"x": float(l.x), "z": float(l.z), "rot": float(W.SITES.get("sites", {}).get(id, l.get("angle", 0.0)))}
	if ref.has("way"):
		if _ways.is_empty():
			for w in G.data("waysides", {}).get("WAYSIDES", []):
				_ways[str(w.id)] = w
		var w = _ways.get(str(ref.way))
		return {"x": float(w.x), "z": float(w.z), "rot": float(w.angle)} if w is Dictionary else {}
	return {}


## World heading of something turned `face` radians in its place's frame.
static func yaw(ref, face := 0.0) -> float:
	return float(frame(ref).get("rot", 0.0)) + face


static func _world(p: Array, o: Dictionary) -> Vector3:
	if p.size() >= 3:
		return Vector3(float(p[0]), float(p[1]), float(p[2]))
	var W = G.sys("world")
	var x := float(p[0])
	var z := float(p[1])
	var dy := float(o.get("y", 0.0))
	if o.get("abs", false):
		return Vector3(x, dy, z)
	var on: Array = o.get("on", p)
	var h: float = W.height_at(float(on[0]), float(on[1])) if W else 0.0
	if o.get("top", false):
		if W and not W.ground_ready(x, z):
			unsure = Vector3(x, h, z)
		h = surface(x, z, h)
	elif o.get("water", false) and W:
		h = maxf(h, W.water_level_at(x, z))
	return Vector3(x, h + dy, z)


static func _shore(o: Dictionary) -> Vector3:
	var W = G.sys("world")
	var a := Vector2(float(o.shore[0]), float(o.shore[1]))
	var b := Vector2(float(o.to[0]), float(o.to[1]))
	var u := (b - a).normalized()
	var s := 0.0
	while W and s < a.distance_to(b) and W.height_at(a.x + u.x * s, a.y + u.y * s) > W.water_level_at(a.x + u.x * s, a.y + u.y * s) + 0.05:
		s += 0.5
	var p := a + u * (s - float(o.get("back", 1.5)))
	return _world([p.x, p.y], o)


## The highest solid under (x, z) from `up` metres above the ground on, at least the ground.
static func surface(x: float, z: float, ground: float, up := 40.0) -> float:
	var W = G.sys("world")
	if W == null or not (W.root is Node3D) or not W.root.is_inside_tree():
		return ground
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, ground + up, z), Vector3(x, ground - 0.5, z), 1)
	var space: PhysicsDirectSpaceState3D = W.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(q)
	var own: Array[RID] = []
	while hit and hit.collider is Node and G.sys("byways").root.is_ancestor_of(hit.collider) and own.size() < 8:
		own.append(hit.rid)          # what the byways themselves put there does not count: the new lamp stands where the old one stood
		q.exclude = own
		hit = space.intersect_ray(q)
	return maxf(ground, float(hit.position.y)) if hit else ground


## Is what stands at p in the world by now?
static func sure(p: Vector3) -> bool:
	var W = G.sys("world")
	return W == null or W.ground_ready(p.x, p.z)


static func pack(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
