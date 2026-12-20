extends RefCounted
## A small fire can still catch after the year's first thaw. An existing
## grass fire cannot run on beneath a newly settled snow cover.
func run(t) -> void:
	await t.boot()
	var look = G.sys("look")
	var season = look.seasons
	var before: String = season.season
	var fire = preload("res://systems/elements/ground_fire.gd").new(G.sys("elements"))
	var x := 2100.7
	var z := -36.67
	var weather = G.sys("weather")
	var wet = weather.enabled
	weather.enabled = false
	season.go("winter",false)
	t.ok(season.snow_at(x,z) > 0.9 and not fire._under_snow(2220.0,60.0),"the glade and the hometown have distinct snow cover")
	t.eq(fire.ignite(x,z,1.3,1.0),0,"dry grass data does not ignite through snow")
	season.go("summer",false)
	t.ok(fire.ignite(x,z,1.3,1.0)>0,"the same spot can ignite after a thaw")
	season.go("winter",false)
	for i in 20:
		fire._tick(fire._now())
	t.eq(fire.ignite(x,z,2.7,1.0),0,"no spreading at the snow line")
	t.ok(fire.heat_at(x,z) == 0.0 and fire.cells.is_empty(),"snow extinguishes an existing grass fire")
	fire.extinguish(x,z,6.0)
	season.go(before,false)
	weather.enabled = wet
