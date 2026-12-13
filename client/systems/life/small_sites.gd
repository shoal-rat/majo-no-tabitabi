extends RefCounted
## Local populations at the new landforms. Coordinates are also the
## place to stop and look. The broad range is for rendering only.
class Site:
	var id: String
	var at: Vector3
	var nest: Vector3
	var day: String
	var dusk: String
	var radius: float
	var reach: float
	var range_m: float
	var key: String
	var airborne := false

	func species(hour: float, rain: float) -> String:
		if id == "tarn" and rain >= 0.25:
			return "frogs"
		if rain > (0.73 if airborne else 0.32):
			return ""
		return day if hour >= 6.4 and hour < 18.4 else dusk


var sites: Array[Site] = []


func setup(world) -> void:
	if not world or not ("landforms" in world) or not world.landforms:
		return
	var data: Dictionary = world.landforms.L
	for p: Dictionary in data.get("pools",[]):
		var mid := Vector3(p.x,p.level,p.z)
		if p.id == "frost_tarn":
			var shore := mid + Vector3(1.0,0,float(p.r)-0.25)
			_add("tarn",shore,11,308,"dragonflies","frogs")
		elif p.has("isle"):
			_add(str(p.isle),mid,7,210,"dragonflies","glowmoths")
	if data.has("summit"):
		var p: Dictionary = data.summit
		_add("summit",Vector3(p.x,p.y,p.z),5.4,365,"eagles","")
	for run: Dictionary in world.landforms.MP.streams.runs:
		var s: Vector4 = run.samples[0]
		if run.stop == "divide":
			_add("divide",Vector3(s.x,s.y,s.z),8,178,"butterflies","glowmoths")
		elif run.stop == "fork":
			_add("fork",Vector3(s.x,s.y,s.z),9,146,"dragonflies","glowmoths")
		elif run.stop == "bench":
			_add("bench",Vector3(s.x,s.y,s.z),9,311,"butterflies","")
	for a: Dictionary in data.get("arches",[]):
		if a.id == "cliff_arch":
			var land := Vector3(a.a[0],a.a[1],a.a[2])
			var sea := Vector3(a.b[0],a.b[1],a.b[2])
			var site := _add("arch",land,15,330,"gullsky","")
			site.nest = land.lerp(sea,0.65) + Vector3(9,0,0)
			site.nest.y = a.top
	for t: Dictionary in data.get("trees",[]):
		if t.id == "waytree":
			var x := float(t.x)+6.0
			_add("blossom",Vector3(x,world.height_at(x,t.z),t.z),12,266,"bees","glowmoths")


func _add(id: String, p: Vector3, radius: float, reach: float, day: String, dusk: String) -> Site:
	var s := Site.new()
	s.id = id
	s.at = p
	s.nest = p
	s.radius = radius
	s.reach = reach
	s.day = day
	s.dusk = dusk
	s.airborne = day == "eagles" or day == "gullsky"
	s.range_m = 126.0 if s.airborne else 39.0
	s.key = "field_"+id
	sites.append(s)
	return s


func lookup(pos: Vector3, observing: bool) -> Site:
	for s in sites:
		var r := s.radius if observing else s.range_m
		if absf(pos.x-s.at.x) > r or absf(pos.z-s.at.z) > r:
			continue
		var clearance := 3.4 if observing else (61.0 if s.airborne else 18.0)
		if absf(pos.y-s.at.y) <= clearance and pos.distance_squared_to(s.at) <= r*r:
			return s
	return null
