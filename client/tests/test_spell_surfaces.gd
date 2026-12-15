extends RefCounted
## Physical columns outside town and below a measured roof. Follow the
## real input and body tick so a visual-only teleport can't pass.
const Surface := preload("res://systems/spells/rising_surface.gd")
const Terraces := preload("res://systems/spells/terraces.gd")
const CAST := {"caster":"player", "team":"player", "power":1.0}

var _t
var _g
var _p
var _s
var _i
var _ground := Vector3.ZERO


func _ticks(n: int) -> void:
	for i in n:
		await _t.physics_frame


func _place() -> void:
	_s.clear()
	_i.sim_release_all()
	await _ticks(2)
	# Earth magic may have heaved this terrain in the preceding case.
	_ground.y = _g.sys("world").height_at(_ground.x, _ground.z)
	_p.teleport(_ground)
	_p.set_state("ground")
	await _ticks(15)


func run(t) -> void:
	_geometry(t, Terraces.column(), Terraces.column(), "basalt")
	_geometry(t, Terraces.shelf(), Terraces.shelf(), "ice")
	await t.boot()
	_t = t
	_g = t.root.get_node("G")
	_p = _g.sys("player")
	_s = _g.sys("spells")
	_i = _g.sys("input")
	var field = _g.sys("world")
	var saved: Vector3 = _p.pos
	_ground = Vector3(-455.0,field.height_at(-455.0,150.0),150.0)
	_g.mode = "play"
	await _place()
	for n in 180:
		if field.ground_ready(_ground.x,_ground.z):
			break
		await _ticks(1)
	await _place()
	t.ok(_p.grounded and absf(_p.pos.y - _ground.y) < 0.1, "at the meadow test site")
	var high := 0.0
	var prev := 0.0
	var worst := 0.0
	var airborne := 0
	var pl: Dictionary = _s.entities.spawn_pillar(_ground, CAST).pillar
	for n in 36:
		await _ticks(1)
		var dy: float = _s.entities.pillar_top(pl) - _ground.y
		var gap: float = _p.pos.y - _ground.y - dy
		worst = maxf(worst, absf(gap))
		if not _p.grounded:
			airborne += 1
		t.ok(dy >= prev - 0.0001 and dy <= 6.001, "no lift recoil below planted feet")
		high = maxf(high,dy-prev)
		prev = dy
	print("[support] rise %.3f, foot error %.4f, max step %.3f, unsupported %d" % [prev,worst,high,airborne])
	t.ok(absf(prev - 6.0) < 0.003, "full height outside")
	t.ok(high < 0.36 and worst < 0.035 and airborne == 0, "bounded step, no loss of floor")
	_i.sim_down("jump")
	await _ticks(5)
	t.ok(_p.vel.y > 0.1 and _p.pos.y > _ground.y + 6.15, "jump immediately on the new floor")
	_i.sim_up("jump")
	await _ticks(66)
	t.ok(_p.grounded, "landed back on the column")
	_s.entities.crumble(pl)
	await _ticks(6)
	t.ok(absf(_p.pos.y - _s.entities.pillar_top(pl)) < 0.10, "fracture stays solid until the stone sinks")
	await _ticks(80)
	t.ok(_p.grounded and absf(_p.pos.y - field.height_at(_ground.x,_ground.z)) < 0.1, "a crumbled column leaves no invisible floor")
	await _place()
	await _roof(4.5)
	await _place()
	await _roof(2.42)
	await _place()
	await _thaw()
	await _place()
	await _edge()
	_s.clear()
	_i.sim_release_all()
	await _ticks(3)
	t.ok(not _s.entities._carrier.is_physics_processing(), "the extra physics pass sleeps with no supports")
	_p.teleport(saved)
	await _ticks(6)


func _roof(clearance: float) -> void:
	var roof := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(7.5, 0.3, 7.5)
	shape.shape = box
	roof.position = _ground + Vector3.UP * (clearance + 0.15)
	roof.add_child(shape)
	_g.world_root.add_child(roof)
	await _ticks(4)
	var pl: Dictionary = _s.entities.spawn_pillar(_ground, CAST).pillar
	await _ticks(35)
	var h: float = _p.pos.y - _ground.y
	_t.ok(absf(h - (clearance - Surface.HEADROOM)) < 0.026, "hat clearance under a low roof (%.3f)" % h)
	_t.ok(_p.grounded and absf(_p.pos.y - _s.entities.pillar_top(pl)) < 0.028, "rider stays below the roof")
	_t.ok(absf(_g.sys("world").height_at(_ground.x,_ground.z) - _ground.y) < 0.025,
		"an overhead limit also suppresses the delayed terrain heave")
	roof.queue_free()
	await _ticks(2)


func _thaw() -> void:
	_t.ok(absf(_p.pos.y-_ground.y) < 0.1, "ice starts on the updated terrain")
	var ice: Dictionary = _s.entities.spawn_dais(_ground,"player")
	await _ticks(35)
	_t.ok(absf(ice.gy-_ground.y) < 0.004, "ice rests on the local surface")
	_t.ok(absf(_p.pos.y - _ground.y - 1.45) < 0.025, "ice reaches its walkable height")
	var last: float = _p.pos.y
	_s.entities.melt_dais(ice, 1.2)
	var worst := 0.0
	for n in 64:
		await _ticks(1)
		var y: float = _p.pos.y
		worst = maxf(worst,absf(last-y))
		last = y
		var actual: float = ice.cs.global_position.y + ice.shape.height * 0.5
		_t.ok(absf(actual-ice.top) < 0.004 and absf(ice.shape.radius-ice.vis.scale.x) < 0.004, "melting collision tracks the shelf")
	_t.ok(worst < 0.06, "a shortened melt never teleports the standing player (%.4f)" % worst)
	await _ticks(30)
	print("[support] ice melt max drop %.4f, final foot error %.4f" % [worst,absf(_p.pos.y-_ground.y)])
	_t.ok(_p.grounded and absf(_p.pos.y-_ground.y) < 0.1, "step back onto the real ground")


func _edge() -> void:
	_p.teleport(_ground + Vector3.RIGHT * 2.85)
	await _ticks(6)
	var y: float = _p.pos.y
	var pl: Dictionary = _s.entities.spawn_pillar(_ground, CAST).pillar
	await _ticks(37)
	_t.ok(absf(_p.pos.y-y) < 0.13, "no pickup outside the cylinder")
	var out := _ground + Vector3.RIGHT * 1.70
	_p.set_pos(out)
	_s.entities._carrier.carry(_ground,2.16,_ground.y+3.0,_ground.y+3.1)
	_t.ok(_p.pos.is_equal_approx(out), "no teleport through the side of a rising slab")
	_s.entities.crumble(pl)


func _geometry(t, mesh: ArrayMesh, repeat: ArrayMesh, label: String) -> void:
	t.ok(mesh == repeat and mesh.get_surface_count() == 1, label + ": one shared surface")
	var arrays := mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	t.ok(0 < indices.size() and indices.size() <= 4600 * 3, label + ": indexed budget")
	var ring := 0
	var flat := true
	var extent := 0.0
	for i in positions.size():
		var p := positions[i]
		var r := Vector2(p.x,p.z).length()
		extent = maxf(r, extent)
		flat = flat and p.y <= 1.00001
		if colors[i].b > 0.5:
			flat = flat and is_equal_approx(p.y, 1.0) and normals[i].y > 0.99
			if r > 0.001:
				if r >= 0.985 and r <= 1.0:
					ring += 1
				else:
					flat = false
	t.ok(flat and ring >= Terraces.N, label + ": flat top fits the physical rim")
	t.ok(extent <= 1.035, label + ": no leg-clipping overshoot on side walls")
