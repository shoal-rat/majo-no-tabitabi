extends RefCounted
## timber — the long squared beams and broad planks of the broken bridge, parts for her star thread like the craft's own
## (systems/craft): their specs are put beside the craft's catalog, their bodies are plain CraftParts. pile() lays the
## baker's timber out, bridge() lays a sound one across (a journey loaded after the bridge was built stands on that),
## top() is where a wheel would run.

const Props := preload("res://systems/byways/props.gd")
const SIZES := {"bw_beam": Vector3(0.36, 0.28, 7.9), "bw_deck": Vector3(1.7, 0.09, 0.62)}
const LAYER := 16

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
			k.block(Vector3.ZERO, size, k.OAK.lightened(0.10), Basis.IDENTITY, Props.WOOD)
			for z in [-1.0, 1.0]:
				k.block(Vector3(0, 0, z * (size.z * 0.5 - 0.05)), Vector3(size.x + 0.03, size.y + 0.03, 0.07), k.IRON)
				k.block(Vector3(0, 0, z * (size.z * 0.5 + 0.002)), Vector3(size.x * 0.9, size.y * 0.9, 0.012), Color("e6bd86"))
			k.block(Vector3(0, size.y * 0.5 + 0.004, 0), Vector3(0.05, 0.008, size.z * 0.9), Color("b98a5c"))
		else:
			for i in 3:
				k.block(Vector3(0, 0, (i - 1) * size.z / 3.0), Vector3(size.x - 0.02 * i, size.y, size.z / 3.0 - 0.02), k.OAK.lightened(0.16 + 0.05 * i), Basis.IDENTITY, Props.WOOD)
			for x in [-1.0, 1.0]:
				k.block(Vector3(x * size.x * 0.36, size.y * 0.5 + 0.012, 0), Vector3(0.10, 0.03, size.z), k.OAK, Basis.IDENTITY, Props.WOOD), 220.0)


## Spawn one part; it belongs to the run and goes with it.
static func part(run, t: String, at: Vector3, basis: Basis) -> CraftPart:
	ready()
	var C = G.sys("craft")
	if C == null:
		return null
	var p: CraftPart = C.spawn(t, at, {"basis": basis, "persistent": true})
	run.things.append(p)
	return p


static func pile(run, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	for i in 2:
		part(run, "bw_beam", at + b * Vector3(-0.55 + i * 0.6, 0.18, 0), b)
	for i in 5:
		part(run, "bw_deck", at + b * Vector3(1.15, 0.08 + i * 0.105, -1.2), b * Basis(Vector3.UP, 0.05 * sin(i * 2.0)))


## Two beams side by side and five planks across, tied: what a good bridge looks like.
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
	for i in 5:
		var at := mid + b * Vector3(0, 0.345, (i - 2) * 1.35)
		var p := part(run, "bw_deck", at, b)
		for k in 2:
			C.tie(beams[k], p, at + b * Vector3((k * 2 - 1) * 0.45, -0.05, 0))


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
