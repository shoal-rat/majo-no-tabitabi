class_name CraftPart
extends RigidBody3D
## A loose physics prop the star thread can catch (web PARTS: logs, planks, sails, crates, barrels, boulders …), as a
## Jolt rigid body. Web src/physics/forces.js ported onto real forces instead of velocity hacks:
##
## - **Water**: every buoyancy cell (systems/craft/part_models.gd) is pushed up by the weight of the water it displaces
##   (MASS_SCALE × g × submerged volume), at the cell, so a raft floats level, rocks and rights itself from its own
##   geometry. Drag acts at each cell on the water-relative velocity of that point (web WATER dragH / dragV per second at
##   full immersion), so it slows a raft from below the waterline the way water does, plus the web's spin drag.
## - **Wind**: web WIND (acceleration c × material wind × V^⅔ / mass × |w| × w on the relative wind, out of water).
## - **Ground**: the web's rolling resistance for round parts and the tumble calming for boxes.
## - **Thread drive**: while caught, the body is steered to a pose by velocity (it stays dynamic, so it stops against
##   the world instead of passing through it like a kinematic target).

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_PART := 16
const G_GODOT := 9.8

var type := ""
var def: Dictionary = {}
var part: Dictionary = {}        # craft PARTS row (tie, sail)
var is_part := false             # a type in PARTS (the thread may catch it)
var spec: Dictionary = {}
var volume := 0.0
var part_radius := 0.5
var half := Vector3.ONE * 0.5
var alive := true
var hp := 30.0
var max_hp := 30.0
var fragile := 12.0
const KNOCK := 3.0                # m/s lost in one step: from here on a blow is announced (physics:impact)
var _knocked := -100
var burning := false
var persistent := false
var group := "prop"              # "prop" | "debris" | "fixed"
var submerged := 0.0             # fraction of the volume under water, 0..1
var grounded := false
var sail_area := 0.0
var wind_k := 0.0
var visual: Node3D
var held := false:
	set(v):
		if v == held:
			return
		held = v
		_apply_layers()
## thread drive (set by the craft system while caught)
## An optional partner for carry tasks. Give a low sweep a little
## clearance over this exact part. A free gift should remain movable.
var mate: CraftPart
var drive := false
var drive_pos := Vector3.ZERO
var drive_basis := Basis.IDENTITY
var _cells: Dictionary = {}
var _roll := 0.3
var _hold := 0.45
var _round := false
var _wind := Vector3.ZERO
var _tick := 0
var _prev_v := Vector3.ZERO
var _highlight := false
var _wl := -INF
var _wl_t := 0
var _current := Vector3.ZERO
const Immersion := preload("res://systems/physics/immersion.gd")
var id := 0

static var _next_id := 1
static var _hl_mat: ShaderMaterial


func setup_part(t: String, pattern := "") -> void:
	type = t
	id = _next_id
	_next_id += 1
	name = "part_%s_%d" % [t, id]
	def = CraftData.row(t)
	var pr = CraftData.PARTS.get(t)
	is_part = CraftData.PARTS.has(t)
	part = pr if pr is Dictionary else {}
	spec = CraftModels.fitted(t, pattern)
	sail_area = float(part.get("sail", 0.0))
	for sh in spec.shapes:
		var cs := CollisionShape3D.new()
		cs.shape = sh[0]
		cs.transform = sh[1]
		add_child(cs)
	visual = spec.build.call()
	visual.name = "visual"
	add_child(visual)
	_cells = spec.cells
	volume = float(spec.volume)
	part_radius = float(spec.radius)
	half = spec.half
	mass = maxf(0.05, float(spec.mass))
	if spec.com != Vector3.ZERO:
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = spec.com
	var m := CraftData.material(str(def.get("phys", "wood")))
	var pm := PhysicsMaterial.new()
	pm.friction = float(def.get("friction", m.friction))
	pm.bounce = float(def.get("restitution", m.restitution))
	physics_material_override = pm
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = float(m.linDamp)
	angular_damp = float(m.angDamp)
	gravity_scale = CraftData.GRAVITY / G_GODOT
	continuous_cd = false
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = true
	# web: _windK = material wind × V^⅔ / mass (from the collider's own volume, not the cell volume)
	var cv := maxf(1e-3, float(spec.mass) / (float(def.get("density", m.density)) * CraftData.MASS_SCALE))
	wind_k = float(m.wind) * pow(cv, 2.0 / 3.0) / maxf(mass, 1e-3)
	var rl = def.get("rolling")
	_round = str(def.get("shape", "box")) != "box"
	_roll = float(rl.get("roll", CraftData.ROLL.roll)) if rl is Dictionary else float(CraftData.ROLL.roll)
	_hold = float(rl.get("hold", CraftData.ROLL.hold)) if rl is Dictionary else float(CraftData.ROLL.hold)
	max_hp = float(def.get("hp", 30.0))
	hp = max_hp
	var fr = def.get("fragile", 12.0)
	fragile = 1e9 if fr == null or (fr is float and is_inf(fr)) or str(fr) == "Infinity" else float(fr)
	set_meta("climb", false)
	set_meta("surface", "wood" if str(def.get("phys", "wood")) == "wood" else "stone")
	set_meta("craft_part", true)
	_apply_layers()


func _apply_layers() -> void:
	if group == "debris":
		collision_layer = LAYER_PART
		collision_mask = LAYER_WORLD | LAYER_PART
	elif held:
		# carried on the thread: still bumps into the world and other parts, but neither shoves nor blocks her (web held)
		collision_layer = LAYER_PART
		collision_mask = LAYER_WORLD | LAYER_PART
	else:
		collision_layer = LAYER_WORLD | LAYER_PART
		collision_mask = LAYER_WORLD | LAYER_PLAYER | LAYER_PART
	gravity_scale = 0.0 if held else CraftData.GRAVITY / G_GODOT
	if held:
		sleeping = false


## Is this a part the thread may catch (web catchable(): a live dynamic craft part, not too heavy)?
func catchable() -> bool:
	return alive and is_part and group == "prop" and not freeze and mass <= float(CraftData.THREAD.MAX_MASS)


func tieable() -> bool:
	return catchable() and part.get("tie", true) != false


func highlight(on: bool) -> void:
	if on == _highlight or visual == null:
		return
	_highlight = on
	if _hl_mat == null:
		_hl_mat = ShaderMaterial.new()
		_hl_mat.shader = load("res://systems/craft/highlight.gdshader")
	var stack: Array = [visual]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).material_overlay = _hl_mat if on else null
		stack.append_array(n.get_children())


## Damage from a spell or a blow (web prop damage). Breaking emits prop:broken and removes the part.
func damage(amount: float, info: Dictionary = {}) -> void:
	if not alive or group == "fixed":
		return
	hp -= amount
	if hp <= 0.0:
		break_apart(info)


func ignite() -> void:
	burning = true


func break_apart(info: Dictionary = {}) -> void:
	if not alive:
		return
	var c = G.sys("craft")
	if c and c.has_method("on_part_broken"):
		c.on_part_broken(self, info)
	else:
		alive = false
		queue_free()


func water_level() -> float:
	var p := global_position
	return Immersion.level(p.x, p.z)


func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if not alive:
		return
	var dt := st.step
	var xf := st.transform
	var com := xf.origin + xf.basis * st.center_of_mass_local
	var v := st.linear_velocity
	var w := st.angular_velocity
	_tick += 1
	if drive:
		_drive(st, dt, xf, com)
		return
	if held:
		st.linear_velocity = v * maxf(0.0, 1.0 - 4.0 * dt)
		st.angular_velocity = w * maxf(0.0, 1.0 - 4.0 * dt)
		return
	# ---- water: per-cell buoyancy and drag ------------------------------------------------------------------------
	_wl_t -= 1
	if _wl_t <= 0:
		_wl_t = 6
		_wl = water_level()
		_current = Immersion.current(G.sys("water"), xf.origin, _wl) if xf.origin.y - part_radius < _wl else Vector3.ZERO
	var sub := 0.0
	var b := xf.basis
	if is_finite(_wl) and xf.origin.y - part_radius < _wl:
		var cc: PackedVector3Array = _cells.c
		var ch: PackedVector3Array = _cells.h
		var cax: PackedInt32Array = _cells.ax
		var cr: PackedFloat32Array = _cells.r
		var cl: PackedFloat32Array = _cells.l
		var cv: PackedFloat32Array = _cells.v
		var rho_g := CraftData.MASS_SCALE * CraftData.GRAVITY
		var vt := 0.0
		for i in cc.size():
			var p: Vector3 = xf * cc[i]
			var depth := _wl - p.y
			var ax := cax[i]
			var u: float
			if ax == -1:
				var hh: Vector3 = ch[i]
				u = Immersion.box(depth, absf(b.x.y) * hh.x, absf(b.y.y) * hh.y, absf(b.z.y) * hh.z)
			elif ax == 3:
				u = clampf(0.5 + depth / maxf(2.0 * cr[i], 0.001), 0.0, 1.0)
			else:
				var ay := absf(b[ax].y)
				u = Immersion.cylinder(depth, cr[i] * sqrt(maxf(0.0, 1.0 - ay * ay)), ay * cl[i])
			vt += cv[i]
			if u <= 0.0:
				continue
			if ax == 3:
				u = u * u * (3.0 - 2.0 * u)   # sphere cap
			sub += cv[i] * u
			var r := p - com
			var pv := v + w.cross(r) - _current
			var mi := mass * cv[i] / maxf(volume, 1e-4)
			var f := Vector3(0.0, rho_g * cv[i] * u, 0.0)
			f.x -= mi * float(CraftData.WATER.dragH) * u * pv.x
			f.z -= mi * float(CraftData.WATER.dragH) * u * pv.z
			f.y -= mi * float(CraftData.WATER.dragV) * u * pv.y
			st.apply_force(f, p - xf.origin)
		sub = sub / maxf(vt, 1e-4)
		if sub > 0.0:
			# spin drag of the water (web dragA), on top of what the cells' point drag already does
			st.apply_torque(-w * float(CraftData.WATER.dragA) * sub * _inertia_scale())
			if submerged == 0.0 and v.y < -float(CraftData.WATER.splashSpeed):
				_splash(-v.y)
	submerged = sub
	# ---- ground: rolling resistance (web forces.js), out of water --------------------------------------------------
	grounded = st.get_contact_count() > 0
	if grounded and sub < 0.3:
		var wm := w.length()
		if not _round:
			if wm > 1e-4:
				var k := maxf(0.0, 1.0 - float(CraftData.ROLL.box) * CraftData.GRAVITY * dt / (part_radius * wm))
				st.angular_velocity = w * k
		else:
			var sp := v.length()
			var dv := _roll * CraftData.GRAVITY * dt
			if sp > 1e-4:
				var k := maxf(0.0, 1.0 - dv / sp)
				st.linear_velocity = Vector3(v.x * k, v.y * k if v.y > 0.0 else v.y, v.z * k)
			if wm > 1e-4:
				st.angular_velocity = w * maxf(0.0, 1.0 - dv / (maxf(half.y, 0.1) * wm))
	# ---- wind (web WIND), out of water ---------------------------------------------------------------------------------
	if wind_k > 0.0 and sub < 1.0:
		if (_tick + id) % int(CraftData.WIND.every) == 0:
			var c = G.sys("craft")
			_wind = c.wind_at(xf.origin) if c and c.has_method("wind_at") else Vector3.ZERO
		var rel := _wind - v
		var rm := rel.length()
		var rate := float(CraftData.WIND.c) * wind_k * rm
		if rate * rm > float(CraftData.WIND.min):
			st.apply_central_force(rel * rate * mass * (1.0 - sub))
	# ---- impacts (fragile parts break on hard knocks) -------------------------------------------------------------------
	var dvv := (v - _prev_v).length()
	if dvv > fragile and grounded and _tick > 30:
		damage(max_hp * (dvv - fragile * 0.8) / maxf(fragile, 1.0), {"by": "impact"})
	if dvv > KNOCK and grounded and _tick - _knocked > 14 and _tick > 30:   # heard, fled from, felt by the ground
		_knocked = _tick
		G.emit("physics:impact", {"body": self, "speed": dvv, "mass": mass, "material": str(def.get("phys", "wood")),
			"pos": xf.origin + (st.get_contact_local_position(0) - xf.origin).limit_length(part_radius * 1.5)})
	_prev_v = v
	if v.length_squared() > CraftData.MAX_SPEED * CraftData.MAX_SPEED:
		st.linear_velocity = v.normalized() * CraftData.MAX_SPEED


func _inertia_scale() -> float:
	return mass * part_radius * part_radius * 0.4


## The thread steers the caught part to drive_pos / drive_basis (velocity drive, web setKinematicTarget).
func _drive(st: PhysicsDirectBodyState3D, dt: float, xf: Transform3D, _com: Vector3) -> void:
	var to := drive_pos - xf.origin
	var want := to / maxf(dt, 1e-3) * 0.35
	var mx := 26.0
	if want.length() > mx:
		want = want.normalized() * mx
	st.linear_velocity = st.linear_velocity.lerp(want, 0.6)
	var dq := Quaternion(drive_basis.orthonormalized()) * Quaternion(xf.basis.orthonormalized()).inverse()
	if dq.w < 0.0:
		dq = -dq
	var ang := 2.0 * acos(clampf(dq.w, -1.0, 1.0))
	var axis := Vector3(dq.x, dq.y, dq.z)
	var wv := Vector3.ZERO
	if axis.length_squared() > 1e-10 and ang > 1e-4:
		wv = axis.normalized() * minf(ang / maxf(dt, 1e-3) * 0.3, 12.0)
	st.angular_velocity = st.angular_velocity.lerp(wv, 0.6)


func _splash(speed: float) -> void:
	var wa = G.sys("water")
	if wa and wa.has_method("spray"):
		wa.spray(global_position, clampf(speed / 6.0, 0.2, 1.2))
	var au = G.sys("audio")
	if au and au.has_method("sfx"):
		au.sfx("splash", {"pos": global_position, "vol": clampf(speed / 8.0, 0.2, 0.9)})
