extends "res://systems/byways/marks/piece.gd"
## mirror — a mirror on a frame that throws the sun where it is wanted: {fn (props_sun.gd: its child "Disc" turns), at, face, up
## (m, the middle of the disc), to?: place | {variant: place} (where it points when nobody turns it), r = 2.4 (m, the light on the
## ground), hour = [9, 15.5], fed?: mark (it only has what that mark's mirror sends it), col?}. The light is a real lamp close above the ground,
## the way there a shaft of dust. aim(p) while `led`; sunny(): is there a sun to send?

const Sun := preload("res://systems/byways/props_sun.gd")

var led := false
var k := 0.0
var _n: Node3D
var _disc: Node3D
var _mid := Vector3.ZERO
var _to := Vector3.INF
var _lamp: SpotLight3D
var _shaft: MeshInstance3D
var _sun := false
var _slow := 0.0


func build() -> void:
	var at := Places.at(d.at)
	_n = add(Props.make(str(d.fn)), at, Places.yaw(d.at, float(d.get("face", 0.0))))
	_disc = _n.get_node("Disc")
	_mid = _disc.global_position
	if d.has("col"):
		Props.WP.collider(root, at, float(d.col[0]), at.y - 0.3, at.y + float(d.col[1]), id)
	if d.has("to"):
		_to = Places.at(d.to if not (d.to is Dictionary and not d.to.has("p")) else d.to.get(str(rec.get("v", "")), d.to.values()[0]))
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color("#ffdfa6")
	_lamp.spot_range = 24.0
	_lamp.spot_attenuation = 0.35
	_lamp.spot_angle_attenuation = 0.28
	_lamp.shadow_enabled = str(G.quality.get("name", "high")) == "high"
	_lamp.visible = false
	root.add_child(_lamp)
	_shaft = Sun.shaft()
	_shaft.visible = false
	root.add_child(_shaft)
	_slow = 0.0


func sunny() -> bool:
	return _sun


func aim(p: Vector3) -> void:
	_to = p


## Seldom: is the sun up there, and is there one behind the clouds?
func _look() -> void:
	var h: float = B.hour()
	var hours: Array = d.get("hour", [9.0, 15.5])
	var W = G.sys("weather")
	_sun = h > float(hours[0]) and h < float(hours[1]) and (W == null or float(W.state.get("cover", 0.3)) < 0.78 and float(W.rain_at(_mid)) < 0.2)
	if _sun and d.has("fed"):
		var from = B.marks.piece(str(d.fed), "mirror") if str(d.fed) != id else null
		_sun = from != null and from.k > 0.5


func tick(dt: float) -> void:
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.5
		_look()
	k = move_toward(k, 1.0 if _sun and _to != Vector3.INF else 0.0, dt * 0.8)
	_lamp.visible = k > 0.01
	_shaft.visible = _lamp.visible
	if k <= 0.01:
		return
	var r := float(d.get("r", 2.4))
	var way := _mid - _to
	var far := maxf(1.0, way.length())
	way /= far
	var up := minf(14.0, far)
	_lamp.global_position = _to + way * up
	_lamp.look_at(_to, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT)
	_lamp.spot_angle = rad_to_deg(atan2(r, up))
	_lamp.light_energy = float(d.get("glow", 9.0)) * k
	Sun.set_shaft(_shaft, _mid, _to, float(d.get("wide", 0.5)), r * 0.86, k * float(d.get("dust", 1.0)))
	# the disc halves the angle between the sun and the way the light goes
	var sun: Vector3 = G.sys("sky").sun_dir
	var face := (sun - way).normalized()
	if face.length_squared() > 0.5:
		var want := Basis.looking_at(-face, Vector3.UP if absf(face.y) < 0.95 else Vector3.RIGHT)
		_disc.global_basis = _disc.global_basis.orthonormalized().slerp(want, 1.0 - exp(-dt * 4.0))
