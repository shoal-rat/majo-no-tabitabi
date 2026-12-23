extends RefCounted
## One cached mesh and one draw per flourish. Projectile simulation and collision
## decide *where* it happens. This layer can drop a flourish without affecting play.
const Strokes := preload("res://systems/fx/spell_lines.gd")
const INK := preload("res://systems/fx/spellwork.gdshader")
const Y := Vector3.UP
const PALETTE := {
	"charm":[Color("ff9227"),Color("3cdce7")], "guard":[Color("43caf5"),Color("ffee91")],
	"shikigami":[Color("f7b23c"),Color("fff2c6")], "kinkan":[Color("f7a52a"),Color("fff0b4")],
	"fire":[Color("ff3919"),Color("ffa21d")], "water":[Color("1473ff"),Color("24e6ff")],
	"ice":[Color("4990f9"),Color("67fff5")], "wind":[Color("12c69c"),Color("7affc3")],
	"earth":[Color("dc5a11"),Color("ffc12d")], "thunder":[Color("8034ff"),Color("e57bff")],
	"moon":[Color("833ff6"),Color("69deff")], "sun":[Color("ff981d"),Color("ffeb48")],
	"rewind":[Color("169da4"),Color("ffda6e")]
}
# Element, angle swept over a lifetime (radians), translation in local radii.
const DESIGN := {
	"flick":["charm",1.45,0.25], "return":["charm",-1.45,0.25], "seal":["charm",1.51,0.23],
	"quill":["charm",0.49,0.13], "fire":["fire",0.79,0.10], "inferno":["fire",0.93,0.10],
	"water":["water",0.16,0.0], "rain":["water",0.18,-0.54],
	"ice":["ice",0.13,0.0], "winter":["ice",0.17,0.0],
	"wind":["wind",3.1,3.8], "vortex":["wind",6.7,0.22], "bolt":["thunder",0.06,0.0],
	"basalt":["earth",0.11,0.14], "fall":["earth",0.25,0.1], "sun":["sun",0.88,0.28],
	"eclipse":["kinkan",1.47,0.13], "moon":["moon",-2.7,0.31], "orrery":["moon",-1.43,0.12],
	"rewind":["rewind",-4.5,0.2], "guard":["guard",0.0,0.0], "cranes":["shikigami",2.12,0.18],
	"cross":["charm",2.98,0.04], "wings":["wind",0.0,-0.13], "knot":["rewind",1.8,0.34],
}
const BEATS := ["flick","return","seal"]


class Stroke:
	var node: MeshInstance3D
	var t := 0.0
	var life := 0.0
	var size := 1.0
	var p := Vector3.ZERO
	var v := Vector3.ZERO         # it goes along with whoever drew it
	var frame := Basis()
	var kind := ""


var _root: Node3D
var _mat := ShaderMaterial.new()
var meshes := {}
var _live: Array[Stroke] = []
var _pool: Array[Stroke] = []
var _guard: MeshInstance3D
var _beat := 0
var _last := -2.0
var _now := 0.0
var cap := 32
var spawned := 0


func setup(parent: Node3D, quality: float) -> void:
	_root = parent
	_mat.shader = INK
	cap = 16 if quality < 0.8 else 32
	for kind in DESIGN:
		meshes[kind] = Strokes.new().bake(kind)
	_guard = _instance()
	_inks(_guard, PALETTE.guard[0], PALETTE.guard[1])
	_guard.mesh = meshes.guard


func _instance() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = 1 << 19
	node.material_override = _mat
	node.visible = false
	_root.add_child(node)
	return node


func _inks(n: MeshInstance3D, c: Color, b: Color) -> void:
	MvDrawParam.put(n, "ink", c.srgb_to_linear())
	MvDrawParam.put(n, "foil", b.srgb_to_linear())


func _basis(axis: Vector3) -> Basis:
	var y := axis.normalized() if axis.length_squared() > 0.0001 else Y
	var x := y.cross(Vector3.FORWARD if absf(y.y) > 0.98 else Y).normalized()
	return Basis(x,y,x.cross(y))


func cast(e: Dictionary) -> void:
	var id := str(e.get("spell",""))
	if not PALETTE.has(id) or id == "guard" or e.get("failed",false):
		return
	var d: Vector3 = e.dir.normalized() if e.get("dir") is Vector3 else Y
	if id == "charm":
		var own: bool = e.get("team","player") == "player"
		if own and _now - _last > 1.05:
			_beat = 0
		var beat := _beat if own else 0
		play(BEATS[beat], e.pos + d * 0.23, d, 0.58 if beat == 2 else 0.46, 0.26 if beat == 2 else 0.22)
		if own:
			_beat = (_beat+1) % 3
			_last = _now
		return
	if id == "shikigami":
		return # the birds draw from their actual summoning point
	var big: bool = e.get("form","") == "big" or id == "kinkan"
	play("seal" if big else "flick", e.pos + d * 0.23, d, 0.9 if big else 0.42,
		0.51 if big else 0.25, id, id)


func play(kind: String, pos: Vector3, axis: Vector3, radius: float, life: float, one := "", two := "", vel := Vector3.ZERO) -> void:
	if _live.size() >= cap or not meshes.has(kind) or life <= 0.0 or radius <= 0.0:
		return
	var s: Stroke
	if _pool.is_empty():
		s = Stroke.new()
		s.node = _instance()
	else:
		s = _pool.pop_back()
	s.kind = kind
	s.life = life
	s.t = 0.0
	s.p = pos
	s.v = vel
	# Only compact the decorative impact. Fields, damage and landing
	# telegraphs keep their gameplay radii even right under the lens.
	s.size = radius
	if kind in ["quill", "water", "ice", "fire", "bolt"]:
		var eye: Camera3D = G.camera
		if is_instance_valid(eye) and eye.is_inside_tree():
			var span := pos.distance_to(eye.global_position) * tan(deg_to_rad(eye.fov * 0.5))
			var share := 0.32 if kind == "quill" else (0.61 if kind == "water" else 0.52)
			s.size = minf(radius, maxf(0.39, span * share))
	s.frame = _basis(axis)
	s.node.mesh = meshes[kind]
	var dye: Array = PALETTE[DESIGN[kind][0]]
	var first: Color = PALETTE[one][0] if PALETTE.has(one) else dye[0]
	var second: Color = PALETTE[two][0 if two != one else 1] if PALETTE.has(two) else dye[1]
	_inks(s.node,first,second)
	_pose(s)
	s.node.visible = true
	_live.append(s)
	spawned += 1


func _pose(s: Stroke) -> void:
	var t := clampf(s.t/s.life, 0.0, 1.0)
	var info: Array = DESIGN[s.kind]
	var rev := s.kind == "rewind"
	var travel: float = 1.0 - pow(1.0 - t, 2.15)
	var size: float = 0.2 + 0.8 * (1.0 - pow(1.0 - t, 4.0))
	var lift := float(info[2]) * t
	var vertical := 1.0
	match s.kind:
		"rewind":
			size = 1.1 - 1.04 * t * t
		"fire", "inferno":
			# Pressure runs out across the ground before the flame lifts.
			# Keep the middle open for the enemy's recovery animation.
			size = 0.21 + 0.86 * (1.0 - pow(1.0 - t, 3.4))
			vertical = (0.16 + 0.77 * smoothstep(0.025, 0.64, t)) / size
			lift = 0.024 * t + 0.26 * t * t * t
		"wind":
			size = 0.17 + 0.93 * travel
			lift = float(info[2]) * travel
		"rain":
			size = 1.0
			lift = 0.27 - 0.81 * t * t
		"water":
			# The rim keeps spreading as the sheet rises and collapses.
			size = 0.19 + 0.93 * (1.0 - pow(1.0 - t, 2.05))
			vertical = maxf(0.04, 1.08 - 4.65 * (t - 0.32) * (t - 0.32)) / size
		"bolt", "quill":
			size = 0.48 + 0.61 * travel
	var turn := float(info[1]) * lerpf(t, travel, 0.52)
	var b := s.frame * Basis(Y,turn) * size * s.size
	b.y *= vertical
	s.node.transform = Transform3D(b, s.p + s.frame.y * lift * s.size)
	var alpha := (1.0 - smoothstep(0.36, 1.0, t)) * (0.92 if s.size < 7.0 else 0.8)
	if s.kind == "water":
		alpha *= 1.0 - smoothstep(0.47, 0.83, t)
	elif s.kind == "fire" or s.kind == "inferno":
		alpha *= 1.0 - smoothstep(0.39, 0.9, t)
	elif s.kind == "quill":
		alpha *= 1.0 - smoothstep(0.14, 0.87, t)
	MvDrawParam.put(s.node, "beat",Vector4(t,alpha,1 if rev else 0,0))


func update(now: float, dt: float, arts) -> void:
	_now = now
	for i in range(_live.size()-1,-1,-1):
		var s := _live[i]
		s.t += dt
		s.p += s.v * dt
		if s.t >= s.life:
			s.node.visible = false
			_live.remove_at(i)
			_pool.append(s)
		else:
			_pose(s)
	# The guard is tied to the blocking plane, including its perfect-guard
	# window. Dropping it, dying or cancelling cannot leave an active shield.
	var held: bool = arts != null and arts.guard != null and arts.guard.alive
	if held:
		var t: float = arts.guard.t
		var pulse := 1.0 - smoothstep(arts.PERFECT - 0.06,arts.PERFECT,t)
		var size := (0.52 + 0.43 * smoothstep(0,0.105,t)) * (1.0 + 0.11 * pulse)
		_guard.transform = Transform3D(_basis(arts._fwd()) * Basis(Y, t*0.41) * size, arts._guard_center())
		MvDrawParam.put(_guard, "beat",Vector4(t * 1.84,0.58 + 0.39 * pulse,0,1))
	_guard.visible = held


func count() -> int:
	return _live.size() + int(_guard.visible)


func clear() -> void:
	for s in _live:
		s.node.visible = false
		_pool.append(s)
	_guard.visible = false
	_live.clear()
	_beat = 0
	_last = -2.0
