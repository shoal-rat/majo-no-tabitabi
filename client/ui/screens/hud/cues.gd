extends Control
## Drawn over the crosshair in design units. Different radii keep a
## projectile landing, the next cast, and an incoming blow independent. Each mark is a flick of the brush over ink.
const T := preload("res://ui/theme/mv_tok.gd")
const HK := preload("res://ui/screens/hud/hk.gd")
const CENTER := Vector2(120, 120)
const INK := Color("#23140f")
const GOLD := Color("#ffcf5e")
const IVORY := Color("#fffbee")
const BLADE := 84.0            # radius the crescents are cut for
const DIAGONALS := [Vector2(0.707, 0.707), Vector2(-0.707, 0.707), Vector2(-0.707, -0.707), Vector2(0.707, -0.707)]
var cast := ""
var cast_t := 1.0
var cast_s := 0.2
var cast_color := IVORY
var power := 0.0
var hit := ""
var hit_t := 1.0
var hit_s := 0.2
var hit_color := IVORY
var weight := 0.0
var defense := ""
var defense_t := 1.0
var defense_color := GOLD
var hurt_t := 1.0
var threat_t := 1.0            # a blow begun outside the picture: where it comes from, as long as it winds up
var threat_s := 0.5
var threat := Vector3.ZERO
var incoming := Vector3.ZERO
var damage := 0.0
static var _blades := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(40.0, 40.0) - CENTER
	size = CENTER * 2.0
	G.on("combat:cue", cue)
	G.mode_changed.connect(_mode)


func _exit_tree() -> void:
	G.off("combat:cue", cue)


func _mode(m: String) -> void:
	if m != "play":
		cast_t = 1.0
		hit_t = 1.0
		defense_t = 1.0
		hurt_t = 1.0
		threat_t = 1.0
		queue_redraw()


func cue(ev: Dictionary) -> void:
	match ev.kind:
		"draw", "windup", "ready", "queued", "release", "denied", "cover":
			cast = ev.kind
			cast_t = 0.0
			cast_color = ev.color
			power = ev.strength
			cast_s = 0.24 if cast == "denied" else (0.125 + power * 0.105)
			if cast == "cover":
				cast_s = 0.48
		"threat":
			threat_t = 0.0
			threat_s = ev.strength
			threat = ev.direction
		"hurt":
			hurt_t = 0.0
			incoming = ev.direction
			damage = ev.strength
		"parry", "dodge", "block":
			defense = ev.kind
			defense_t = 0.0
			defense_color = ev.color
		"ward", "hit", "heavy", "weak", "break", "finish":
			hit = ev.kind
			hit_t = 0.0
			hit_color = ev.color
			weight = ev.strength
			hit_s = 0.16 + 0.14 * weight
	queue_redraw()


func step(dt: float) -> void:
	if minf(minf(cast_t, hit_t), minf(minf(hurt_t, threat_t), defense_t)) >= 1.0:
		return
	# A stop can change the global scale after this frame was sampled.
	# Use the combat clock to avoid ageing the whole mark in one frame.
	var combat = G.sys("combat")
	if combat and combat.get("rdt") != null and combat.rdt > 0.0:
		dt = combat.rdt
	cast_t = minf(1.0, cast_t + dt / cast_s)
	hit_t = minf(1.0, hit_t + dt / hit_s)
	defense_t = minf(1.0, defense_t + dt / 0.35)
	hurt_t = minf(1.0, hurt_t + dt / 0.72)
	threat_t = minf(1.0, threat_t + dt / threat_s)
	queue_redraw()


func _draw() -> void:
	if cast_t < 1.0:
		_cast()
	if hit_t < 1.0:
		_hit()
	if defense_t < 1.0:
		_defend()
	if hurt_t < 1.0 and G.camera:
		_incoming()
	if threat_t < 1.0 and G.camera:
		_warn()


func _stroke(p: Vector2, q: Vector2, col: Color, width: float, a: float) -> void:
	HK.flick(self, p, q, width + 3.2, T.a(INK, 0.8 * a))
	HK.flick(self, p, q, width + 0.7, T.a(col, a))
	HK.flick(self, p, q, width, T.a(col, a), 1)


## A crescent of the brush round the middle, thick at its heart and gone at both tips, `half` radians to each side of
## `angle`. Cut once for every length it comes in, then only turned and scaled.
func _crescent(angle: float, half: float, r: float, w: float, col: Color, a: float) -> void:
	var key := roundi(half * 50.0)
	if not _blades.has(key):
		var pts := PackedVector2Array()
		for side in 2:
			for i in 15:
				var u := (i / 14.0 if side == 0 else 1.0 - i / 14.0) * 2.0 - 1.0
				if side == 1 and (i == 0 or i == 14):
					continue
				pts.append(Vector2.from_angle(u * key / 50.0) * (BLADE + (0.5 if side == 0 else -0.5) * w * (1.0 - u * u)))
		var rim := pts.duplicate()
		rim.append(pts[0])
		_blades[key] = [pts, rim]
	draw_set_transform(CENTER, angle, Vector2.ONE * r / BLADE)
	draw_polyline(_blades[key][1], T.a(INK, 0.78 * a), 3.4, true)
	draw_colored_polygon(_blades[key][0], T.a(col, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _cast() -> void:
	var a := 1.0 - cast_t * cast_t
	var k := HK.ease_out(cast_t)
	if cast == "cover":
		var tint := T.a(cast_color, a)
		var c := CENTER + Vector2(0, 27 + 4 * k)
		draw_arc(c, 9.0, 0, TAU, 28, T.a(INK, 0.8 * a), 5.0, true)
		draw_arc(c, 9.0, 0, TAU, 28, tint, 2.4, true)
		_stroke(c + Vector2(-6, 6), c + Vector2(6, -6), cast_color, 2.4, a)
		return
	if cast == "denied":
		# A closed bar across the lower rim. Never a diagonal hit flash.
		var c := CENTER + Vector2(3.5 * sin(cast_t * 4.0 * PI) * a, 19.0)
		_stroke(c - Vector2(9, 0), c + Vector2(9, 0), cast_color, 3.5, a)
		return
	var r := lerpf(30.0, 17.0, k)
	if cast == "release":
		r = 13.0 + k * (15.0 + power * 15.0)
	elif cast == "queued":
		r = 21.0
	elif cast == "ready":
		r = 24.0 + 12.0 * k
	var color := cast_color.lerp(IVORY, 0.48 * a)
	for i in 4:
		var d := Vector2.from_angle(float(i) * PI * 0.5)
		var side := d.orthogonal() * r * (0.2 + 0.18 * power * a)
		_stroke(CENTER + d * r - side, CENTER + d * r + side, color, 2.4, a)
		if power > 0.8:
			_stroke(CENTER + d * (r + 2.0), CENTER + d * (r + 7.0 * a + 3.0), IVORY, 1.6, a)


func _hit() -> void:
	var a := 1.0 - HK.ease(clampf((hit_t - 0.34) / 0.66, 0.0, 1.0))
	var k := HK.ease_out(hit_t * 3.3)
	var r := 10.0 + 7.0 * (1.0 - k) + hit_t * hit_t * 6.0
	var w := 2.1 + weight * 1.35
	var edge := GOLD if hit == "weak" or hit == "finish" else hit_color
	if hit == "break":
		edge = Color("#6fe0ff")
	for d: Vector2 in DIAGONALS:
		var side := d.orthogonal()
		if hit == "ward":
			var p := CENTER + d * (20.0 + 4.0 * k)
			_stroke(p - side * 5.5, p + side * 5.5, edge, 2.8, a)
			continue
		var p := CENTER + d * r
		var q := p + d * ((8.0 + weight * 9.0) * (0.6 + 0.4 * a))
		_stroke(p, q, edge, w, a)
		HK.flick(self, p, p.lerp(q, 0.65), w * 0.7, T.a(IVORY, a))
		if hit == "break" or hit == "finish" or hit == "weak":
			var tail := q + d * (3.0 + hit_t * 10.0)
			_stroke(tail, tail + d * 6.0 * a, edge, 2.5, a)
	if hit == "finish":
		var p := CENTER - Vector2(0, 28.0 + 7.0 * k)
		_stroke(p - Vector2(0, 7), p + Vector2(0, 7), GOLD, 2.5, a)
		_stroke(p - Vector2(5, 0), p + Vector2(5, 0), IVORY, 2.0, a)


func _defend() -> void:
	var k := HK.ease_out(defense_t)
	var a := 1.0 - defense_t * defense_t
	for i in 2:
		var sign_x := -1.0 if i == 0 else 1.0
		var x := sign_x * (21.0 + k * (9.0 if defense == "block" else 21.0))
		var tip := CENTER + Vector2(x, 0)
		var span := 8.0 if defense == "block" else 14.0
		for side in 2:
			var p := tip + Vector2(-sign_x * 6.0, span if side == 0 else -span)
			_stroke(p, tip, defense_color, 2.6, a)
		if defense != "block":
			_stroke(tip + Vector2(sign_x * 5.0, 0), tip + Vector2(sign_x * (6.0 + 10.0 * a), 0), IVORY, 2.0, a)


## Where a direction in the world lies round the crosshair: ahead is up.
func _bearing(v: Vector3) -> Vector2:
	var right: Vector3 = G.camera.global_basis.x
	right.y = 0.0
	right = right.normalized()
	return Vector2(v.dot(right), v.dot(right.cross(Vector3.UP)))


## Two claws that close in on the side the blow will come from; they meet when it falls.
func _warn() -> void:
	var dir := _bearing(threat)
	var angle := dir.angle()
	var k := threat_t * threat_t
	var a := minf(1.0, threat_t * 7.0) * (1.0 - smoothstep(0.86, 1.0, threat_t) * 0.6)
	var r := 84.0
	var open := lerpf(0.52, 0.06, k)
	var tint := Color("#ffab38").lerp(Color("#ff4d28"), k)
	for s: float in [-1.0, 1.0]:
		_crescent(angle + s * (open + 0.16), 0.18, r, 7.5, tint, a)
	var tip := CENTER + dir * (r + 10.0)
	_stroke(tip + dir.orthogonal() * 6.0, tip - dir * 8.0, tint, 2.8, a)
	_stroke(tip - dir.orthogonal() * 6.0, tip - dir * 8.0, tint, 2.8, a)


func _incoming() -> void:
	var dir := _bearing(incoming)
	var angle := dir.angle()
	var a := (1.0 - hurt_t * hurt_t) * (0.65 + 0.35 * damage)
	var r := 92.0 - HK.ease_out(hurt_t * 4.0) * 13.0
	var span := snappedf(0.24 + 0.18 * damage, 0.02)
	_crescent(angle, span, r, 7.5, Color("#f0382e"), a)
	var p := CENTER + dir * (r + 9.0)
	var q := CENTER + dir * (r + 1.0)
	_stroke(q + dir.orthogonal() * 7.0, p, Color("#ff8a66"), 2.6, a)
	_stroke(q - dir.orthogonal() * 7.0, p, Color("#ff8a66"), 2.6, a)
