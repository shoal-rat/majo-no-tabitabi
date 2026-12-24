extends "res://systems/regions/wayside.gd"
## A cord beside the way (docs/systems/wilds.md, "Chains"): somebody has hung a cord between two posts, one knot in it for
## each thing that has to happen here. A knot begins to glow when its thing holds; what comes at the wrong time lets the
## last one go out again. When all of them glow, a box rises, and what she has done stays as it is.
## The rule is systems/wilds/chain_rules.gd, the box and the save are systems/wilds/puzzles.gd (kind "chain"), its rows
## data/wilds_extra.json. A script in places/ builds the things, tells with hear(on, at) what happened to them, and
## overrides settle_in() (how it all stands once it is solved), begun(), lost(i) and finale().
## Texts: chains.<script without chain_>.{meet, hint.0 …, solved, after}.

const Rules := preload("res://systems/wilds/chain_rules.gd")
const Cords := preload("res://systems/knots/cords.gd")
const Props := preload("res://systems/wilds/props.gd")
const SIGNS := ["heron", "thin_ice", "echo", "goose", "stitch"]      # the shapes of its knots, one after the other
const TINTS := [Color("d9683f"), Color("4f8fc4"), Color("d8a23c"), Color("7ba05a"), Color("a86fb0")]
const SPAN := 1.7                                                   # m between its posts
const GLOW := 0.55                                                  # s until a knot glows

var chain: Rules.Chain
var rec                          # its record in wilds.puzzles
var cord_at := Vector3.ZERO      # between the posts, on the ground
var cord_yaw := 0.0              # the way they look
var solved := false
var hung := 0                    # knots on its cord
var _hearts: Array = []          # what glows in each knot
var _heat := PackedFloat32Array()
var _told_slip := false
var _end := -1.0                 # s until the box rises, once all of them glow


func adopt(regions, r: Dictionary) -> void:
	super(regions, r)
	tongue = str(r.script).trim_prefix("chain_")


func say(what: String, args := {}, seconds := 5.2) -> void:
	var ui = G.sys("ui")
	if ui:
		ui.toast(G.t("chains.%s.%s" % [tongue, what], args), {"dur": seconds})


## Where its cord hangs: row.cord = [x, z, yaw], metres from its middle, turned with it.
func plant() -> void:
	super()
	var c: Array = row.get("cord", [0.0, 5.0, 0.0])
	cord_at = spot_at(float(c[0]), float(c[1]))
	cord_yaw = float(row.get("yaw", 0.0)) + float(c[2])


## A point of its own plan (x, z in metres, turned by row.yaw), on the ground.
func spot_at(x: float, z: float, up := 0.0) -> Vector3:
	var b := Basis(U_, float(row.get("yaw", 0.0))) * Vector3(x, 0, z)
	return on_ground(foot.x + b.x, foot.z + b.z, up)


## The posts, the cord and its knots, for near().
func hang(n: int) -> void:
	hung = n
	var k = part("cord", {"to": 120.0})
	var b := Basis(U_, cord_yaw)
	var wood := F.DRIFT.darkened(0.12)
	var ends := []
	for s in [-1.0, 1.0]:
		var p := on_ground(cord_at.x + b.x.x * s * SPAN * 0.5, cord_at.z + b.x.z * s * SPAN * 0.5)
		var top: Vector3 = p + U_ * (1.62 + 0.07 * s) + b.x * s * 0.05
		k.limb(p - U_ * 0.3, p.lerp(top, 0.5) + b.z * 0.03 * s, top, 0.062, 0.045, 7, wood)
		k.bead(top + U_ * 0.02, 0.058, 0.05, wood.lightened(0.18))
		solid_cylinder(p - U_ * 0.2, 0.08, 1.8)
		for q in 3:
			k.hoop(top - U_ * (0.10 + 0.035 * q), 0.056, 0.012, F.ROPE_PALE, b, 9, 0)
		ends.append(top - U_ * 0.13)
	var line := PackedVector3Array()
	for q in 13:
		line.append(_on_cord(ends, q / 12.0))
	k.cord(line, 0.019, k.ROPE, 0, 5)
	for i in n:
		var at: Vector3 = _knot_at(ends, i, n)
		k.cord(PackedVector3Array([_on_cord(ends, (i + 1.0) / (n + 1.0)), at + U_ * 0.13]), 0.010, k.ROPE, 0, 4)
		Cords.into(k, SIGNS[i % SIGNS.size()], Transform3D(b, at), 0.135, TINTS[i % TINTS.size()])


static func _on_cord(ends: Array, t: float) -> Vector3:
	return (ends[0] as Vector3).lerp(ends[1], t) - U_ * 0.17 * (1.0 - pow(2.0 * t - 1.0, 2.0))


static func _knot_at(ends: Array, i: int, n: int) -> Vector3:
	return _on_cord(ends, (i + 1.0) / (n + 1.0)) - U_ * 0.27


func wake() -> void:
	var W_ = G.sys("wilds")
	rec = W_.puzzles.get_p(id) if W_ else null
	chain = Rules.Chain.new(rec.def.steps if rec else [])
	var b := Basis(U_, cord_yaw)
	var ends := []
	for s in [-1.0, 1.0]:
		ends.append(on_ground(cord_at.x + b.x.x * s * SPAN * 0.5, cord_at.z + b.x.z * s * SPAN * 0.5) + U_ * (1.49 + 0.07 * s) + b.x * s * 0.05)
	_hearts.clear()
	_heat.resize(chain.steps.size())
	_heat.fill(0.0)
	for i in chain.steps.size():
		var m := MeshInstance3D.new()
		m.mesh = orb(0.062, 0.124, 10, 5)
		m.material_override = Props.glow(TINTS[i % TINTS.size()].lightened(0.35), 0.0)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = 120.0
		near_root.add_child(m)
		m.global_position = _knot_at(ends, i, chain.steps.size())
		m.visible = false
		_hearts.append(m)
	hotspot(cord_at + U_ * 0.8, 2.3, "chains.look", look)
	_bare(true)
	begun()


## What the cord says: which knot is next, or, when all is done, what has become of it.
func look() -> void:
	sound("cloth_rustle", cord_at, 0.4)
	say("after" if solved else "hint.%d" % chain.i, {}, 7.0)


func begin() -> void:
	super()
	var W_ = G.sys("wilds")
	solved = W_ != null and W_.wstate().puzzles.has(id)
	_end = -1.0
	if chain == null or not awake:
		return
	chain.i = chain.steps.size() if solved else 0
	for i in _heat.size():
		_heat[i] = 1.0 if solved else 0.0
		_show_heart(i)
	settle_in()


## row.bare = [[x, z, r], …] of its plan: ground that feet have trodden bare. Her fire does not run off through the meadow there.
func _bare(on: bool) -> void:
	var i := 0
	for c: Array in row.get("bare", []):
		var p := spot_at(float(c[0]), float(c[1]))
		W.set_grass_zone("%s_%d" % [id, i], {"kind": "paved", "x": p.x, "z": p.z, "r": float(c[2]), "stop": float(c[3]), "band": [-0.9, 1.4], "inside": 0.2} if on else null)
		i += 1


# ---- to override -----------------------------------------------------------------------------------------------------
func begun() -> void: pass                # wake(): reactors, hotspots, moving things
func settle_in() -> void: pass            # as the save has it: solved or not
func lost(_i: int) -> void: pass          # knot i has gone out again
func finale() -> void: pass               # all of them glow: what stays


# ---- what happens ----------------------------------------------------------------------------------------------------

## Something happened at one of its marks. True when it was the next thing.
func hear(on: String, at := 0) -> bool:
	if solved or chain == null or _end >= 0.0 or G.mode != "play":
		return false
	var said := chain.hear(on, at)
	if said > 0:
		sound("bell_small", cord_at, 0.9, 0.84 + 0.14 * chain.i)
		if chain.done():
			_end = 1.1
	elif said < 0:
		_slip()
	return said > 0


func _slip() -> void:
	sound("cloth_rustle", cord_at, 0.8, 0.7)
	sound("bell_small", cord_at, 0.5, 0.5)
	lost(chain.i)
	if not _told_slip:
		_told_slip = true
		var ui = G.sys("ui")
		if ui:
			ui.toast(G.t("chains.slip"), {"dur": 4.4})


func _show_heart(i: int) -> void:
	var m: MeshInstance3D = _hearts[i]
	m.visible = _heat[i] > 0.01
	Props.set_glow(m.material_override, 1.7 * _heat[i])
	m.scale = Vector3.ONE * (0.4 + 0.6 * _heat[i])


func tick(dt: float, her: Vector3) -> void:
	super(dt, her)
	if chain == null:
		return
	if not solved and _end < 0.0 and chain.tick(dt) < 0:
		_slip()
	for i in _heat.size():
		var want := 1.0 if i < chain.i else 0.0
		if _heat[i] != want:
			_heat[i] = move_toward(_heat[i], want, dt / GLOW)
			_show_heart(i)
	if _end >= 0.0:
		_end -= dt
		if _end < 0.0:
			solved = true
			finale()
			var W_ = G.sys("wilds")
			if rec:
				W_.puzzles._solve(rec)


func _burst(what: String, at: Vector3, o := {}) -> void:
	var fx = G.sys("fx")
	if fx:
		fx.burst(what, at, o)


func _ring(at: Vector3, col: Color, r := 1.4, dur := 0.6) -> void:
	var fx = G.sys("fx")
	if fx:
		fx.ring(at, {"color": col, "radius": r, "dur": dur})


## Something of the element system that stands here. Freed with the place.
func reactor(o: Dictionary):
	var E = G.sys("elements")
	if E == null:
		return null
	o["owner"] = self
	_reactors.append(E.register(o))
	return _reactors[-1]


var _reactors: Array = []


func sleep() -> void:
	var E = G.sys("elements")
	for r in _reactors:
		if E:
			E.unregister(r)
	_reactors.clear()
	_hearts.clear()
	_bare(false)
	chain = null
