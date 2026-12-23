extends MeshInstance3D
## The wings the wind lends her: 43 feathers of light a side in three rows, one mesh, folded and beaten by its shader.
## They open with one deep beat, ride still, breathe in a lift, answer a gust at her back with a beat and spread to it,
## lie back in a head wind, cup the air on the last metres before the ground, and go out in flakes when she lets go. The
## hand trails a thin line of light from each tip at speed.
## Seen from behind like a bird's: the arm rises from the shoulder blades, the long feathers fan from the hand. From a
## barn owl's spread wing (the rounded hand, the even rows of coverts) and the gilded wings of Fra Angelico's angels.
##
##   update(dt, on, P): on = she glides on them (not while the bells' wind carries her down)
##   lent = true: they stand open while she stands (the scene in which she gets them)

const OPEN := 0.42            # s
const FOLD := 0.30
const FLARE := 2.6            # m over the ground where she starts to brake
const ARM := Vector3(0.40, 0.50, 0.24)      # its three bones, as in the shader

static var _made: ArrayMesh

var lent := false
var _open := 0.0
var _on := false
var _ph := 0.0
var _beat := 0.0              # strength now
var _next := 0.0              # s to the next lazy beat
var _met := false             # this gust has its answer
var _sweep := 0.3
var _fan := 1.0
var _flare := 0.0
var _mat: ShaderMaterial
var _trails := []
var _sound                    # the air over them (audio.gd AudioLoop)


func _init() -> void:
	name = "wings"
	position = Vector3(0, 1.20, -0.17)
	visible = false
	if _made == null:
		_made = _feathers()
	mesh = _made
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://systems/player/light_wings.gdshader")
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2.3, -1.6, -1.6), Vector3(4.6, 3.8, 2.6))


func update(dt: float, on: bool, P) -> void:
	var fly := on
	on = on or lent
	if on != _on:
		_on = on
		if on:
			_ph = 0.9
			_beat = 1.0
			_next = 2.6
		else:
			_trail_stop()
			if _open > 0.5:
				P.fx("feathers", global_position + Vector3(0, 0.1, 0), {"color": Color("ffe9a8"), "scale": 0.55})
	if not on and _open <= 0.0:
		return
	_open = clampf(_open + (dt / OPEN if on else -dt / FOLD), 0.0, 1.0)
	visible = _open > 0.01
	if not visible:
		return
	var gap: float = P.pos.y - P.ground_y
	var brake: float = clampf((FLARE - gap) / 1.6, 0.0, 1.0) if fly and P.vel.y < 0.2 else 0.0
	_flare = Broom.damp(_flare, brake, 9.0, dt)
	var lift: float = P.wings_lift
	var tail: float = P.wings_tail if fly else 0.0
	var push := maxf(tail, 0.0)
	var rush := clampf((P.speed - 6.0) / 8.0, 0.0, 1.0)
	# a gust is answered as soon as the wings are free, however lately they beat for themselves
	if push < 0.3:
		_met = false
	elif push > 0.6 and not _met:
		_met = true
		_next = minf(_next, 0.6)
	_next -= dt * (1.0 if push < 0.6 else 4.0)
	if on and _next <= 0.0 and _beat < 0.1 and lift < 0.2 and _flare < 0.1:
		_next = 3.2 + 1.7 * absf(sin(_ph + P.pos.x))
		_ph = 0.0
		_beat = lerpf(0.34, 0.62, smoothstep(0.4, 0.9, push))     # a lazy beat now and then, a real one into a gust
	var hold := maxf(0.55 * _flare, 0.16 * lift)
	_beat = maxf(hold, _beat - dt * 0.62)
	_ph += dt * lerpf(5.6, 11.0, maxf(_flare, 0.35 * lift))
	_sweep = Broom.damp(_sweep, lerpf(0.26, 0.66, rush) - 0.62 * _flare - 0.16 * lift - 0.24 * tail, 5.0, dt)
	_fan = Broom.damp(_fan, lerpf(1.04, 0.84, rush) + 0.10 * lift + 0.16 * _flare + 0.16 * push, 5.0, dt)
	var o := 1.0 - pow(1.0 - _open, 2.4)
	if on and _open < 1.0:
		o *= 1.0 + 0.14 * sin(_open * PI)      # it opens a little too far, and settles
	var w = G.sys("weather")
	var night: float = float(w.state.night) if w else 0.0
	_mat.set_shader_parameter("wing", Vector4(o, _ph, _sweep, _fan))
	_mat.set_shader_parameter("air", Vector4(_beat, P.bank, 0.25 + 0.55 * rush + 0.6 * lift + 0.5 * absf(tail),
		lerpf(0.97, 1.12, night) * (1.0 + 0.16 * push)))
	if fly and _trails.is_empty():
		_trail_start()
	# the air writes a line behind each tip when she hurries, leans into a turn or has the wind behind her
	var line := clampf(0.75 * rush + 1.2 * absf(P.bank) + 0.6 * push - 0.22, 0.0, 1.0) * _open
	if _sound:
		_sound.set_vol((0.07 + 0.20 * rush + 0.22 * push + 0.12 * lift) * _open)
	for i in _trails.size():
		var p := global_transform * _tip(1.0 if i == 0 else -1.0, o, P.bank)
		_trails[i].intensity = 1.5 * line
		if line > 0.04:
			_trails[i].push(p)
		else:
			_trails[i].last = p


## Where the longest feather of a side ends, on the same bones as in the shader.
func _tip(side: float, o: float, bank: float) -> Vector3:
	var hand := smoothstep(0.12, 1.0, o)
	var tilt := bank * side * 0.30
	var b1 := _beat * sin(_ph) * 0.34
	var b2 := _beat * sin(_ph - 0.55) * 0.46
	var b3 := _beat * sin(_ph - 1.15)
	var a1 := lerpf(-1.02, 0.66, o) + tilt + b1
	var a2 := lerpf(1.30, 0.16, o) + tilt + b2
	var a3 := lerpf(-1.42, -0.04, hand) + tilt + b3 * 0.60
	var a := lerpf(-1.59, -0.95 + 0.82 * _fan, hand) + (b3 * 0.60 + tilt) * 0.85
	var p := Vector2.from_angle(a1) * ARM.x + Vector2.from_angle(a2) * ARM.y + Vector2.from_angle(a3) * ARM.z * 0.74 \
		+ Vector2.from_angle(a) * 1.03 * lerpf(0.55, 1.0, o)
	var z := -1.03 * (0.16 + 0.22 * _beat * sin(_ph - 1.15))
	var s := _sweep * lerpf(0.35, 1.0, clampf(p.x, 0.0, 1.0)) * o + (1.0 - o) * 0.20
	return Vector3((p.x * cos(s) + z * sin(s) + 0.055) * side, p.y, -p.x * sin(s) + z * cos(s))


func _trail_start() -> void:
	var f = G.sys("fx")
	if f == null or not _trails.is_empty():
		return
	for i in 2:
		_trails.append(f.trail({"color": Color("fff4cf"), "color2": Color("ffc55e"), "width": 0.035, "life": 0.42}))
	var au = G.sys("audio")
	if au:
		_sound = au.loop("broom_loop", {"vol": 0.0, "smooth": 3.0})


func _trail_stop() -> void:
	for tr in _trails:
		tr.stop()
	_trails.clear()
	if _sound:
		_sound.stop(0.35)
		_sound = null


func _exit_tree() -> void:
	_trail_stop()


# ---- the feathers -------------------------------------------------------------------------------------------------------

static func _feathers() -> ArrayMesh:
	var rows: Array = []      # [place on the arm, angle open, angle folded, length, half width, layer, long]
	for i in 9:               # primaries, from the tip in
		var u := i / 8.0
		rows.append([lerpf(2.98, 2.02, u), lerpf(0.20, -0.98, pow(u, 0.92)), lerpf(-1.62, -1.50, u),
			[0.86, 0.98, 1.03, 1.02, 0.97, 0.91, 0.85, 0.80, 0.76][i], lerpf(0.062, 0.080, u), 0.0, 1.0])
	for i in 9:               # secondaries
		var u := i / 8.0
		rows.append([lerpf(1.95, 1.05, u), lerpf(-1.05, -1.44, u), -1.52, lerpf(0.74, 0.60, u), 0.082, 0.0, 1.0])
	for i in 4:
		var u := i / 3.0
		rows.append([lerpf(0.92, 0.35, u), lerpf(-1.48, -1.72, u), -1.56, lerpf(0.55, 0.36, u), 0.078, 0.0, 1.0])
	for i in 12:              # the greater coverts over them
		var u := i / 11.0
		rows.append([lerpf(2.92, 0.42, u), lerpf(-0.02, -1.62, pow(u, 0.62)), -1.52, lerpf(0.34, 0.27, u), 0.060, 1.0, 0.0])
	for i in 9:               # and the small ones along the bone
		var u := i / 8.0
		rows.append([lerpf(2.86, 0.55, u), lerpf(0.02, -1.55, pow(u, 0.55)), -1.50, 0.165, 0.052, 2.0, 0.0])
	var P := PackedVector3Array()
	var U := PackedVector2Array()
	var U2 := PackedVector2Array()
	var C := PackedColorArray()
	var K := PackedFloat32Array()
	var T := PackedInt32Array()
	const CUT := [[0.0, 0.34], [0.16, 0.72], [0.42, 1.0], [0.70, 0.96], [0.88, 0.70], [0.965, 0.38], [1.0, 0.0]]
	for side in 2:
		for n in rows.size():
			var r: Array = rows[n]
			var from := P.size()
			for c: Array in CUT:
				for k in 3:
					P.append(Vector3.ZERO)
					U.append(Vector2(c[0], (k - 1.0) * c[1]))
					U2.append(Vector2(r[0], fposmod(n * 0.381, 1.0)))
					C.append(Color(clampf(float(r[0]) / 3.0, 0, 1), r[5], r[6], side))
					K.append_array(PackedFloat32Array([r[1], r[2], r[3], r[4]]))
			for i in CUT.size() - 1:
				for k in 2:
					var a := from + i * 3 + k
					T.append_array(PackedInt32Array([a, a + 1, a + 4, a, a + 4, a + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P
	arrays[Mesh.ARRAY_TEX_UV] = U
	arrays[Mesh.ARRAY_TEX_UV2] = U2
	arrays[Mesh.ARRAY_COLOR] = C
	arrays[Mesh.ARRAY_CUSTOM0] = K
	arrays[Mesh.ARRAY_INDEX] = T
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m
