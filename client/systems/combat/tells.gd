extends Node3D
## Ground warnings sampled on the combat collision surface, once at
## wind-up. Playback reads the owning attack, never wall-clock time.
const LIMIT := 24
var _mat := ShaderMaterial.new()
var _free: Array[MeshInstance3D] = []
var _live: Array[Dictionary] = []
var _st := SurfaceTool.new()


func _ready() -> void:
	name = "windups"
	_mat.shader = preload("res://systems/combat/tell.gdshader")


func _point(C, origin: Vector3, offset: Vector3, uv: Vector2) -> void:
	var at := origin + offset
	var ground: float = C.ground_at(at.x, at.z, at.y + 1.85)
	offset.y += clampf(ground - at.y, -2.2, 1.65) + 0.174
	_st.set_uv(uv)
	_st.add_vertex(offset)


func _grid(rows: int, cols: int) -> void:
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			var b := a + cols + 1
			_st.add_index(a)
			_st.add_index(b)
			_st.add_index(a + 1)
			_st.add_index(a + 1)
			_st.add_index(b)
			_st.add_index(b + 1)


func _place(e: Foe, origin: Vector3, tint: Color, lane: float) -> void:
	if _live.size() >= LIMIT:
		_release(0)
	var mi: MeshInstance3D
	if _free.is_empty():
		mi = MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = _mat
		add_child(mi)
	else:
		mi = _free.pop_back()
	mi.mesh = _st.commit()
	_st.clear()
	mi.global_position = origin
	MvDrawParam.put(mi, "tint", tint)
	MvDrawParam.put(mi, "lane", lane)
	MvDrawParam.put(mi, "hollow", 0.0)
	MvDrawParam.put(mi, "progress", 0.0)
	mi.visible = true
	_live.append({"mi": mi, "ref": weakref(e), "seq": e.attack_id})


func disc(C, e: Foe, at: Vector3, radius: float, tint: Color) -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 32 if radius > 3.0 else 20
	var rows := 4 if radius > 3.0 else 2
	for j in rows + 1:
		for i in segments + 1:
			var a := TAU * i / segments
			var dir := Vector3(sin(a), 0, cos(a)) * (float(j) / rows)
			_point(C, at, dir * radius, Vector2(0.5 + 0.5 * dir.x, 0.5 + 0.5 * dir.z))
	_grid(rows, segments)
	_place(e, at, tint, 0.0)


## The ground between two circles. `span`: seconds from the start of the attack until this band goes off, which may be
## after the first blow, so that several bands can burst one after another.
func band(C, e: Foe, at: Vector3, r0: float, r1: float, tint: Color, span: float) -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 48
	for j in 4:
		for i in segments + 1:
			var a := TAU * i / segments
			var r := lerpf(r0, r1, j / 3.0)
			var dir := Vector3(sin(a), 0, cos(a))
			_point(C, at, dir * r, Vector2(0.5, 0.5) + Vector2(dir.x, dir.z) * (0.5 * r / r1))
	_grid(3, segments)
	_place(e, at, tint, 0.0)
	var h := _live.back() as Dictionary
	h["span"] = span
	MvDrawParam.put(h.mi, "hollow", maxf(0.001, r0 / r1))


## A single connected route. Use the same body sweep as the charge and
## follow changing elevation so the trail stops at the first solid wall.
func route(C, e: Foe, dir: Vector3, reach: float, width: float, tint: Color) -> float:
	var side := Vector3(-dir.z, 0, dir.x)
	var along := 0.0
	var anchor := e.pos
	var points := PackedVector3Array([Vector3.ZERO])
	for i in ceili(reach / 0.86):
		var d := minf(0.86, reach - along)
		var f: float = C.contacts.sweep(e, anchor, dir * d)
		along += f * d
		anchor += dir * (f * d)
		anchor.y = C.ground_at(anchor.x, anchor.z, anchor.y + 0.95)
		points.append(anchor - e.pos)
		if f < 1.0:
			break
	if along < 0.15:
		disc(C, e, e.pos, e.radius + 0.26, tint)
		return along
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in points:
		for i in 5:
			_point(C, e.pos, p + side * ((0.5 * i - 1.0) * width), Vector2(0.25 * i, p.dot(dir) / along))
	_grid(points.size() - 1, 4)
	_place(e, e.pos, tint, along / maxf(0.1, width))
	var h := _live.back() as Dictionary
	h["path"] = points
	h["flow"] = dir
	h["width"] = width
	h["next"] = 0
	return along


## A forward bite has a sector, rather than a circle beyond the snout.
func sector(C, e: Foe, yaw: float, reach: float, half_angle: float, tint: Color) -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 5:
		for i in 17:
			var a := yaw + (float(i) / 8.0 - 1.0) * half_angle
			var v := float(j) / 4.0
			var delta := Vector3(sin(a), 0, cos(a)) * (v * reach)
			_point(C, e.pos, delta, Vector2(float(i) / 16.0, v))
	_grid(4, 16)
	_place(e, e.pos, tint, -1.0)


func _release(i: int) -> void:
	var mi: MeshInstance3D = _live[i].mi
	mi.visible = false
	mi.mesh = null
	_free.append(mi)
	_live.remove_at(i)


func step() -> void:
	for i in range(_live.size() - 1, -1, -1):
		var h := _live[i]
		var e: Foe = h.ref.get_ref()
		if e == null or e.dead or e.dormant or e.attack_id != h.seq or e.atk == null:
			_release(i)
			continue
		if h.has("span"):
			if e.atk.t >= h.span:
				_release(i)
			else:
				MvDrawParam.put(h.mi, "progress", e.atk.t / h.span)
			continue
		if e.atk.fired:
			# As the paws pass, erase the lane behind them. The faint
			# remainder vanishes immediately on contact or interruption.
			if h.has("path") and float(e.data.get("bite", 0.0)) > 0.0:
				var along: float = (e.pos - h.mi.global_position).dot(h.flow)
				var span: float = e.data.run_span
				MvDrawParam.put(h.mi, "progress", 1.001 + clampf(along / maxf(span, 0.15), 0.0, 1.0))
			else:
				_release(i)
			continue
		var t := clampf(e.atk.t / maxf(0.001, e.atk.windup), 0.0, 1.0)
		MvDrawParam.put(h.mi, "progress", t)
		if h.has("path"):
			# One small swath per terrain slice. Pausing an attack also
			# pauses the advancing wind. Never resample a completed slice.
			var path: PackedVector3Array = h.path
			var until := mini(path.size() - 1, floori((path.size() - 1) * t + 0.45))
			if h.next <= until:
				var wind = G.sys("wake")
				while h.next <= until:
					if wind:
						wind.gust(h.mi.global_position + path[h.next], h.width + 0.66, 0.63, h.flow)
					h.next += 2


func clear() -> void:
	while not _live.is_empty():
		_release(_live.size() - 1)
