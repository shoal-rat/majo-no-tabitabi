extends Node3D
const Projector := preload("res://systems/fx/ground_projector.gd")
## Stand-in burns and craters for the rewind while the magic system (branch r2-magic) is not merged. Same lists and
## calls as G.sys("magic"): `burns` [{x, z, r, s}], `unburn(x, z, r, level)`, `scars()` [[x, z, r, depth]],
## `uncarve(x, z, r, k)`. Visual only: a scorch decal with small flames, a crater's thrown-up rim and dark floor (the
## world has no terrain deform yet). Tests and the craft captures use burn() / crater(); the game gets these from
## magic, and the rewind reads magic first (rewind.gd _src()).

var C
var burns: Array = []     # {x, z, r, s, s0, node, decal, light, flame}
var _scars: Array = []    # [x, z, r, depth, depth0, node]
var _flames: CraftSprites
static var _scorch_tex: ImageTexture


func _init(c) -> void:
	C = c
	name = "craft_stand_in"


func _ready() -> void:
	_flames = CraftSprites.new(160, "res://systems/craft/flame.gdshader", "stand_in_flames")
	add_child(_flames)


static func _scorch() -> ImageTexture:
	if _scorch_tex:
		return _scorch_tex
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.045
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var dx := (x - 63.5) / 63.5
			var dy := (y - 63.5) / 63.5
			var r := sqrt(dx * dx + dy * dy) + n.get_noise_2d(x, y) * 0.35
			var a := clampf(1.0 - smoothstep(0.55, 1.0, r), 0.0, 1.0)
			var ember := clampf(1.0 - r * 2.2, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.05 + ember * 0.06, 0.04 + ember * 0.03, 0.035, a * 0.92))
	_scorch_tex = ImageTexture.create_from_image(img)
	return _scorch_tex


func _ground(x: float, z: float) -> float:
	var W = G.sys("world")
	return W.height_at(x, z) if W else 0.0


## A scorch of radius r, strength s (0..1), burning for `flame` seconds.
func burn(pos: Vector3, r: float, s := 1.0, flame := 60.0) -> Dictionary:
	var y := _ground(pos.x, pos.z)
	var d: Node3D = Projector.new() if Projector.needed() else Decal.new()
	d.texture_albedo = _scorch()
	d.size = Vector3(r * 2.2, 3.0, r * 2.2)
	if d is Decal:
		d.upper_fade = 0.3
		d.lower_fade = 0.3
	add_child(d)
	d.global_position = Vector3(pos.x, y, pos.z)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.25)
	l.omni_range = r * 2.5 + 2.0
	l.light_energy = 1.6 * s
	l.shadow_enabled = false
	add_child(l)
	l.global_position = Vector3(pos.x, y + 0.8, pos.z)
	var b := {"x": pos.x, "z": pos.z, "r": r, "s": s, "s0": s, "decal": d, "light": l, "flame": flame,
		"pts": _flame_points(pos.x, pos.z, r)}
	burns.append(b)
	G.emit("terrain:scorch", {"x": pos.x, "z": pos.z, "r": r, "s": s, "kind": "burn"})
	return b


func _flame_points(x: float, z: float, r: float) -> Array:
	var out := []
	var n := clampi(roundi(r * 8.0), 8, 40)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2(x, z))
	for i in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r * 0.8
		var px := x + cos(a) * d
		var pz := z + sin(a) * d
		out.append(Vector4(px, _ground(px, pz), pz, rng.randf_range(1.0, 2.3)))
	return out


## Scorch within r of (x, z) down to `level` (0 = gone).
func unburn(x: float, z: float, r: float, level: float) -> void:
	for i in range(burns.size() - 1, -1, -1):
		var b: Dictionary = burns[i]
		if Vector2(float(b.x) - x, float(b.z) - z).length() > r + float(b.r) * 0.5:
			continue
		b.s = minf(float(b.s), level)
		b.flame = 0.0 if level < float(b.s0) else b.flame
		var k: float = float(b.s) / maxf(0.01, float(b.s0))
		b.decal.modulate = Color(1, 1, 1, k)
		(b.light as OmniLight3D).light_energy = 0.0
		if level <= 0.01:
			b.decal.queue_free()
			b.light.queue_free()
			burns.remove_at(i)


## A crater of radius r and depth (stand-in: a ring of thrown-up earth and a dark floor).
func crater(pos: Vector3, r: float, depth: float) -> Array:
	var y := _ground(pos.x, pos.z)
	var n := Node3D.new()
	n.name = "stand_in_crater"
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r * 0.7
	tm.outer_radius = r * 1.25
	tm.rings = 32
	tm.ring_segments = 8
	rim.mesh = tm
	rim.material_override = CraftModels.mat(Color("6e5038"), "earth")
	rim.scale = Vector3(1, minf(1.0, depth * 0.9), 1)
	rim.position.y = -0.05
	n.add_child(rim)
	var floor_d: Node3D = Projector.new() if Projector.needed() else Decal.new()
	floor_d.texture_albedo = _scorch()
	floor_d.size = Vector3(r * 1.7, 3.0, r * 1.7)
	floor_d.modulate = Color(0.75, 0.62, 0.5, 1.0)
	n.add_child(floor_d)
	add_child(n)
	n.global_position = Vector3(pos.x, y, pos.z)
	var s := [pos.x, pos.z, r, depth, depth, n]
	_scars.append(s)
	return s


## [[x, z, r, depth]] (the extra fields are the stand-in's own).
func scars() -> Array:
	return _scars


## The crater within r of (x, z) to k of its dug depth (1 = as dug, 0 = gone).
func uncarve(x: float, z: float, r: float, k: float) -> void:
	for i in range(_scars.size() - 1, -1, -1):
		var s: Array = _scars[i]
		if Vector2(float(s[0]) - x, float(s[1]) - z).length() > r:
			continue
		s[3] = float(s[4]) * k
		var n: Node3D = s[5]
		if k <= 0.01:
			n.queue_free()
			_scars.remove_at(i)
			continue
		n.scale = Vector3(1, maxf(0.05, k), 1)
		for c in n.get_children():
			if c is Decal or c is Projector:
				c.modulate.a = k


func _process(dt: float) -> void:
	_flames.begin()
	for b in burns:
		if float(b.flame) <= 0.0:
			continue
		b.flame = float(b.flame) - dt
		var k: float = clampf(float(b.flame) / 1.5, 0.0, 1.0) * float(b.s)
		for p in b.pts:
			var h: float = p.w * (0.75 + 0.35 * k)
			_flames.add(Vector3(p.x, p.y + h * 0.45, p.z), h * 0.62, Color(1, 1, 1, k), h)
		(b.light as OmniLight3D).light_energy = 1.6 * k * (0.85 + 0.15 * sin(C.time * 13.0 + float(b.x)))
	_flames.finish()


func clear() -> void:
	unburn(0, 0, INF, 0.0)
	for s in _scars.duplicate():
		uncarve(s[0], s[1], 0.1, 0.0)
