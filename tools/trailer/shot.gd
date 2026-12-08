extends RefCounted
## A trailer shot: one take of the promo, rendered off-screen by `tools/trailer/take.sh <shot>` (tools/trailer/rig.gd).
## Write one file per take in tools/trailer/shots/<name>.gd that extends this one and overrides what it needs:
##
##   extends "res://tools/trailer/shot.gd"
##   func _init() -> void:
##       seconds = 5.0                                   # the shot proper; the take adds `handles` on each side
##       args = {"quality": "ultra", "hour": "10.5"}     # game params read at boot (`--hour`, `--outfit`, `--god` …)
##   func setup(R) -> void:                             # untimed, may await: story jump, weather, place her, mount
##       await R.story("flowers", "girl")
##       await R.place(Vector3(-1388, 0, 230), 1.28)
##   func drive(R, t: float) -> void:                   # every physics tick: inputs and steering
##       R.move(0, 1)
##   func camera(R, t: float):                          # every frame: a view (pos, look, fov, roll) or null = game camera
##       return view(R.P.visual_pos + Vector3(0, 2, 5), R.P.visual_pos, 50.0)
##
## Time: t = 0 is the first frame of the shot proper. The rig runs drive / camera / frame over
## [-handles - preroll, seconds + handles) at exactly 1/60 s per frame and records [-handles, seconds + handles):
## (seconds + 2 × handles) × 60 frames. The preroll is not recorded: streaming, TAA history and the exposure settle there.
## Camera moves written as pure functions of t (spline, ring, along) are smooth by construction; R.chase smooths a camera
## that rides with her. The rig's API (R.P, R.cam, R.inp, R.world, R.story(), R.place(), R.mount(), R.steer(), R.hold(),
## R.move(), R.broom_pitch(), R.chase(), R.hud(), R.dialogue(), R.weather(), R.frames(), R.wait()) is listed in rig.gd.

## seconds of the shot proper
var seconds := 5.0
## seconds recorded before and after it (cut room for the edit)
var handles := 0.5
## seconds run before the first recorded frame, not recorded
var preroll := 1.0
## game params (`--key=value` after `--`), merged before the systems start; values are strings
var args: Dictionary = {"quality": "ultra"}
## the in-play HUD (vitals, compass, prompts, toasts, place cards): off for clean plates
var hud := false
## dialogue boxes and captions
var dialogue := true


## Untimed preparation (may await): story jump, weather, place her, mount the broom, stage props.
func setup(_R) -> void:
	pass


## Every physics tick over the whole timeline (preroll included): virtual inputs and steering.
func drive(_R, _t: float) -> void:
	pass


## Every frame: a view Dictionary {pos, look, fov = 60, roll = 0} (see view()), or null for the game's own camera.
func camera(_R, _t: float):
	return null


## Every frame, after every system: HUD toggles, one-off events at a time, logging.
func frame(_R, _t: float) -> void:
	pass


# ---- camera helpers (pure functions: the same t gives the same view) -------------------------------------------------

static func view(pos: Vector3, look: Vector3, fov := 60.0, roll := 0.0) -> Dictionary:
	return {"pos": pos, "look": look, "fov": fov, "roll": roll}


## u in 0..1 eased: linear, in, out, inOut (cubic), smooth (smoothstep), smoother (C2: no jolt at either end).
static func ease01(u: float, kind := "smoother") -> float:
	u = clampf(u, 0.0, 1.0)
	match kind:
		"linear": return u
		"in": return u * u * u
		"out": return 1.0 - pow(1.0 - u, 3.0)
		"inOut": return 4.0 * u * u * u if u < 0.5 else 1.0 - pow(-2.0 * u + 2.0, 3.0) / 2.0
		"smooth": return u * u * (3.0 - 2.0 * u)
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)


## How far t is through [t0, t1] (clamped), eased.
static func along(t: float, t0: float, t1: float, kind := "smoother") -> float:
	return ease01((t - t0) / maxf(1e-6, t1 - t0), kind)


## A point on a level circle round `center`: angle in rad (0 = +z, PI/2 = +x), `height` above the center.
static func ring(center: Vector3, radius: float, angle: float, height := 0.0) -> Vector3:
	return center + Vector3(sin(angle) * radius, height, cos(angle) * radius)


## Catmull-Rom (centripetal) through `points` (>= 2), u 0..1 by arc length: a constant-speed path when u is linear in t.
static func spline(points: Array, u: float) -> Vector3:
	var n := points.size()
	if n == 0:
		return Vector3.ZERO
	if n == 1:
		return points[0]
	const SUB := 24
	var lens := PackedFloat32Array()
	var total := 0.0
	var prev: Vector3 = points[0]
	for s in n - 1:
		for k in range(1, SUB + 1):
			var p := _seg(points, s, float(k) / SUB)
			total += prev.distance_to(p)
			lens.append(total)
			prev = p
	var want := clampf(u, 0.0, 1.0) * total
	var i := lens.bsearch(want)
	i = mini(i, lens.size() - 1)
	var l0 := lens[i - 1] if i > 0 else 0.0
	var f := (want - l0) / maxf(1e-6, lens[i] - l0)
	var seg := i / SUB
	var local := (float(i % SUB) + f) / SUB
	return _seg(points, seg, local)


static func _seg(pts: Array, s: int, u: float) -> Vector3:
	var p1: Vector3 = pts[s]
	var p2: Vector3 = pts[s + 1]
	var p0: Vector3 = pts[s - 1] if s > 0 else p1 + (p1 - p2)
	var p3: Vector3 = pts[s + 2] if s + 2 < pts.size() else p2 + (p2 - p1)
	# centripetal knots (alpha 0.5): no cusps or loops on uneven key spacing
	var t0 := 0.0
	var t1 := t0 + pow(maxf(1e-4, p0.distance_to(p1)), 0.5)
	var t2 := t1 + pow(maxf(1e-4, p1.distance_to(p2)), 0.5)
	var t3 := t2 + pow(maxf(1e-4, p2.distance_to(p3)), 0.5)
	var t := lerpf(t1, t2, u)
	var a1 := p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
	var a2 := p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
	var a3 := p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
	var b1 := a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
	var b2 := a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
	return b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1))
