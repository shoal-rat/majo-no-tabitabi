extends Node
## systems/physics — real motion for the loose things of the world, on the project's Jolt Physics (60 Hz).
##
## The engine was always Jolt; what was missing is what moved on it. This system holds the shared pieces:
##   - the debris pool (systems/physics/debris.gd): every stone, clod, sod, splinter and ice chip a blast, a felled
##     trunk, a broken crate or a crumbling pillar throws is a Jolt rigid body with mass, friction, restitution,
##     damping and continuous collision; it tumbles, bounces, rolls, settles, sleeps, lies a few seconds and sinks
##     away; in water it floats or sinks by its density (buoyancy + drag). Capped per quality tier
##     (data/quality.json debris_bodies: low 12, med 28, high 48, ultra 64).
##   - blast impulses with torque (`impulse`): a push lands on the side of a body that faces the blast, above its
##     centre of mass, so crates and barrels topple and spin instead of sliding.
##   - foe mass for knockback (`foe_mass`, `knock_dv`): a blow is an impulse; light foes fly, heavy ones budge.
##
## API: chunks(at, basis, n, o) · throw_earth(at, n, o) · rocks(at, n, size, o) · splinters(at, n, r, col) ·
##      impulse(body, J, from) · foe_mass(radius, height) · knock_dv(kb, radius, height) · near_camera(at) ·
##      stats() · clear()
## Everything copes with a missing world (headless tests boot the whole game; the pool just stays empty).

const Debris := preload("res://systems/physics/debris.gd")
const NEAR := 70.0             # m from the camera: closer blasts throw bodies, farther ones keep the sprite chunks
const SPRITE_G := 18.0         # fx chunks' sprite gravity (specs.gd "chunks" g): launch speeds are rescaled from it

var debris
var cap := 48
var step_ms := 0.0             # this system's own script time per physics tick (smoothed), ms
var _ok := false
var _water: Callable
var _feel: Callable
var _cam_pos := Vector3.ZERO


func setup() -> void:
	var qd: Dictionary = G.quality if G.quality is Dictionary else {}
	cap = int(qd.get("debris_bodies", 48))
	if G.params.has("debris-cap"):
		cap = int(G.params["debris-cap"])
	var parent: Node3D = G.world_root if G.world_root is Node3D else null
	var w3d: World3D = parent.get_world_3d() if parent and parent.is_inside_tree() else get_viewport().find_world_3d()
	debris = Debris.new()
	debris.setup(parent if parent else _own_root(), cap, w3d.space if w3d else RID())
	_water = _water_at
	_feel = _on_feel
	_ok = true


func _own_root() -> Node3D:
	var n := Node3D.new()
	add_child(n)
	return n


func _exit_tree() -> void:
	if debris:
		debris.free_all()


func _physics_process(dt: float) -> void:
	if not _ok:
		return
	var t0 := Time.get_ticks_usec()
	var cam: Camera3D = G.camera
	if cam and cam.is_inside_tree():
		_cam_pos = cam.global_position
	debris.step(dt, _water, _feel, _cam_pos)
	step_ms = lerpf(step_ms, float(Time.get_ticks_usec() - t0) / 1000.0, 0.1)


func _process(_dt: float) -> void:
	if _ok:
		debris.draw(Engine.get_physics_interpolation_fraction())


func _water_at(x: float, z: float) -> float:
	var W = G.sys("world")
	return W.water_level_at(x, z) if W and W.has_method("water_level_at") else -INF


func _on_feel(kind: String, pos: Vector3, k: float) -> void:
	if kind == "splash":
		var wa = G.sys("water")
		if wa and wa.has_method("spray"):
			wa.spray(pos, clampf(k / 6.0, 0.12, 0.7))
		return
	var au = G.sys("audio")
	if au == null or not au.has_method("sfx"):
		return
	var nm := "hit_wood" if kind == "wood" else ("thud" if kind == "earth" or kind == "sod" else "hit_stone")
	if au.has_method("has") and not au.has(nm):
		return
	au.sfx(nm, {"pos": pos, "vol": clampf(k * 0.03, 0.04, 0.3), "pitch": randf_range(1.1, 1.5)})


func _gy(x: float, z: float, y: float) -> float:
	var W = G.sys("world")
	return W.height_at(x, z) if W and W.has_method("height_at") else y - 10.0


## Is a blast at `at` close enough to the camera to throw bodies? (Far ones keep the sprite chunks: cheaper, and as
## small on screen.)
func near_camera(at: Vector3) -> bool:
	return _ok and cap > 0 and at.distance_squared_to(_cam_pos if G.camera else at) < NEAR * NEAR


static func lin(c) -> Color:
	if c is Color:
		return (c as Color).srgb_to_linear()
	return Color.hex((int(c) << 8) | 0xff).srgb_to_linear()


## The fx "chunks" layer as bodies (systems/fx burst step "p chunks"): n pieces from `at`, launched inside the spec's
## cone around basis.y, with the sprite's size and speed ranges. Speeds are rescaled so a piece reaches the height the
## sprite reached under its own scaled gravity (the shader scales gravity with the burst; real gravity does not).
## o: {size: [a, b] m (sprite size at scale 1), speed: [a, b], cone: deg, col, col2 (hex), scale}
func chunks(at: Vector3, basis: Basis, n: int, o := {}) -> int:
	if not _ok or n <= 0:
		return 0
	var rng: RandomNumberGenerator = debris.rng()
	var sc := maxf(0.05, basis.get_scale().x)
	var up := basis.orthonormalized().y
	var cone := deg_to_rad(float(o.get("cone", 57.0)))
	var sz: Array = o.get("size", [0.1, 0.28])
	var sp: Array = o.get("speed", [4.0, 10.0])
	var vk := sqrt(sc * Debris.GRAVITY / SPRITE_G)
	var c1 := lin(o.get("col", 0x8a8791))
	var c2 := lin(o.get("col2", 0x7a6a5c))
	var mat := str(o.get("mat", "stone"))
	var gy := _gy(at.x, at.z, at.y)
	var made := 0
	for i in n:
		var r := rng.randf_range(float(sz[0]), float(sz[1])) * sc * 0.36
		var d := _in_cone(up, cone, rng)
		var v := d * rng.randf_range(float(sp[0]), float(sp[1])) * vk
		var p := at + Vector3(rng.randf() - 0.5, rng.randf() * 0.5, rng.randf() - 0.5) * (0.3 * sc + r)
		p.y = maxf(p.y, gy + r * 1.2 + 0.05)
		var w := Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * rng.randf_range(8.0, 24.0)
		var col := c1.lerp(c2, rng.randf())
		var m := mat
		if mat == "stone" and rng.randf() < 0.3:
			m = "slate"
		if debris.spawn(p, v, w, r, m, col):
			made += 1
	return made


## A direction inside a cone of half-angle `cone` around `axis` (uniform over the cap, as the sprite shader).
static func _in_cone(axis: Vector3, cone: float, rng: RandomNumberGenerator) -> Vector3:
	var ct := lerpf(1.0, cos(cone), rng.randf())
	var st := sqrt(maxf(0.0, 1.0 - ct * ct))
	var ph := rng.randf() * TAU
	var t := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.FORWARD).normalized()
	var b := axis.cross(t)
	return (axis * ct + t * (st * cos(ph)) + b * (st * sin(ph))).normalized()


## Earth thrown out of a blast (web destruction.js throwEarth): n pieces; a share are stones (grey, hard, bouncing), a
## share sods (grass on top: green clods), the rest soil clods; launched outward (speed) and up (up), from a disc of
## radius spread. o: {speed, up, stones, sods, size, spread, soil: Array[Color], sod: Color, stone: Array[Color]}
func throw_earth(at: Vector3, n: int, o := {}) -> int:
	if not _ok or n <= 0:
		return 0
	var rng: RandomNumberGenerator = debris.rng()
	var speed := float(o.get("speed", 7.0))
	var upv := float(o.get("up", 7.0))
	var stones := float(o.get("stones", 0.25))
	var sods := float(o.get("sods", 0.25))
	var size := float(o.get("size", 1.0))
	var spread := float(o.get("spread", 1.0))
	var soil: Array = o.get("soil", [Color(0.43, 0.31, 0.22)])
	var sod: Color = o.get("sod", Color(0.37, 0.54, 0.23))
	var stone: Array = o.get("stone", [Color(0.6, 0.6, 0.64)])
	var made := 0
	for i in n:
		var a := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * spread
		var p := at + Vector3(cos(a) * rr, 0.0, sin(a) * rr)
		var r := rng.randf_range(0.07, 0.16) * size
		p.y = maxf(p.y, _gy(p.x, p.z, p.y) + r * 1.3 + 0.05)
		var out := rng.randf_range(0.45, 1.0) * speed
		var v := Vector3(cos(a) * out, rng.randf_range(0.55, 1.0) * upv, sin(a) * out)
		var w := Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * rng.randf_range(6.0, 16.0)
		var u := rng.randf()
		var ok := false
		if u < stones:
			ok = debris.spawn(p, v, w, r * 0.8, "stone", lin(stone[rng.randi() % stone.size()]))
		elif u < stones + sods:
			ok = debris.spawn(p, v, w, r * 1.1, "sod", lin(sod))
		else:
			ok = debris.spawn(p, v, w, r, "earth", lin(soil[rng.randi() % soil.size()]))
		if ok:
			made += 1
	return made


## Rock pieces (a crumbling pillar, a meteor's rim): n pieces of radius ~size, thrown up and out from a 2 m disc.
## o: {color, mat}
func rocks(at: Vector3, n: int, size: float, o := {}) -> int:
	if not _ok or n <= 0:
		return 0
	var rng: RandomNumberGenerator = debris.rng()
	var col := lin(o.get("color", Color(0.55, 0.53, 0.5)))
	var mat := str(o.get("mat", "stone"))
	var made := 0
	for i in n:
		var r := size * rng.randf_range(0.6, 1.3) * 0.5
		var p := at + Vector3((rng.randf() - 0.5) * 2.0, rng.randf(), (rng.randf() - 0.5) * 2.0)
		p.y = maxf(p.y, _gy(p.x, p.z, p.y) + r * 1.2 + 0.05)
		var v := Vector3((rng.randf() - 0.5) * 8.0, 4.0 + rng.randf() * 6.0, (rng.randf() - 0.5) * 8.0)
		var w := Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * 8.0
		if debris.spawn(p, v, w, r, mat, col.lerp(Color.BLACK, rng.randf() * 0.2)):
			made += 1
	return made


## Splinters of a broken part (craft): n pieces sized by the part's radius r, in its colour; wood unless stone.
func splinters(at: Vector3, n: int, r: float, col: Color, mat := "wood") -> int:
	if not _ok or n <= 0:
		return 0
	var rng: RandomNumberGenerator = debris.rng()
	var c := lin(col)
	var made := 0
	for i in n:
		var a := rng.randf() * TAU
		var p := at + Vector3(cos(a), rng.randf() * 0.6, sin(a)) * r * 0.5
		var pr := clampf(r * 0.35, 0.08, 0.3) * rng.randf_range(0.6, 1.2)
		p.y = maxf(p.y, _gy(p.x, p.z, p.y) + pr * 0.5 + 0.05)
		var v := Vector3(cos(a) * rng.randf_range(1.5, 4.0), rng.randf_range(2.0, 5.0), sin(a) * rng.randf_range(1.5, 4.0))
		var w := Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * rng.randf_range(6.0, 18.0)
		if debris.spawn(p, v, w, pr, mat, c.lerp(Color.BLACK, rng.randf() * 0.25)):
			made += 1
	return made


## A blast's push on a rigid body as a real impulse: J (N·s) lands on the face of the body toward `from`, a little
## above its centre of mass, so the push also turns it (a crate tips over, a barrel spins away) instead of sliding.
static func impulse(b: RigidBody3D, J: Vector3, from: Vector3) -> void:
	if b == null or not is_instance_valid(b) or b.freeze:
		return
	var com := b.global_transform * (b.center_of_mass if b.center_of_mass_mode == RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM else Vector3.ZERO)
	var r := 0.5
	var half = b.get("half")
	if half is Vector3:
		r = maxf(0.15, minf((half as Vector3).length(), 2.0))
	var to := from - com
	to.y = 0.0
	var side := to.normalized() * (r * 0.5) if to.length_squared() > 1e-6 else Vector3.ZERO
	var off := com - b.global_position + side + Vector3(0, r * 0.35, 0)
	b.sleeping = false
	b.apply_impulse(J, off)


## A blast's push on the loose debris: pieces within r get dv (m/s) × falloff, outward (or along dir inside a cone of
## cos ca), lifted by up, and a tumble. Same falloff as elements.push.
func blast(pos: Vector3, r: float, dv: float, up := 0.5, dir := Vector3.ZERO, ca := -1.0) -> int:
	if not _ok or debris.live_n <= 0 or not (dv > 0.0):
		return 0
	var n := 0
	var rng: RandomNumberGenerator = debris.rng()
	for p: Debris.Piece in debris.pieces:
		if not p.live or p.sink >= 0.0:
			continue
		var d: Vector3 = p.cur.origin - pos
		var l := d.length()
		if l >= r:
			continue
		if dir != Vector3.ZERO and l > 1.5 and d.dot(dir) / maxf(l, 1e-3) < ca:
			continue
		var k := 1.0 - l / r
		var o := (dir if dir != Vector3.ZERO else (d / l if l > 1e-3 else Vector3.UP)) + Vector3(0, up, 0)
		var J: Vector3 = o.normalized() * dv * k * p.mass
		var off := Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * p.r
		PhysicsServer3D.body_set_state(p.rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)
		PhysicsServer3D.body_apply_impulse(p.rid, J, off)
		p.rest = 0.0
		n += 1
	return n


## A foe's mass from its size, in the craft parts' units (water 100 per m³, systems/craft MASS_SCALE): a standing
## cylinder of its radius and height, 60 % filled.
static func foe_mass(radius: float, height: float) -> float:
	return clampf(100.0 * PI * radius * radius * height * 0.6, 2.0, 4000.0)


## The speed a knockback of kb m/s gives this foe. The numbers were tuned on mid-sized foes (a wolf: radius .55,
## height 1, REF); a blow is the same impulse, so the speed goes as REF mass / its mass, within .6 × … 1.4 × (a paper
## sprite flies farther, a bear budges less, and neither leaves the fight).
static func knock_dv(kb: float, radius: float, height: float) -> float:
	return kb * clampf(foe_mass(0.55, 1.0) / foe_mass(radius, height), 0.6, 1.4)


func stats() -> Dictionary:
	var d: Dictionary = debris.counts() if debris else {"bodies": 0, "live": 0, "sleeping": 0, "resting": 0, "cap": cap}
	if debris:
		d.merge(debris.stats)
	d["step_ms"] = step_ms
	d["physics_ms"] = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	d["active_bodies"] = Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)
	return d


func clear() -> void:
	if debris:
		debris.clear()
