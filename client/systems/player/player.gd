class_name PlayerSystem
extends Node
## G.sys("player") — the travelling witch: the movement controller (web src/player/player.js, same numbers and state
## machine), swimming, climbing (climb.gd), light wings, the broom (broom.gd), stamina (stamina.gd), mana, damage,
## the wardrobe (wardrobe.gd) and the actor that draws her (actors/actor.gd). docs/systems/player.md has the API.
##
## The body is a CharacterBody3D (Jolt) moved with move_and_slide; velocities, gravity, jumps, coyote / buffer, dodge,
## slides and the state machine are the web's. Visuals are interpolated between physics ticks in _process.

# ---- tuning (web MOVE, §3.4) ---------------------------------------------------------------------------------------
const WALK := 5.5
const SPRINT := 8.5
const ACCEL := 46.0
const DECEL := 38.0
const TURN := 14.0
const AIR_ACCEL := 15.0
const AIR_TURN := 5.0
const GRAVITY := 22.0
const FALL_MUL := 1.18
const CUT_MUL := 2.1
const MAX_FALL := 42.0
const JUMP := 7.5
const AIR_JUMP := 7.0
const COYOTE := 0.12
const BUFFER := 0.15
const STEP := 0.55
const SLIDE_SLOPE := 0.93
const MAX_CLIMB := 0.95
const DODGE_DIST := 6.0
const DODGE_TIME := 0.36
const DODGE_IFRAMES := 0.35
const DODGE_CD := 0.45
const SWIM := 3.3
const SWIM_FAST := 5.0
const SWIM_DEPTH := 1.05
const GLIDE_SPEED := 9.5
const GLIDE_SINK := 2.3
const GLIDE_TURN := 2.1
const BITE := 1.2             # s between two bites of the eat key
const LightWings := preload("res://systems/player/light_wings.gd")
const RADIUS := 0.4
const HEIGHT := 1.6
## terrain rising more than 2.2 × the horizontal step is a wall (web integrate): atan(2.2)
const CLIFF := 1.144
## loading guard (_hold_ground): the longest she is held standing above the land while her chunk's colliders load (s)
const HOLD_HIGH := 5.0
## The world's edge (move_body; the baked island, not the test arena): the baked square is ±2560 m (world HALF), the coast
## reaches |x| 2440 m, and the sea goes on past both. Flying or swimming out, her outward speed fades over the last
## EDGE_BAND m before EDGE (per axis, from the island's centre), so she slows to a stop over the sea; inward and along
## the edge she moves freely. OUT_OF_WORLD lies past the edge: the out-of-world recovery is for a real fall out of the
## world only, never for flying out to sea.
const EDGE := 2800.0
const EDGE_BAND := 100.0
const OUT_OF_WORLD := 3000.0
const WORLD_MASK := 1
const LowWalls := preload("res://systems/world/low_walls.gd")
const HOP := 0.17             # s: so long before a low wall she takes off, and is over it at its height
const HOP_LEAN := 0.15        # s of walking against one before she hops from standing
const RIDER_LAYER := 1 << 14  # visual layer 15, separate from the body’s physics layer
const PLAYER_LAYER := 2
## The broom shaft's spring collider: along the holder's +Z like the shaft mesh (PlayerProps.broom); parked far below
## her (in the springs' space) while she walks, so it never touches her cloth.
const BROOM_COL_XF := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.0, 0.0, 0.05))
const TWIGS_COL_XF := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.0, 0.0, -0.82))   # bundle -0.46 … -1.15
const MANA_NIGHT := 1.6         # mana that comes back in a second without the sun ..
const MANA_DAY := 6.0           # .. and under it, when it stands high: the broom flies on these, whatever she drank or tied
const BROOM_COL_PARK := Vector3(0.0, -1000.0, 0.0)
const LIE_T := 2.8       # s she lies there after a lost fight before she is carried back
const SINK_T := 2.3      # s from the last breath in deep water to the same
const DARK_T := 0.45     # the picture goes dark this long before either (ui dip)
const LIFT := 60.0       # m over the land: how high put() looks for open ground
const SET_T := 0.5       # s after put(): if she still falls then, what she stood on is gone
const JAM_T := 0.2       # s without falling any further between faces that are no floor: she stands

# ---- public state (read by other systems) ---------------------------------------------------------------------------
var body: CharacterBody3D
var actor: Node3D            # actors/actor.gd (null until the model is in)
var vel := Vector3.ZERO
var yaw := 0.0
var state := "ground"        # ground | air | glide | broom | swim | climb
var grounded := true
var on_broom := false
var gliding := false
var speed := 0.0
var sprinting := false
var boosting := false
var aiming := false
var aim := {}                # shared with spells for continuous beam steering
var move_mul := 1.0           # other systems' stride factor (craft: 0.6 while a part is on the star thread, web THREAD.WALK)
var guarding := false
var hp := 100.0
var max_hp := 100.0
var mana := 100.0
var max_mana := 100.0
var dead := false
var control := true
var stam := Stamina.new()
var broom: Broom
var wardrobe: Wardrobe
var radius := RADIUS
var height := HEIGHT
## feet position drawn this frame (interpolated between physics ticks)
var visual_pos := Vector3.ZERO
var ground_y := 0.0
var ground_normal := Vector3.UP
var damage_floor = null
## The loading guard held her this tick: the physics ground under her is still streaming in (world.ground_ready), so
## she stands on the land's height (height_at) instead of dropping through. See _hold_ground.
var holding := false

var pos: Vector3:
	get: return body.global_position if body else Vector3.ZERO
var stamina: float:
	get: return stam.value
var max_stamina: float:
	get: return stam.max
var winded: bool:
	get: return stam.winded
var outfit: String:
	get: return wardrobe.outfit if wardrobe else ""

# ---- private state (web S) ------------------------------------------------------------------------------------------
var coyote := 0.0
var buffer := 0.0
var jump_cut := false
var air_jumps := 1
var air_dodge := true
var jump_held_t := 0.0
var dodge_t := 0.0
var dodge_cd := 0.0
var dodge_dir := Vector3.ZERO
var iframes := 0.0
var invuln := 0.0
var lock_t := 0.0
var stun_t := 0.0
var land_lock := 0.0
var face_aim_t := 0.0
var face_yaw = null
var fall_max_vy := 0.0
var wind_bank := Vector3.INF
var wind_landing := false   # The return bell catches a flying traveller, even before wings unlock.
var air_t := 0.0
var footsteps := preload("res://actors/ground_stride.gd").new()
var safe := Vector3.ZERO
var safe_t := 0.0
var swim_t := 0.0
var wade := false
var mana_night := MANA_NIGHT  # the same on her feet, where a brew or a knot may change it
var mana_day := MANA_DAY
var sure_foot := false        # mud, frost and shallow water do not slow her
var dead_t := 0.0
var slide_t := 0.0
var slide_on := false
var on_slide := false
var splash_cd := 0.0
var climb_cd := 0.0
var wall_push := 0.0
var wind_told := false
var sink_t := 0.0
var _lost_t := 0.0           # s she has been falling under the land with nothing below
var _jam_t := 0.0            # s she has been held up by faces too steep to stand on (between two rocks)
var _set_t := 0.0            # s left to look after her once she has been set down (put)
var _dark := false           # the picture is dark round being carried back
var sink_warn := 0.0
var dive_dip := 0.0
var bank_t := 0.0
var wings_lift := 0.0
var wings_tail := 0.0          # -1 the wind in her face .. 1 a gust at her back (what the wings show of it)
var squash := 0.0
var squash_v := 0.0
var step_vis := 0.0
var _step_height := 0.0
var _step_time := 0.0
var _step_span := 0.0
var tread := Vector4.ZERO    # XZ points downhill. Y is the high surface, W the edge plane.
var tread_base := 0.0
var _tread_time := 0.0
var bank := 0.0
var pitch := 0.0
var prev_speed := 0.0
var _way := 0.0               # metres since the last note in the save's tally
var _bite_t := 0.0            # until the next bite
var acc_f := 0.0
var sprint_on := false
var auto_fwd := false
var exp_t := 0.0
var climb := {"nx": 0.0, "nz": 1.0, "kind": "", "col": null, "eave": false, "jump_t": 0.0, "jx": 0.0, "jy": 0.0, "t": 0.0, "eave_told": false}
var mantle := {"t": 0.0, "dur": 0.6, "edge": Vector3.ZERO, "a": Vector3.ZERO, "b": Vector3.ZERO}

var _world: Node
var _arena: Node3D
var _guarded := false        # _world streams its colliders (ground_ready): the loading guard is on
var _hold_t := 0.0           # game seconds the loading guard has held her
var _rq := PhysicsRayQueryParameters3D.new()
var _low_q := PhysicsRayQueryParameters3D.new()
var _lean := 0.0              # s she has been walking against a low wall
var _hop := false             # this jump is a hop: its height does not hang on the key
var _kc := KinematicCollision3D.new()
var _visual: Node3D          # top_level: yaw
var _tilt: Node3D            # bank / pitch / squash
var _broom_holder: Node3D
var _broom_guard: CollisionShape3D             # swept world contact on both ends, only while riding
var _broom_col: SpringBoneCollisionCapsule3D   # the shaft for her cloth / hair springs while she rides (else parked)
var _twigs_col: SpringBoneCollisionCapsule3D   # the twig bundle behind her, likewise
var _seat_lift: SeatLift                      # lifts the coat's roots over the shaft while she rides
var _seat_drape: SeatLift                     # after the springs: her cloth over the broom, not through it
var _wings: LightWings
var _prev_pos := Vector3.ZERO
var _cur_pos := Vector3.ZERO
var _prev_yaw := 0.0
var _anim_yaw := 0.0
var _I := {"mx": 0.0, "my": 0.0, "wx": 0.0, "wz": 0.0, "wish": 0.0, "sprint": false, "jump_p": false, "jump_h": false,
	"jump_r": false, "down": false, "dodge": false, "broom": false, "heal": false}
var _BIN := {"mx": 0.0, "my": 0.0, "up": false, "down": false, "boost": false}
var _strip: Node             # capture driver (--strip=…)
var _swim_wake := {"pos": Vector3.ZERO, "speed": 0.0}   # reused each tick


# ---- setup ----------------------------------------------------------------------------------------------------------

func setup() -> void:
	_world = G.sys("world")
	if _world == null or not _world.has_method("height_at"):
		_world = null
		# the baked world is not in yet: a test arena stands in (systems/player/arena.gd)
		_arena = PlayerArena.new()
		G.world_root.add_child(_arena)
		if not G.has_sys("sky"):
			PlayerArena.add_plain_lighting(G.world_root)
		_world = _arena
	_guarded = _world != _arena and _world.has_method("ground_ready")
	stam.god = G.params.has("god")
	_build_body()
	broom = Broom.new(self)
	wardrobe = Wardrobe.new(self)
	_rq.collision_mask = WORLD_MASK | LowWalls.LAYER
	_low_q.collision_mask = LowWalls.LAYER
	_rq.exclude = [body.get_rid()]
	var sp: Vector3 = _spawn()
	teleport(sp)
	yaw = float(G.params.get("yaw", "0"))
	# the title flow (ui.show_title, called by the story) moves boot → play; with no ui, or with `-- --play`
	# (captures, trying the round-1 build), she starts straight in play
	if G.mode == "boot" and (G.params.has("play") or not G.has_sys("ui")):
		G.mode = "play"
	await wardrobe.start(G.params.get("outfit", ""))
	if G.params.has("strip"):
		_strip = load("res://systems/player/strip.gd").new()
		add_child(_strip)


func _spawn() -> Vector3:
	if G.params.has("at"):
		var a: PackedStringArray = str(G.params.at).split(",")
		if a.size() >= 2:
			var x := float(a[0])
			var z := float(a[a.size() - 1])
			if a.size() == 3:
				return Vector3(x, float(a[1]), z)
			return Vector3(x, ground_y_at(x, z, 1000.0), z)
	var w = G.sys("world")
	if w and w.has_method("anchor"):
		var s = w.anchor("spawn")
		if s is Vector3 and s.is_finite():
			return s
	return Vector3(0, ground_y_at(0, 0, 1000.0), 0)


func _build_body() -> void:
	body = CharacterBody3D.new()
	body.name = "player"
	body.collision_layer = PLAYER_LAYER
	body.collision_mask = WORLD_MASK | LowWalls.LAYER
	body.floor_max_angle = CLIFF
	body.floor_snap_length = 0.62
	body.floor_stop_on_slope = true
	body.floor_block_on_wall = true
	body.max_slides = 4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = HEIGHT
	cs.shape = cap
	cs.position.y = HEIGHT * 0.5
	body.add_child(cs)
	_broom_guard = CollisionShape3D.new()
	_broom_guard.name = "BroomContact"
	var shaft := CapsuleShape3D.new()
	shaft.radius = 0.12
	shaft.height = 1.94
	_broom_guard.shape = shaft
	_broom_guard.disabled = true
	body.add_child(_broom_guard)
	G.world_root.add_child(body)
	_visual = Node3D.new()
	_visual.name = "player_visual"
	_visual.top_level = true
	body.add_child(_visual)
	_tilt = Node3D.new()
	_tilt.name = "tilt"
	_visual.add_child(_tilt)
	_broom_holder = PlayerProps.broom()
	_broom_holder.position = Broom.SEAT
	_broom_holder.visible = false
	_tilt.add_child(_broom_holder)
	_tag_rider(_broom_holder)
	_wings = LightWings.new()
	_tilt.add_child(_wings)


## Keep one live skeleton and one set of cloth springs. The main view still sees
## these meshes, and water can draw just the mounted pair without the whole world.
static func _tag_rider(root: Node3D) -> void:
	for mesh: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if mesh.layers == 1:
			mesh.layers = RIDER_LAYER


## The broom as it is drawn; what somebody hangs on it is to be tagged afterwards (systems/knots/charms.gd).
func broom_node() -> Node3D:
	return _broom_holder


func tag_rider(root: Node3D) -> void:
	_tag_rider(root)


## The actor (rig) that draws her; the wardrobe calls this when an outfit's model is in.
func set_actor(a: Node3D) -> void:
	stage_seat()
	if actor and is_instance_valid(actor) and actor != a:
		actor.queue_free()
	actor = a
	if a and a.get_parent() != _tilt:
		if a.get_parent():
			a.get_parent().remove_child(a)
		_tilt.add_child(a)
	if a is Actor:
		_tag_rider(a)
		a.fidgets = true
		if a.pose:
			a.pose.style = "girl"
			if a.pose.motion:
				a.pose.motion.ride.holder = _broom_holder
			a.pose.strength = float(G.params.get("demeanor", ActorPose.GIRL_STRENGTH))
		# the broom shaft as a spring collider: coat, skirt, sleeves and hair drape over it instead of through it
		_broom_col = null
		_twigs_col = null
		_seat_lift = null
		_seat_drape = null
		if a.springs:
			_broom_col = SpringBoneCollisionCapsule3D.new()
			_broom_col.name = "col_broom"
			_broom_col.radius = 0.034
			_broom_col.mid_height = PlayerProps.SHAFT_LEN
			_broom_col.position = BROOM_COL_PARK
			a.springs.add_child(_broom_col)
			_twigs_col = SpringBoneCollisionCapsule3D.new()
			_twigs_col.name = "col_twigs"
			_twigs_col.radius = 0.085
			_twigs_col.mid_height = 0.5
			_twigs_col.position = BROOM_COL_PARK
			a.springs.add_child(_twigs_col)
			_seat_lift = SeatLift.new()
			_seat_lift.name = "seat_lift"
			a.skeleton.add_child(_seat_lift)
			a.skeleton.move_child(_seat_lift, a.springs.get_index())   # after the pose layer, before the springs
			_seat_drape = SeatLift.new()
			_seat_drape.name = "seat_drape"
			_seat_drape.post = true
			_seat_drape.lap_drape = a.lap
			a.skeleton.add_child(_seat_drape)                           # after the springs
		if a.asset_id == "char_elaina_voile" and a.skeleton:
			var dress := preload("res://actors/voile_drape.gd").new()
			dress.name = "voile_drape"
			if dress.bind(a, _seat_lift):
				a.skeleton.add_child(dress)
			else:
				dress.free()
				push_error("Missing nightdress cutting pattern or joints")


# Sample wall contacts after movement. Reach targets belong to the story and stay intact.
var climb_pose := preload("res://actors/climb_pose.gd").new()


# ---- world queries (G.sys("world") or the arena) --------------------------------------------------------------------

## The water surface (web W.seaLevel): the arena's when she is in it, else the water system's sea level, else the
## world's SEA (0).
func sea_level() -> float:
	if _arena and _world == _arena:
		return _arena.sea_level
	var w = G.sys("water")
	if w and "sea_level" in w:
		return float(w.sea_level)
	return 0.0


## Wet tests use the water system's local height. Keep sea_level() as the global ocean datum.
func water_surface_at(x: float, z: float) -> float:
	if _arena and _world == _arena:
		return _arena.sea_level
	var w = G.sys("water")
	if w and w.has_method("level_at"):
		return w.level_at(x, z)
	if _world and _world.has_method("water_level_at"):
		var h: float = _world.water_level_at(x, z)
		if is_finite(h):
			return h
	return sea_level()


## Water at this column (web W.isWater): the arena's lake, else the ground under the water system's surface there
## (sea, lakes, the bake's pools), else the world's water_level_at.
func world_is_water(x: float, z: float) -> bool:
	if _arena and _world == _arena:
		return _arena.is_water(x, z)
	var w = G.sys("water")
	if w and w.has_method("is_water"):
		return w.is_water(x, z, height_at(x, z))
	if _world and _world.has_method("water_level_at"):
		return _world.water_level_at(x, z) > height_at(x, z)
	return false


## Tests and captures: move her into the test arena, parked outside the baked island (|x|, |z| > 2560) so its colliders
## never meet the world's; `at` = the arena's origin, at sea level so heights such as the broom's MAX_Y stay absolute.
## Returns the origin (ZERO when the arena already stands in for an absent world). use_world() brings her back.
func use_arena(at: Vector3 = Vector3(6000, 0, 6000)) -> Vector3:
	if _arena == null:
		_arena = PlayerArena.new(at)
		G.world_root.add_child(_arena)
	_world = _arena
	_guarded = false
	teleport(Vector3(_arena.origin.x, height_at(_arena.origin.x, _arena.origin.z), _arena.origin.z))
	return _arena.origin


func use_world() -> void:
	var w = G.sys("world")
	if w == null or not w.has_method("height_at"):
		return
	_world = w
	_guarded = w.has_method("ground_ready")
	if _arena:
		_arena.queue_free()
		_arena = null
	teleport(_spawn())


func height_at(x: float, z: float) -> float:
	if _world:
		return _world.height_at(x, z)
	return ground_y_at(x, z, 1000.0)


func rain_at(_p: Vector3) -> float:
	var w = G.sys("weather")
	return w.rain_at(_p) if w and w.has_method("rain_at") else 0.0


## A physics ray against the world (the player's own capsule excluded). inside = report a start point inside a shape.
func ray(from: Vector3, to: Vector3, inside: bool = false) -> Dictionary:
	# Weather can ask about overhead cover during the paced title, before setup has built a body.
	if not is_instance_valid(body) or not body.is_inside_tree():
		return {}
	_rq.from = from
	_rq.to = to
	_rq.hit_from_inside = inside
	return body.get_world_3d().direct_space_state.intersect_ray(_rq)


## Height of the first surface below (x, y_top, z), or the land height when nothing is hit. Sets ground_normal.
func ground_y_at(x: float, z: float, y_top: float) -> float:
	var hit := ray(Vector3(x, y_top, z), Vector3(x, minf(y_top - 400.0, -60.0), z))
	if hit.is_empty():
		ground_normal = Vector3.UP
		return _world.height_at(x, z) if _world else -1e9
	ground_normal = hit.normal
	return (hit.position as Vector3).y


## web groundBelow: the floor under feet at y, allowing a STEP up.
func ground_below(x: float, z: float, y: float) -> float:
	return ground_y_at(x, z, y + STEP)


func set_pos(p: Vector3) -> void:
	body.global_position = p


## Move along a straight path with collisions (climb, mantle corrections).
func move_to(p: Vector3) -> void:
	var d := p - body.global_position
	if d.length_squared() > 1e-10:
		body.move_and_collide(d)


## The support solves just after walking. Put the result in this tick's
## sample too, or the actor and camera lag a complete lift step behind.
func ride_surface(rise: float) -> void:
	move_to(pos + Vector3.UP * rise)
	_cur_pos.y = pos.y
	if grounded:
		ground_y = pos.y
	if actor is Actor:
		var dt := maxf(get_physics_process_delta_time(), 0.001)
		actor.air_velocity.y = clampf((_cur_pos.y - _prev_pos.y) / dt, -24.0, 24.0)


## move_and_slide with the web velocity; returns true when the head hit a ceiling. Near the world's edge the outward
## part of v fades (EDGE).
func move_body(v: Vector3, snap: float) -> bool:
	if on_broom:
		_ride_contact(broom.heading, pitch)
	if _world != _arena:
		var p := body.global_position
		if v.x * p.x > 0.0:
			v.x *= clampf((EDGE - absf(p.x)) / EDGE_BAND, 0.0, 1.0)
		if v.z * p.z > 0.0:
			v.z *= clampf((EDGE - absf(p.z)) / EDGE_BAND, 0.0, 1.0)
	body.velocity = v
	body.floor_snap_length = snap
	body.move_and_slide()
	return body.is_on_ceiling()


## Match the shaft and twigs in props.gd (-1.17 to +0.73 along local Z).
## One sweep with the rider preserves sliding, even when backing into a roof.
static func _shaft_pose(heading: float, tilt: float) -> Transform3D:
	var pose := Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, tilt)
	return Transform3D(pose * Basis(Vector3.RIGHT, PI / 2),
		pose * (Broom.SEAT + Vector3.FORWARD * 0.22))


func _ride_contact(heading: float, tilt: float) -> void:
	_broom_guard.transform = _shaft_pose(heading,tilt)


## Resume only at an unoccupied hover. Do not enable the second body
## shape just to probe it, and keep the regular ground respawn intact.
func resume_hover(y: float, heading: float) -> bool:
	if not is_finite(y) or not is_finite(heading) or on_broom or broom.active or dead \
			or y < pos.y+Broom.CLEAR or y > Broom.MAX_Y or not ability("broom"):
		return false
	var at := Vector3(pos.x,y,pos.z)
	var bells = G.sys("windbells")
	if bells and bells.locked_at(at) >= 0:
		return false
	var place := Transform3D(Basis.IDENTITY,at)
	if body.test_move(place,Vector3.ZERO,null,0.018,true):
		return false
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = _broom_guard.shape
	sweep.transform = place * _shaft_pose(heading,0.0)
	sweep.collision_mask = WORLD_MASK
	sweep.margin = 0.05
	if not body.get_world_3d().direct_space_state.intersect_shape(sweep,1).is_empty():
		return false
	var dry := safe
	teleport(at,false)
	safe = dry
	yaw = heading
	set_state("broom")
	broom.mount(false,true)
	act("sit_broom",{"fade":0.0})
	var lens = G.sys("camera")
	if lens:
		lens.set_behind(heading)
		lens.snap()
	return true


func upgrade(name: String) -> int:
	var st = G.sys("save")
	if st and st.has_method("upgrade"):
		return int(st.upgrade(name))
	return 0


func ability(name: String) -> bool:
	if G.params.has("autostart") or G.params.has(name) or G.params.has("strip"):
		return true
	var st = G.sys("save")
	return st != null and st.has_method("ability") and st.ability(name)


# ---- hooks to systems that may be absent ----------------------------------------------------------------------------

func fx(kind: String, at: Vector3, opts: Dictionary = {}) -> void:
	var f = G.sys("fx")
	if f and f.has_method("burst"):
		f.burst(kind, at, opts)


func sfx(id: String, vol: float = 1.0, pitch_k: float = 1.0) -> void:
	var a = G.sys("audio")
	if a and a.has_method("sfx"):
		a.sfx(id, {"pos": pos, "vol": vol, "pitch": pitch_k})


func toast(key: String) -> void:
	var u = G.sys("ui")
	if u and u.has_method("toast"):
		u.toast(G.t(key))


func act(state_name: String, o: Dictionary = {}) -> bool:
	return actor.play(state_name, o) if actor else false


# ---- API ------------------------------------------------------------------------------------------------------------

func recalc_stats() -> void:
	var hpf := hp / max_hp if max_hp > 0.0 else 1.0
	max_hp = 100.0 + 20.0 * upgrade("hp")
	max_mana = 100.0 + 20.0 * upgrade("mana")
	hp = minf(max_hp, hp if hp > 0.0 else hpf * max_hp)
	mana = minf(max_mana, mana)
	stam.recalc(upgrade("stamina"))


## What a brew (campfire) or a knot on her broom (knots) has changed: asked when either changes.
func recalc_gifts() -> void:
	var F = G.sys("campfire")
	var K = G.sys("knots")
	var long: bool = K != null and K.on("long_night")
	mana_night = 4.0 if long or F != null and F.has("night") else MANA_NIGHT
	mana_day = 4.5 if long else MANA_DAY
	sure_foot = F != null and F.has("road")


## Deal damage. opts { element, from (Vector3), knock (float m/s or Vector3), source, dot }. Returns damage taken.
func take_damage(amount: float, o: Dictionary = {}) -> float:
	if dead or not (amount > 0.0):
		return 0.0
	if (not o.get("dot", false) and (invuln > 0.0 or iframes > 0.0)) or G.params.has("god"):
		return 0.0
	var a := amount
	var from = o.get("from")
	var blocked := false
	if guarding:
		var front := true
		if from is Vector3:
			var d: Vector3 = from - pos
			d.y = 0.0
			front = d.length_squared() < 1e-4 or (d.normalized().x * sin(yaw) + d.normalized().z * cos(yaw)) > -0.1
		if front:
			blocked = true
			a *= 0.2
	a = roundf(a * 10.0) / 10.0
	if damage_floor != null and hp - a <= float(damage_floor):
		a = maxf(0.0, roundf((hp - float(damage_floor)) * 10.0) / 10.0)
	if a <= 0.0:
		return 0.0
	hp = maxf(0.0, hp - a)
	G.emit("player:damaged", {"amount": a, "element": o.get("element"), "from": from, "source": o.get("source"),
		"dot": o.get("dot", false), "guarded": blocked})
	if o.get("dot", false):
		if hp <= 0.0:
			_die(o)
		return a
	var kn := 0.0
	var knock = o.get("knock", 0.0)
	if knock is Vector3:
		vel += knock
		kn = (knock as Vector3).length()
	elif float(knock) > 0.0:
		kn = float(knock)
		var d := Vector3(-sin(yaw), 0, -cos(yaw))
		if from is Vector3:
			d = pos - from
			d.y = 0.0
			d = d.normalized() if d.length_squared() > 1e-4 else Vector3(-sin(yaw), 0, -cos(yaw))
		if not on_broom:
			vel.x += d.x * kn
			vel.z += d.z * kn
			if grounded:
				vel.y = minf(4.0, kn * 0.4)
				set_state("air")
	var heavy := a >= 22.0 or kn >= 6.0
	if hp <= 0.0:
		_die(o)
		return a
	if actor:
		actor.set_expression("sorrow", 1.0, 14.0)
		actor.set_expression("blink", 0.55, 22.0)
		exp_t = 0.7
	if heavy and not on_broom and state != "swim":
		act("hit_heavy", {"restart": true})
		lock_t = 0.55
	elif not (guarding and not heavy):
		act("hit" if randf() < 0.5 else "hit_head", {"restart": true})
	invuln = maxf(invuln, 0.8 if heavy else 0.4)
	return a


func heal(n: float) -> float:
	if dead or not (n > 0.0):
		return 0.0
	var before := hp
	hp = minf(max_hp, hp + n)
	var got := hp - before
	if got > 0.0:
		G.emit("player:healed", {"amount": got})
	return got


func spend_mana(n: float) -> bool:
	if not (n >= 0.0) or mana + 1e-6 < n:
		return false
	mana = maxf(0.0, mana - n)
	return true


func add_mana(n: float) -> float:
	if n > 0.0:
		mana = minf(max_mana, mana + n)
	return mana


func invulnerable(sec: float = 1.0) -> void:
	invuln = maxf(invuln, sec)


## A seated exchange owns the drawing rig only. The physical feet,
## streamed chunk, return camera and save coordinates stay on the path.
var _bench := Vector3.INF
var _on_grass := false


func talk_mark() -> Vector3:
	return _bench if _bench.is_finite() else pos


func stage_seat(mark := Vector3.INF, heading := 0.0, grass := false) -> bool:
	var sitting := mark.is_finite()
	if not sitting and not _bench.is_finite():
		return false
	var clip := "sit_ground" if grass else "sit"
	if sitting and (not actor is Actor or not grounded or on_broom or dead or not actor.play(clip, {"fade": 0.0})):
		return false
	_on_grass = grass and sitting
	_bench = mark
	if sitting and broom.vanishing:
		broom.visuals(1.0, _broom_holder)   # seated straight from the saddle: nothing of it stays under her
	visual_pos = talk_mark()
	if is_instance_valid(_visual):
		_visual.global_transform = Transform3D(Basis(Vector3.UP, heading if sitting else yaw), visual_pos)
		_tilt.transform = Transform3D.IDENTITY
	if actor is Actor:
		actor.reset_air()
		if actor.pose:
			actor.pose.release_feet()
			actor.pose.seated_lap = 1.0 if sitting and not grass else 0.0
			actor.pose.seated_grass = 1.0 if _on_grass else 0.0
			actor.pose.extended_heel = _on_grass
		if actor.lap:
			actor.lap.on_bench = sitting and not grass
			actor.lap.on_ground = _on_grass
		if not sitting and actor.current in ["sit", "sit_ground"]:
			actor.play("idle", {"fade": 0.0})
	return true


## Move instantly. Feet on the ground below when snap (on the broom over water: on the surface, never down on the bed);
## picks the state (swim / ground / air) and snaps the camera. Only a spot on dry ground becomes the safe spot: a
## teleport over the water keeps the last one, so the out-of-world recovery and drowning never put her on the sea bed.
func teleport(p: Vector3, snap: bool = true) -> void:
	stage_seat()
	var gy := ground_y_at(p.x, p.z, p.y + 0.15 if not snap else p.y + 2.0)
	var wet := world_is_water(p.x, p.z)
	var level := water_surface_at(p.x, p.z) if wet else sea_level()
	var y := gy + 0.02 if snap else p.y
	if snap and on_broom and wet:
		y = maxf(y, level)
	body.global_position = Vector3(p.x, y, p.z)
	_prev_pos = body.global_position
	_cur_pos = _prev_pos
	visual_pos = _prev_pos
	footsteps.reset()
	tread = Vector4.ZERO
	_tread_time = 0.0
	slide_t = 0.0
	on_slide = false
	slide_on = false
	_step_span = 0.0
	step_vis = 0.0
	if broom:
		broom.clear_approach()
	ground_normal = Vector3.UP
	if actor is Actor:
		actor.reset_air()
		if actor.pose:
			actor.pose.release_feet()
	vel = Vector3.ZERO
	if not wet and gy > sea_level() - 0.3:
		safe = Vector3(p.x, maxf(y, gy), p.z)
	ground_y = gy
	coyote = 0.0
	fall_max_vy = 0.0
	air_t = 0.0
	if not on_broom:
		if wet and gy < level - SWIM_DEPTH and y <= level + 0.2:
			body.global_position.y = level
			set_state("swim")
		elif y <= gy + 0.1:
			body.global_position.y = gy
			set_state("ground")
		else:
			set_state("air")
	var cam = G.sys("camera")
	if cam:
		cam.snap()


## The one safe way to set her down where she has not walked to: a journey loaded, back from the water, a lost fight or a fall
## out of the world, a cut of the story. The ground and the houses there come in first (up to 1.5 s when they lie far off: let
## the picture be dark), she gets a spot with room for her, and the lens goes along. `p` is where her feet should be;
## snap: its height is only a guess, take the surface there. A stage or a bridge of the story may come under her a moment
## later; if nothing has after SET_T (a raft or a pillar of ice that has gone, an old save made in the air) she stands on the
## ground below.
func put(p: Vector3, snap: bool = false) -> void:
	if _guarded:
		_world.reach(p)
		var lands = G.sys("regions")
		if lands:
			lands.reach(p)
		p = _spot(p, snap)
		snap = false
	teleport(p, snap)
	_set_t = SET_T


## `p` itself if she fits there, out of the land; else a floor beside it; else the nearest ground under the open sky, on her own
## level if there is any (the street, not the roof of the house she was in), or the nearest roof.
func _spot(p: Vector3, snap: bool) -> Vector3:
	var land: float = _world.height_at(p.x, p.z)
	var at := p
	if snap:
		at.y = _rest_y(p.x, p.z, maxf(p.y + 2.0, land + 1.25))
	elif not on_broom:
		at.y = maxf(at.y, ground_y_at(p.x, p.z, p.y + 0.5))
	if at.y < land - 0.5:
		at.y = land + 0.02
	if _world.fit(at, RADIUS, HEIGHT):
		return at
	var chest := Vector3.UP
	for r: float in [0.3, 0.6, 1.0, 1.5, 2.1]:
		for i in 12:
			var q := at + Vector3(sin(TAU * i / 12.0), 0.0, cos(TAU * i / 12.0)) * r
			if not on_broom:
				q.y = _rest_y(q.x, q.z, at.y + 0.6)
				if absf(q.y - at.y) > 0.6 or ground_normal.y < 0.7:
					continue
			if _world.fit(q, RADIUS, HEIGHT) and ray(at + chest, q + chest).is_empty():
				return q
	for level: float in [0.8, INF]:
		for r: float in [0.0, 2.0, 4.0, 7.0, 11.0, 16.0, 24.0]:
			for i in (8 if r > 0.0 else 1):
				var q := at + Vector3(sin(TAU * i / 8.0), 0.0, cos(TAU * i / 8.0)) * r
				q.y = _rest_y(q.x, q.z, maxf(_world.height_at(q.x, q.z), at.y) + LIFT)
				if absf(q.y - at.y) > level or ground_normal.y < 0.7:
					continue
				if on_broom:
					q.y += 2.2
				if _world.fit(q, RADIUS, HEIGHT) if on_broom else _firm(q):
					return q
	return at


## The height she comes to rest at under y_top: feet on the first surface, or afloat over a deep bed.
func _rest_y(x: float, z: float, y_top: float) -> float:
	var y := ground_y_at(x, z, y_top) + 0.02
	if world_is_water(x, z):
		var level := water_surface_at(x, z)
		if y < level - SWIM_DEPTH:
			ground_normal = Vector3.UP
			return level
	return y


## Where a save should put her back: where she stands or swims; from the air the firm ground under her; after a lost fight,
## while she sinks or falls out of the world the last firm ground she stood on.
func rest_place() -> Vector3:
	if dead or _lost_t > 0.0 or (state == "swim" and sink_t > 0.0):
		return safe
	if state == "swim":
		return Vector3(pos.x, water_surface_at(pos.x, pos.z), pos.z)
	if grounded:
		return pos
	var from := wind_bank + Vector3.UP * 1.5 if wind_landing and wind_bank.is_finite() else pos
	for r: float in [0.0, 1.5, 3.0, 5.0, 8.0]:
		for i in (8 if r > 0.0 else 1):
			var q := from + Vector3(sin(TAU * i / 8.0), 0.0, cos(TAU * i / 8.0)) * r
			q.y = _rest_y(q.x, q.z, from.y + 0.3)
			if ground_normal.y > 0.7 and _firm(q):
				return q
	return Vector3(from.x, _rest_y(from.x, from.z, from.y), from.z)


## Room for her, and ground round her feet: not the top of a trunk or a post she never climbed.
func _firm(feet: Vector3) -> bool:
	if _guarded and not _world.fit(feet, RADIUS, HEIGHT):
		return false
	var held := 0
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		if world_is_water(feet.x, feet.z) or not ray(feet + d * 0.45 + Vector3.UP * 0.6, feet + d * 0.45 + Vector3.DOWN * 0.7).is_empty():
			held += 1
	return held >= 3


func set_control(on: bool) -> void:
	control = on
	if not on:
		vel.x *= 0.2
		vel.z *= 0.2


func toggle_broom() -> bool:
	if not on_broom:
		return mount_broom()
	return broom.request_landing() or dismount_broom()


func touch_broom_floor() -> bool:
	var down := Vector3.DOWN * 0.135
	if not body.test_move(body.global_transform, down, _kc) or _kc.get_local_shape() == _broom_guard:
		return false
	var travel := _kc.get_travel()
	var normal := _walkable_contact(_kc.get_normal(), pos + travel)
	if normal.y < cos(body.floor_max_angle):
		return false
	body.move_and_collide(travel)
	ground_normal = normal
	ground_y = pos.y
	return true


func mount_broom() -> bool:
	if on_broom or dead:
		return false
	if not ability("broom"):
		toast("player.noBroom")
		return false
	var bells = G.sys("windbells")
	if bells and not bells.allow_mount(pos):
		return false
	var from_ground := grounded
	set_state("broom")
	broom.mount(from_ground)
	if from_ground:
		act("broom_mount", {"restart": true})
	else:
		act("sit_broom", {"fade": 0.18})
	return true


func land_on_wind(bank_target := Vector3.INF) -> void:
	if on_broom:
		broom.dismount("wind")
	elif not gliding:
		return
	set_state("glide")
	wind_landing = true
	wind_bank = bank_target
	if wind_bank.is_finite():
		vel = Vector3.ZERO
	vel = vel.limit_length(6.0)
	vel.y = 0.0 if wind_bank.is_finite() else -2.0
	fx("feathers", pos + Vector3.UP, {"scale": 1.1, "color": Color("ffe9a8")})
	sfx("chime")


func dismount_broom(reason: String = "manual") -> bool:
	if not on_broom:
		return false
	broom.dismount(reason)
	if reason == "water":
		body.global_position.y = water_surface_at(pos.x, pos.z)
		set_state("swim")
		_splash(0.6)
	elif reason == "ground":
		set_state("ground")
		vel = Vector3.ZERO
		act("broom_dismount", {"fade": 0.08, "restart": true, "next": "move"})
	else:
		set_state("air")
		act("broom_dismount" if reason == "manual" else "fall", {"fade": 0.08, "restart": true})
	return true


## Play an action (logical clip state). opts { lock, face (Vector3), face_aim, speed, layer, fade, restart, next }.
func play_action(name: String, o: Dictionary = {}) -> bool:
	if name == "guard_end" or name == "stop":
		if name == "guard_end":
			guarding = false
		if actor:
			actor.stop("upper", 0.15)
		return true
	if name == "guard":
		guarding = true
	if name == "death":
		_die(o)
		return true
	if not actor or not actor.has(name):
		return false
	if o.has("lock"):
		lock_t = maxf(lock_t, float(o.lock))
	if o.get("face") is Vector3:
		var d: Vector3 = o.face - pos
		if d.x * d.x + d.z * d.z > 1e-4:
			face_yaw = atan2(d.x, d.z)
			face_aim_t = 0.5
	elif o.get("face_aim", name.begins_with("cast")):
		face_yaw = null
		face_aim_t = maxf(face_aim_t, 0.55)
	var def: Dictionary = actor.def_of(name)
	var layer: String = o.get("layer", def.get("layer", "full"))
	if layer == "full" and (on_broom or state == "swim" or not grounded):
		layer = "upper"
	if layer == "full" and not def.get("loop", false) and not o.has("lock"):
		lock_t = maxf(lock_t, 0.35)
	var oo := o.duplicate()
	oo.layer = layer
	if not oo.has("restart"):
		oo.restart = not def.get("loop", false)
	return actor.play(name, oo)


func set_outfit(id: String, quiet: bool = false) -> bool:
	return await wardrobe.set_outfit(id, quiet)


func revive(at = null) -> void:
	if at is Vector3:
		put(at)
	dead = false
	hp = max_hp
	mana = maxf(mana, max_mana * 0.6)
	lock_t = 0.9
	invuln = 2.5
	dead_t = 0.0
	sink_t = 0.0
	stam.fill()
	act("revive", {"fade": 0.05, "next": "idle"})
	if actor:
		actor.clear_expressions()
	G.emit("player:respawn", {})


func respawn() -> void:
	if dead:
		_tally("deaths", 1.0)
		revive(safe)


## The journey's running totals (save.state.stats): metres travelled, falls. The end card reads them.
func _tally(key: String, n: float) -> void:
	var sv = G.sys("save")
	if sv == null or not sv.started:
		return
	if not (sv.state.get("stats") is Dictionary):
		sv.state["stats"] = {}
	sv.state.stats[key] = float(sv.state.stats.get(key, 0.0)) + n


func _die(o: Dictionary = {}) -> void:
	if dead:
		return
	dead = true
	hp = 0.0
	if on_broom:
		broom.dismount("death")
	if state != "swim":
		set_state("ground" if grounded else "air")
	if actor:
		actor.stop("upper", 0.1)
		actor.set_expression("sorrow", 0.8)
	act("death", {"fade": 0.1})
	dead_t = 0.0
	guarding = false
	G.emit("player:died", {"element": o.get("element"), "from": o.get("from")})


# ---- state helpers --------------------------------------------------------------------------------------------------

func set_state(s: String) -> void:
	if state == s:
		return
	var prev := state
	if prev == "climb":
		climb_pose.release()
	state = s
	wind_landing = false
	wind_bank = Vector3.INF
	grounded = s == "ground"
	on_broom = s == "broom"
	if _broom_guard and (prev == "broom" or on_broom):
		if on_broom:
			_ride_contact(yaw, 0.0)
		_broom_guard.disabled = not on_broom
		_feet(not on_broom)
	var gl := s == "glide"
	if gl != gliding:
		gliding = gl
		G.emit("player:glide", {"on": gl})
		if gl:
			sfx("wings_open")
	if prev == "swim" and s != "swim":
		swim_t = 0.0
		sink_t = 0.0
		dive_dip = 0.0
	if s != "climb":
		climb.kind = ""
	if s != "air" and s != "ground":       # caught in the air: neither the fall nor the dodge before it goes on
		fall_max_vy = 0.0
		dodge_t = 0.0
	if s != "air" and s != "glide":        # something holds her up: the second jump and the air dodge are hers again
		air_jumps = 1
		air_dodge = true


## Field walls and fences are there for her feet only. Coming down from the broom into one she stands on it.
func _feet(on: bool) -> void:
	var mask := WORLD_MASK | (LowWalls.LAYER if on else 0)
	body.collision_mask = mask
	_rq.collision_mask = mask
	if on:
		var top := ground_y_at(pos.x, pos.z, pos.y + 1.2)
		if top > pos.y + STEP and top < pos.y + 1.2:
			body.global_position.y = top


## Running at a field wall or a fence she hops over it in stride; leaning against one, after a moment.
func _low_ahead(dt: float, I: Dictionary) -> bool:
	if state != "ground" or I.wish < 0.5 or guarding or dodge_t > 0.0 or not control:
		_lean = 0.0
		return false
	var from := pos + Vector3.UP * (STEP + 0.12)
	var run := maxf(0.0, vel.x * I.wx + vel.z * I.wz)
	_low_q.from = from
	_low_q.to = from + Vector3(I.wx, 0.0, I.wz) * (RADIUS + 0.1 + HOP * run)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(_low_q)
	if hit.is_empty() or -(hit.normal.x * I.wx + hit.normal.z * I.wz) < 0.55:
		_lean = 0.0
		return false
	_lean += dt
	return run > 2.0 or _lean > HOP_LEAN


func _splash(power: float) -> void:
	if splash_cd > 0.0:
		return
	splash_cd = 0.25
	var at := Vector3(pos.x, water_surface_at(pos.x, pos.z) + 0.1, pos.z)
	var water = G.sys("water")
	if water and water.has_method("spray"):
		water.spray(at, clampf(power, 0.3, 2.0))
	else:
		fx("splash", at, {"power": clampf(power, 0.3, 2.0), "scale": 0.6 + power * 0.5})
	sfx("splash", clampf(power, 0.3, 1.0))
	G.emit("player:splash", {"pos": at, "power": power})


# ---- per tick -------------------------------------------------------------------------------------------------------

func _read_input(mobile := true) -> Dictionary:
	var inp = G.sys("input")
	var I := _I
	var ok := mobile and G.mode == "play" and control and not dead and lock_t <= 0.0 and stun_t <= 0.0
	I.mx = inp.move_x if ok and inp else 0.0
	I.my = inp.move_y if ok and inp else 0.0
	# Auto-forward (toggle, web #49): one press walks forward, the next stops it; forward or back cancels it. Losing
	# control (dialogue, a cutscene, a menu, death, a stun) clears it; a short action lock (lock_t) only pauses it.
	if G.mode != "play" or not control or dead or stun_t > 0.0:
		auto_fwd = false
	elif ok and inp:
		if inp.pressed("autoForward"):
			auto_fwd = not auto_fwd
		if inp.held("back") or inp.held("forward"):
			auto_fwd = false
		if auto_fwd:
			I.my = maxf(I.my, 1.0)
	I.sprint = ok and inp != null and inp.held("sprint")
	# sprint: hold or toggle (settings); a menu keeps the latch, death does not
	if dead:
		sprint_on = false
	if ok and inp and inp.sprint_mode == "toggle":
		if inp.pressed("sprint"):
			sprint_on = not sprint_on
		I.sprint = sprint_on
	elif ok and inp:
		sprint_on = inp.held("sprint")
	I.jump_p = ok and inp != null and inp.pressed("jump")
	I.jump_h = ok and inp != null and inp.held("jump")
	I.jump_r = inp != null and inp.released("jump")
	I.down = ok and inp != null and inp.held("descend")
	I.dodge = ok and inp != null and inp.pressed("dodge")
	I.broom = ok and inp != null and inp.pressed("broom")
	I.heal = ok and inp != null and inp.pressed("heal")
	# camera-relative wish direction
	var cam = G.sys("camera")
	var cy: float = cam.yaw if cam else 0.0
	var fx_ := -sin(cy)
	var fz := -cos(cy)
	var rx := cos(cy)
	var rz := -sin(cy)
	var wx: float = fx_ * I.my + rx * I.mx
	var wz: float = fz * I.my + rz * I.mx
	var l := Vector2(wx, wz).length()
	if l > 1e-4:
		wx /= l
		wz /= l
	I.wx = wx
	I.wz = wz
	I.wish = minf(1.0, l) if l > 1e-4 else 0.0
	return I


func _physics_process(dt: float) -> void:
	if body == null or dt <= 0.0:
		return
	_prev_pos = _cur_pos
	_tick(dt)
	_cur_pos = body.global_position
	# Resolve sound on the same contact phase as the boots, using actual
	# travel after the physics sweep. A held key at a wall is silent.
	var metres := Vector2(_cur_pos.x - _prev_pos.x, _cur_pos.z - _prev_pos.z).length()
	if metres < 2.0 and G.mode == "play":   # (more in one tick is a script carrying her, not travel)
		_way += metres
		if _way > 20.0:
			_tally("distance", _way)
			_way = 0.0
	var step := footsteps.advance(metres, dt,
		state == "ground" and not on_slide and not holding and not dead and dodge_t <= 0.0,
		actor is Actor and actor._move_back)
	if step >= 0:
		G.emit("player:step", {"surface": "water" if wade else _surface(), "speed": speed, "left": step == 1})
	if actor is Actor and actor.pose:
		if state == "climb" and not dead:
			climb_pose.sample(self, actor.pose, dt)
		elif actor.pose.climbing:
			climb_pose.release()
		if actor.pose.motion:
			var ride = actor.pose.motion.ride
			ride.intent = broom.look if on_broom else 0.0
			ride.loading = (1.0 - smoothstep(0.18, 0.43, broom.flight_t)) if on_broom and broom.launch else 0.0
			ride.landing = broom.settle if on_broom else 0.0
			# The skeleton restores clip transforms between modifier passes.
			# Sample the incoming ankle curve for Jolt, not that stale clip.
			footsteps.sample(1.0, actor.asset_id)
			actor.pose.motion.steps = footsteps
		if not _bench.is_finite():
			actor.pose.sample_feet(self, dt)
		# Airflow is visual only. Read actual travel so the cloth relaxes against a wall.
		var motion := (_cur_pos - _prev_pos) / maxf(dt, 0.001)
		actor.air_velocity = motion.limit_length(32.0) if motion.length_squared() < 2500.0 and state != "swim" else Vector3.ZERO


func _tick(dt: float) -> void:
	holding = false
	_tread_time -= dt
	if _tread_time <= 0.0:
		tread = Vector4.ZERO
	invuln = maxf(0.0, invuln - dt)
	iframes = maxf(0.0, iframes - dt)
	lock_t = maxf(0.0, lock_t - dt)
	stun_t = maxf(0.0, stun_t - dt)
	land_lock = maxf(0.0, land_lock - dt)
	dodge_cd = maxf(0.0, dodge_cd - dt)
	face_aim_t = maxf(0.0, face_aim_t - dt)
	if face_aim_t <= 0.0:
		face_yaw = null
	coyote = maxf(0.0, coyote - dt)
	buffer = maxf(0.0, buffer - dt)
	splash_cd = maxf(0.0, splash_cd - dt)
	climb_cd = maxf(0.0, climb_cd - dt)
	if exp_t > 0.0:
		exp_t -= dt
		if exp_t <= 0.0 and actor:
			actor.clear_expressions()
	if dead:
		dead_t += dt
		vel.x = Broom.damp(vel.x, 0.0, 4.0, dt)
		vel.z = Broom.damp(vel.z, 0.0, 4.0, dt)
		if state == "air" or state == "glide":
			if state == "glide":
				set_state("air")
			_integrate(dt, _zero_input())
		if dead_t > LIE_T:
			respawn()
		_after_move(dt)
		return
	var pace := _stride_factor()
	# Suppress steering and mount requests before dispatching by movement mode.
	var I := _read_input(pace > 0.0)
	# In the clearing she may choose to leave the butterfly. Keep
	# the first movement and free the visual root in the same tick.
	if _on_grass and (I.wish > 0.01 or I.dodge or I.jump_p or I.broom or not grounded or actor.current != "sit_ground"):
		stage_seat()
	if I.jump_p and not on_broom:
		buffer = BUFFER
	jump_held_t = jump_held_t + dt if I.jump_h else 0.0
	var bells = G.sys("windbells") if on_broom or gliding or I.broom else null
	if bells and (on_broom or gliding):
		bells.catch_broom(self)
	if I.broom:
		toggle_broom()
	_bite_t = maxf(0.0, _bite_t - dt)
	if I.heal and _bite_t <= 0.0 and (state == "ground" or state == "air"):
		var bag = G.sys("collect")
		if bag and bag.eat():
			_bite_t = BITE
	match state:
		"broom":
			_BIN.mx = I.mx; _BIN.my = I.my; _BIN.up = I.jump_h; _BIN.down = I.down; _BIN.boost = I.sprint
			var res := broom.fly(dt, _BIN)
			if res == "dive":
				# a skimming dive into deep water: she goes in with the broom's way on and surfaces swimming
				var sp := Vector2(vel.x, vel.z).length()
				body.global_position.y = water_surface_at(pos.x, pos.z)
				set_state("swim")
				vel = Vector3(vel.x * 0.4, 0, vel.z * 0.4)
				dive_dip = clampf(sp / 12.0, 0.8, 1.6)
				splash_cd = 0.0
				_splash(clampf(sp / 10.0, 1.0, 2.0))
				G.emit("player:dive", {"speed": sp, "from": "broom"})
			elif res == "landed":
				var p := pos
				if world_is_water(p.x, p.z) and ground_y_at(p.x, p.z, p.y + 0.3) < water_surface_at(p.x, p.z) - SWIM_DEPTH:
					body.global_position.y = water_surface_at(pos.x, pos.z)
					set_state("swim")
					_splash(0.6)
				else:
					set_state("ground")
					squash_v -= 0.46
					# The approach has already moved this tick. Consume the
					# current input without doing a second physics integration.
					if I.dodge:
						_start_dodge(I)
					_step_ground(dt, I, pace)
			if bells and on_broom:
				bells.catch_broom(self)
			boosting = broom.boosting
		"swim":
			_step_swim(dt, I)
			if state == "swim" and I.dodge and sink_t <= 0.0 and stam.spend(Stamina.STROKE):
				vel.x += sin(yaw) * 4.0
				vel.z += cos(yaw) * 4.0
				_splash(0.4)
				G.emit("player:stroke", {})
			if state == "swim" and sink_t <= 0.0:
				Climb.try_grab(self, I, dt, "swim")
		"climb":
			Climb.step(dt, self, I)
			if state == "climb" and world_is_water(pos.x, pos.z) and pos.y < water_surface_at(pos.x, pos.z) - 0.3:
				body.global_position.y = water_surface_at(pos.x, pos.z)
				set_state("swim")
				_splash(0.4)
		"glide":
			_step_glide(dt, I)
			if state == "glide" and not wind_landing:
				stam.drain(Stamina.GLIDE, dt)
				if not I.jump_h or not ability("wings") or winded:
					set_state("air")
				else:
					Climb.try_grab(self, I, dt, "glide")
		_:
			_step_ground_air(dt, I, pace)
	boosting = on_broom and broom.boosting
	_after_move(dt)
	_animate(dt, I)


func _zero_input() -> Dictionary:
	return {"mx": 0.0, "my": 0.0, "wx": 0.0, "wz": 0.0, "wish": 0.0, "sprint": false, "jump_p": false, "jump_h": false,
		"down": false, "dodge": false}


func _stride_factor() -> float:
	var elements = G.sys("elements")
	if elements != null and elements.has_method("speed_mul"):
		var k: float = elements.speed_mul(elements.player_r)
		return 1.0 if sure_foot and k > 0.0 else k
	return 1.0


func _step_ground_air(dt: float, I: Dictionary, pace: float) -> void:
	if state == "air":
		air_t += dt
		fall_max_vy = maxf(fall_max_vy, -vel.y)
	else:
		air_t = 0.0
	# Keep gravity and impact bookkeeping active through a freeze.
	if pace <= 0.0:
		buffer = 0.0
		dodge_t = 0.0
		_step_ground(dt, I, 0.0)
		_integrate(dt, I)
		_water_entry()
		return
	var hop := buffer <= 0.0 and _low_ahead(dt, I)
	if hop:
		buffer = BUFFER
	var jumped := _try_jump(hop)
	if not jumped and state == "air" and I.jump_p and coyote <= 0.0:
		if air_jumps > 0:
			jumped = _air_jump(I)
		elif ability("wings"):
			_start_glide(true)
	if state == "air" and not jumped:
		if not I.jump_h and vel.y > 0.0 and not jump_cut and not _hop:
			jump_cut = true
		# hold jump while falling -> unfold the wings
		if I.jump_h and ability("wings") and vel.y < -1.0 and jump_held_t > 0.22 and air_t > 0.25:
			_start_glide()
	if state == "glide":
		return
	if I.dodge:
		_start_dodge(I)
	_step_ground(dt, I, pace)
	_integrate(dt, I)
	if state == "ground" or state == "air":
		Climb.try_grab(self, I, dt, state)
	_water_entry()


func _water_entry() -> void:
	# water entry from ground / air
	var p := pos
	var sea := water_surface_at(p.x, p.z)
	if state != "swim" and state != "climb" and world_is_water(p.x, p.z):
		if ground_y < sea - SWIM_DEPTH and p.y < sea - 0.25:
			var v := -vel.y
			body.global_position.y = sea
			vel = Vector3(vel.x * 0.5, 0, vel.z * 0.5)
			set_state("swim")
			dive_dip = clampf(v / 12.0, 0.0, 1.6)   # a fall into deep water goes under for a moment (never hurts)
			_splash(clampf(v / 8.0, 0.4, 2.0))
			if v > 9.0:
				G.emit("player:dive", {"speed": v, "from": "air"})
	wade = state == "ground" and ground_y < sea - 0.25 and ground_y > sea - SWIM_DEPTH - 0.1
	if state == "ground":
		coyote = COYOTE


func _step_ground(dt: float, I: Dictionary, pace: float = 1.0) -> void:
	var air := state == "air" or state == "glide"
	# sprinting costs stamina; winded she cannot sprint and trudges a little slower
	var sprint: bool = I.sprint and not air and pace > 0.0 and stam.can()
	if sprint and I.wish > 0.0:
		stam.drain(Stamina.SPRINT, dt)
	var max_v := SPRINT if sprint or (air and I.sprint and not winded) else WALK   # a running jump keeps its pace
	if winded:
		max_v *= 0.8
	if wade and not sure_foot:
		max_v *= 0.68
	if guarding:
		max_v *= 0.45
	max_v *= move_mul * pace
	var tvx: float = I.wx * max_v * I.wish
	var tvz: float = I.wz * max_v * I.wish
	var acc := AIR_ACCEL if air else (ACCEL if I.wish > 0.0 else DECEL)
	if not air and I.wish > 0.0 and vel.x * tvx + vel.z * tvz < 0.0:
		acc *= 1.6   # sharp reversal on the ground: brake harder
	var dvx := tvx - vel.x
	var dvz := tvz - vel.z
	var dl := Vector2(dvx, dvz).length()
	var stp := acc * dt
	if dodge_t <= 0.0 and slide_t <= 0.0:
		if dl <= stp:
			vel.x = tvx
			vel.z = tvz
		elif not (air and I.wish <= 0.0):
			vel.x += dvx / dl * stp
			vel.z += dvz / dl * stp
	sprinting = sprint and I.wish > 0.0
	# facing
	# Keep velocity camera-relative while the upper body presents the wand.
	# The locomotion blend below already has backpedal and strafe variants.
	var face_t = face_yaw if face_aim_t > 0.0 else null
	var casting := (face_aim_t > 0.0 or guarding) and control and G.mode == "play"
	if face_t == null:
		var cb = G.sys("combat")
		var lt = cb.get("lock_target") if cb else null
		if lt and (state == "ground" or casting) and not lt.get("dead"):
			var lp: Vector3 = lt.get("pos")
			face_t = atan2(lp.x - pos.x, lp.z - pos.z)
		elif casting and aim.get("dir") is Vector3:
			var line: Vector3 = aim.dir
			if line.x * line.x + line.z * line.z > 0.0001:
				face_t = atan2(line.x, line.z)
	if face_t == null and I.wish > 0.0:
		face_t = atan2(I.wx, I.wz)
	if face_t != null and dodge_t <= 0.0:
		var facing := Broom.damp_angle(yaw, face_t, 19.0 if casting else (AIR_TURN if air else TURN), dt)
		# Limit rotation across a planted foot. Velocity, aim and dodge
		# remain responsive even during a complete reversal.
		if not casting and not air:
			var step := lerpf(9.2, 14.0, smoothstep(0.0, 5.0, speed)) * dt
			facing = yaw + clampf(facing - yaw, -step, step)
		yaw = facing


func _integrate(dt: float, I: Dictionary) -> void:
	var p := pos
	# dodge drive
	if dodge_t > 0.0:
		var k := 1.0 - dodge_t / DODGE_TIME
		var v := DODGE_DIST * 1.5 / DODGE_TIME * (1.0 - k * k)
		vel.x = dodge_dir.x * v
		vel.z = dodge_dir.z * v
		dodge_t -= dt
		if dodge_t <= 0.0:
			vel.x = dodge_dir.x * 4.5
			vel.z = dodge_dir.z * 4.5
	# steep slope slide (steer across the fall line), and a slide on purpose: {descend} held running downhill over ~17°
	if state == "ground":
		var n := ground_normal
		var sl := acos(clampf(n.y, -1.0, 1.0))
		var h := Vector2(n.x, n.z).length()
		if h > 1e-4:
			var dx := n.x / h
			var dz := n.z / h
			if not slide_on and I.down and sl > 0.3 and vel.x * dx + vel.z * dz > 3.0 and dodge_t <= 0.0:
				slide_on = true
				G.emit("player:slide", {"on": true})
			if slide_on and (not I.down or (sl < 0.12 and speed < 4.0) or speed < 1.2):
				slide_on = false
				G.emit("player:slide", {"on": false})
			if sl > SLIDE_SLOPE or slide_on:
				var a := GRAVITY * sin(sl) * (0.75 if slide_on else 0.9)
				vel.x += dx * a * dt
				vel.z += dz * a * dt
				if I.wish > 0.0:
					var side: float = I.wx * dz - I.wz * dx
					vel.x += dz * side * 5.0 * dt
					vel.z -= dx * side * 5.0 * dt
				if slide_on:
					var sp := Vector2(vel.x, vel.z).length()
					var kk := (1.0 - 0.2 * dt) * (16.0 / sp if sp > 16.0 else 1.0)
					vel.x *= kk
					vel.z *= kk
				slide_t = maxf(slide_t, 0.12 if slide_on else 0.25)
		elif slide_on:
			slide_on = false
	elif slide_on:
		slide_on = false
	if slide_t > 0.0:
		slide_t -= dt
	on_slide = slide_t > 0.0
	# gravity
	if state == "air":
		var g := GRAVITY
		if vel.y < 0.0:
			g *= FALL_MUL
		elif jump_cut:
			g *= CUT_MUL
		vel.y = maxf(-MAX_FALL, vel.y - g * dt)
	var ground := state == "ground"
	var before := p
	var v := Vector3(vel.x, vel.y if not ground else 0.0, vel.z)
	var ceiling := move_body(v, 0.62 if ground else 0.0)
	# test_move does not change move_and_slide's contacts. A successful step
	# already has its own floor. Do not copy the old wall's zero speed or mark
	# the character airborne for a tick at the top of each stair.
	if ground and body.is_on_wall() and _step_up(before, dt):
		ground_y = pos.y
		vel.y = 0.0
		return
	# A mantle or a manual step can end flush with a tread and with no
	# previous slide contact. Reacquire support before entering coyote time.
	if ground and not body.is_on_floor():
		body.apply_floor_snap()
	if body.is_on_wall():
		vel.x = body.velocity.x
		vel.z = body.velocity.z
	p = pos
	var stuck := not body.is_on_floor() and (ground or vel.y < -1.0) and before.distance_squared_to(p) < 6e-5
	_jam_t = _jam_t + dt if stuck else 0.0
	if ground:
		if body.is_on_floor():
			ground_normal = body.get_floor_normal()
			# Remove the continuous slope component. Ease just the discontinuity
			# in height when the floor snap descends to a lower tread.
			var drop := (before - p).dot(ground_normal) / maxf(ground_normal.y, 0.45)
			if not on_slide and drop > 0.055 and drop <= 0.63:
				_step_weight(minf(0.31, step_vis + drop * 0.78))
				squash_v -= minf(0.66, drop * 1.55)
			vel.y = 0.0
		elif not _hold_ground(p, true, dt) and _jam_t <= JAM_T:
			# no floor within the snap: she leaves the ground (coyote time to jump)
			set_state("air")
			coyote = COYOTE
			vel.y = minf(vel.y, 0.0)
	elif state == "air":
		if body.is_on_floor() and vel.y <= 0.0:
			ground_normal = body.get_floor_normal()
			_land(-vel.y)
		elif ceiling and vel.y > 0.0:
			vel.y = 0.0
		elif _jam_t > JAM_T:
			# wedged between two steep faces: what holds her up is as good as a floor, she can stand on it and jump
			ground_normal = Vector3.UP
			_land(0.0)
		elif not _hold_ground(p, false, dt) and stuck:
			vel.y = -1.5
	p = pos
	ground_y = ground_below(p.x, p.z, p.y) if not body.is_on_floor() else p.y
	if body.is_on_floor():
		ground_normal = _walkable_contact(body.get_floor_normal())


## A round capsule rolling over a square edge produces an apparent ramp,
## sometimes steep enough to trigger a slide. Only classify the edge as
## a step when two independent vertical rays find level treads.
func _walkable_contact(normal: Vector3, feet: Vector3 = pos) -> Vector3:
	if normal.y > 0.996 or normal.y < 0.30:
		return normal
	var across := Vector3(normal.x, 0.0, normal.z).normalized()
	var edge := feet - across * (RADIUS * sqrt(1.0 - normal.y * normal.y))
	var high := ray(edge - across * 0.10 + Vector3.UP * 0.51, edge - across * 0.10 - Vector3.UP * 0.12)
	if high.is_empty() or high.normal.y < 0.985:
		return normal
	var low := ray(edge + across * 0.10 + Vector3.UP * 0.12, edge + across * 0.10 - Vector3.UP * 0.61)
	if low.is_empty() or low.normal.y < 0.985:
		return normal
	var rise: float = high.position.y - low.position.y
	if rise < 0.045 or rise > STEP + 0.02 or absf(high.position.y - feet.y - RADIUS * (1.0 - normal.y)) > 0.055:
		return normal
	tread = Vector4(across.x, high.position.y, across.z, edge.dot(across))
	tread_base = low.position.y
	_tread_time = 0.15
	return Vector3.UP


## Loading guard: the physics ground under her (the terrain tile's heightfield, the chunk's colliders; world.ground_ready)
## is not in yet: just after a teleport or a lake change, or on a slow machine whose frames carry several physics steps
## before the streaming catches up. Standing, she keeps standing at her height (lifted to the land's height_at if it
## rises under her while the heightfield is out). Falling, she falls as ever until she reaches height_at and lands there:
## the same _land (and fall damage) the heightfield gives her at that height. Never above the ground: no hold in the air
## or while rising, and over deep water the water takes her first (no colliders needed). Standing above the land (a
## bridge, a roof whose chunk is still loading) she is held HOLD_HIGH game seconds at most, then comes down to the land.
## A room floor under the terrain (a few city rooms) waits for its chunk where she is. Off ground / air states (broom,
## glide, swim, climb) it never runs; nor in the test arena. Returns true when it held her.
func _hold_ground(p: Vector3, standing: bool, dt: float) -> bool:
	if not _guarded or vel.y > 0.0 or _world.ground_ready(p.x, p.z):
		_hold_t = 0.0
		return false
	var land: float = _world.height_at(p.x, p.z)
	if not standing and p.y > land + 0.02:
		return false
	_hold_t += dt
	if standing and p.y > land + STEP and _hold_t > HOLD_HIGH:
		return false
	holding = true
	if p.y < land and not _world.ground_ready(p.x, p.z, true):
		body.global_position.y = land
	if standing:
		vel.y = 0.0
	else:
		_land(-vel.y)
	return true


## Step onto a ledge up to STEP high that move_and_slide stopped her at.
func _step_up(before: Vector3, dt: float) -> bool:
	var want := Vector3(vel.x, 0, vel.z) * dt
	var got := pos - before
	got.y = 0.0
	var rem := want - got
	if rem.length() < 0.002:
		return false
	var t := body.global_transform
	if body.test_move(t, Vector3(0, STEP, 0)):
		return false
	t.origin.y += STEP
	var fwd := rem.normalized() * maxf(rem.length(), 0.08)
	if body.test_move(t, fwd):
		return false
	t.origin += fwd
	if not body.test_move(t, Vector3(0, -STEP - 0.05, 0), _kc):
		return false
	# Bench seats support a deliberate jump, but walking up to a seated
	# speaker should not put a foot on their lap.
	var surface := _kc.get_collider()
	if surface is StaticBody3D and surface.has_meta(&"no_step"):
		return false
	if _kc.get_normal().y < cos(SLIDE_SLOPE):
		return false
	var ny := t.origin.y + _kc.get_travel().y
	var rise := ny - before.y
	# A round foot can already be on the corner while its bottom is
	# still well below it. Check the height at the contact, but move
	# only by the swept distance so ordinary stairs keep their weight.
	var lip := rise + RADIUS * (1.0 - _kc.get_normal().y)
	if rise < 0.02 or lip > STEP + 0.02:
		return false
	body.global_position = Vector3(t.origin.x, ny, t.origin.z)
	_step_weight(maxf(step_vis, 0.0) - minf(rise * 0.84, 0.39))
	ground_normal = _kc.get_normal()
	return true


## Load the bent knee, push from the tread, then settle. A new
## tread can interrupt the transfer without delaying movement.
func _step_weight(height: float) -> void:
	step_vis = height
	_step_height = height
	_step_time = 0.0
	_step_span = lerpf(0.17, 0.081, smoothstep(1.0, SPRINT, speed))


func _try_jump(hop := false) -> bool:
	if buffer <= 0.0:
		return false
	if state == "ground" or coyote > 0.0:
		buffer = 0.0
		coyote = 0.0
		_hop = hop
		set_state("air")
		vel.y = JUMP
		jump_cut = false
		jump_held_t = 0.0
		air_t = 0.0
		act("jump", {"restart": true, "next": "fall"})
		squash_v += 1.2
		if Vector2(vel.x, vel.z).length() > 6.0:
			fx("dust", pos + Vector3(0, 0.1, 0), {"power": 0.4, "scale": 0.6})
		if not hop:
			G.emit("player:jump", {"air": false})
		sfx("jump")
		return true
	return false


func _air_jump(I: Dictionary) -> bool:
	if air_jumps <= 0:
		return false
	air_jumps -= 1
	buffer = 0.0
	vel.y = AIR_JUMP
	if I.wish > 0.0:
		var sp := maxf(Vector2(vel.x, vel.z).length(), 4.0)
		vel.x = I.wx * sp
		vel.z = I.wz * sp
		yaw = atan2(I.wx, I.wz)
	jump_cut = false
	jump_held_t = 0.0
	act("air_jump", {"restart": true, "next": "fall"})
	fx("jump", pos + Vector3(0, 0.2, 0), {"color": Color("ffe9a8")})
	G.emit("player:jump", {"air": true})
	sfx("jump_air")
	return true


func _start_dodge(I: Dictionary) -> bool:
	if dodge_cd > 0.0 or dodge_t > 0.0:
		return false
	var air := state != "ground"
	if air and not air_dodge:
		return false
	var dx: float = I.wx if I.wish > 0.0 else -sin(yaw)
	var dz: float = I.wz if I.wish > 0.0 else -cos(yaw)
	dodge_dir = Vector3(dx, 0, dz)
	dodge_t = DODGE_TIME
	dodge_cd = DODGE_TIME + DODGE_CD
	iframes = DODGE_IFRAMES
	var cb = G.sys("combat")
	var locked: bool = cb != null and cb.get("lock_target") != null
	var faced := yaw
	if I.wish > 0.0 and not locked:
		yaw = atan2(dx, dz)
	if air:
		air_dodge = false
		vel.y = maxf(vel.y, 2.2)
	act("dodge", {"restart": true, "speed": 2.2 if air else 1.75, "way": dodge_dir.rotated(Vector3.UP, -yaw), "whip": angle_difference(yaw, faced)})
	if air:
		fx("dash", pos + Vector3(0, 0.7, 0), {"dir": dodge_dir})
	else:                       # the gust takes along what lies where she stood
		fx("petals" if _surface() == "grass" else "dust", pos + Vector3(0, 0.15, 0), {"scale": 0.8, "dir": dodge_dir})
		fx("dust_ring", pos, {"scale": 0.45, "power": 0.6})
	G.emit("player:dodge", {"dir": dodge_dir, "air": air})
	sfx("dodge")
	return true


func _land(fall_speed: float) -> void:
	var was_glide := state == "glide"
	set_state("ground")
	vel.y = 0.0
	jump_cut = false
	var fell := maxf(fall_speed, fall_max_vy)
	fall_max_vy = 0.0
	if fell > 3.5:
		G.emit("player:land", {"speed": fell})
		squash_v -= clampf(fell / 16.0, 0.05, 1.1) * 2.2
		var moving := Vector2(vel.x, vel.z).length() > 1.5
		if fell > 9.0:
			fx("land" if fell > 15.0 else "dust", pos + Vector3(0, 0.15, 0), {"power": clampf(fell / 14.0, 0.3, 2.0)})
		var cur: String = actor.current if actor else ""
		if not moving and dodge_t <= 0.0 and (not actor or not actor.busy or cur == "jump" or cur == "air_jump"):
			# Return directly to locomotion. Restoring the previous fall loop
			# for one frame snaps both empty hands back after a dismount.
			act("land_hard" if fell > 17.0 else ("land" if fell > 12.0 else "land_soft"), {"restart": true, "next": "move"})
		elif moving and fell > 12.0 and dodge_t <= 0.0:
			squash_v -= 1.2   # running landing: a deeper dip, no stop
		if fell > 12.0 and not moving:
			land_lock = 0.18
		sfx("land", clampf(fell / 15.0, 0.3, 1.0))
		if fell > 24.0 and not was_glide:
			take_damage(roundf((fell - 24.0) * 3.0), {"source": "fall"})
	elif was_glide:
		# the wings set her down: a soft knee, a ring of dust from the last beat
		squash_v -= 0.55
		fx("dust", pos + Vector3(0, 0.08, 0), {"power": 0.42, "scale": 0.8})
		sfx("land", 0.3)
		if dodge_t <= 0.0 and Vector2(vel.x, vel.z).length() < 3.0:
			act("land_soft", {"restart": true, "next": "move"})


func _start_glide(asked := false) -> void:
	if state != "air" or not stam.can():
		return
	# where a bell still sleeps the wind lends nothing; it says so only when she asks for the wings outright
	var bells = G.sys("windbells")
	if bells and bells.locked_at(pos) >= 0:
		if asked:
			bells.allow_mount(pos, "client.arts.wings.block")
		return
	set_state("glide")
	vel.y = maxf(vel.y, -3.0)
	fx("feathers", pos + Vector3(0, 1.2, 0), {"color": Color("ffe9a8"), "scale": 0.8})


func _step_glide(dt: float, I: Dictionary) -> void:
	var air = G.sys("winds")
	# in a warm column a lean to one side becomes a circle, as on the broom
	var round_ := 0.0
	if air and not wind_landing and absf(I.mx) > 0.25 and I.my >= 0.0:
		round_ = air.round_turn(pos, yaw, Vector2(vel.x, vel.z).length(), signf(I.mx))
	broom.carried = Broom.damp(broom.carried, 1.0 if round_ > 0.0 else 0.0, 4.0, dt)
	if I.wish > 0.0:
		var want := atan2(I.wx, I.wz)
		var d := angle_difference(yaw, want)
		var rate := -signf(I.mx) * round_ if round_ > 0.0 else clampf(d * 3.0, -GLIDE_TURN, GLIDE_TURN)
		yaw += rate * dt
		bank_t = clampf(-rate * 0.3, -0.6, 0.6)
	else:
		bank_t = 0.0
	var fwd := (GLIDE_SPEED if I.wish > 0.0 else 5.5) * (1.35 if I.sprint else 1.0) * (1.25 if I.down else 1.0)
	if wind_landing:
		fwd = 6.0 if I.wish > 0.0 else 0.0
	vel.x = Broom.damp(vel.x, sin(yaw) * fwd, 2.4, dt)
	vel.z = Broom.damp(vel.z, cos(yaw) * fwd, 2.4, dt)
	var lift := 0.0
	var tail := 0.0
	if not wind_landing and air:
		var w: Vector3 = air.under(pos + Vector3(0, 1, 0))
		lift = w.y
		tail = w.x * sin(yaw) + w.z * cos(yaw)
		vel.x += w.x * 0.6 * dt
		vel.z += w.z * 0.6 * dt
	wings_lift = Broom.damp(wings_lift, clampf(lift / 8.0, 0.0, 1.0), 3.0, dt)
	wings_tail = Broom.damp(wings_tail, clampf(tail / 7.0, -1.0, 1.0), 4.0, dt)
	var sink := -(GLIDE_SINK * (1.6 if I.sprint else 1.0) * (3.2 if I.down else 1.0))
	if wind_landing and wind_bank.is_finite():
		# Ease onto the nearest shelf in one continuous glide. Slow down before
		# touching down, so holding forward cannot carry her back into the sea.
		var gap := (wind_bank - pos) * Vector3(1, 0, 1)
		var drift := (gap * 2.8).limit_length(13.0)
		yaw = lerp_angle(yaw, atan2(gap.x, gap.z), minf(1.0, dt * 5.0))
		vel.x = Broom.damp(vel.x, drift.x, 11.0, dt)
		vel.z = Broom.damp(vel.z, drift.z, 11.0, dt)
		var shelf := maxf(wind_bank.y, height_at(pos.x + drift.x * 0.35, pos.z + drift.z * 0.35))
		sink = clampf((shelf + 3.2 - pos.y) * 2.0, -16.0, 9.0)
		if gap.length_squared() < 0.7:
			wind_bank = Vector3.INF
	elif wind_landing:
		var elevation := pos.y - maxf(height_at(pos.x, pos.z), sea_level())
		sink = -clampf(3.0 + elevation * 0.45, 3.0, 18.0)
	var vy_t := sink + lift * 1.1
	vel.y = Broom.damp(vel.y, minf(vy_t, 14.0), 2.2 if lift > 0.5 else 3.5, dt)
	# move (gravity off: the glide owns vertical speed)
	var ceiling := move_body(vel, 0.0)
	var p := pos
	if p.y > Broom.MAX_Y:
		body.global_position.y = Broom.MAX_Y
		vel.y = minf(0.0, vel.y)
	if ceiling:
		vel.y = minf(0.0, vel.y)
	ground_y = ground_below(p.x, p.z, p.y + 0.3)
	if body.is_on_floor() or p.y <= ground_y + 0.02:
		_land(maxf(0.0, -vel.y))
	elif world_is_water(p.x, p.z):
		var level := water_surface_at(p.x, p.z)
		if p.y < level + 0.05 and ground_y < level - SWIM_DEPTH:
			body.global_position.y = level
			set_state("swim")
			_splash(0.6)


func _step_swim(dt: float, I: Dictionary) -> void:
	var p := pos
	var sea := water_surface_at(p.x, p.z)
	# winded in deep water: she struggles, then sinks, and the water gives her back at the last bank she stood on
	if winded:
		sink_t += dt
		if sink_t > 0.7:
			vel.x = Broom.damp(vel.x, 0.0, 3.0, dt)
			vel.z = Broom.damp(vel.z, 0.0, 3.0, dt)
			body.global_position.y = Broom.damp(p.y, sea - 1.9, 1.6, dt)
			sink_warn -= dt
			if sink_warn <= 0.0:
				sink_warn = 0.45
				fx("splash", Vector3(p.x, sea + 0.05, p.z), {"scale": 0.35, "power": 0.3})
			if sink_t > SINK_T:
				_drown()
			return
	else:
		sink_t = 0.0
	var fast: bool = I.sprint and I.wish > 0.0 and stam.can()
	stam.drain(Stamina.SWIM_FAST if fast else Stamina.SWIM, dt)
	var max_v := SWIM_FAST if fast else SWIM
	vel.x = Broom.damp(vel.x, I.wx * max_v * I.wish, 3.2, dt)
	vel.z = Broom.damp(vel.z, I.wz * max_v * I.wish, 3.2, dt)
	if I.wish > 0.0:
		yaw = Broom.damp_angle(yaw, atan2(I.wx, I.wz), 5.0, dt)
	swim_t += dt
	# after a dive she is under for a moment and comes up
	dive_dip = Broom.damp(dive_dip, 0.0, 1.7, dt)
	var ty := Broom.damp(p.y, sea + sin(swim_t * 2.4) * 0.035 - dive_dip, 10.0 if dive_dip > 0.05 else 6.0, dt)
	move_body(Vector3(vel.x, (ty - p.y) / dt, vel.z), 0.0)
	vel.y = 0.0
	p = pos
	# wake ripples
	if I.wish > 0.0:
		_swim_wake.pos = Vector3(p.x, sea, p.z)
		_swim_wake.speed = speed
		G.emit("player:swim_wake", _swim_wake)
		var water = G.sys("water")
		if water and water.has_method("wake"):
			water.wake(_swim_wake.pos, clampf(speed / 5.0, 0.2, 1.0))
	# shallow: stand up
	var g := ground_below(p.x, p.z, p.y + 0.2)
	ground_y = g
	if g > sea - SWIM_DEPTH + 0.08 or (not world_is_water(p.x, p.z) and g > sea - 1.4):
		body.global_position.y = maxf(g, p.y - 0.4)
		set_state("ground" if g >= pos.y - 0.05 else "air")
		if state == "ground":
			body.global_position.y = g
	# jump out (climb a bank)
	if I.jump_p and state == "swim":
		set_state("air")
		vel.y = 6.6
		act("jump", {"restart": true, "next": "fall"})
		_splash(0.6)
		G.emit("player:jump", {"air": false, "water": true})


func _drown() -> void:
	sink_t = 0.0
	put(safe)
	stam.fill()
	take_damage(8.0, {"source": "drown", "dot": true})
	G.emit("player:drowned", {})


func _after_move(dt: float) -> void:
	var p := pos
	speed = Vector2(vel.x, vel.z).length()
	# remember a safe spot; recover from falling out of the world
	safe_t -= dt
	if state == "ground" and safe_t <= 0.0 and not on_slide and not holding and _jam_t <= 0.0 and not world_is_water(p.x, p.z) and ground_y > sea_level() - 0.3:
		safe = p
		safe_t = 0.5
	var o: Vector3 = _arena.origin if _arena and _world == _arena else Vector3.ZERO   # (the test arena stands off the island)
	_lost_t = _lost_t + dt if _under_everything(p) else 0.0
	if _lost_t > DARK_T or not is_finite(p.x + p.y + p.z) or p.y - o.y < -60.0 \
			or absf(p.x - o.x) > OUT_OF_WORLD or absf(p.z - o.z) > OUT_OF_WORLD:
		_lost_t = 0.0
		put(safe)
		take_damage(8.0, {"source": "fall"})
	if _set_t > 0.0:
		_set_t -= dt
		if state != "air" or dead:
			_set_t = 0.0
		elif _set_t <= 0.0:
			put(rest_place())
	var dark := _lost_t > 0.0 or (dead and dead_t > LIE_T - DARK_T) or (state == "swim" and sink_t > SINK_T - DARK_T)
	if dark != _dark:
		_dark = dark
		var ui = G.sys("ui")
		if ui:
			ui.dip(dark)
	# mana regen: daylight (a night floor) plus lit lanterns (fix2)
	if not (on_broom and broom.boosting):
		var env = G.sys("sky")
		var light := 1.0
		if env and "weather" in env:
			light = clampf(float(env.weather.get("sunlight", 1.0)) * (1.0 - float(env.weather.get("night", 0.0))), 0.0, 1.0)
		# (what a brew or a knot gives is for her feet: in the air the roads stay as long as they are)
		mana = minf(max_mana, mana + (maxf(MANA_NIGHT, MANA_DAY * light) if on_broom else maxf(mana_night, mana_day * light)) * dt)
	# stamina refills on firm ground and on the broom
	stam.tick(dt, state == "ground" or state == "broom")


## Falling under the land with no floor left below her: she has slipped out of the world.
func _under_everything(p: Vector3) -> bool:
	return _guarded and state == "air" and vel.y < -6.0 and p.y < _world.height_at(p.x, p.z) - 3.0 \
			and ray(p, p + Vector3.DOWN * 120.0).is_empty()


func _surface() -> String:
	var hit := ray(pos + Vector3(0, 0.3, 0), pos + Vector3(0, -0.5, 0))
	if hit.is_empty():
		return "grass"
	var c: Object = hit.collider
	if c and c.has_meta("surface"):
		return str(c.get_meta("surface"))
	if pos.y < sea_level() + 1.4:
		return "sand"
	return "grass"


## Pick the full-body state from movement (web animate()).
func _animate(dt: float, _I: Dictionary) -> void:
	if actor == null or dead or _bench.is_finite():
		return
	var a = actor
	var want = null
	var v := 0.0
	var leg_yaw := 0.0
	var back := false
	a.blend_w.glide_l = 0.0
	a.blend_w.glide_r = 0.0
	var yaw_rate := angle_difference(_anim_yaw, yaw) / dt if dt > 0.0 else 0.0
	_anim_yaw = yaw
	match state:
		"broom":
			if broom.settle > 0.0:
				pass
			elif not (a.busy and a.current == "broom_mount"):
				want = "broom_boost" if broom.boosting else "sit_broom"
		"swim":
			want = "swim" if speed > 0.6 else "swim_idle"
			v = speed
		"climb":
			want = null if climb.kind == "mantle" else "climb_hold"
		"glide":
			want = "glide"
			var b := clampf(-bank_t / 0.45, -1.0, 1.0)
			a.blend_w.glide_l = maxf(0.0, -b)
			a.blend_w.glide_r = maxf(0.0, b)
		"air":
			if a.current == "broom_dismount" and a.progress < 0.39:
				pass
			elif dodge_t > 0.0 or (a.busy and (a.current == "jump" or a.current == "air_jump" or a.current == "dodge")):
				want = null
			else:
				want = "fall"
		_:
			if dodge_t > 0.0:
				want = null
			elif a.current == "broom_dismount" and _I.wish > 0.0 and lock_t <= 0.0:
				want = "move"
				v = speed
			elif a.busy and (lock_t > 0.0 or speed < 0.6):
				want = null
			elif a.busy and (str(a.current).begins_with("land") or a.current == "broom_dismount") and speed < 1.5:
				want = null
			elif on_slide:
				want = "slide"
			else:
				want = "move"
				v = speed
				if v > 0.5:
					var rel := angle_difference(yaw, atan2(vel.x, vel.z))
					if absf(rel) > 1.95:
						back = true
						leg_yaw = clampf(angle_difference(PI, rel), -0.95, 0.95)
					else:
						leg_yaw = clampf(rel, -1.05, 1.05)
					if back:
						v *= 0.92
				elif v < 0.3 and absf(yaw_rate) > 1.3:
					v = minf(0.75, absf(yaw_rate) * 0.22)   # turn in place: little steps
	a.leg_yaw = leg_yaw
	if want == "move":
		a.move(v, back)
	elif want != null and a.current != want:
		a.play(want)
	if want == "swim" and a.current == "swim":
		a.set_ground_speed(v)
	a.exert = Broom.damp(a.exert, 1.0 if sprinting or (state == "swim" and speed > 3.5) else 0.0, 0.5 if sprinting else 0.12, dt)
	a.plant = clampf(1.0 - speed / 3.0, 0.0, 1.0) if state == "ground" and dodge_t <= 0.0 and not on_slide else 0.0


# ---- visuals (per rendered frame) -----------------------------------------------------------------------------------

static func landing_response(x: float, v: float, dt: float) -> Vector2:
	var c := cos(11.0 * dt)
	var s := sin(11.0 * dt) / 11.0
	return exp(-7.0 * dt) * Vector2(x * c + (v + 7.0 * x) * s, v * c - (7.0 * v + 170.0 * x) * s)


func _process(dt: float) -> void:
	if body == null:
		return
	if _bench.is_finite():
		return
	var f := Engine.get_physics_interpolation_fraction()
	visual_pos = _prev_pos.lerp(_cur_pos, f)
	_visual.global_position = visual_pos
	if actor is Actor and actor.pose and actor.pose.motion:
		footsteps.sample(f, actor.asset_id)
	if G.mode == "talk" and grounded and actor is Actor and actor.pose and actor.pose.attention.is_finite():
		var to: Vector3 = actor.pose.attention - visual_pos
		if to.x * to.x + to.z * to.z > 0.01:
			yaw = actor.pose.follow_yaw(yaw, atan2(to.x, to.z), dt)
	_visual.rotation = Vector3(0, yaw, 0)
	var yaw_rate := angle_difference(_prev_yaw, yaw) / dt if dt > 0.0 else 0.0
	_prev_yaw = yaw
	var bk := 0.0
	var pt := 0.0
	match state:
		"broom":
			bk = broom.bank
			pt = broom.pitch
		"glide":
			bk = bank_t
			pt = 0.18 + clampf(-vel.y * 0.02, -0.15, 0.2)
		"ground":
			var acc := (speed - prev_speed) / dt if dt > 0.0 else 0.0
			acc_f = Broom.damp(acc_f, acc, 10.0, dt)
			bk = clampf(-yaw_rate * speed * 0.012, -0.16, 0.16)
			pt = (0.07 if sprinting else 0.0) + clampf(acc_f * 0.0035, -0.11, 0.09)
			if not on_slide and ground_normal.y > 0.58:
				var uphill := -ground_normal.dot(Vector3(sin(yaw), 0.0, cos(yaw)))
				var across := ground_normal.dot(Vector3(cos(yaw), 0.0, -sin(yaw)))
				var moving := smoothstep(0.3, WALK, speed)
				pt += clampf(uphill * 0.21, -0.07, 0.125) * moving
				bk += clampf(across * 0.11, -0.075, 0.075) * moving
		"air":
			pt = 0.04 + minf(0.08, Vector2(vel.x, vel.z).length() * 0.012)
	prev_speed = speed
	bank = Broom.damp(bank, bk, 8.0, dt)
	pitch = Broom.damp(pitch, pt, 6.0, dt)
	# Exact damped oscillator x'' + 14 x' + 170 x = 0. A long render frame cannot pump a landing.
	var response := landing_response(squash, squash_v, dt)
	squash = clampf(response.x, -0.28, 0.25)
	squash_v = response.y
	_tilt.scale = Vector3(1.0 - squash * 0.5, 1.0 + squash, 1.0 - squash * 0.5)
	if _step_span > 0.0:
		_step_time += dt
		var stage := minf(1.0, _step_time / _step_span)
		var rise := _step_height < 0.0
		var load_k := sin(PI * stage) * minf(absf(_step_height) * 0.13, 0.035)
		step_vis = _step_height * (1.0 - smoothstep(0.0, 0.90 if rise else 0.75, stage)) - load_k
		if stage >= 1.0 or state != "ground":
			_step_span = 0.0
			step_vis = 0.0
	_tilt.position = Vector3(0, step_vis, 0)
	_tilt.rotation = Vector3(pitch, 0, bank)
	broom.visuals(dt, _broom_holder)
	if _broom_col and is_instance_valid(_broom_col):
		var riding := _broom_holder.visible and on_broom
		var hx := _broom_holder.global_transform.orthonormalized()
		if riding:
			_broom_col.global_transform = hx * BROOM_COL_XF
			_twigs_col.global_transform = hx * TWIGS_COL_XF
		elif _broom_col.position != BROOM_COL_PARK:
			_broom_col.position = BROOM_COL_PARK
			_twigs_col.position = BROOM_COL_PARK
		_seat_lift.w = Broom.damp(_seat_lift.w, 1.0 if riding else 0.0, 10.0, dt)
		_seat_drape.w = 1.0 if riding else 0.0
		(actor as Actor).seated_fold(_seat_lift.w)
		if _seat_lift.w > 0.001:
			_seat_lift.shaft = (actor as Actor).skeleton.global_transform.affine_inverse() * hx
			_seat_drape.shaft = _seat_lift.shaft
	_wings.update(dt, gliding and not wind_landing, self)
