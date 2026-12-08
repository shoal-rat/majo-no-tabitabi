extends RefCounted
## The rooms' hearth fire (web world/builders/journey-rooms.js buildJourneyRooms): one shared warm point light that
## sits in the hearth of whichever room the player stands in (her home, Fran's house, the two inns) and flickers.
## Port of the web's numbers: colour ffb373, 17.5 + 1.1 sin(3.77 t) cd, range 12 m, decay 1.55, at the hearth
## (x, floor + 1.65, z - d + 2) while the player is within the room's half extent + 1 m and below floor + 4 m.
## Energy = cd / PI, as every light ported from the web (the look shaders light with LIGHT_COLOR x ATTENUATION / PI,
## and Godot's LIGHT_COLOR carries x PI; systems/sky/sky.gd does the same for the sun).

## web rooms: [x, z, floor y, half width, half depth]
const ROOMS := [
	[2220.0, 48.0, 19.0, 8.1, 8.1],      # elainaHome
	[2055.0, -35.0, 24.0, 8.1, 8.1],     # franHouse
	[-2119.0, -515.0, 30.0, 8.0, 10.5],  # sayaInn
	[-1266.0, 459.0, 50.0, 8.0, 10.5],   # crownInn
]
const COLOR := Color("ffb373")
const CANDELA := 17.5
const FLICKER := 1.1
const RANGE := 12.0
const DECAY := 1.55

var light: OmniLight3D
var room := -1


func setup(parent: Node3D) -> void:
	light = OmniLight3D.new()
	light.name = "HearthFire"
	light.light_color = COLOR
	light.omni_range = RANGE
	light.omni_attenuation = DECAY
	light.shadow_enabled = false
	light.light_specular = 0.2
	light.visible = false
	parent.add_child(light)


## The room a point stands in (index into ROOMS), or -1.
static func room_at(p: Vector3) -> int:
	for i in ROOMS.size():
		var r: Array = ROOMS[i]
		if absf(p.x - r[0]) < r[3] + 1.0 and absf(p.z - r[1]) < r[4] + 1.0 and p.y < r[2] + 4.0:
			return i
	return -1


## Each frame: p = the player's position, t = seconds.
func update(p: Vector3, t: float) -> void:
	if light == null:
		return
	var i := room_at(p) if p.is_finite() else -1
	if i != room:
		room = i
		light.visible = i >= 0
		if i >= 0:
			var r: Array = ROOMS[i]
			light.position = Vector3(r[0], r[2] + 1.65, r[1] - r[4] + 2.0)
	if i >= 0:
		light.light_energy = (CANDELA + FLICKER * sin(t * 3.77)) / PI
