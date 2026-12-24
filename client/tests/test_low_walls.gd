extends RefCounted
## Field walls and rail fences (systems/world/low_walls.gd) are solid under her own feet and for nothing else: she hops
## over one at a run and from standing against it, stands on it when she comes down there, and on the broom, for foes and
## for every ray of the world it is not there.

const Low := preload("res://systems/world/low_walls.gd")
const NEAR := {"flora_drywall": Vector2(116.7, -513.5), "flora_fence": Vector2(1016.6, 143.4)}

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
	for kind in NEAR:
		await _one(kind)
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


## A piece with open, level ground on both sides: [its middle at the foot, the way across].
func _pick(kind: String) -> Array:
	var c: Vector2 = NEAR[kind]
	for q: Array in Low.boxes(W.pieces("%d_%d" % [W._ci(c.x), W._ci(c.y)], [kind], false)):
		var tr: Transform3D = q[0]
		var out := tr.basis.z * Vector3(1, 0, 1)
		if q[1].x < 0.7 or out.length() < 0.98 or Vector2(tr.origin.x, tr.origin.z).distance_to(c) > 110.0:
			continue
		out = out.normalized()
		var ok := true
		var foot: float = W.height_at(tr.origin.x, tr.origin.z)
		for k in [-5.0, -3.5, -2.2, -1.2, 1.2, 2.2, 3.5]:
			var p: Vector3 = tr.origin + out * k
			p.y = W.height_at(p.x, p.z)
			ok = ok and absf(p.y - foot) < 0.16 * absf(k) + 0.12 and W.fit(p, 0.4, 1.6)
		if ok:
			return [Vector3(tr.origin.x, foot, tr.origin.z), out, tr.origin.y + q[1].y]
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


func _one(kind: String) -> void:
	var c: Vector2 = NEAR[kind]
	P.teleport(Vector3(c.x, W.height_at(c.x, c.y) + 0.2, c.y))
	await W.settle(P.pos)
	for i in 60:
		if W.ground_ready(c.x, c.y):
			break
		await _ticks(2)
	var q := _pick(kind)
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
