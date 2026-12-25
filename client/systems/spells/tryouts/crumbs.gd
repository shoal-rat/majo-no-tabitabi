extends "res://systems/spells/tryouts/spot.gd"
## Paper birds: five crumbs of stardust hang above her, as shy as sparrows. Whatever she does they keep out of reach, on
## foot or on the broom; a paper bird they let come close. They gather where she learned the art, and afterwards wherever
## she sends the birds up outside a fight.

const N := 5
const NOTES := [1.0, 1.122, 1.26, 1.498, 1.682]

var list: Array[Dictionary] = []      # {i, pos, home, vel, gone, bird}
var _n := 0


func _setup(_row: Dictionary) -> void:
	art = "shikigami"
	key = "crumbs"
	icon = "star"
	S.arts.birds.keepers.push_front(self)
	G.on("arts:learned", func(e):
		if e is Dictionary and str(e.get("id", "")) == art:
			_gather())


func wanted() -> bool:
	return A.knows(art) and not A.spot_done(key) and at.is_finite()


func step(dt: float, P) -> void:
	if S.arts.cranes != null and A.knows(art) and not A.busy and not A.spot_done(key) and not S.arts.birds.fighting \
			and (not at.is_finite() or P.pos.distance_squared_to(at) > 45.0 * 45.0):
		_gather()
	super(dt, P)


func _gather() -> void:
	clear()
	at = G.sys("player").pos
	_look_t = 0.0


func build() -> void:
	list.clear()
	_n = 0
	var C = G.sys("collect")
	var star: Mesh = C._mm.star.multimesh.mesh if C else SphereMesh.new()
	for i in N:
		var a := TAU * i / N + 0.6
		var home := at + Vector3(sin(a) * (3.4 + 0.5 * (i % 3)), 0, cos(a) * (3.4 + 0.5 * (i % 3)))
		home.y = ground(home.x, home.z) + 5.4 + 0.7 * (i % 3)
		var mi := piece(star, null, home)
		mi.scale = Vector3.ONE * 0.001
		list.append({"i": i, "pos": home + Vector3(0, 6, 0), "home": home, "vel": Vector3.ZERO, "gone": false, "bird": "", "node": mi, "age": -0.12 * i})
	S.sfx("sparkle", at + Vector3(0, 5, 0), 0.8)


func tick(dt: float, P) -> void:
	var her: Vector3 = P.pos + Vector3(0, 1.0, 0)
	for c in list:
		c.age += dt
		if c.gone:
			c.node.visible = false
			continue
		if c.bird != "carry":
			var away: Vector3 = c.pos - her
			var d := maxf(0.05, away.length())
			var want: Vector3 = c.home + Vector3(0, 0.25 * sin(time * 1.5 + c.i * 2.1), 0)
			if c.bird == "" and d < 6.0:
				# up first, then aside, faster than she can come
				want = c.pos + (away / d * Vector3(1, 0.35, 1) + Vector3(0, 0.9, 0)).normalized() * (6.2 - d) * 2.2
			c.vel += ((want - c.pos) * 26.0 - c.vel * 8.4) * dt
			c.pos += c.vel * dt
			if c.bird == "" and her.distance_to(c.pos) < 3.2:      # no hand gets there, however fast the broom
				c.pos = her + (c.pos - her).normalized() * 3.2
		var shy := 1.0 if c.bird != "" else 0.72 + 0.28 * sin(time * 5.0 + c.i * 1.9)
		c.node.position = c.pos
		c.node.rotation = Vector3(0, time * 1.6 + c.i, 0.18 * sin(time * 2.0 + c.i))
		c.node.scale = Vector3.ONE * maxf(0.001, 0.92 * shy * smoothstep(0.0, 0.5, c.age))
	if _n >= N:
		clear()


# ---- what a paper bird asks of its keeper ---------------------------------------------------------------------------------

func bird_seek(from: Vector3, reach: float):
	if root == null:
		return null
	var best = null
	var bd := (reach + 4.0) * (reach + 4.0)
	for c in list:
		if c.gone or c.bird != "" or c.age < 0.8:
			continue
		var d2: float = c.pos.distance_squared_to(from)
		if d2 < bd:
			bd = d2
			best = c
	if best != null:
		best.bird = "wait"               # it holds still for a bird
	return best


func bird_carry(c: Dictionary, pos: Vector3) -> void:
	c.bird = "carry"
	c.pos = pos
	c.vel = Vector3.ZERO


func bird_give(c: Dictionary) -> void:
	var P = G.sys("player")
	if root == null or c.gone or c.bird != "carry" or P == null or c.pos.distance_to(P.pos + Vector3(0, 1.0, 0)) > 3.0:
		c.bird = ""
		return
	c.gone = true
	_n += 1
	S.burst("pickup", c.pos, {"scale": 0.6})
	S.sfx("crystal_chime", c.pos, 0.7, NOTES[mini(_n, N) - 1])
	say(_n, N, c.pos)
	if _n == N:
		A.finish(self, c.pos)
