class_name CombatWards
## Elemental wards, poise / staggers and elite affixes (web src/combat/wards.js). Numbers are the web's:
##   ward  only the counter element breaks it: primary ×3, secondary ×1.6, a matching reaction ≥ ×2, any fusion ≥ ×3,
##         anything else ×0.25, a DoT half that; while it stands HP takes 15 % chip; breaking it lets 50 % through,
##         stuns 2.4 s, exposes ≥ 4 s and reforms after `regen` s (default 14). Capped at 360 points.
##   poise heavy ×1.8, countered ×1.5, shatter ×2, a reaction ×1.6, weaving (another element within 4 s) ×1.5, her
##         charm stream ×0.6; at 0: stagger (def.stagger_t or 1.6 heavy / 1.1) ×1.25 s, the stance grows 25 % (≤ 2×
##         base) and is locked 1 s past the stun; a stagger during a wind-up interrupts it. Regen 18 %/s after 2.5 s.
##   affixes frenzy warded bulwark blink leech volatile pack.

const COUNTER := {
	"fire": ["water", "ice"], "ice": ["fire", "earth"], "wind": ["ice", "earth"],
	"thunder": ["earth", "water"], "water": ["thunder", "ice"], "earth": ["thunder", "wind"],
}
const WARD_REACT := {
	"fire": ["extinguish", "steam", "steamblast"], "ice": ["melt", "thaw", "steam", "steamblast"],
	"water": ["conduct", "freeze", "chargedfog"], "earth": ["shatter", "overload"], "thunder": ["mire"], "wind": ["freeze"],
}
const WARD_COLOR := {
	"fire": Color("#ff7a2a"), "ice": Color("#bfefff"), "wind": Color("#9ff0c0"), "thunder": Color("#c39bff"),
	"water": Color("#58c6ff"), "earth": Color("#d6a96a"),
}
const WARD_CAP := 360.0
const AFFIX_COLOR := {
	"frenzy": Color("#ff7a3a"), "warded": Color("#9fd8ff"), "bulwark": Color("#d6a96a"), "blink": Color("#c39bff"),
	"leech": Color("#58c6ff"), "volatile": Color("#ffb347"), "pack": Color("#ffe08a"),
}


# ---- ward ------------------------------------------------------------------------------------------------------------

## Give e an elemental ward of `mx` points. o: {regen = 14}
static func add_ward(C, e: Foe, el: String, mx: float, o: Dictionary = {}) -> Variant:
	if not COUNTER.has(el):
		return null
	mx = minf(mx, WARD_CAP)
	remove_ward(C, e)
	var sh: Dictionary = C.fx.shell(WARD_COLOR[el])
	e.ward = {"el": el, "hp": mx, "max": mx, "regen": float(o.get("regen", 14.0)), "down_t": 0.0, "shell": sh,
		"hit": 0.0, "fill": 1.0, "tip_t": -9.0}
	if not e.data.get("_owns_ward", false):
		e.data["_owns_ward"] = true
		var owner_ref: WeakRef = weakref(e)
		e.own(func():
			var owner = owner_ref.get_ref()
			if owner:
				remove_ward(C, owner))
	return e.ward


static func remove_ward(C, e: Foe) -> void:
	if e.ward == null:
		return
	C.fx.release(e.ward.shell)
	e.ward = null


## Route a hit through the ward; returns the HP damage that gets through.
static func ward_hit(C, e: Foe, n: float, info: Dictionary) -> float:
	var w = e.ward
	if w == null or w.hp <= 0.0:
		return n
	var el: String = str(info.get("element", ""))
	var c: Array = COUNTER.get(w.el, [])
	var k := 0.25
	if el != "" and c.size() > 0 and el == c[0]:
		k = 3.0
	elif el != "" and c.size() > 1 and el == c[1]:
		k = 1.6
	var re: String = str(info.get("reaction", "")) if info.get("reaction") != null else ""
	if re != "" and WARD_REACT.get(w.el, []).has(re):
		k = maxf(k, 2.0)
	if info.get("fusion", false):
		k = maxf(k, 3.0)
	var dot: bool = info.get("dot", false)
	if dot:
		k *= 0.5
	var before: float = w.hp
	w.hp = maxf(0.0, w.hp - n * k)
	w.hit = 1.0
	var top := Vector3(e.pos.x, e.pos.y + e.height + 0.5, e.pos.z)
	if w.hp <= 0.0:
		break_ward(C, e)
		return roundf(n * 0.5)
	if k < 1.0 and not dot and C.time - float(w.tip_t) > 1.6 and C.mine(info.get("source")):
		w.tip_t = C.time
		var ans: String = c[0]
		C.ctext.text(top, G.t("combat.ward.resist", {"el": G.t("core.element." + ans)}), {"kind": "word", "target": e,
			"color": WARD_COLOR.get(ans, WARD_COLOR[w.el]), "size": 0.92, "dur": 1.2})
		C.sfx("guard", {"pos": e.pos, "vol": 0.45, "pitch": 1.4})
	elif k >= 1.0 and before > 0.0:
		C.fx.burst("hit_" + str(w.el), top, {"scale": 0.7})
	return roundf(n * 0.15)


static func break_ward(C, e: Foe) -> void:
	var w = e.ward
	if w == null:
		return
	w.hp = 0.0
	w.down_t = w.regen
	var c := e.center()
	var col: Color = WARD_COLOR[w.el]
	# Retire the shell on this tick even during hit stop. The surface
	# breaks at its current size rather than blooming from the centre.
	w.shell.mi.visible = false
	var r := maxf(e.radius * 1.5, e.height * 0.62)
	var tint := Color("#49ccff") if w.el == "ice" else col
	C.fx.accents.fracture(e.pos + Vector3.UP * (e.height * 0.52), C.fx.shell_radii(r, e.height), tint)
	C.fx.accents.hit(c, e.pos - C.player_pos(), clampf(e.height, 1.38, 2.3), tint, 0.55)
	C.fx.flash(c, col, 1.15, 0.16, 5.5)
	C.ctext.text(Vector3(e.pos.x, e.pos.y + e.height + 0.7, e.pos.z), G.t("combat.ward.broken"),
		{"kind": "word", "target": e, "color": Color("#fff0c0"), "size": 1.2, "dur": 1.4})
	C.sfx("shatter_crystal", {"pos": e.pos})
	C.fx.starburst(c, {"color": col, "radius": 0.88, "dur": 0.14})
	C.hitstop(0.07)
	C.fx.shake(0.22, 0.25)
	e.stun(2.4)
	e.exposed_t = maxf(e.exposed_t, 4.0)
	G.emit("enemy:ward", {"enemy": e, "state": "break", "el": w.el})


static func update_ward(C, e: Foe, dt: float) -> void:
	var w = e.ward
	if w == null:
		return
	if w.hp <= 0.0:
		w.down_t -= dt
		w.fill = 0.0
		if w.down_t <= 0.0 and not e.dead:
			w.hp = w.max
			w.fill = 0.01
			C.fx.burst("charge_done", e.center(), {"color": WARD_COLOR[w.el], "scale": 1.0})
			G.emit("enemy:ward", {"enemy": e, "state": "reform", "el": w.el})
	else:
		w.fill = minf(1.0, w.fill + dt * 1.2)
	w.hit = maxf(0.0, w.hit - dt * 4.0)
	var show: bool = not e.dead and not e.dormant and not e.hidden and w.fill > 0.001
	var r := maxf(e.radius * 1.5, e.height * 0.62)
	C.fx.set_shell(w.shell, Vector3(e.pos.x, e.pos.y + e.height * 0.52, e.pos.z), r, e.height, w.fill, w.hit,
		clampf(1.0 - w.hp / w.max, 0.0, 1.0) * 0.8, show)


# ---- poise -----------------------------------------------------------------------------------------------------------

static func poise_hit(C, e: Foe, n: float, info: Dictionary, countered: bool) -> void:
	if not (e.poise_max > 0.0) or info.get("dot", false):
		return
	var now: float = C.time
	var el: String = str(info.get("element", "")) if info.get("element") != null else ""
	var weave := el != "" and e._el_last != "" and el != e._el_last and now - e._el_t < 4.0
	if el != "":
		e._el_last = el
		e._el_t = now
	if e._poise_lock_t > 0.0:
		return
	var k := 1.8 if info.get("heavy", false) else 1.0
	if countered:
		k *= 1.5
	if info.get("shatter", false):
		k *= 2.0
	if info.get("reaction") != null and str(info.get("reaction")) != "":
		k *= 1.6
	if weave:
		k *= 1.5
	if el == "sun" and C.mine(info.get("source")):
		k *= 0.6
	e.poise -= n * k
	e._poise_t = 2.5
	if e.poise > 0.0:
		return
	if e.poise_base < 0.0:
		e.poise_base = e.poise_max
	e.staggers += 1
	e.poise_max = minf(roundf(e.poise_base * 2.0), roundf(e.poise_max * 1.25))
	e.poise = e.poise_max
	var sec := float(e.def.get("stagger_t", 1.6 if e.def.get("heavy", false) else 1.1)) * 1.25
	var interrupted: bool = e.atk != null and not e.atk.fired
	e.stun(sec)
	e._poise_lock_t = sec + 1.0
	e.exposed_t = maxf(e.exposed_t, sec + (1.4 if interrupted else 0.8))
	if not e.def.get("heavy", false) and not e.boss and not e.def.get("no_knock", false):
		var sp = C._pos_of(info.get("source"))
		if sp == null:
			sp = C.player_pos()
		var d := Vector3(e.pos.x - sp.x, 0, e.pos.z - sp.z)
		if d.length_squared() > 1e-4:
			d = d.normalized()
			var ph = G.sys("physics")
			var kb: float = ph.knock_dv(5.0, e.radius, e.height) if ph and ph.has_method("knock_dv") else 5.0
			e.vel.x += d.x * kb
			e.vel.z += d.z * kb
			if not e.fly:
				e.vel.y = maxf(e.vel.y, 3.0)
	var top := Vector3(e.pos.x, e.pos.y + e.height + 0.55, e.pos.z)
	C.ctext.text(top, G.t("combat.interrupt" if interrupted else "combat.stagger"), {"kind": "word", "target": e,
		"color": Color("#ffe27a") if interrupted else Color("#ffd98a"), "size": 1.15 if interrupted else 1.05, "dur": 1.2})
	C.fx.burst("spark", top, {"scale": 1.3 if interrupted else 0.9, "color": Color("#ffe7a4")})
	C.fx.starburst(e.center(), {"color": Color("#ffe7a4"), "radius": 1.8 if interrupted else 1.3, "dur": 0.28})
	C.fx.accents.hit(e.center(), e.pos - C.player_pos(), 1.76 if interrupted else 1.3, Color("#ffc356"))
	C.sfx("hit_heavy", {"pos": e.pos, "vol": 0.8, "pitch": 1.05 if interrupted else 1.2})
	C.hitstop(0.09 if interrupted else 0.07)
	C.fx.shake(0.26 if interrupted else 0.18, 0.25)
	if not e.actor and e.clips.has("hit"):
		e.play("hit", {"once": true, "speed": 0.8})
	G.emit("enemy:stagger", {"enemy": e, "interrupted": interrupted})
	if interrupted:
		G.emit("enemy:interrupt", {"enemy": e})


static func update_poise(e: Foe, dt: float) -> void:
	if e._poise_lock_t > 0.0:
		e._poise_lock_t -= dt
	if e._poise_t > 0.0:
		e._poise_t -= dt
	elif e.poise < e.poise_max:
		e.poise = minf(e.poise_max, e.poise + e.poise_max * 0.18 * dt)
	if e.exposed_t > 0.0:
		e.exposed_t -= dt


# ---- affixes ---------------------------------------------------------------------------------------------------------

static func make_elite(C, e: Foe, list: Array) -> void:
	e.elite = true
	e.affixes = list.duplicate()
	for a in list:
		match a:
			"frenzy":
				e.speed_mul *= 1.3
				e.haste *= 1.3
			"warded":
				if e.ward == null:
					var els := ["fire", "ice", "thunder", "water"]
					var el: String = str(e.opts.get("ward_el", els[(e.id * 7) % els.size()]))
					add_ward(C, e, el, roundf(e.max_hp * 0.4), {"regen": 16.0})
			"bulwark":
				e.max_hp = roundf(e.max_hp * 1.5)
				e.hp = e.max_hp
				e.poise_max *= 2.2
				e.poise = e.poise_max
			"pack":
				e.data["pack_leader"] = true
	if e.actor == null:
		e.data["scale_k"] = float(e.data.get("scale_k", 1.0)) * 1.18
	e.data["elite_col"] = AFFIX_COLOR.get(list[0] if list.size() > 0 else "", Color("#ffe08a"))
	e.dmg_mul *= 1.15


static func affix_event(C, e: Foe, kind: String, args: Array) -> void:
	if e.affixes.is_empty():
		return
	for a in e.affixes:
		match [a, kind]:
			["blink", "on_damaged"]:
				_blink(C, e)
			["leech", "on_hit_player"]:
				var P = C.player
				if P and float(P.mana) > 30.0:
					P.mana = maxf(30.0, float(P.mana) - 8.0)
					C.fx.burst("hit_water", P.pos + Vector3(0, 1.2, 0), {"scale": 0.6})
			["leech", "on_death"]:
				C.spawn_pickup("mana", args[0], 1)
			["volatile", "on_death"]:
				C.volatile_blast(args[0])


static func _blink(C, e: Foe) -> void:
	if e.dead or C.time - e._blink_t < 3.5 or randf() > 0.45 or C.player == null:
		return
	e._blink_t = C.time
	var at := blink_spot(C, e)
	if not at.is_finite():
		return                        # walled in on all sides: it stays where it is
	C.fx.burst("summon", e.center(), {"color": Color("#c39bff"), "scale": 0.8})
	e.pos = at + Vector3.UP * (e.hover if e.fly else 0.0)
	e.vel = Vector3.ZERO
	C.fx.burst("summon", e.center(), {"color": Color("#c39bff"), "scale": 0.8})
	C.sfx("teleport", {"pos": e.pos, "vol": 0.6})


## Open ground 5 to 8 m from her that e can blink to: room for its body and nothing solid between the two. INF: none.
static func blink_spot(C, e: Foe) -> Vector3:
	var pp: Vector3 = C.player_pos()
	for k in 8:
		var a := randf() * TAU
		var r := 5.0 + randf() * 3.0
		var at := Vector3(pp.x + cos(a) * r, 0.0, pp.z + sin(a) * r)
		at.y = C.ground_at(at.x, at.z, pp.y + 3.0)
		if not e.fly and C.is_water(at.x, at.z):
			continue
		if C.encounters.room(e.def, at) and C.clear_segment(pp + Vector3.UP * 1.2, at + Vector3.UP * (e.height * 0.6 + (e.hover if e.fly else 0.0))):
			return at
	return Vector3.INF
