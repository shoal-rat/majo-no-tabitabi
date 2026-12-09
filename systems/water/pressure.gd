extends Node
## The broom's pressure waves on the water (web src/world/water/pressure-field.js): a wave field of n x n nodes `cell`
## m apart on a fixed world grid round the brush, stepped at 40 Hz on the GPU (render/water_pressure.gdshader, two
## SubViewports in ping-pong, RGBA16F: height, the height a step before, breaking froth). The brush presses a trough
## under itself and a shoulder each side (systems/water `source`); the free surface carries the waves on at 6.7 m/s,
## losing them at exp(-1.05 t) and in the window's outer band. The window recentres by whole cells once the brush is 5
## cells off (centre 10 m behind it, 22 m at planing speed), so the waves stay where they were made. With no brush for
## 5 s the field stops (rect.z = 0, the water skips it).
##
## API: setup(tier) · advance(dt, time, src: Dictionary or null) · texture() · rect (x0, z0 world of node 0,
## 1 / (n * cell), 0.5 / n; z = 0 off) · cell · n · steps

const STEP := 1.0 / 40.0
const SIZES := [88, 112, 136]       # web tier 0-2
const CELLS := [0.78, 0.64, 0.54]
const LINGER := 5.0                 # s the field keeps running after the brush lifts (web remaining)

var n := 112
var cell := 0.64
var rect := Vector4.ZERO
var steps := 0                      # steps run (tests, stats)
var _vps: Array[SubViewport] = []
var _mats: Array[ShaderMaterial] = []
var _cur := 0                       # the buffer holding the latest state
var _x0 := 0
var _z0 := 0
var _live := false                  # a state is in the buffers
var _remaining := 0.0
var _carry := 0.0
var _aft := 10.0


func setup(tier: int) -> void:
	tier = clampi(tier, 0, 2)
	n = SIZES[tier]
	cell = CELLS[tier]
	var sh: Shader = load("res://render/water_pressure.gdshader")
	for i in 2:
		var vp := SubViewport.new()
		vp.name = "WaterPressure%d" % i
		vp.size = Vector2i(n, n)
		vp.disable_3d = true
		vp.use_hdr_2d = true            # RGBA16F: signed heights
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		vp.audio_listener_enable_2d = false
		vp.gui_disable_input = true
		vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		var r := ColorRect.new()
		r.size = Vector2(n, n)
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("n", n)
		m.set_shader_parameter("cell", cell)
		r.material = m
		vp.add_child(r)
		add_child(vp)
		_vps.append(vp)
		_mats.append(m)
	for i in 2:
		_mats[i].set_shader_parameter("state", _vps[1 - i].get_texture())


func texture() -> Texture2D:
	return _vps[_cur].get_texture() if _vps.size() == 2 else null


func active() -> bool:
	return rect.z > 0.0


## One frame: src = {x, z, dx, dz, speed, drive, turn} while the brush presses the water, else null. Runs at most one
## 40 Hz step per frame (below 40 fps the waves slow down rather than run two passes in a frame).
func advance(dt: float, time: float, src) -> void:
	if _vps.size() != 2:
		return
	if src != null:
		_remaining = LINGER
		var reach := 10.0 + 12.0 * smoothstep(28.0, 34.0, float(src.speed))
		_aft = maxf(reach, _aft + (reach - _aft) * (1.0 - exp(-dt * 0.7)))   # slowing down keeps the old waves in view
	else:
		if not _live:
			return
		_remaining = maxf(0.0, _remaining - dt)
		if _remaining <= 0.0:
			_live = false
			_carry = 0.0
			_aft = 10.0
			rect.z = 0.0
			return
	_carry = minf(_carry + minf(dt, 0.15), STEP * 2.0)
	if _carry < STEP - 1e-6 and _live:
		return
	_carry = maxf(0.0, _carry - STEP)
	var shift := Vector2i.ZERO
	var clear := not _live
	if src != null:
		var x0 := roundi((float(src.x) - float(src.dx) * _aft) / cell) - (n >> 1)
		var z0 := roundi((float(src.z) - float(src.dz) * _aft) / cell) - (n >> 1)
		if clear or absi(x0 - _x0) >= 5 or absi(z0 - _z0) >= 5:
			shift = Vector2i(x0 - _x0, z0 - _z0)
			if absi(shift.x) >= n or absi(shift.y) >= n:
				clear = true
			_x0 = x0
			_z0 = z0
	if clear:
		shift = Vector2i.ZERO
	var nxt := 1 - _cur
	var m := _mats[nxt]
	m.set_shader_parameter("shift", shift)
	m.set_shader_parameter("clear_all", clear)
	m.set_shader_parameter("origin", Vector2(_x0 * cell, _z0 * cell))
	if src != null:
		m.set_shader_parameter("src", Vector4(src.x, src.z, src.dx, src.dz))
		m.set_shader_parameter("src_k", Vector4(src.speed, src.drive, src.turn, time))
	else:
		m.set_shader_parameter("src_k", Vector4.ZERO)
	_vps[nxt].render_target_update_mode = SubViewport.UPDATE_ONCE
	_cur = nxt
	_live = true
	steps += 1
	rect = Vector4(_x0 * cell, _z0 * cell, 1.0 / (n * cell), 0.5 / n)
