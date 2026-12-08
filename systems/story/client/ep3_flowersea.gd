extends Node
## K5 · the flower sea's two states (docs/story/EXPANSION.md §3 K5; scripts docs/story/scripts/ep3-02.md, ep3-10.md).
## Built on the web port's setFade (flowers_beats.gd: world.set_fade dulls and droops the baked heads once per change):
## this adds what the heads turn toward and how they answer her, without touching a single instance on the CPU.
##
##   bloom  the first visit: the heads follow the live sun; within a few metres of her they turn a few degrees toward
##          her (lagged, so circling a patch shows it); wind sends a wave through them and a coloured whirl of petals up;
##          water lifts them straight and makes them shine for a while; a flame makes them curl away and close (they
##          never burn); ice frosts a patch white and bows it, then the frost sinks in from the edge to the middle and
##          the heads come back brighter than water left them (they drank it; a second time they also turn to her);
##          her feet part them.
##   grey   the return: dull and drooping (setFade 1); every head turns toward the siblings; they are brittle: her steps
##          crunch and break grey flakes off, wind lifts the flakes like ash and moves nothing else, water runs off,
##          a flame finds nothing that will take it, frost lies on them and melts slowly like on anything dead.
##
## How: the baked heads (world proto source "flowerSea:heads"; the look draws each as a clump of three life-size
## flowers of its band, systems/look/flower_sea.gd) get a copy of the look's own flower material whose shader has a
## vertex block added (world.set_source_material): it turns the whole clump about the stem top. Everything moves in
## that block from a few uniforms this node sets each frame (no per-instance CPU work, no allocation). The colour band
## under a point (picking flowers) comes from the baked instance colours, read once into a 2 m grid on a worker. The
## whirl and the broom's wake (flowers_beats.gd) are loose petals of the band they rise from (FlowerSea.petals).
##
##   var K = stage.sea      # S.layer.module("ep3").sea
##   K.state ("" | "bloom" | "grey") · K.set_state(s) · K.band_at(x, z) → 0 red · 1 blue · 2 yellow · 3 pale · 4 violet · -1
##   K.find(band, near: Vector3, r) → Vector3 | INF · K.look_at(p, k) (the heads' common target, grey) · K.clear_look()
##   K.wind(pos, dir, power) · K.water(pos) · K.fire(pos) · K.ice(pos) · K.step(pos) (a footstep) · K.inside(p)
##   K.responses · K.ice_age (s since the last ice)
##   K.hint(band, k) (the heads of one colour band near her lift and brighten: fail-forward hint while she searches)
##   K.grid_ready (the band grid is built) · K.hooked (the world took the material: the heads answer)

const FlowerSea = preload("res://systems/look/flower_sea.gd")
const SOURCE := "flowerSea:heads"
const CELL := 2.0
const SUN0 := Vector3(0.72, 0.59, 0.36)   # the web bake's fixed sun (flower-lands.js SUN)
const BAND_COL := [Color("c8352e"), Color("4f6fd0"), Color("f0c43a"), Color("f2ead8"), Color("9a6ec8")]

var stage
var state := ""
var grid_ready := false
var hooked := false
var responses := {}           # {"wind" | "water" | "fire" | "ice" | "step" | "look": count} what she has tried (lines read it)
var centre := Vector3(-1330.0, 0.0, 255.0)
var radius := 64.0

var _mat: ShaderMaterial
var _grid := PackedByteArray()    # band + 1 per cell (0 = no flower)
var _gx0 := 0.0
var _gz0 := 0.0
var _gn := 0
var _task := -1
var _cells: Array = []            # worker result: [grid, gx0, gz0, n, positions-by-band]
var _by_band: Array = [[], [], [], [], []]   # [PackedVector2Array] flower positions per band (picking, hints)
var _her_lag := Vector3(0, -1000, 0)
var _t := 0.0
var _gust_age := 99.0
var _water_age := 99.0
var _fire_age := 99.0
var ice_age := 99.0
var _ice_pos := Vector3.ZERO
var _gust_pos := Vector3.ZERO
var _water_pos := Vector3.ZERO
var _fire_pos := Vector3.ZERO
var _hint := Vector4(0, -1000, 0, 0)
var _hint_k := 0.0
var _look := Vector4(0, -1000, 0, 0)
var _whirl: CPUParticles3D
var _flakes: CPUParticles3D
var _drops: CPUParticles3D
var _root: Node3D
var _step_acc := 0.0
var _ramps := {}                  # band -> the whirl's colour ramp (built once each)
var _wakes := {}                  # band -> the broom wake's colour ramp
var _wake_band := -9
var _fb                           # flowers_beats.gd (its _petals: the broom's wake)
var _last_feet := Vector3.ZERO


func _init(st) -> void:
	stage = st
	name = "ep3_flowersea"


func setup_from(fb) -> void:
	_fb = fb
	if fb:
		centre = Vector3(fb.SEA.x, 0.0, fb.SEA.z)
		radius = fb.SEA.y


## "" (nothing near: uniforms parked), "bloom" or "grey".
func set_state(s: String) -> void:
	if s == state:
		return
	state = s
	if s == "":
		_park()
		return
	_build()
	_hook()
	if not grid_ready and _task < 0:
		_start_grid()
	if _mat:
		var grey := s == "grey"
		_mat.set_shader_parameter("e3_sun", 0.0 if grey else 1.0)
		_mat.set_shader_parameter("e3_stiff", 1.0 if grey else 0.0)
		_mat.set_shader_parameter("e3_her", Vector4(0, -1000, 0, 0.0 if grey else 0.17))
	if s == "bloom":
		clear_look()


func inside(p: Vector3) -> bool:
	return Vector2(p.x - centre.x, p.z - centre.z).length() < radius


# ---- the material on the baked heads ---------------------------------------------------------------------------------

func _hook() -> void:
	if hooked:
		return
	var W = G.sys("world")
	if W == null or not W.has_method("set_source_material"):
		return
	_mat = _make_material()
	if _mat == null:
		return
	W.set_source_material(SOURCE, _mat)
	hooked = true


func unhook() -> void:
	var W = G.sys("world")
	if hooked and W and W.has_method("set_source_material"):
		W.set_source_material(SOURCE, null)
	hooked = false


## The look's own flower material (its textures and knobs), its shader swapped for the flower shader with the K5
## vertex block: identical look, plus the motion.
func _make_material() -> ShaderMaterial:
	var m: ShaderMaterial = FlowerSea.head_material().duplicate()
	var sh := Shader.new()
	sh.code = patch_toon(FlowerSea.head_shader().code, false)
	m.shader = sh
	m.resource_name = "ep3 K5 flowerSea heads"
	_mat = m
	_park()
	return m


## A look shader (the flower heads', or the plain toon) with the K5 vertex block (static: tests compile it on its own).
## The block goes in at the shader's "// K5" line (after the flower shader builds the clump), else first in vertex().
static func patch_toon(code: String, double: bool) -> String:
	var c := code
	if double:
		c = c.replace("render_mode diffuse_lambert,", "render_mode cull_disabled, diffuse_lambert,")
	c = c.replace("varying vec3 v_wp;", "varying vec3 v_wp;\n" + K5_DECL)
	if c.find("\t// K5\n") >= 0:
		c = c.replace("\t// K5\n", K5_VERTEX)
	else:
		c = c.replace("void vertex() {\n", "void vertex() {\n" + K5_VERTEX)
	c = c.replace("\tALBEDO = c.rgb;", "\tc.rgb = mix(c.rgb * (1.0 + 0.45 * v_shine), vec3(0.86, 0.93, 1.0), 0.75 * v_frost);\n\tALBEDO = c.rgb;")
	return c


const K5_DECL := """
// ep3 K5 (systems/story/client/ep3_flowersea.gd): what the flower-sea heads turn toward and how they answer her
uniform vec4 e3_her = vec4(0.0, -1000.0, 0.0, 0.0);    // xyz her chest (lagged), w turn toward her (rad)
uniform vec4 e3_feet = vec4(0.0, -1000.0, 0.0, 0.0);   // xyz her feet, w part strength (rad)
uniform vec4 e3_look = vec4(0.0, -1000.0, 0.0, 0.0);   // xyz the point every head turns to (grey), w 0..1
uniform vec4 e3_gust = vec4(0.0, -1000.0, 0.0, 99.0);  // xyz centre, w age (s)
uniform vec4 e3_gust_d = vec4(1.0, 0.0, 1.0, 0.0);     // x z direction, y radius scale, w power
uniform vec4 e3_water = vec4(0.0, -1000.0, 0.0, 99.0); // xyz centre, w age (s)
uniform vec4 e3_fire = vec4(0.0, -1000.0, 0.0, 99.0);  // xyz centre, w age (s)
uniform vec4 e3_ice = vec4(0.0, -1000.0, 0.0, 99.0);   // xyz centre, w age (s)
uniform vec4 e3_ice_d = vec4(0.0, 5.0, 0.0, 0.0);      // x drink (1 bloom: the frost sinks in; 0 grey), y radius, z turn to her
uniform vec4 e3_hint = vec4(0.0, -1000.0, 0.0, 0.0);   // xyz centre, w strength (heads of one band glow)
uniform vec4 e3_hint_c = vec4(1.0, 1.0, 1.0, 0.0);     // rgb the band colour (linear), w tolerance
uniform float e3_sun = 1.0;                            // follow the live sun (bloom)
uniform float e3_stiff = 0.0;                          // grey: brittle, nothing bends
varying float v_shine;
varying float v_frost;

vec3 e3_rot(vec3 v, vec3 ax, float a) {
	return v * cos(a) + cross(ax, v) * sin(a) + ax * dot(ax, v) * (1.0 - cos(a));
}
// n turned toward t by at most a (rad)
vec3 e3_toward(vec3 n, vec3 t, float a) {
	vec3 ax = cross(n, t);
	float s = length(ax);
	if (s < 1e-4 || a <= 0.0) return n;
	float full = atan(s, dot(n, t));
	return e3_rot(n, ax / s, min(a, full));
}
"""

const K5_VERTEX := """
	{
		vec3 o = MODEL_MATRIX[3].xyz;
		mat3 M = mat3(MODEL_MATRIX);
		vec3 up0 = normalize(M[1]);
		vec3 n = up0;
		float scl = 1.0;
		v_shine = 0.0;
		v_frost = 0.0;
		float jit = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
		// the live sun (the bake leaned every head to one fixed sun)
		if (e3_sun > 0.0 && mv_sun_dir.y > 0.02) {
			vec3 l0 = normalize(vec3(0.3246, 1.0, 0.1623));   // flower-lands.js lean: (SUN.x .45, 1, SUN.z .45)
			vec3 l1 = normalize(vec3(mv_sun_dir.x * 0.45, 1.0, mv_sun_dir.z * 0.45));
			vec3 ax = cross(l0, l1);
			float s = length(ax);
			if (s > 1e-4) n = e3_rot(n, ax / s, atan(s, dot(l0, l1)) * e3_sun);
		}
		// her: a few degrees within a few metres
		float dh = distance(o.xz, e3_her.xz);
		n = e3_toward(n, normalize(e3_her.xyz - o), e3_her.w * (1.0 - smoothstep(2.5, 7.0, dh)));
		// the common point (grey: the siblings): turn the drooping heads round to face it
		if (e3_look.w > 0.0) {
			vec2 h = n.xz;
			vec2 tt = e3_look.xz - o.xz;
			if (dot(h, h) > 1e-5 && dot(tt, tt) > 1e-3) {
				float a = atan(h.x * tt.y - h.y * tt.x, dot(h, tt));
				n = e3_rot(n, vec3(0.0, -1.0, 0.0), a * e3_look.w * (0.85 + 0.15 * jit));
			}
			n = e3_toward(n, normalize(e3_look.xyz - o), 0.2 * e3_look.w);
		}
		float soft = 1.0 - e3_stiff;
		// her feet part them
		float df = distance(o.xz, e3_feet.xz);
		if (df < 1.1 && soft > 0.0) {
			vec3 away = normalize(vec3(o.x - e3_feet.x, 0.25, o.z - e3_feet.z) + vec3(0.0, 0.001, 0.0));
			n = e3_toward(n, away, e3_feet.w * soft * (1.0 - smoothstep(0.35, 1.1, df)));
		}
		// wind: a wave runs out from where it landed
		if (e3_gust.w < 2.2 && soft > 0.0) {
			float dg = distance(o.xz, e3_gust.xz);
			float front = e3_gust.w * 11.0;
			float band = exp(-pow((dg - front) / 2.6, 2.0)) * (1.0 - e3_gust.w / 2.2);
			vec3 push = normalize(vec3(e3_gust_d.x, 0.0, e3_gust_d.z) * 0.6 + normalize(vec3(o.x - e3_gust.x, 0.0, o.z - e3_gust.z) + vec3(0.001, 0.0, 0.0)) * 0.4);
			n = e3_toward(n, normalize(push + vec3(0.0, 0.15, 0.0)), 1.05 * band * e3_gust_d.w * (0.8 + 0.4 * jit));
		}
		// water: they lift straight up and shine, then settle back over six seconds
		if (e3_water.w < 7.0) {
			float dw = distance(o.xz, e3_water.xz);
			float k = (1.0 - smoothstep(4.0, 7.5, dw)) * smoothstep(0.0, 0.5, e3_water.w - jit * 0.4) * (1.0 - smoothstep(4.5, 7.0, e3_water.w));
			n = e3_toward(n, vec3(0.0, 1.0, 0.0), 1.4 * k * soft);
			scl *= 1.0 + 0.16 * k * soft;
			v_shine = max(v_shine, k * soft);
		}
		// a flame: they curl away from it and close (never burn)
		if (e3_fire.w < 6.0) {
			float dr = distance(o.xz, e3_fire.xz);
			float k = (1.0 - smoothstep(2.0, 5.0, dr)) * smoothstep(0.0, 0.35, e3_fire.w) * (1.0 - smoothstep(3.5, 6.0, e3_fire.w));
			vec3 away = normalize(vec3(o.x - e3_fire.x, -0.4, o.z - e3_fire.z) + vec3(0.001, 0.0, 0.0));
			n = e3_toward(n, away, 1.25 * k * soft);
			scl *= 1.0 - 0.32 * k * soft;
		}
		// ice: white at once and bowed stiff; bloom: the frost sinks in from the edge to the middle and each head comes
		// back brighter (drank it), a second time turning to her as well; grey: it lies there and melts slowly
		if (e3_ice.w < 9.0) {
			float di = distance(o.xz, e3_ice.xz);
			float inr = 1.0 - smoothstep(e3_ice_d.y * 0.7, e3_ice_d.y, di);
			float t_th = mix(3.8, 1.6, clamp(di / e3_ice_d.y, 0.0, 1.0)) + jit * 0.3;
			float thaw_b = smoothstep(t_th, t_th + 0.6, e3_ice.w);
			float thaw = mix(smoothstep(4.0, 9.0, e3_ice.w), thaw_b, e3_ice_d.x);
			float fr = inr * smoothstep(0.0, 0.4, e3_ice.w) * (1.0 - thaw);
			v_frost = max(v_frost, fr);
			n = e3_toward(n, normalize(n + vec3(0.0, -0.9, 0.0)), 0.45 * fr * soft);
			float drank = e3_ice_d.x * inr * thaw_b * (1.0 - smoothstep(t_th + 2.0, t_th + 5.0, e3_ice.w));
			v_shine = max(v_shine, 1.5 * drank);
			n = e3_toward(n, vec3(0.0, 1.0, 0.0), 0.5 * drank * soft);
			scl *= 1.0 + 0.18 * drank;
			n = e3_toward(n, normalize(e3_her.xyz - o), e3_ice_d.z * drank);
		}
		// the fail-forward hint: heads of one colour near her lift a little and glow
		if (e3_hint.w > 0.0) {
			vec3 dc = COLOR.rgb - e3_hint_c.rgb;
			float match_ = 1.0 - smoothstep(e3_hint_c.w * 0.6, e3_hint_c.w, length(dc));
			float k = match_ * e3_hint.w * (1.0 - smoothstep(6.0, 14.0, distance(o.xz, e3_hint.xz)));
			n = e3_toward(n, vec3(0.0, 1.0, 0.0), 0.9 * k);
			scl *= 1.0 + 0.25 * k;
			v_shine = max(v_shine, k * (0.6 + 0.4 * sin(TIME * 3.0 + jit * 6.0)));
		}
		// turn the head (about its centre) from where the bake left it to n
		vec3 ax = cross(up0, n);
		float s = length(ax);
		vec3 wv = M * VERTEX * scl;
		vec3 wn = M * NORMAL;
		if (s > 1e-4) {
			float a = atan(s, dot(up0, n));
			wv = e3_rot(wv, ax / s, a);
			wn = e3_rot(wn, ax / s, a);
		}
		mat3 Mi = inverse(M);
		VERTEX = Mi * wv;
		NORMAL = normalize(Mi * wn);
	}
"""


func _park() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("e3_feet", Vector4(0, -1000, 0, 0))
	_mat.set_shader_parameter("e3_gust", Vector4(0, -1000, 0, 99))
	_mat.set_shader_parameter("e3_water", Vector4(0, -1000, 0, 99))
	_mat.set_shader_parameter("e3_fire", Vector4(0, -1000, 0, 99))
	_mat.set_shader_parameter("e3_ice", Vector4(0, -1000, 0, 99))
	_mat.set_shader_parameter("e3_hint", Vector4(0, -1000, 0, 0))


# ---- what she does to them -------------------------------------------------------------------------------------------

func wind(pos: Vector3, dir: Vector3, power := 1.0) -> void:
	_count("wind")
	_gust_age = 0.0
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length_squared() > 1e-6 else Vector3.FORWARD
	if _mat:
		_mat.set_shader_parameter("e3_gust", Vector4(pos.x, pos.y, pos.z, 0.0))
		_mat.set_shader_parameter("e3_gust_d", Vector4(d.x, 1.0, d.z, clampf(power, 0.3, 1.6)))
	_build()
	_gust_pos = pos
	if state == "grey":
		_burst(_flakes, pos + Vector3(0, 0.6, 0), int(40 * _q()))
		return
	# the whirl: the colours of the band she blew over (and its neighbours a little)
	var b := band_at(pos.x, pos.z)
	_whirl.color_initial_ramp = _ramp(b)
	_whirl.direction = (d + Vector3(0, 1.6, 0)).normalized()
	_burst(_whirl, pos + Vector3(0, 0.5, 0), int(50 * _q()))


func water(pos: Vector3) -> void:
	_count("water")
	_water_age = 0.0
	if _mat:
		_mat.set_shader_parameter("e3_water", Vector4(pos.x, pos.y, pos.z, 0.0))
	_water_pos = pos
	if state == "grey":
		_build()
		_burst(_drops, pos + Vector3(0, 0.4, 0), int(36 * _q()))


func fire(pos: Vector3) -> void:
	_count("fire")
	_fire_age = 0.0
	if _mat:
		_mat.set_shader_parameter("e3_fire", Vector4(pos.x, pos.y, pos.z, 0.0))
	_fire_pos = pos


## Ice on the heads: frost. Bloom: it sinks in and they come back brighter; from the second time they also turn to her.
## Grey: it lies on them and melts slowly.
func ice(pos: Vector3) -> void:
	_count("ice")
	ice_age = 0.0
	_ice_pos = pos
	if _mat:
		var bloom := state == "bloom"
		_mat.set_shader_parameter("e3_ice", Vector4(pos.x, pos.y, pos.z, 0.0))
		_mat.set_shader_parameter("e3_ice_d", Vector4(1.0 if bloom else 0.0, 5.0, 0.6 if bloom and int(responses.ice) >= 2 else 0.0, 0.0))


## A footstep in the grey sea: brittle heads break, flakes, the crunch (the stage calls it every ~0.6 m she walks).
func step(feet: Vector3) -> void:
	_count("step")
	if state != "grey":
		return
	_build()
	_burst(_flakes, feet + Vector3(0, 0.35, 0), int(8 * _q()))
	stage.sfx("paper", feet)


## Grey: every head turns toward p (the siblings), k 0..1.
func look_at(p: Vector3, k: float) -> void:
	_look = Vector4(p.x, p.y, p.z, clampf(k, 0.0, 1.0))
	if _mat:
		_mat.set_shader_parameter("e3_look", _look)


func clear_look() -> void:
	_look = Vector4(0, -1000, 0, 0)
	if _mat:
		_mat.set_shader_parameter("e3_look", _look)


## The fail-forward hint while she looks for a colour: heads of that band near her lift and glow (k 0 = off).
func hint(band: int, k: float) -> void:
	_hint_k = k
	if _mat == null:
		return
	if k <= 0.0 or band < 0 or band >= BAND_COL.size():
		_mat.set_shader_parameter("e3_hint", Vector4(0, -1000, 0, 0))
		return
	var c: Color = BAND_COL[band].srgb_to_linear()
	_mat.set_shader_parameter("e3_hint_c", Vector4(c.r, c.g, c.b, 0.22))


func _count(k: String) -> void:
	responses[k] = int(responses.get(k, 0)) + 1


func _q() -> float:
	var q: Dictionary = G.quality if G.quality is Dictionary else {}
	if q.get("mobile", false):
		return 0.4
	match str(q.get("name", "")):
		"low":
			return 0.6
		"high", "ultra":
			return 1.3
	return 1.0


# ---- per frame (uniforms only) ---------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	_t += dt
	if not grid_ready and _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_adopt()
	if state == "":
		return
	var P = G.sys("player")
	if P == null:
		return
	var p: Vector3 = P.pos
	var near := Vector2(p.x - centre.x, p.z - centre.z).length() < radius + 30.0
	var moving: bool = Vector2(P.vel.x, P.vel.z).length() > 0.6 if "vel" in P and P.vel is Vector3 else false
	var up: float = p.y - stage.height(p.x, p.z)
	var low: bool = up < 2.2 and up > -1.5
	# grey footsteps on foot inside the sea (flakes and the crunch need no shader)
	if state == "grey" and near and not P.on_broom and low and moving and inside(p):
		_step_acc += Vector2(p.x - _last_feet.x, p.z - _last_feet.z).length()
		if _step_acc > 0.65:
			_step_acc = 0.0
			step(p)
	_last_feet = p
	var ice_on := ice_age < 9.0
	if ice_on:
		ice_age += dt
	if _mat == null:
		return
	# her, lagged ~1.5 s (circling a patch shows the heads following)
	var chest := p + Vector3(0, 1.3, 0)
	if _her_lag.y < -500.0 or _her_lag.distance_to(chest) > 25.0:
		_her_lag = chest
	_her_lag = _her_lag.lerp(chest, minf(1.0, dt * 0.7))
	if state == "bloom":
		_mat.set_shader_parameter("e3_her", Vector4(_her_lag.x, _her_lag.y, _her_lag.z, 0.17 if near else 0.0))
	_mat.set_shader_parameter("e3_feet", Vector4(p.x, p.y, p.z, 0.7 if (low and near) else 0.0))
	if _gust_age < 9.0:
		_gust_age += dt
		_mat.set_shader_parameter("e3_gust", Vector4(_gust_pos.x, _gust_pos.y, _gust_pos.z, _gust_age))
	if _water_age < 9.0:
		_water_age += dt
		_mat.set_shader_parameter("e3_water", Vector4(_water_pos.x, _water_pos.y, _water_pos.z, _water_age))
	if _fire_age < 9.0:
		_fire_age += dt
		_mat.set_shader_parameter("e3_fire", Vector4(_fire_pos.x, _fire_pos.y, _fire_pos.z, _fire_age))
	if ice_on:
		_mat.set_shader_parameter("e3_ice", Vector4(_ice_pos.x, _ice_pos.y, _ice_pos.z, ice_age))
	if _hint_k > 0.0:
		_mat.set_shader_parameter("e3_hint", Vector4(p.x, p.y, p.z, _hint_k))
	_wake_colours(p)


## The broom's wake (flowers_beats.gd _petals) rises from the band under her: its petals take that band's colours
## (a ramp per band, built once; set only when the band changes).
func _wake_colours(p: Vector3) -> void:
	var w = _fb.get("_petals") if _fb else null
	if not (w is CPUParticles3D) or float(_fb.get("wake")) <= 0.0:
		return
	var b := band_at(p.x, p.z)
	if b == _wake_band:
		return
	_wake_band = b
	if b < 0:
		return
	if not _wakes.has(b):
		_wakes[b] = FlowerSea.band_gradient([BAND_COL[b], BAND_COL[(b + 1) % 3], BAND_COL[3], BAND_COL[4]], [0.0, 0.78, 0.88, 0.97])
	(w as CPUParticles3D).color_initial_ramp = _wakes[b]


# ---- the band grid (baked instance colours → 2 m cells) ---------------------------------------------------------------

## The band of the flowers at (x, z): 0 red · 1 blue · 2 yellow · 3 pale · 4 violet; -1 none (or the grid is not built).
func band_at(x: float, z: float) -> int:
	if not grid_ready or _gn <= 0:
		return -1
	var i := int((x - _gx0) / CELL)
	var j := int((z - _gz0) / CELL)
	if i < 0 or j < 0 or i >= _gn or j >= _gn:
		return -1
	return int(_grid[j * _gn + i]) - 1


## The nearest flower of a band to `near` within r (m), else Vector3.INF.
func find(band: int, near: Vector3, r := 60.0) -> Vector3:
	if not grid_ready or band < 0 or band >= _by_band.size():
		return Vector3.INF
	var best := r * r
	var out := Vector3.INF
	var pts: PackedVector2Array = _by_band[band]
	for q in pts:
		var d := (q.x - near.x) * (q.x - near.x) + (q.y - near.z) * (q.y - near.z)
		if d < best:
			best = d
			out = Vector3(q.x, stage.height(q.x, q.y), q.y)
	return out


## The centre of the nearest 2 m cell whose flowers are of `band` (the band the picking reads), else Vector3.INF.
## A one-off search (tests, hints), never per frame.
func spot(band: int, near: Vector3, r := 90.0, away := Vector3.INF, min_d := 0.0) -> Vector3:
	if not grid_ready or band < 0:
		return Vector3.INF
	var best := r * r
	var out := Vector3.INF
	for j in _gn:
		for i in _gn:
			if int(_grid[j * _gn + i]) - 1 != band:
				continue
			# only cells whose four neighbours agree (well inside the band, not on a seam)
			if i < 1 or j < 1 or i >= _gn - 1 or j >= _gn - 1:
				continue
			if int(_grid[j * _gn + i - 1]) - 1 != band or int(_grid[j * _gn + i + 1]) - 1 != band \
					or int(_grid[(j - 1) * _gn + i]) - 1 != band or int(_grid[(j + 1) * _gn + i]) - 1 != band:
				continue
			var x := _gx0 + (i + 0.5) * CELL
			var z := _gz0 + (j + 0.5) * CELL
			if away != Vector3.INF and (x - away.x) * (x - away.x) + (z - away.z) * (z - away.z) < min_d * min_d:
				continue
			var d := (x - near.x) * (x - near.x) + (z - near.z) * (z - near.z)
			if d < best:
				best = d
				out = Vector3(x, stage.height(x, z), z)
	return out


func _start_grid() -> void:
	var files := _bake_blocks()
	if files.is_empty():
		return
	_task = WorkerThreadPool.add_task(_grid_task.bind(files, centre, radius))


func _bake_blocks() -> Array:
	var raw = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/instances.json")) if FileAccess.file_exists("res://assets/world/instances.json") else null
	var protos = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/protos.json")) if FileAccess.file_exists("res://assets/world/protos.json") else null
	var ids := {}
	if protos is Dictionary:
		for p in protos.get("protos", []):
			if str(p.get("source", "")) == SOURCE:
				ids[str(p.id)] = true
	var out: Array = []
	if raw is Dictionary:
		for row in raw.get("chunks", []):
			for b in row.get("blocks", []):
				if ids.has(str(b.proto)):
					out.append(["res://assets/world/instances/" + str(row.file), int(b.offset), int(b.count), int(b.stride)])
	return out


## Worker: classify every baked head by its colour into the band grid (dominant band per cell) and per-band points.
func _grid_task(files: Array, c: Vector3, r: float) -> void:
	var n := int(ceil(r * 2.0 / CELL)) + 2
	var x0 := c.x - r - CELL
	var z0 := c.z - r - CELL
	var votes := PackedInt32Array()
	votes.resize(n * n * 5)
	var pts: Array = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	var lin: Array = []
	for col in BAND_COL:
		lin.append(col.srgb_to_linear())
	for f in files:
		var fa := FileAccess.open(str(f[0]), FileAccess.READ)
		if fa == null:
			continue
		fa.seek(int(f[1]))
		var buf := fa.get_buffer(int(f[2]) * int(f[3]) * 4).to_float32_array()
		var stride: int = f[3]
		for k in int(f[2]):
			var o := k * stride
			var x: float = buf[o + 3]
			var z: float = buf[o + 11]
			var col := Color(buf[o + 12], buf[o + 13], buf[o + 14])
			var best := 0
			var bd := 99.0
			for b in 5:
				var lc: Color = lin[b]
				var d := absf(col.r - lc.r) + absf(col.g - lc.g) + absf(col.b - lc.b)
				if d < bd:
					bd = d
					best = b
			var i := int((x - x0) / CELL)
			var j := int((z - z0) / CELL)
			if i >= 0 and j >= 0 and i < n and j < n:
				votes[(j * n + i) * 5 + best] += 1
			(pts[best] as PackedVector2Array).append(Vector2(x, z))
	var grid := PackedByteArray()
	grid.resize(n * n)
	for cell in n * n:
		var top := 0
		var tv := 0
		for b in 3:   # the cell's band is its main colour (pale and violet are scattered through every band)
			if votes[cell * 5 + b] > tv:
				tv = votes[cell * 5 + b]
				top = b + 1
		grid[cell] = top
	_cells = [grid, x0, z0, n, pts]


func _adopt() -> void:
	if _cells.size() < 5:
		return
	_grid = _cells[0]
	_gx0 = _cells[1]
	_gz0 = _cells[2]
	_gn = _cells[3]
	_by_band = _cells[4]
	_cells = []
	grid_ready = true


## Tests: build the grid now (blocking).
func build_now() -> void:
	if grid_ready:
		return
	if _task < 0:
		_start_grid()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_adopt()


# ---- particles (built once; bursts reuse them) --------------------------------------------------------------------------

func _build() -> void:
	if _root:
		return
	_root = Node3D.new()
	_root.name = "ep3_flowersea"
	(G.world_root if G.world_root else self).add_child(_root)
	var q := _q()
	_whirl = _particles(int(100 * q), 2.6, Vector2(0.16, 0.16), 3.0, 6.0, -0.9, 70.0)
	FlowerSea.petals(_whirl, 0.024, 0.05)   # loose petals of the band (2.4–5 cm), lit, tumbling
	_flakes = _particles(int(120 * q), 2.2, Vector2(0.1, 0.07), 0.8, 2.4, -1.6, 55.0)
	var fr := Gradient.new()
	fr.offsets = PackedFloat32Array([0.0, 0.5])
	fr.colors = PackedColorArray([Color("a49c8c"), Color("8f887a")])
	fr.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	_flakes.color_initial_ramp = fr
	_drops = _particles(int(60 * q), 0.9, Vector2(0.05, 0.05), 1.5, 3.0, -9.0, 35.0)
	var dr := Gradient.new()
	dr.offsets = PackedFloat32Array([0.0])
	dr.colors = PackedColorArray([Color(0.75, 0.85, 0.95, 0.8)])
	_drops.color_initial_ramp = dr


func _particles(n: int, life: float, size: Vector2, v0: float, v1: float, grav: float, spread: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(8, n)
	p.lifetime = life
	p.lifetime_randomness = 0.4
	p.one_shot = true
	p.explosiveness = 0.85
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.2
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.gravity = Vector3(0, grav, 0)
	p.damping_min = 0.8
	p.damping_max = 1.6
	var quad := QuadMesh.new()
	quad.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	quad.material = m
	p.mesh = quad
	_root.add_child(p)
	return p


## The whirl's colours: mostly the band blown over, some of the neighbours, pale and violet (one per petal; linear).
func _ramp(band: int) -> Gradient:
	var key := clampi(band, 0, 2)
	if _ramps.has(key):
		return _ramps[key]
	var g := FlowerSea.band_gradient([BAND_COL[key], BAND_COL[(key + 1) % 3], BAND_COL[(key + 2) % 3], BAND_COL[3], BAND_COL[4]],
		[0.0, 0.55, 0.7, 0.85, 0.95])
	_ramps[key] = g
	return g


func _burst(p: CPUParticles3D, at: Vector3, n: int) -> void:
	if p == null:
		return
	p.global_position = at
	p.restart()
	p.emitting = true


func clear() -> void:
	unhook()
	if _root:
		_root.queue_free()
		_root = null
	state = ""
