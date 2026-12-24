extends RefCounted
## Field walls and rail fences (systems/world/low_walls.gd) are solid under her own feet and for nothing else: she hops
## over one at a run and from standing against it, stands on it when she comes down there, and on the broom, for foes and
## for every ray of the world it is not there.

const Low := preload("res://systems/world/low_walls.gd")
const KINDS := ["flora_drywall", "flora_fence"]

var t
var g
var P
var I
var W
var cam


func run(t_) -> void:
	t = t_
	await t.boot()
	g = t.root.get_node("G")
	P = g.sys("player")
	I = g.sys("input")
	W = g.sys("world")
	cam = g.sys("camera")
	var before := [g.mode, P.pos, g.params.get("broom"), g.params.get("god")]
	g.mode = "play"
	g.params["god"] = true
	var n := 0
	var most := 0
	for key in W._inst:
		var c := Low.boxes(W.pieces(key, Low.TALL.keys(), false)).size()
		n += c
		most = maxi(most, c)
	t.ok(n > 2500 and most < 400, "%d pieces of wall and fence are solid, %d at most in one chunk" % [n, most])
	for kind in KINDS:
		await _one(kind)
	await _in_the_brook()
	I.sim_release_all()
	for k in [["broom", 2], ["god", 3]]:
		if before[k[1]] == null:
			g.params.erase(k[0])
		else:
			g.params[k[0]] = before[k[1]]
	g.mode = before[0]
	P.teleport(before[1])
	await W.settle(before[1])


func _ticks(n: int) -> void:
	for i in n:
		await t.physics_frame


## A piece with open, level ground on both sides, the levellest of the country first: [its middle at the foot, the way
## across, its top]. wet: one that stands in water she can wade through.
func _pick(kind: String, wet := false) -> Array:
	var all := []
	for key: String in W._inst:
		for q: Array in Low.boxes(W.pieces(key, [kind], false)):
			var tr: Transform3D = q[0]
			var out := tr.basis.z * Vector3(1, 0, 1)
			if q[1].x < 0.7 or out.length() < 0.98:
				continue
			out = out.normalized()
			var foot: float = W.height_at(tr.origin.x, tr.origin.z)
			var rough := 0.0
			for k in [-9.0, -5.0, -3.5, -2.2, -1.2, 1.2, 2.2, 3.5]:
				rough = maxf(rough, absf(W.height_at(tr.origin.x + out.x * k, tr.origin.z + out.z * k) - foot) / absf(k))
			var deep: float = P.water_surface_at(tr.origin.x, tr.origin.z) - foot
			if foot > 1.0 and rough < 0.14 and (deep > 0.3 and deep < 0.9 if wet else deep < -0.1):
				all.append([rough, [Vector3(tr.origin.x, foot, tr.origin.z), out, tr.origin.y + q[1].y]])
	all.sort_custom(func(x, y): return x[0] < y[0])
	for one: Array in all.slice(0, 12):
		var mid: Vector3 = one[1][0]
		P.teleport(mid + one[1][1] * 4.0 + Vector3.UP * 0.2)
		await W.settle(P.pos)
		await _ticks(4)
		var ok: bool = W.ground_ready(mid.x, mid.z)
		for k in [-9.0, -5.0, -3.5, -2.2, -1.2, 1.2, 2.2, 3.5]:
			var p: Vector3 = mid + one[1][1] * k
			ok = ok and W.fit(Vector3(p.x, W.height_at(p.x, p.z), p.z), 0.4, 1.6)
		if ok:
			return one[1]
	return []


func _stand(at: Vector3, way: Vector3) -> void:
	I.sim_release_all()
	await _ticks(2)
	P.teleport(Vector3(at.x, W.height_at(at.x, at.z) + 0.05, at.z))
	P.vel = Vector3.ZERO
	P.yaw = atan2(way.x, way.z)
	cam.set_behind(P.yaw)
	cam.snap()
	await _ticks(8)


## A wall that runs through a brook stops nobody either.
func _in_the_brook() -> void:
	var q := await _pick("flora_drywall", true)
	if q.is_empty():
		return
	await _stand(q[0] - q[1] * 1.6, q[1])
	I.sim_move(0, 1)
	var waded := false
	var over := -1
	for i in 150:
		await t.physics_frame
		waded = waded or P.wade
		if (P.pos - q[0]).dot(q[1]) > 0.8:
			over = i
			break
	I.sim_release_all()
	t.ok(waded and over > 0, "wading she gets over a wall in the water (after %d ticks)" % over)


func _one(kind: String) -> void:
	var q := await _pick(kind)
	t.ok(not q.is_empty(), kind + ": there is one with level ground on both sides")
	if q.is_empty():
		return
	var mid: Vector3 = q[0]
	var way: Vector3 = q[1]
	var jumps := [0]
	var heard := func(_e): jumps[0] += 1
	g.on("player:jump", heard)
	# at a run
	await _stand(mid - way * 4.0, way)
	I.sim_move(0, 1)
	var slow := 99.0
	var over := -1
	for i in 100:
		await t.physics_frame
		if i > 20 and over < 0:
			slow = minf(slow, Vector2(P.vel.x, P.vel.z).length())
		if over < 0 and (P.pos - mid).dot(way) > 1.0:
			over = i
	t.ok(over > 0 and slow > 4.0, "%s: at a run she is over it in stride (after %d ticks, never slower than %.1f m/s)" % [kind, over, slow])
	# standing against it
	await _stand(mid - way * 0.75, way)
	I.sim_move(0, 1)
	over = -1
	for i in 90:
		await t.physics_frame
		if (P.pos - mid).dot(way) > 0.8:
			over = i
			break
	t.ok(over > 0, "%s: leaning on it she hops over (after %d ticks)" % [kind, over])
	I.sim_release_all()
	t.eq(jumps[0], 0, kind + ": a hop is no jump for whoever counts those")
	g.off("player:jump", heard)
	# from above
	P.teleport(mid + Vector3.UP * 3.0)
	P.vel = Vector3.ZERO
	await _ticks(70)
	t.ok(absf(P.pos.y - float(q[2])) < 0.12 or Vector2(P.pos.x - mid.x, P.pos.z - mid.z).length() > 0.3,
		"%s: she stands on it, not in it (%.2f m, its top %.2f m)" % [kind, P.pos.y, q[2]])
	# not there for anything else
	t.ok(W.fit(mid, 0.3, 1.0), kind + ": a foe finds its way through")
	g.params["broom"] = true
	await _stand(mid - way * 9.0, way)
	var bells = g.sys("windbells")
	if bells and not bells.allow_mount(P.pos):
		return                       # a sleeping wind bell keeps her on the ground here
	I.sim_tap("broom")
	await _ticks(40)
	t.ok(P.on_broom and P.body.collision_mask & Low.LAYER == 0, "%s: the broom does not know it (%s, mask %d)" % [kind, P.state, P.body.collision_mask])
	I.sim_tap("broom")
	await _ticks(30)
	t.ok(not P.on_broom and P.body.collision_mask & Low.LAYER != 0, kind + ": on her feet again it is there")
