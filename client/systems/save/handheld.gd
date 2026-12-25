extends RefCounted
## Mobile policy is applied by save.setup() before sky, player and world are built.
## Keep the shared tier names. Several content systems use them for their LOD policy.


static func enabled() -> bool:
	return OS.has_feature("android") or G.params.has("android-preview")


static func configure(settings: Dictionary, stored: bool) -> void:
	var requested := str(settings.get("quality", "")) if stored else "low"
	var tier := str(G.params.get("quality", requested))
	if tier not in ["low", "med", "high"]:
		tier = "low"
	var q: Dictionary = G.data("quality")[tier].duplicate(true)
	q.name = tier
	q.mobile = true
	for key in ["fsr", "taa", "fxaa", "ssao", "ssil", "sdfgi", "volumetric_fog", "water_refraction", "weathering"]:
		q[key] = false
	q.water_mirror = 0.0
	q.msaa = 0
	q.render_scale = 1.0   # cap the SubViewport only, never downsample text or touch input
	q.shadow_splits = 2
	q.shadow_filter = 0
	q.shadow_distance = 125
	q.shadow_size = 2048
	q.cloud_steps = 4
	q.view_distance = minf(q.view_distance, 1500.0)
	q.grass_range = minf(q.grass_range, 65.0)
	q.lod_threshold = maxf(q.lod_threshold, 1.5)
	if tier == "low":
		compact(q)
		q.life = 0.24
	settings.quality = tier
	G.quality = q
	G.params["nolock"] = "1"
	if OS.has_feature("android"):
		Engine.max_fps = 60 if settings.get("android60", false) else 30
		Engine.get_main_loop().set_quit_on_go_back(false)
		G.on("settings:changed", _settings)


# Also used by touch browsers on low. Keep the high-resolution terrain at
# least as far out as the collision radius. Encounters and room streaming
# distances are the same as on a desktop of this tier. Its far woods, street
# dressing, painted walls and the bent bed under the water stay away.
static func compact(q: Dictionary) -> void:
	q.compact_world = true
	q.shadow_splits = 1
	q.shadow_distance = 46
	q.shadow_size = 1024
	q.shadow_filter = 0
	q.flora_shadows = [26.0, 62.0]
	q.grass_range = 34
	q.flora_density = 0.36
	q.cloud_shadows = false
	q.weathering = false
	q.water_refraction = false
	q.world = {"lod": [168.0, 336.0, 672.0, 1344.0], "plant": 202.0, "rock": 222.0}


static func _settings(all) -> void:
	if all is Dictionary and all.has("android60"):
		Engine.max_fps = 60 if all.android60 else 30


static func render_size(px: Vector2, tier: String) -> Vector2i:
	var lines := 1080.0 if tier == "high" else (900.0 if tier == "med" else 720.0)
	var k := minf(1.0, lines / maxf(1.0, maxf(px.y, px.x / 2.2)))
	return Vector2i(maxi(1, roundi(px.x * k)), maxi(1, roundi(px.y * k)))
