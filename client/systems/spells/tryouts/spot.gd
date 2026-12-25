extends RefCounted
## One place that asks for a new art. It stands in the world while `wanted()` and she is within NEAR of it.

const NEAR := 190.0
const FAR := 230.0

var A                          # systems/spells/sources.gd
var S
var art := ""
var key := ""                  # saved in state.arts.spots
var icon := "star"
var gift := ""                 # an item besides the stardust
var at := Vector3.INF
var root: Node3D
var time := 0.0
var _look_t := 0.0


func _init(sources, row: Dictionary = {}) -> void:
	A = sources
	S = sources.S
	_setup(row)


func _setup(_row: Dictionary) -> void:
	pass


func wanted() -> bool:
	return A.knows(art) and not A.spot_done(key) and at.is_finite()


## Where the map pins it: once she has the art and until it is done.
func marker():
	return at if A.knows(art) and not A.spot_done(key) and at.is_finite() else null


func build() -> void:
	pass


func tick(_dt: float, _P) -> void:
	pass


func step(dt: float, P) -> void:
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.25
		var want: bool = wanted()                # it may only now find out where it stands
		var d: float = P.pos.distance_to(at) if at.is_finite() else INF
		if root == null and d < NEAR and want:
			root = Node3D.new()
			root.name = "try_" + key
			(G.world_root if G.world_root else S).add_child(root)
			build()
		elif root != null and (d > FAR or not want):
			clear()
	if root != null:
		time += dt
		tick(dt, P)


func clear() -> void:
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null


func piece(mesh: Mesh, mat: Material, pos := Vector3.ZERO, shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat:
		mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


func say(n: int, of: int, pos: Vector3) -> void:
	S.text(pos + Vector3(0, 0.5, 0), G.t("client.arts." + art + ".one", {"n": n, "of": of}), {"kind": "call", "color": Color("ffe6a6"), "dur": 1.1})


func ground(x: float, z: float) -> float:
	var W = G.sys("world")
	return W.height_at(x, z) if W else 0.0
