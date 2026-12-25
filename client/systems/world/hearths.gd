extends RefCounted
## The rooms' hearth fire (web world/builders/journey-rooms.js buildJourneyRooms): one shared warm point light that
## sits in the hearth of whichever room the player stands in (her home, Fran's house, the two inns) and flickers.
## Port of the web's numbers: colour ffb373, 17.5 + 1.1 sin(3.77 t) cd, range 12 m, decay 1.55, at the hearth
## (x, floor + 1.65, z - d + 2) while the player is within the room's half extent + 1 m and below floor + 4 m. After dark
## the nearest room's fire can also be seen from the street.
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
const SEEN := 50.0                   # metres from which a fire shows through the door after dark

var light: OmniLight3D
var room := -1                       # the one she stands in
var _at := -1                        # the one that is lit; from outside + ROOMS.size()
var _fire: Object
var _coals: MeshInstance3D


## The two parlours have real grates. The inns only share the light.
## Keep the flame centre between the fireback and the irons. In the
## exported rooms the old cones sit behind the stone.
func _grate(i: int) -> void:
	if _fire and _fire.removed:
		_fire = null
	if _fire:
		_fire.count = 0
	_coals.visible = i in [0, 1]
	if i < 0 or i > 1:
		return
	if not _fire:
		var fx = G.sys("fx")
		if fx:
			_fire = fx.flames(17)
	if not _fire:
		return
	var r: Array = ROOMS[i]
	# Both interiors are 16 m deep. ROOMS includes a trigger margin.
	# The back plate in Fran's parlour ends at local z = -6.69 and
	# the grille starts at -6.6175. At home the gap is much wider.
	var p := Vector3(r[0], r[2] + 0.21, r[1] - 8.0 + 0.6 + 0.744)
	_coals.position = p
	p.y += 0.054
	for j in 7:
		var x := float(j - 3) * 0.204
		var h := (1.32 if i == 1 else 1.06) - x * x * 1.24
		_fire.set_cell(j, p + Vector3(x, 0, (j % 2) * 0.004), 0.47, 0.95, j % 3, -h / 0.47)
	for j in 10:
		_fire.set_loop(j + 7, preload("res://systems/fx/flames.gd").EMBER, p, (j + 0.5) * 0.098,
			0.73, Vector3(0.42, 1.37, 0.02), Vector3(0, 0, 0.48 + 0.025 * j), -1.0)
	_fire.count = 17


const Contacts := preload("res://systems/world/room_contacts.gd")
const Dressing := preload("res://systems/world/room_dress.gd")
const Pools := preload("res://systems/world/room_light.gd")
const Page := preload("res://systems/world/illuminated_page.gd")
const Bed := preload("res://systems/world/bed.gd")
const BEDS := [[Vector3(-6.12, 0, 1.5)], [Vector3(-6.07, 0, 1.5)], [Vector3(4.4, 0, -7.0), Vector3(-4.6, 0, -7.3)]]
const BOOKS := [Vector3(0.1, 0.96, -3.34), Vector3(0, 0.8, 0.6), Vector3(4.5, 1.39, 4.25)]


static func _add(parent: Node3D, title: String, mesh: Mesh, m: Material, p: Vector3, reach: float) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = title
	instance.mesh = mesh
	instance.material_override = m
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = reach
	instance.position = p
	parent.add_child(instance)
	return instance


static func _entry(folio: Node3D) -> void:
	var note := Label3D.new()
	note.name = "Bridge"
	note.font = preload("res://ui/theme/mv_fonts.gd").body(0.025, 52)
	note.font_size = 52
	note.text = G.t("story.ep1.atlas")
	note.line_spacing = 20
	note.modulate = Color("442e48")
	note.outline_size = 0
	note.pixel_size = 0.000595
	note.position = Vector3(0.232, 0.121, 0.016)
	note.rotation = Vector3(-PI / 2, 0, -0.04)
	note.double_sided = false
	note.visibility_range_end = 10.0
	folio.add_child(note)


static func _furnish(parent: Node3D, m: Material) -> void:
	var atlas := Page.new().spread(true)
	var ledger := Page.new().spread(false)
	var light_mat := ShaderMaterial.new()
	light_mat.shader = Pools.MATERIAL
	light_mat.render_priority = -4
	# Both inns use the same furniture plan and share their three meshes.
	var furniture: Array[Mesh] = []
	var pools: Array[Mesh] = []
	for k in 3:
		furniture.append(Dressing.new().furnish(k))
		pools.append(Pools.new().paint(k))
	for i in ROOMS.size():
		var r: Array = ROOMS[i]
		var at := Vector3(r[0], r[2], r[1])
		var plan := mini(i, 2)
		Contacts.place(parent, at, i)
		_add(parent, "Interior%d" % i, furniture[plan], m, at, 36)
		_add(parent, "Daylight%d" % i, pools[plan], light_mat, at, 29)
		var book := _add(parent, "Folio%d" % i, atlas if i < 2 else ledger, m, at + BOOKS[plan], 25)
		if i < 2:
			_entry(book)
		for spot: Vector3 in BEDS[plan]:
			_add(parent, "Bed%d" % i, Bed.model(Bed.HOME if i < 2 else Bed.INN), m, at + spot, 36).material_overlay = Bed.ink()


func setup(parent: Node3D, material: Material = null) -> void:
	_furnish(parent, material)
	light = OmniLight3D.new()
	light.name = "HearthFire"
	light.light_color = COLOR
	light.omni_range = RANGE
	light.omni_attenuation = DECAY
	light.shadow_enabled = false
	light.light_specular = 0.2
	light.visible = false
	parent.add_child(light)
	var kit = preload("res://systems/world/atelier_mesh.gd").new()
	for j in 17:
		var q := Vector3((j - 8) * 0.098, 0.039 + 0.02 * sin(j * 4.57), -0.02)
		kit.bead(q, 0.096, 0.063, Color("392332"))
		kit.bead(q + Vector3(0.03, 0.029, 0.028), 0.054, 0.026, Color("ff6115"), kit.LAMP)
	for i in 4:
		var p := Vector3(i * 0.38 - 0.58, 0.031, -0.027)
		kit.beam(p - Vector3(0.235, 0.04, -0.01), p + Vector3(0.235, 0.04, -0.01), 0.068, kit.DARK)
	_coals = MeshInstance3D.new()
	_coals.name = "EmberBed"
	_coals.mesh = kit.build()
	_coals.material_override = material
	_coals.visible = false
	_coals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(_coals)


## The room a point stands in (index into ROOMS), or -1.
static func room_at(p: Vector3) -> int:
	for i in ROOMS.size():
		var r: Array = ROOMS[i]
		if absf(p.x - r[0]) < r[3] + 1.0 and absf(p.z - r[1]) < r[4] + 1.0 and p.y < r[2] + 4.0:
			return i
	return -1


## The room whose open front or windows she could look into from a point outside, or -1.
static func _seen_from(p: Vector3) -> int:
	var best := -1
	var far := SEEN
	for i in ROOMS.size():
		var r: Array = ROOMS[i]
		var d := Vector3(r[0] - p.x, r[2] - p.y, r[1] - p.z).length()
		if d < far:
			far = d
			best = i
	return best


## Each frame: p = the player's position, t = seconds. Indoors the fire lights the room round her. From outside, once it is
## dark, it lights the nearest room, from the floor before the hearth so that it falls out through the door and not the wall.
func update(p: Vector3, t: float) -> void:
	if light == null:
		return
	room = room_at(p) if p.is_finite() else -1
	var i := room
	var share := 1.0
	if i < 0:
		var sky = G.sys("sky") if p.is_finite() else null
		share = smoothstep(0.35, 0.75, float(sky.weather.night)) if sky else 0.0
		i = _seen_from(p) if share > 0.0 else -1
		if i >= 0:
			share *= smoothstep(SEEN, SEEN * 0.7, Vector3(ROOMS[i][0], ROOMS[i][2], ROOMS[i][1]).distance_to(p))
	var at := i if room >= 0 or i < 0 else i + ROOMS.size()
	if at != _at or (i in [0, 1] and (not _fire or _fire.removed)):
		_at = at
		_grate(i)
		light.visible = i >= 0
		if i >= 0:
			var r: Array = ROOMS[i]
			light.position = Vector3(r[0], r[2] + 1.65, r[1] - r[4] + 2.0) if room >= 0 else Vector3(r[0], r[2] + 2.3, r[1] - 2.5)
			light.omni_range = RANGE
	if i >= 0:
		light.light_energy = (CANDELA + FLICKER * sin(t * 3.77)) / PI * share
