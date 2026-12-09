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
	var _l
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
		if _l:
			_l._unhold(self)


var root: Node3D
var now := 0.0
var _flash: Array = []        # [{node, birth, dur, e0}]
var _held: Array = []
var _free: Array = []


func setup(parent: Node3D) -> void:
	root = parent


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
			if x.node.light_energy < f.node.light_energy:
				f = x
		if f.node.light_energy > energy:
			return
	else:
		f = {"node": _node(), "birth": 0.0, "dur": 0.0, "e0": 0.0}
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


func light(pos: Vector3, col: Color, energy: float, rng: float, decay := HELD_DECAY) -> Light:
	var h := Light.new()
	h._l = self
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
			n.light_energy = f.e0 * (1.0 - k) * (1.0 - k)
		i -= 1


func counts() -> int:
	return _flash.size() + _held.size()


func clear() -> void:
	for f in _flash:
		f.node.visible = false
		_free.append(f.node)
	_flash.clear()
	for h in _held.duplicate():
		h.remove()
