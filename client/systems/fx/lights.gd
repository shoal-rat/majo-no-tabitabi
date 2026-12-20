extends RefCounted
## fx lights: pooled OmniLight3D flashes and sustained lights (web src/fx/lights.js). Shadows off.
## flash_cd() is the web's flash: the caller asks in candela (the web's numbers), the HDR budget compresses it (linear
## to 30 cd, logarithmic above: 220 -> 80, 500 -> 100), the reach follows the compressed strength (6 + 3.2 sqrt(cd) m,
## never past the asked range), the falloff is three's decay 2, and the energy is cd / PI like the sun's (sky.gd: the
## look shaders light with LIGHT_COLOR x ATTENUATION / PI, and Godot's LIGHT_COLOR carries x PI). Four flashes at most
## (web MAX_FLASH): a new one takes the dimmest, and is dropped when all four are brighter.
## flash() takes a Godot energy (callers tuned by eye, falloff ^1.2); light() is a sustained light in the same units.

const FLASH_CAP := 4
const HELD_CAP := 12
const FLASH_DECAY := 2.0       # web PointLight decay 2
const HELD_DECAY := 1.2


## web budgetCandela: the flash-light HDR budget (linear up to 30 cd, logarithmic above)
static func budget_cd(i: float) -> float:
	return maxf(0.0, i) if i <= 30.0 else 30.0 + 25.0 * log(1.0 + (i - 30.0) / 30.0)


## web flash(): the reach of a budgeted flash (m), never past the asked range (12 m when none)
static func flash_reach(cd_budget: float, rng: float) -> float:
	return minf(rng if rng > 0.0 else 12.0, 6.0 + sqrt(cd_budget) * 3.2)


class Light:
	extends RefCounted
	var _pool_ref: WeakRef
	var node: OmniLight3D
	var removed := false
	var pos: Vector3:
		set(v):
			pos = v
			if node:
				node.global_position = v
	var energy: float = 1.0:
		set(v):
			energy = v
			if node:
				node.light_energy = maxf(0.0, v)
	var color: Color = Color.WHITE:
		set(v):
			color = v
			if node:
				node.light_color = v

	func remove() -> void:
		if removed:
			return
		removed = true
		var pool = _pool_ref.get_ref() if _pool_ref else null
		if pool:
			pool._unhold(self)


var root: Node3D
var now := 0.0
var _flash: Array = []        # [{node, birth, dur, e0, live, spread, at}]
var _held: Array = []
var _self_ref: WeakRef  # a light left burning must not retain its pool
var _free: Array = []


func setup(parent: Node3D) -> void:
	root = parent
	_self_ref = weakref(self)


func _node() -> OmniLight3D:
	var n: OmniLight3D
	if _free.size() > 0:
		n = _free.pop_back()
	else:
		n = OmniLight3D.new()
		n.shadow_enabled = false
		n.light_specular = 0.2
		root.add_child(n)
	n.omni_attenuation = HELD_DECAY
	n.visible = true
	return n


## a flash in Godot energy (falloff ^1.2), as tuned by its callers
func flash(pos: Vector3, col: Color, energy: float, dur: float, rng: float) -> void:
	_flash_at(pos, col, energy, dur, maxf(1.0, rng), HELD_DECAY)


## the web's flash: candela in, budgeted, reach-capped, decay 2 (see the header)
func flash_cd(pos: Vector3, col: Color, cd: float, dur: float, rng: float) -> void:
	var i := budget_cd(cd)
	_flash_at(pos, col, i / PI, dur, maxf(1.0, flash_reach(i, rng)), FLASH_DECAY)


## web FlashLights.flash: the dimmest live flash makes room; nothing when all FLASH_CAP are brighter than this one
func _flash_at(pos: Vector3, col: Color, energy: float, dur: float, rng: float, decay: float) -> void:
	var f: Dictionary
	if _flash.size() >= FLASH_CAP:
		f = _flash[0]
		for x in _flash:
			if x.live < f.live:
				f = x
		if f.live > energy:
			return
	else:
		f = {"node": _node(), "birth": 0.0, "dur": 0.0, "e0": 0.0, "live": 0.0, "spread": 1.0, "at": pos}
		_flash.append(f)
	var n: OmniLight3D = f.node
	n.global_position = pos
	n.light_color = col
	n.omni_range = rng
	n.omni_attenuation = decay
	n.light_energy = energy
	f.birth = now
	f.dur = maxf(0.03, dur)
	f.e0 = energy
	f.at = pos
	f.live = energy
	# Match intensity at about 2.5 m for the two falloff curves.
	f.spread = 1.0 if decay == FLASH_DECAY else 2.08


func light(pos: Vector3, col: Color, energy: float, rng: float, decay := HELD_DECAY) -> Light:
	var h := Light.new()
	h._pool_ref = _self_ref
	if _held.size() >= HELD_CAP:
		h.removed = true
		return h
	h.node = _node()
	h.node.omni_range = maxf(1.0, rng)
	h.node.omni_attenuation = decay
	h.pos = pos
	h.energy = energy
	h.color = col
	_held.append(h)
	return h


func _unhold(h: Light) -> void:
	_held.erase(h)
	if h.node:
		h.node.visible = false
		_free.append(h.node)
		h.node = null


func update(t: float) -> void:
	now = t
	var i := _flash.size() - 1
	while i >= 0:
		var f: Dictionary = _flash[i]
		var k: float = (now - f.birth) / f.dur
		var n: OmniLight3D = f.node
		if k >= 1.0:
			n.visible = false
			_free.append(n)
			_flash[i] = _flash[_flash.size() - 1]
			_flash.pop_back()
		else:
			f.live = f.e0 * (1.0 - k) * (1.0 - k)
			n.light_energy = f.live
		i -= 1


## At most sixteen pairs. A chain can light the same patch with four
## flashes during hit stop. Measure overlap in the world and compress
## only that neighbourhood. No exposure change to the whole meadow.
## Always recompute from unfaded input, including a second draw of the
## same tick (water probes, screenshots, paused frame).
func expose(eye: Vector3, half_cone: float) -> void:
	for f in _flash:
		var at: Vector3 = f.at
		var extent := at.distance_to(eye) * half_cone
		var distant := smoothstep(3.9, 13.0, extent)
		var knee := lerpf(2.2, 26.0, distant)
		var total := 0.0
		for other in _flash:
			var d2 := at.distance_squared_to(other.at)
			total += other.live * other.spread * (1.0 - smoothstep(1.0, 49.0, d2))
		var scale := 1.0
		if total > knee:
			var room := lerpf(5.1, 21.0, distant)
			var excess := total - knee
			scale = (knee + excess * room / (excess + room)) / total
		f.node.light_energy = f.live * scale


func counts() -> int:
	return _flash.size() + _held.size()


func clear() -> void:
	for f in _flash:
		f.node.visible = false
		_free.append(f.node)
	_flash.clear()
	for h in _held.duplicate():
		h.remove()
