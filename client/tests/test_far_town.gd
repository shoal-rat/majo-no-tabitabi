extends RefCounted
## Towns from further off (systems/world/far_town.gd, data/far_town.*): the light faces take over from the bake's tiles and
## balusters with distance and give them back, fill the same place and cost an eighth.
const STREET := Vector3(-2223, 31.7, -536)


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	var p = g.sys("player")
	var w = g.sys("world")
	p.teleport(STREET - Vector3.UP * 1.6, false)
	w.settle(STREET)
	var afar = w.trim.afar
	afar.follow(STREET, true)
	for key: String in afar._index:
		t.eq(afar._index[key].hash, w._chunks[key].hash, key + ": made from the bake that ships")
	var near := 0
	var far := 0
	var astray := []
	for h: Array in afar._held:
		if not is_instance_valid(h[0]):
			continue
		t.ok(h[5], "%s has its far body" % h[0].name)
		near += _tris(h[0].mesh)
		if h[3] == null:
			t.ok(_tris(h[0].mesh) < 60000 and _coarse(h[0].mesh) < 0.02, "%s holds only small things" % h[0].name)
			continue
		far += _tris(h[3].mesh)
		var a: AABB = (h[0].transform * h[0].get_aabb()).grow(0.4)
		if not a.encloses(h[3].transform * h[3].get_aabb()):
			astray.append(str(h[0].name))
	t.ok(near > 1500000 and far * 8 < near, "%d triangles near, %d far" % [near, far])
	t.eq(astray.size(), 0, "the far bodies stand where the near ones do %s" % str(astray.slice(0, 6)))
	_twins(t, w)
	_look(t, afar, STREET, "in the street")
	_look(t, afar, STREET + Vector3(0, 60, 1200), "from the fields")
	_look(t, afar, STREET, "back in the street")


## What the bake's walls throw on the street comes from twins in a plain paint, of the same mesh (systems/world/still_shadow.gd);
## only tiles have a paint of their own there, which lets them sag as they do in the picture.
func _twins(t, w) -> void:
	var many := 0
	var tiles := 0
	var odd := []
	for n: MeshInstance3D in w.root.find_children("Cast", "MeshInstance3D", true, false):
		var of: MeshInstance3D = n.get_parent()
		var surf = of.get_active_material(0).get_shader_parameter("surf")
		var tile: bool = surf is Vector4 and surf.x == Look.SURFACES.tile[0]
		var cut: bool = w.bake_fixes._cuts.get(str(of.get_parent().name).trim_prefix("chunk_"), {}).has(int(n.mesh.surface_get_material(0).resource_name.trim_prefix("wm")))
		many += 1
		tiles += int(tile)
		# (a mesh that is cut is made anew where nothing is drawn, as here: systems/world/bake_fixes.gd)
		if n.mesh != of.mesh or n.mesh.shadow_mesh == null and not cut or n.transform != Transform3D.IDENTITY or tile != (n.material_override is ShaderMaterial) \
				or n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or of.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			odd.append(str(of.get_path()))
	t.ok(many > 200 and tiles > 20 and odd.is_empty(), "%d walls and %d tiled roofs throw their shadow through a twin %s" % [many - tiles, tiles, odd.slice(0, 4)])


## Each sub-mesh is there once: as the bake made it, or as its far body.
func _look(t, afar, eye: Vector3, where: String) -> void:
	afar.follow(eye)
	var wrong := 0
	var there := 0
	for h: Array in afar._held:
		if not is_instance_valid(h[0]):
			continue
		var d := eye.distance_to(eye.clamp(h[1].position, h[1].end))
		var far: bool = d > afar._far
		there += int(far)
		wrong += int(h[0].visible == far or h[3] != null and h[3].visible != far)
		var twin = h[0].get_node_or_null("Cast")
		wrong += int((h[0].cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or twin and twin.visible) != (d < afar._near))
	t.eq(wrong, 0, "%s: %d of %d seen from afar, each once" % [where, there, afar._held.size()])


static func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		n += (mesh.surface_get_array_index_len(s) if mesh.surface_get_array_index_len(s) > 0 else mesh.surface_get_array_len(s)) / 3
	return n


## Share of the triangles one could still see from the far distance: larger than a quarter of a square metre and no lath.
static func _coarse(mesh: Mesh) -> float:
	var a := mesh.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var tri = a[Mesh.ARRAY_INDEX]
	var n := 0
	var all := 0
	for k in range(0, (tri.size() if tri else p.size()) - 2, 3):
		var i: int = tri[k] if tri else k
		var j: int = tri[k + 1] if tri else k + 1
		var l: int = tri[k + 2] if tri else k + 2
		all += 1
		var area := (p[j] - p[i]).cross(p[l] - p[i]).length()
		n += int(area > 0.5 and area > 0.25 * maxf(p[i].distance_to(p[j]), maxf(p[j].distance_to(p[l]), p[l].distance_to(p[i]))))
	return float(n) / maxi(all, 1)
