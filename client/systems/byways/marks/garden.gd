extends "res://systems/byways/marks/piece.gd"
## garden — the six beds of the flower valley: {quest, beds: [place, …], face, low: place (the hollow where water stays)}.
## While the quest runs each bed shows how wet it is (`wet`, kept in the run's variable "wet"); afterwards the variant
## says what grew: "bed_<colour>", "pool" (the hollow is a lotus pond) or "thyme".

const COLORS := {"white": "#fff4e6", "red": "#e8505b", "blue": "#7d93e6"}
var beds: Array = []            # [{node, at, soil (material), sprouts}]
var wet: Array = []
var need := 6.0
var over := 12.0


func build() -> void:
	var v := str(rec.get("v", ""))
	var kept = B.rec(str(d.quest)).get("vars", {}).get("wet", [])
	var list: Array = d.beds
	for i in list.size():
		var at := Places.at(list[i])
		var n := add(Props.make("bed_plot"), at, Places.yaw(list[i], float(d.get("face", 0.0)) + 0.12 * sin(i * 2.3)))
		_lay(n, at)
		beds.append({"node": n, "at": at, "soil": (n.get_node("Soil") as MeshInstance3D).material_override, "sprouts": n.get_node("Sprouts")})
		wet.append(float(kept[i]) if kept is Array and i < kept.size() else 0.0)
		if v.begins_with("bed_"):
			n.add_child(Props.make("bed_flowers", Color(COLORS.get(v.substr(4), "#fff4e6")).lerp(Color.WHITE, 0.0)))
		elif v == "thyme":
			n.add_child(Props.make("bed_thyme"))
	if v == "pool":
		var low := Places.at(d.low)
		add(Props.make("lotus_pool"), low + Vector3(0, float(d.low.get("lift", 0.0)), 0))
	for i in beds.size():
		show_bed(i, v == "")


## Tilt the plot with the land under it.
func _lay(n: Node3D, at: Vector3) -> void:
	var W = G.sys("world")
	if W == null:
		return
	var up := Vector3(W.height_at(at.x - 1.2, at.z) - W.height_at(at.x + 1.2, at.z), 2.4, W.height_at(at.x, at.z - 1.2) - W.height_at(at.x, at.z + 1.2)).normalized()
	var f := n.global_basis.z
	var x := up.cross(f).normalized()
	n.global_basis = Basis(x, up, x.cross(up).normalized())


## 0 dry · 1 watered · 2 too much
func state(i: int) -> int:
	return 0 if wet[i] < need else (1 if wet[i] <= over else 2)


func show_bed(i: int, growing := true) -> void:
	var b: Dictionary = beds[i]
	var k := clampf(wet[i] / need, 0.0, 1.0)
	var flood := smoothstep(over, over + 3.0, wet[i]) if growing else 0.0
	var m := b.soil as ShaderMaterial
	m.set_shader_parameter("tone", Color(0.23, 0.13, 0.12, 0.72 * k).lerp(Color(0.24, 0.40, 0.46, 0.80), flood))
	m.set_shader_parameter("mirror", flood)
	b.sprouts.visible = growing and wet[i] >= need
	b.sprouts.scale = Vector3.ONE * clampf(0.35 + (wet[i] - need) * 0.4, 0.35, 1.0)
	b.sprouts.position.y = -0.05 * flood


## Rain on the garden at p for dt: the bed under the cloud drinks. → its index or -1
func pour(p: Vector3, r: float, dt: float) -> int:
	var best := -1
	var least := r
	for i in beds.size():
		var g := Vector2(beds[i].at.x - p.x, beds[i].at.z - p.z).length()
		if g < least:
			least = g
			best = i
	if best >= 0:
		wet[best] = minf(over + 4.0, wet[best] + dt)
		show_bed(best)
	return best
