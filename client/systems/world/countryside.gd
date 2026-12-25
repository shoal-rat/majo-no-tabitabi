extends RefCounted
## Visual adjuncts to the existing sites in data/gen/landmarks.json. The
## static holder owns their lifetime. The cache only keeps immutable meshes.
const Relief := preload("res://systems/world/rural.gd")
const FORMS := {
	"windmills": "mills",
	"trilithons": "crown",
	"stoneCircle": "circle",
	"lighthouse": "light",
	"bridgeRuin": "bridge",
	"chapelRuin": "abbey",
	"well": "well",
	"pier": "harbour",
	"cairn": "cairn",
	"bench": "bench",
	"flowerValley": "bench",
	"swingTree": "swing",
	"dolmen": "dolmen",
	"wayShrine": "roadside",
	"snags": "snag",
	"fallenGiant": "fallwood",
	"rockfall": "rockfall",
	"ancientTree": "grove",
	"watchtower": "tower",
	"aqueduct": "aqueduct",
	"hermitCottage": "hermit",
	"farmstead": "farm",
	"charcoalCamp": "charcoal",
	"shepherdHut": "shepherd",
	"tarn": "pond",
	"boathouse": "boat",
	"apiary": "apiary",
	"cragFalls": "crag", "quarry": "quarry", "tor": "granite", "beaconKeep": "keep",
}
var sites := {}
var cache := {}
var trunk := Transform3D.IDENTITY


func setup(world) -> void:
	for row in G.data("landmarks", {}).get("LANDMARKS", []):
		if not FORMS.has(row.kind):
			continue
		if G.quality.get("name") == "low" and not row.kind in ["cragFalls", "quarry", "tor", "beaconKeep", "watchtower"]:
			continue
		var key: String = world.chunk_key(row.x, row.z)
		# The fallen trunk is instance-only. Its nearest static neighbour
		# is the watchtower, 350 m away (well inside the stream radius).
		if row.id == "fallen_giant":
			if not world._chunks.has(key):
				key = "11_7"
			var log_id := "flora_fallen1"
			if world._fit.get(log_id) == "x":
				var box: Dictionary = world._protos[log_id].box
				var half := maxf(absf(box.min[0]), absf(box.max[0])) * 0.8 * 2.7
				var anchor := Vector3(row.x, world.height_at(row.x, row.z), row.z)
				var xf := Transform3D(Basis(Vector3.UP, row.angle), anchor)
				trunk = xf.affine_inverse() * world.on_slope(xf, 0, half)
		if not sites.has(key):
			sites[key] = []
		sites[key].append(row)


static func _place(row: Dictionary, height: Callable) -> Transform3D:
	var yaw := float(row.angle)
	match row.kind:
		"pier": yaw = 5.0 * PI / 16.0
		"bridgeRuin": yaw -= PI * 0.5
		"cragFalls": yaw = 0.06981317
		"boathouse": yaw = 0.0
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(row.x, height.call(row.x, row.z), row.z))


func _kit(row: Dictionary, height: Callable, low: bool):
	var builder := Relief.new()
	builder.frame_world = _place(row, height)
	builder.trunk = trunk
	builder.variant = absi(hash(str(row.id))) % 127
	builder.height = height
	builder.low = low
	builder.call(FORMS[row.kind])
	return builder


## The sites of a chunk whose meshes are not made yet (main thread) …
func missing(key: String) -> Array:
	return sites.get(key, []).filter(func(row): return not cache.has(str(row.id)))


## … and their kits, filled on any thread. attach() makes the meshes.
func fill(rows: Array, height: Callable, low: bool) -> Dictionary:
	var out := {}
	for row in rows:
		out[str(row.id)] = _kit(row, height, low)
	return out


func attach(parent: Node3D, key: String, height: Callable, material: Material, kits := {}) -> void:
	if not sites.has(key):
		return
	var holder := parent.get_node_or_null("chunk_" + key) as Node3D
	if not holder:
		return
	for row in sites[key]:
		var xf := _place(row, height)
		var id := str(row.id)
		if not cache.has(id):
			cache[id] = (kits[id] if kits.has(id) else _kit(row, height, G.quality.get("name") == "low")).build()
		if not cache[id]:
			continue
		var node := MeshInstance3D.new()
		node.name = "Country_" + id
		node.mesh = cache[id]
		node.material_override = material
		node.transform = holder.transform.affine_inverse() * xf
		node.visibility_range_end = 760.0 if row.kind in ["cragFalls", "beaconKeep", "quarry"] else 310.0
		node.visibility_range_end_margin = 26.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.extra_cull_margin = 1.35
		holder.add_child(node)
