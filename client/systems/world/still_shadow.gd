extends RefCounted
## The shadow of a still mesh of the bake. The paint of its walls (render/toon.gdshader) thins out before the camera and
## lets old roofs sag, so the engine would draw it into every shadow map with the whole of it: each corner once for every
## face that meets there, and a fragment asked whether it is there at all. A twin in a plain paint throws the shadow
## instead: the mesh's welded points (meshes/create_shadow_meshes) and nothing else. Tiles, whose ribs shade the grooves
## between them, sag in their twin as they do in the picture (render/roof_shadow.gdshader).

const TWIN := "Cast"
const TILE := 6.0                                       # layer of the tiles in Look.SURFACES
enum {ONE_SIDE, BOTH_SIDES, TILES}
static var _plain: Array[Material] = []


## From now on mi throws its shadow through a twin, unless its paint has holes.
static func hand_over(mi: MeshInstance3D) -> void:
	if mi.mesh == null or mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or mi.has_node(TWIN):
		return
	var kind := ONE_SIDE
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s) as ShaderMaterial
		var both := m != null and m.shader == Look._double_sided_toon()
		if m == null or not both and m.shader != Look.shader("toon") or m.get_shader_parameter("alpha_scissor") != 0.0 \
				or m.get_shader_parameter("field_paint"):
			return
		var surf = m.get_shader_parameter("surf")
		if both:
			kind = BOTH_SIDES
		elif surf is Vector4 and surf.x == TILE and m.get_shader_parameter("weather_k"):
			kind = TILES
	if _plain.is_empty():
		for paint in [StandardMaterial3D.new(), StandardMaterial3D.new(), ShaderMaterial.new()]:
			_plain.append(paint)
		_plain[BOTH_SIDES].cull_mode = BaseMaterial3D.CULL_DISABLED
		_plain[TILES].shader = Look.shader("roof_shadow")
	var twin := MeshInstance3D.new()
	twin.name = TWIN
	twin.mesh = mi.mesh
	twin.material_override = _plain[kind]
	twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	twin.gi_mode = GeometryInstance3D.GI_MODE_DISABLED      # its paint is nobody's colour
	twin.layers = mi.layers
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(twin)


## Whether mi throws a shadow, by itself or through its twin.
static func throw(mi: MeshInstance3D, on: bool) -> void:
	var twin := mi.get_node_or_null(TWIN) as MeshInstance3D
	if twin:
		twin.visible = on
	else:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
