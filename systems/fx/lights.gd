extends RefCounted
## fx lights: pooled OmniLight3D flashes (cap 8 live, the oldest is reused) and sustained lights (web src/fx/lights.js).
## Shadows off. Energy in Godot units (the look shaders light with LIGHT_COLOR x ATTENUATION / PI).

const FLASH_CAP := 8
const HELD_CAP := 12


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
		n.omni_attenuation = 1.2
		n.light_specular = 0.2
		root.add_child(n)
	n.visible = true
	return n


func flash(pos: Vector3, col: Color, energy: float, dur: float, rng: float) -> void:
	var f: Dictionary
	if _flash.size() >= FLASH_CAP:
		f = _flash[0]
		for x in _flash:
			if x.birth < f.birth:
				f = x
	else:
		f = {"node": _node(), "birth": 0.0, "dur": 0.0, "e0": 0.0}
		_flash.append(f)
	var n: OmniLight3D = f.node
	n.global_position = pos
	n.light_color = col
	n.omni_range = maxf(1.0, rng)
	n.light_energy = energy
	f.birth = now
	f.dur = maxf(0.03, dur)
	f.e0 = energy


func light(pos: Vector3, col: Color, energy: float, rng: float) -> Light:
	var h := Light.new()
	h._l = self
	if _held.size() >= HELD_CAP:
		h.removed = true
		return h
	h.node = _node()
	h.node.omni_range = maxf(1.0, rng)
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
