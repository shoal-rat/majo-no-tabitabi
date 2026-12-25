extends "res://systems/regions/place.gd"
## The small things beside the paths (docs/systems/regions.md, "Waysides"): six kinds, four of each. A row of
## data/regions.json names the script and which of the four it is (k). They greet nobody and stand on no chart; the first
## time she comes close one line says what she sees. Texts: regions.<script>.….

const F := Forms
const Shore := preload("res://systems/regions/shore.gd")
const U_ := Vector3.UP
const WIND := Vector3(0.8645, 0.0, 0.5026)      # where the wind blows to (systems/sky/sky.gd, mv_wind)
const CLOSE := 9.0                              # m: the first line

static var _stone: ShaderMaterial

var k_ := 0                                     # which of the four
var foot := Vector3.ZERO                        # its middle, on the ground
var _met := true


func adopt(regions, r: Dictionary) -> void:
	super(regions, r)
	k_ = int(r.get("k", 0))


## Old stone in the open, one material for all of them (render/field_stone.gdshader): UV.y is the height above the ground.
static func stone() -> ShaderMaterial:
	if _stone == null:                                       # whole before anyone sees it: places are built on several threads
		var m := ShaderMaterial.new()
		m.shader = preload("res://render/field_stone.gdshader")
		_stone = m
	return _stone


## Tells the points a kit has got since `from` how high above the ground they are.
func rise(k, from: int) -> void:
	for i in range(from, k._p.size()):
		var p: Vector3 = k._p[i]
		k._uvs[i] = Vector2(0.0, maxf(0.0, p.y - ground(p.x, p.z)))


## Its place on the ground: first thing in far() and near().
func plant() -> void:
	foot = on_ground(float(row.site[0]), float(row.site[1]))


func begin() -> void:
	_met = bool(state().get("met", false))


func tick(_dt: float, her: Vector3) -> void:
	if _met or G.mode != "play" or her.distance_squared_to(foot) > CLOSE * CLOSE or _hush():
		return
	_met = true
	state()["met"] = true
	say("meet")


## In a scene, a race, a spar or a fight it keeps its first line for the next time.
static func _hush() -> bool:
	var E = G.sys("errands")
	var C = G.sys("combat")
	return E != null and not E.can_talk() or C != null and C.in_combat


## How many of its four are done.
func kin() -> int:
	var n := 0
	for id_ in sys.places:
		var p = sys.places[id_]
		if p.tongue == tongue and bool(p.state().get("done", false)):
			n += 1
	return n


## Its own is done: the line for this one, and when it was the last of the four the line for all of them.
func finish(line := "") -> void:
	var first := not bool(state().get("done", false))
	if line != "":
		say(line, {}, 6.0)
	done()
	if first and kin() == 4:
		say("all", {}, 7.0)
