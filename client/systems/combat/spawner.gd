class_name CombatSpawner
extends RefCounted
## Story waves (web src/combat/spawner.js spawnWave): a list of foes in a ring, staggered, resolved when every one of
## them is down. The web spawner also held camps and the 影巢 nests: its update never ran (the journey's camps live in
## encounters.gd) and NESTS is empty, so neither is ported; update() stays for the combat loop.
## A wave is {id, members: [Foe], pending, done, ok}; a member's foe.wave points at it.

signal wave_done

const MAX_ACTIVE := 24
const SPAWN_R := 70.0
const DESPAWN_R := 110.0
const DARK := Color("#8a3cff")
const PAPER := Color("#fff1c4")

var C
var active := false            # a wave is out
var waves: Array = []
var WAVES: Dictionary = {}


func _init(c) -> void:
	C = c
	WAVES = G.data("camps", {}).get("WAVES", {})


func update(_dt: float) -> void:
	pass


func clear() -> void:
	for w in waves:
		w.done = true
		w.ok = false
		w.members.clear()
	waves.clear()
	active = false
	wave_done.emit()


func on_killed(e) -> void:
	if e.camp is Dictionary and e.camp.has("alive"):
		e.camp.alive.erase(e)
	if e.wave is Dictionary:
		_check(e.wave)


## Spawn a wave at pos (x, z; Vector3.INF = the wave's own spot, else 9 m in front of her) and return when it is over:
## true when every member was beaten, false when it was called off (combat cleared, a member taken away).
## id: a camps.json WAVES id, or a list ["paper", ["wolf", 2], ...].
## opts: {r = 7, stagger = 0.18, aggro = true, hp_mul, color, on_spawn: Callable(foe)}.
func spawn_wave(id, pos: Vector3, opts: Dictionary = {}) -> bool:
	var kinds: Array = []
	var r := float(opts.get("r", 7.0))
	var at := pos
	var wid := "list"
	if id is String or id is StringName:
		wid = str(id)
		var w = WAVES.get(wid)
		if not (w is Dictionary):
			push_error("[combat] unknown wave " + wid)
			return true
		kinds = w.get("kinds", [])
		r = float(opts.get("r", w.get("r", r)))
		if not _given(at) and w.get("at") is Dictionary:
			at = Vector3(float(w.at.x), NAN, float(w.at.z))
	elif id is Array:
		for k in id:
			kinds.append(k if k is Array else [k, 1])
	if not _given(at):
		var P = C.player
		at = Vector3(P.pos.x + sin(P.yaw) * 9.0, NAN, P.pos.z + cos(P.yaw) * 9.0) if P != null else Vector3(0, NAN, 0)
	var wave := {"id": wid, "members": [], "pending": 0, "done": false, "ok": false}
	var total := 0
	for k in kinds:
		total += int(k[1])
	var stagger := float(opts.get("stagger", 0.18))
	var i := 0
	waves.append(wave)
	active = true
	for k in kinds:
		var type := str(k[0])
		for j in int(k[1]):
			var p := _ring_pos(type, at.x, at.z, r, i, total)
			var delay := stagger * i
			i += 1
			wave.pending += 1
			if delay > 0.0:
				C.after(delay, func(): _go(wave, type, p, opts))
			else:
				_go(wave, type, p, opts)
	_check(wave)
	while not wave.done:
		await wave_done
	return wave.ok


func _given(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.z)


## A place of its own for number i of n, clear of walls and trunks where the ring has one.
func _ring_pos(type: String, x: float, z: float, r: float, i: int, n: int) -> Vector3:
	var def: Dictionary = C.TYPES.get(type, {})
	var p := Vector3.ZERO
	for k in 6:
		var a := (float(i) / maxf(1.0, n)) * TAU + randf() * 0.6
		var d := r * (0.35 + 0.6 * randf())
		p = Vector3(x + cos(a) * d, NAN, z + sin(a) * d)
		if C.encounters.room(def, Vector3(p.x, C.land_at(p.x, p.z), p.z)):
			break
	return p


func _go(w: Dictionary, type: String, p: Vector3, opts: Dictionary) -> void:
	w.pending -= 1
	if w.done:
		return
	var so := {"aggro": opts.get("aggro", true) != false, "persistent": true, "wave": w}
	if opts.has("hp_mul"):
		so["hp_mul"] = float(opts.hp_mul)
	var e: Foe = C.spawn(type, p, so)
	if e != null:
		w.members.append(e)
		C.fx.burst("summon", e.center(), {"color": opts.get("color", PAPER if type == "paper" else DARK), "scale": 0.9})
		var cb = opts.get("on_spawn")
		if cb is Callable and cb.is_valid():
			cb.call(e)
	_check(w)


## Done when nothing is left to spawn and every member is down; ok unless a member was despawned (hp left).
func _check(w: Dictionary) -> void:
	if w.done or w.pending > 0:
		return
	var ok := true
	for m in w.members:
		if not m.dead:
			return
		if m.hp > 0.0:
			ok = false
	w.done = true
	w.ok = ok
	w.members.clear()    # the foes point at the wave: break the cycle
	waves.erase(w)
	active = not waves.is_empty()
	wave_done.emit()
