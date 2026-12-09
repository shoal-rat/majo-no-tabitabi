extends Node3D
## A small placed fire (a camp fire, a fire bowl, a leaf pile, a brazier, a candle) drawn with the fire look of the
## ground fire (systems/elements/ground_fire.gd, web elements/flames.js): flame tongues on the fx flames cards in three
## depth layers, the firelight card on the ground, a thin column of smoke, a few embers, and one warm flickering light.
## Every hearth shares one flames handle (one draw for all of them, BLOCK slots each); the cards animate on the GPU, so
## a burning hearth costs a few floats a frame (the light's flicker). Put it under the prop: it burns while it is
## visible in the tree and goes out (slots and light freed) when hidden or freed, so a prop's lit / unlit switch is its
## own `visible`.
##
##   const Hearth = preload("res://systems/fx/hearth.gd")
##   var f := Hearth.new({"size": 0.7})        # size: flame height at heat 1 (m)
##   f.position = Vector3(0, 0.1, 0)           # the fire's foot (the top of the logs)
##   prop.add_child(f)
##   f.heat = 0.35                             # 0..1.2: tongues shrink and cool, smoke and embers thin (0: out)
##
## Options: size, heat, kind ("fire" | "candle": two tongues on a wick, a small light), light (web pickLights weight:
## (8 + 20 x night) cd x it, 0 none), range (m), color (the light's), smoke (density x, 0 none), embers (count at heat
## 1, quality-scaled), glow (x, 0 none), ground (m from the foot down to the ground the glow card lies on), spread (m:
## how far round the foot the tongues stand, .13 x size; a wide bowl or heap spreads them).

const Flm := preload("res://systems/fx/flames.gd")
const BLOCK := 12             # slots per hearth: smoke 0-1, glow 2, back 3, middle 4-5, front 6-7, embers 8-11
const BLOCKS := 24
const LIGHT_COL := Color(1.0, 0.541, 0.227)   # web fire light 0xff8a3a (ground_fire.gd LIGHT_COL)
const CANDLE_COL := Color(1.0, 0.72, 0.42)

static var _h = null          # the shared flames handle (fx.clear() removes it: the next hearth takes a new one)
static var _gen := 0          # bumped with every new handle: hearths holding a block of an older one take a new block
static var _used := PackedByteArray()

var size := 0.7
var heat := 1.0:
	set(v):
		heat = maxf(v, 0.0)
		_dirty = true
var kind := "fire"
var light_w := 0.6
var light_range := 0.0
var light_col := LIGHT_COL
var smoke := 1.0
var embers := 4
var glow := 1.0
var ground := 0.0
var spread := 0.0

var _blk := -1
var _g := -1
var _dirty := true
var _at := Vector3.INF
var _wind := Vector2(0.3, 0.15)
var _night := 0.0
var _low := false            # low quality (read with the world, not per frame)
var _slow := 0.0
var _t := 0.0
var _seed := 0.0
var _light: OmniLight3D = null


func _init(o := {}) -> void:
	name = "hearth"
	size = float(o.get("size", size))
	heat = float(o.get("heat", heat))
	kind = str(o.get("kind", kind))
	var candle := kind == "candle"
	light_w = float(o.get("light", 0.04 if candle else light_w))
	light_range = float(o.get("range", 2.5 if candle else 3.0 + 10.0 * size))
	light_col = o.get("color", CANDLE_COL if candle else LIGHT_COL)
	smoke = float(o.get("smoke", 0.0 if candle else smoke))
	embers = int(o.get("embers", 0 if candle else embers))
	glow = float(o.get("glow", 0.0 if candle else glow))
	ground = float(o.get("ground", ground))
	spread = float(o.get("spread", 0.13 * size))


func _ready() -> void:
	if light_w > 0.0:
		_light = OmniLight3D.new()
		_light.light_color = light_col
		_light.omni_range = light_range
		_light.omni_attenuation = 2.0          # web decay 2 (fx lights.gd)
		_light.shadow_enabled = false
		_light.light_energy = 0.0
		_light.visible = false
		# over the flames' body (a light at the foot grazes the logs, the wick's candle top goes dark)
		_light.position = Vector3(0.0, size * (0.7 if kind == "candle" else 0.5) + (0.0 if kind == "candle" else 0.15), 0.0)
		add_child(_light)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_TREE:
			_dirty = true
			set_process(true)
		NOTIFICATION_EXIT_TREE:
			_release()
		NOTIFICATION_VISIBILITY_CHANGED:
			if is_inside_tree() and is_visible_in_tree():
				_dirty = true
				set_process(true)
			else:
				_release()


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		_release()
		set_process(false)
		return
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.5
		_read_world()
	if _blk < 0 or _g != _gen or _h == null or _h.removed:
		if not _take():
			return
	var p := global_position
	if _dirty or p != _at:
		_write(p)
	if _light:
		_t += dt
		var fl := 0.78 + 0.14 * sin(_t * 13.0 + _seed) + 0.08 * sin(_t * 29.0 + _seed * 3.0)
		var k := clampf(heat, 0.0, 1.2)
		_light.light_energy = light_w * (8.0 + 20.0 * _night) * k * fl / PI
		_light.visible = k > 0.01


## The night (sky), the breeze here (elements weather) and the quality, twice a second.
func _read_world() -> void:
	var low := is_low()
	if low != _low:
		_low = low
		_dirty = true
	var sky = G.sys("sky")
	_night = float(sky.weather.get("night", 0.0)) if sky != null and "weather" in sky else 0.0
	var E = G.sys("elements")
	var w = E.get("weather") if E != null else null
	if w != null and w.has_method("breeze_at"):
		var b: Vector3 = w.breeze_at(global_position)
		var nw := Vector2(snappedf(b.x, 0.25), snappedf(b.z, 0.25))
		if nw != _wind:
			_wind = nw
			_dirty = true


static func is_low() -> bool:
	var qd: Dictionary = G.quality if G.quality is Dictionary else {}
	var p = qd.get("particles")
	if p == null:
		p = {"low": 0.5, "med": 0.8}.get(str(qd.get("name", "high")), 1.0)
	return float(p) < 0.6


## A block of the shared handle (a new handle if fx dropped the old one); false when there is no fx or no room.
func _take() -> bool:
	if _h == null or _h.removed:
		var fx = G.sys("fx")
		_h = fx.flames(BLOCK * BLOCKS) if fx != null and fx.has_method("flames") else null
		if _h == null:
			return false
		_gen += 1
		_used.resize(BLOCKS)
		_used.fill(0)
	if _g != _gen:
		_blk = -1
		_g = _gen
	if _blk < 0:
		for b in BLOCKS:
			if _used[b] == 0:
				_blk = b
				break
		if _blk < 0:
			return false
		_used[_blk] = 1
		_count()
	_seed = fposmod(global_position.x * 0.37 + global_position.z * 0.71, 50.0)
	_dirty = true
	return true


func _release() -> void:
	if _light:
		_light.visible = false
	if _blk < 0:
		return
	if _g == _gen and _h != null and not _h.removed:
		for i in BLOCK:
			_h.set_cell(_blk * BLOCK + i, Vector3.ZERO, 0.0, 0.0)
		_used[_blk] = 0
		_count()
	_blk = -1
	_at = Vector3.INF


static func _count() -> void:
	var n := 0
	for b in BLOCKS:
		if _used[b] != 0:
			n = b + 1
	_h.count = n * BLOCK


## Lay the cards out for the current heat (web tongue proportions: ground_fire.gd _style, a middle tongue 1.79 x as tall
## as wide, a front one 1.57; per heat patch a dim back tongue, the firelight card, smoke, embers).
func _write(p: Vector3) -> void:
	_dirty = false
	_at = p
	var i0 := _blk * BLOCK
	var k := clampf(heat, 0.0, 1.2)
	var low := _low
	if k <= 0.001:
		for i in BLOCK:
			_h.set_cell(i0 + i, Vector3.ZERO, 0.0, 0.0)
		return
	if kind == "candle":
		# two tongues on one wick (a middle and a hot front one, their own seeds): the union of two noise-eaten shapes
		# stays a steady teardrop at this size
		for i in BLOCK:
			if i != 4 and i != 6:
				_h.set_cell(i0 + i, Vector3.ZERO, 0.0, 0.0)
		var ch := size * (0.6 + 0.4 * minf(k, 1.0))
		_h.set_cell(i0 + 4, p, ch / 2.1, minf(k, 1.0) * 0.9, 1, 2.1)
		_h.set_cell(i0 + 6, p + Vector3(0.0, 0.08 * ch, 0.0), ch / 2.6, minf(k, 1.0), 2, 2.2)
		return
	var s := size * (0.4 + 0.6 * minf(k, 1.0))         # flame height now
	var hk := 0.45 + 0.55 * minf(k, 1.0)               # tongue heat (cools as it dies down)
	var foot := p - Vector3(0.0, 0.1 * s, 0.0)
	var sd := _seed
	# smoke (drawn first): a thin column off the top, one puff on low
	var dens := smoke * 0.42 * minf(k, 1.0)
	for i in 2:
		var on := dens > 0.01 and (i == 0 or not low)
		_h.set_loop(i0 + i, Flm.SMOKE, p + Vector3(0.0, 0.55 * s + 0.25, 0.0), sd + i * 7.1, dens if on else 0.0,
			Vector3(0.2 * size, 2.6 + 2.4 * size, 0.4 + 0.45 * size), Vector3(_wind.x, _wind.y, 1.0 / (3.4 + i * 0.9)))
	# the firelight on the ground (a flat card .35 m over the point given: the ground under the fire)
	var gs := 4.5 * size + 0.8
	_h.set_loop(i0 + 2, Flm.GLOW, p - Vector3(0.0, ground + 0.3, 0.0), sd, glow * (0.4 + 0.6 * minf(k, 1.0)), Vector3(gs, gs, 0.0))
	# tongues: a dim back one, two middle ones, one or two hot small ones in front, at jittered spots round the foot
	var j := spread
	_h.set_cell(i0 + 3, foot + Vector3(0.03, 0.0, -0.04) * size, 0.72 * s, hk * 0.62 if k > 0.5 else 0.0, 0, 1.35)
	_h.set_cell(i0 + 4, foot + Vector3(-0.6 * j, 0.0, 0.3 * j), 0.56 * s, hk, 1, 1.79)
	_h.set_cell(i0 + 5, foot + Vector3(0.75 * j, 0.0, -0.4 * j), 0.47 * s, hk * 0.92, 1, 1.79)
	_h.set_cell(i0 + 6, foot + Vector3(0.1 * j, 0.0, 0.7 * j), 0.4 * s, hk * 0.95, 2, 1.57)
	_h.set_cell(i0 + 7, foot + Vector3(-0.9 * j, 0.0, 0.8 * j), 0.3 * s, hk * 0.9 if not low and k > 0.5 else 0.0, 2, 1.6)
	# embers: rise a metre or two, drift downwind, reborn (2 on low)
	var ne := mini(embers, 2 if low else 4)
	if k < 0.5:
		ne = mini(ne, 2)
	for i in 4:
		_h.set_loop(i0 + 8 + i, Flm.EMBER, p + Vector3(0.0, 0.05, 0.0), sd + 30.0 + i * 3.3, 0.9 if i < ne else 0.0,
			Vector3(0.3 * size, 1.2 + 1.6 * size, 0.0), Vector3(_wind.x, _wind.y, 1.0 / (1.5 + (i % 3) * 0.45)))
