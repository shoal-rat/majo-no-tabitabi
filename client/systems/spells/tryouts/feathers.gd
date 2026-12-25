extends "res://systems/spells/tryouts/spot.gd"
## Light wings: five feathers hang in the air along a way down near the bell that lent her the wings, a little to the
## left, a little to the right, with motes drifting from one to the next. Only a gliding witch can take them; each rings
## a note higher than the last, and those she has taken stay taken, so a second jump only has to fetch the rest.
## The data gives the ledge and where the feathers hang on the map; their height follows from the ledge's. Woods are planted
## anew and felled trees grow back: where a crown stands in the way, the whole way swings about the ledge until it is free.

const N := 5
const REACH := 3.0             # to the tip of a wing
const FALL := 2.3 / 9.5        # m down for every m of a glide (player.gd GLIDE_SINK, GLIDE_SPEED)
const NOTES := [1.0, 1.122, 1.26, 1.498, 1.682]
const MOTES := 13              # on the way to every feather
const ROOM := 1.5              # m between the way and the next crown, or the grass under it
const AISLE := 45.0            # m to either side of it where the slopes' winds leave her alone (systems/winds)
const SWING := [0.0, 0.1, -0.1, 0.2, -0.2, 0.3, -0.3, 0.4, -0.4, 0.5, -0.5, 0.6, -0.6]

static var _mesh: ArrayMesh
static var _mat: ShaderMaterial

var line: Array[Vector3] = []
var from := Vector3.ZERO
var got: Array[bool] = []
var _nodes: Array[MeshInstance3D] = []
var _gone: Array[float] = []
var _way: MeshInstance3D
var _bell := ""


func _setup(_row: Dictionary) -> void:
	art = "wings"
	key = "feathers"
	icon = "wings"


func wanted() -> bool:
	if not A.knows(art) or A.spot_done(key):
		return false
	var a = A.state().get(art)
	var bell := str(a.get("at", "")) if a is Dictionary else ""
	if bell == "":
		bell = A._bell()
	if bell != _bell and A.D.glides.has(bell):
		_lay_out(bell)
	return at.is_finite()


func marker():
	return from if wanted() else null


## Is this on the way from the ledge to the last feather? They hang where a plain glide passes them.
func about(p: Vector3) -> bool:
	if root == null:
		return false
	var q := Vector2(p.x, p.z)
	return Geometry2D.get_closest_point_to_segment(q, Vector2(from.x, from.z), Vector2(line[-1].x, line[-1].z)).distance_to(q) < AISLE


func _lay_out(bell: String) -> void:
	_bell = bell
	var r: Dictionary = A.D.glides[bell]
	from = Vector3(r.from[0], ground(r.from[0], r.from[1]), r.from[1])
	line = _way_down(0.0)
	at = line[0]


## The way of the data turned about the ledge by `a`: each feather hangs where a glide passes it, at her speed and sink.
func _way_down(a: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var last := from
	var flown := 0.0
	for q in A.D.glides[_bell].line:
		var d := Vector2(q[0] - from.x, q[1] - from.z).rotated(-a)
		var p := Vector3(from.x + d.x, 0.0, from.z + d.y)
		flown += Vector2(p.x - last.x, p.z - last.z).length()
		p.y = maxf(from.y + 2.7 - FALL * flown, ground(p.x, p.z) + 1.7)
		out.append(p)
		last = p
	return out


## The trees that stand about the way today.
func _woods() -> Array:
	var craft = G.sys("craft")
	return craft.trees_near(from.lerp(line[-1], 0.5), from.distance_to(line[-1]) * 0.75 + 12.0) if craft else []


## The least swing that keeps clear of these trees.
func _find_way(trees: Array) -> void:
	var best := -INF
	for a: float in SWING:
		var way := _way_down(a)
		var room := _room(way, trees, best)
		if room > best:
			best = room
			line = way
		if best >= ROOM:
			return


## How near a way comes to a crown or to the grass; no more than `enough` is asked once it is worse than that.
func _room(way: Array[Vector3], trees: Array, enough: float) -> float:
	var least := INF
	var a := from + Vector3(0, 2.7, 0)
	for p in way:
		var n := ceili(a.distance_to(p) / 1.5)
		for i in range(1, n + 1):
			var q := a.lerp(p, float(i) / n)
			if Vector2(q.x - from.x, q.z - from.z).length() < 3.0:
				continue
			least = minf(least, q.y - ground(q.x, q.z))
			for tree in trees:
				var foot: Vector3 = tree.pos
				var h: float = tree.height
				if q.y > foot.y + h * 0.2 and q.y < foot.y + h + ROOM:
					least = minf(least, Vector2(q.x - foot.x, q.z - foot.z).length() - minf(h * 0.42, 3.2 + h * 0.1))
			if least <= enough:
				return least
		a = p
	return least


func build() -> void:
	_find_way(_woods())
	got.resize(N)
	got.fill(false)
	_gone.resize(N)
	_gone.fill(0.0)
	_nodes.clear()
	for i in N:
		var mi := piece(_shape(), _paint(), line[i])
		_nodes.append(mi)
	_way = piece(_motes(), _paint())


func tick(dt: float, P) -> void:
	var her: Vector3 = P.pos + Vector3(0, 0.95, 0)
	var next := got.find(false)
	var left := 0
	for i in N:
		var mi := _nodes[i]
		if got[i]:
			_gone[i] = minf(1.0, _gone[i] + dt * 2.4)
			mi.visible = _gone[i] < 1.0
		else:
			left += 1
			if P.gliding and not P.wind_landing and her.distance_squared_to(line[i]) < REACH * REACH:
				_take(i, P)
		if mi.visible:
			mi.position = line[i] + Vector3(0, 0.14 * sin(time * 1.4 + i * 1.3) + 1.6 * _gone[i], 0)
			mi.rotation = Vector3(0.10, time * (0.5 + 9.0 * _gone[i]) + i, 0.16)
			MvDrawParam.put(mi, &"look", Vector4(1.0, i * 1.7, _gone[i], 1.0 if i == next else 0.0))
	MvDrawParam.put(_way, &"look", Vector4(1.0, float(got.find(false)) if left > 0 else 99.0, 0.0, 0.0))
	if left == 0 and _gone.min() >= 1.0:
		clear()


func _take(i: int, P) -> void:
	var n := got.count(true)
	got[i] = true
	S.burst("feathers", line[i], {"color": Color("ffe9a8"), "scale": 0.7})
	S.burst("spark", line[i], {"scale": 0.8, "color": Color("ffd98a")})
	S.sfx("crystal_chime", line[i], 0.8, NOTES[n])
	say(n + 1, N, line[i])
	if n + 1 < N:
		return
	# the wind claps her on the back
	var E = G.sys("elements")
	if E:
		E.add_wind({"kind": "gust", "pos": P.pos, "dir": Vector3(sin(P.yaw), 0.25, cos(P.yaw)), "radius": 16.0, "strength": 7.0, "duration": 2.4, "visual": false})
	S.sfx("gust", P.pos, 0.7)
	A.finish(self, P.pos + Vector3(0, 1.2, 0))


## The motes on their way from the ledge to the first feather, from that to the next, and so on: one mesh.
func _motes() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var a := from + Vector3(0, 1.4, 0)
	var box := AABB(a, Vector3.ZERO)
	for i in N:
		var d := line[i] - a
		box = box.expand(line[i])
		for m in MOTES:
			for uv in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				st.set_color(Color(0, 1, 0))
				st.set_uv(uv)
				st.set_uv2(Vector2(i, 0))
				st.set_custom(0, Color(d.x, d.y, d.z, (m + 0.37 * (i % 3)) / MOTES))
				st.add_vertex(a)
		a = line[i]
	var out := st.commit()
	out.custom_aabb = box.grow(2.0)
	return out


static func _paint() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://systems/spells/tryouts/light_feather.gdshader")
		_mat.render_priority = 1         # over the crowns of the woods, which are drawn as glass too
	return _mat


static func _shape() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const CUT := [[0.0, 0.10], [0.10, 0.16], [0.18, 0.70], [0.42, 1.0], [0.68, 0.94], [0.86, 0.66], [0.96, 0.32], [1.0, 0.02]]
	for i in CUT.size() - 1:
		var a: Array = CUT[i]
		var b: Array = CUT[i + 1]
		for k in 2:
			var u := k - 1.0
			for v in [[a, u], [a, u + 1.0], [b, u + 1.0], [a, u], [b, u + 1.0], [b, u]]:
				var w: float = v[0][1] * v[1]
				st.set_color(Color(0, 0, 0))
				st.set_uv(Vector2(v[0][0], w))
				st.add_vertex(Vector3(w * 0.150, (v[0][0] - 0.5) * 1.15, 0.05 * absf(w)))
	for v in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		st.set_color(Color(1, 0, 0))
		st.set_uv(v * 0.5 + Vector2(0.5, 0.5))
		st.add_vertex(Vector3(v.x, v.y, 0))
	_mesh = st.commit()
	_mesh.custom_aabb = AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10))
	return _mesh
