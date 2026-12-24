class_name CombatBeasts
## The wild bestiary (web src/combat/beasts.js, golem armour from types.js). Every foe asks for a different answer:
##   paper      流浪书页  flutter, paper-cut darts; fire ×3 / wind ×2 end them             hp 110  poise 40
##   blob       泥沼团    splits at 65 %; fire bakes it 8 s, then earth / thunder / heavy  hp 240  poise 95
##   blob_small           the halves (hp 55 % of what was left, min 8)                    hp 75   poise 28
##   wolf       荒原狼    pack: a bait in front, flankers behind; fire scares, wind shoves  hp 240  poise 100
##   moth       啄星蝠    harries brooms, dives, nibbles mana; wind / thunder tumble it   hp 220  poise 70
##   wisp       迷路的灯火 drifts in and bursts (16, r 3.4); water ×4 / wind ×2           hp 60   poise 10
##   golem      隘口石卫  stone shell 320 (thunder / earth / heavy break it), slam, rocks   hp 950  poise 360
##   froststag  霜角鹿    ice ward 50 % (fire), charge, frost stomp, ice lances            hp 520  poise 210
##   embersnake 余烬蛇    fire ward 50 % (water), bite, ring of flame, lobbed fire          hp 470  poise 185

static var C


static func install(T: Dictionary) -> void:
	C = CombatTypes.C
	T["paper"] = {"body": "pages", "scale": 1.45, "material": "paper", "hp": 110, "radius": 0.5, "height": 1.9, "fly": true,
		"hover": 0.35, "bob": 0.16, "speed": 3.8, "sight": 12, "flammable": 1.0, "burn_time": 2.5, "burn_dps": 30.0,
		"mult": {"fire": 3.0, "wind": 2.0}, "drops": {"stardust": [1, 3], "heart": 0.05}, "poise": 40, "dissolve": Color("#fff1c4"),
		"ranged": true, "think": func(e, dt): paper_think(e, dt)}
	T["blob"] = {"body": "mud", "material": "flesh", "hp": 240, "radius": 0.62, "height": 0.85, "speed": 1.9, "sight": 12,
		"drops": {"stardust": [2, 3], "heart": 0.1}, "poise": 95, "dissolve": Color("#c9a57a"), "mult": {"earth": 1.3},
		"think": func(e, dt): blob_think(e, dt), "damage_scale": func(e, info): return blob_scale(e, info),
		"on_damaged": func(e, n, info): blob_damaged(e, n, info)}
	var small: Dictionary = T.blob.duplicate()
	small.merge({"scale": 0.62, "hp": 75, "radius": 0.42, "height": 0.58, "speed": 2.5, "drops": {"stardust": [1, 1]},
		"poise": 28, "rally": false}, true)
	T["blob_small"] = small
	T["wolf"] = {"asset": "ani_wolf", "scale": 1.6, "material": "flesh", "hp": 240, "radius": 0.6, "height": 1.15, "speed": 7.0,
		"sight": 18, "drops": {"stardust": [2, 4], "heart": 0.12}, "poise": 100, "stagger_t": 1.2, "flammable": 0.5, "burn_dps": 8.0,
		"clips": {"idle": "Idle", "move": "Walk", "run": "Gallop", "attack": "Attack", "hit": "Idle_HitReact_Left", "death": "Death", "leap": "Gallop_Jump"},
		"think": func(e, dt): wolf_think(e, dt), "on_damaged": func(e, n, info): wolf_damaged(e, n, info)}
	T["moth"] = {"asset": "mon_bat", "scale": 1.3, "material": "flesh", "hp": 220, "radius": 0.55, "height": 0.75, "fly": true,
		"hover": 3.4, "bob": 0.25, "speed": 7.0, "sight": 22, "drops": {"stardust": [2, 3], "heart": 0.06}, "flammable": 0.8,
		"burn_dps": 14.0, "conductive": true, "poise": 70, "ranged": true, "mult": {"wind": 1.4},
		"clips": {"idle": "Bat_Flying", "fly": "Bat_Flying", "move": "Bat_Flying", "attack": "Bat_Attack", "hit": "Bat_Hit", "death": "Bat_Death"},
		"think": func(e, dt): moth_think(e, dt), "on_damaged": func(e, _n, info): moth_damaged(e, info)}
	T["wisp"] = {"body": "flame", "material": "flame", "hp": 60, "radius": 0.45, "height": 0.95, "fly": true, "hover": 1.2, "bob": 0.2,
		"speed": 2.6, "sight": 14, "immune": ["fire", "burning"], "mult": {"water": 4.0, "wind": 2.0}, "drops": {"stardust": [1, 3]},
		"no_flee": true, "dissolve": Color("#ffb060"), "poise": 10, "rally": false, "think": func(e, dt): wisp_think(e, dt)}
	T["golem"] = {"asset": "mon_golem_big", "scale": 0.72, "material": "stone", "hp": 950, "radius": 1.0, "height": 2.6, "speed": 2.0,
		"sight": 16, "brave": true, "heavy": true, "armor": 320, "poise": 360, "stagger_t": 1.8, "drops": {"stardust": [6, 9], "heart": 0.5},
		"mult": {"wind": 0.4}, "clips": {"idle": "Idle", "move": "Walk", "run": "Run", "attack": "Attack", "hit": "HitRecieve", "death": "Death"},
		"on_spawn": func(e): e.armor = 320.0, "think": func(e, dt): golem_think(e, dt),
		"damage_scale": func(e, info): return golem_scale(e, info), "on_damaged": func(e, n, info): golem_damaged(e, n, info)}
	T["froststag"] = {"asset": "sculpt_froststag", "scale": 1.05, "material": "flesh", "hp": 520, "radius": 0.85, "height": 2.2,
		"speed": 4.6, "sight": 18, "immune": ["frozen"], "drops": {"stardust": [6, 9], "heart": 0.4}, "poise": 210, "stagger_t": 1.6,
		"mult": {"fire": 1.3}, "clips": {"idle": "Idle", "move": "Walk", "run": "Gallop", "attack": "Attack_Headbutt", "kick": "Attack_Kick",
			"hit": "Idle_HitReact_Left", "death": "Death", "leap": "Gallop_Jump"},
		"on_spawn": func(e): CombatWards.add_ward(C, e, "ice", roundf(e.max_hp * 0.5), {"regen": 14.0}),
		"think": func(e, dt): stag_think(e, dt), "on_crash": func(e): CombatTricks.crashed(e)}
	T["embersnake"] = {"asset": "sculpt_embersnake", "scale": 0.82, "material": "flesh", "hp": 470, "radius": 0.8, "height": 2.3,
		"speed": 2.8, "sight": 16, "immune": ["burning", "fire"], "drops": {"stardust": [6, 9], "heart": 0.4}, "poise": 185,
		"stagger_t": 1.5, "mult": {"water": 1.3, "ice": 1.2},
		"clips": {"idle": "Snake_Idle", "move": "Snake_Walk", "attack": "Snake_Attack", "leap": "Snake_Jump", "hit": "Snake_Idle", "death": "Snake_Idle"},
		"on_spawn": func(e): CombatWards.add_ward(C, e, "fire", roundf(e.max_hp * 0.5), {"regen": 13.0}),
		"think": func(e, dt): snake_think(e, dt)}


# ---- 流浪书页 ---------------------------------------------------------------------------------------------------------

static func paper_think(e: Foe, dt: float) -> void:
	var lv = e.parts.get("leaves")
	if lv is Array:
		# the three leaves open and close about the spine; quicker when it is about to strike
		var beat := sin(C.time * (13.0 if e.atk != null else 5.0) + e.id)
		for i in lv.size():
			lv[i].rotation.y = (i - 1) * 0.62 + (0.30 if i != 1 else 0.10) * beat
	if CombatTypes.front(e, dt) != "fight":
		return
	var P = C.player
	var d := CombatTypes.dist_p(e)
	e.cd -= CombatTypes.haste_dt(e, dt)
	if d < 4.0 and e.cd <= 0.0:
		e.cd = 1.7 + randf() * 1.2
		e.attack("slap", 0.5, 0.6, func(en, _a):
			var dir := CombatAttacks.flat_dir(en.pos, P.pos)
			en.vel += dir * 11.0
			C.after(0.18, func(): CombatAttacks.melee(C, en, 1.6, 1.2, 6.0, {"burst": "hit_wind", "color": Color("#fff1c4"), "knock": 3.0}), en), {
			"tell": func(en):
				en.data["dy"] = 0.5
				C.sfx("paper", {"pos": en.pos, "vol": 0.6, "pitch": 1.4}),
			"during": func(en, a, ddt):
				en.face(P.pos.x, P.pos.z, ddt, 10.0)
				if a.fired:
					en.data["dy"] = 0.0})
		return
	if d >= 4.0 and d < 13.0 and e.cd <= 0.0:
		e.cd = 2.6 + randf()
		e.attack("cuts", 0.55, 0.4, func(en, _a):
			C._shots.volley(CombatTypes.ctx(en, func(): return Vector3(en.pos.x, en.pos.y + 0.95, en.pos.z)), P,
				{"n": 3, "fan": 0.35, "gap": 0.07, "el": "wind", "color": Color("#fff1c4"), "speed": 16.0, "size": 0.18, "damage": 4.0, "turn": 0.2}), {
			"tell": func(en): C.fx.burst("charge_done", Vector3(en.pos.x, en.pos.y + 0.95, en.pos.z), {"color": Color("#ffe0a0"), "scale": 0.45})})
		return
	CombatTypes.circle(e, 3.4, CombatTypes.speed_of(e), dt, 1.0 if e.id % 2 else -1.0)
	if d > 7.0:
		CombatTypes.go_toward(e, P.pos.x, P.pos.z, CombatTypes.speed_of(e), dt, 3.0)


# ---- 泥沼团 -----------------------------------------------------------------------------------------------------------

static func blob_think(e: Foe, dt: float) -> void:
	var D := e.data
	if float(D.get("baked_t", 0.0)) > 0.0:
		D.baked_t -= dt
		e.slow = minf(e.slow, 0.35)
		if D.baked_t <= 0.0:
			var cr = e.parts.get("crust")
			if cr is Node3D:
				cr.visible = false
	if CombatTypes.front(e, dt) != "fight":
		return
	var P = C.player
	var d := CombatTypes.dist_p(e)
	e.cd -= CombatTypes.haste_dt(e, dt) * (0.35 if float(D.get("baked_t", 0.0)) > 0.0 else 1.0)
	if d < 6.5 and e.cd <= 0.0 and e.grounded:
		e.cd = 2.6 + randf()
		var target: Vector3 = P.pos
		e.attack("hop", 0.75, 0.7, func(en, _a):
			var T := 0.62
			en.vel = Vector3((target.x - en.pos.x) / T, 22.0 * T * 0.5, (target.z - en.pos.z) / T)
			C.after(T, func():
				CombatAttacks.shockwave(C, en, en.pos, 2.3, 11.0, {"burst": "splash", "shake": 0.14, "knock": 5.0, "color": Color("#b08a5a"),
					"element": "water", "power": 0.4})
				C.sfx("slime", {"pos": en.pos}), en), {
			"tell": func(en):
				CombatAttacks.warn_at(C, target, 2.3, 0.75 + 0.62, Color("#c9a57a"))
				C.sfx("slime", {"pos": en.pos, "vol": 0.6, "pitch": 0.8})})
		return
	CombatTypes.go_toward(e, P.pos.x, P.pos.z, CombatTypes.speed_of(e), dt, 1.8)
	CombatTypes.anim(e, d > 1.8)


static func blob_scale(e: Foe, info: Dictionary) -> float:
	if not (float(e.data.get("baked_t", 0.0)) > 0.0):
		return 0.4 if info.get("element") == "water" else 1.0
	var el = info.get("element")
	return 2.6 if el == "earth" or el == "thunder" or info.get("heavy", false) or info.get("shatter", false) else 0.6


static func blob_damaged(e: Foe, _n: float, info: Dictionary) -> void:
	var D := e.data
	if e.dead:
		return
	var baked := float(D.get("baked_t", 0.0)) > 0.0
	if info.get("element") == "fire" and not baked:
		D["baked_t"] = 8.0
		var cr = e.parts.get("crust")
		if cr is Node3D:
			cr.visible = true
		C.fx.burst("steam", e.center(), {"scale": 1.0})
		C.ctext.text(Vector3(e.pos.x, e.pos.y + e.height + 0.4, e.pos.z), G.t("combat.baked"), {"kind": "word", "target": e, "color": Color("#f0c890"), "size": 0.9})
		return
	if info.get("element") == "water" and not baked:
		e.hp = minf(e.max_hp, e.hp + 8.0)
		return
	if int(D.get("gen", 0)) >= 1 or D.get("split", false) or baked or info.get("dot", false):
		return
	if e.hp > e.max_hp * 0.65 or e.hp <= 6.0:
		return
	D["split"] = true
	var hp := maxf(8.0, roundf(e.hp * 0.55))
	for sgn in [-1.0, 1.0]:
		var at := Vector3(e.pos.x + cos(e.yaw) * 0.9 * sgn, e.pos.y + 0.3, e.pos.z - sin(e.yaw) * 0.9 * sgn)
		var c: Foe = C.spawn("blob_small", at, {"aggro": true, "hp": hp, "camp": e.camp, "persistent": e.persistent, "wave": e.wave,
			"no_appear": true, "snap": false})
		if c:
			c.data["gen"] = 1
			c.vel = Vector3(cos(e.yaw) * 4.0 * sgn, 6.0, -sin(e.yaw) * 4.0 * sgn)
			c.encounter = e.encounter
	C.fx.burst("splash", e.center(), {"scale": 1.4})
	if C.time - float(C.get_meta("split_tip", -99.0)) > 60.0:
		C.set_meta("split_tip", C.time)
		C.ctext.text(Vector3(e.pos.x, e.pos.y + 1.6, e.pos.z), G.t("combat.splitTip"), {"color": Color("#f0c890"), "size": 0.75, "dur": 2.0})
	C.sfx("slime", {"pos": e.pos, "pitch": 1.2})
	C.kill(e, "split", {"silent": true})


# ---- 荒原狼 -----------------------------------------------------------------------------------------------------------

static func _pack_of(e: Foe):
	return e.encounter if e.encounter != null else e.camp


static func _her_facing() -> float:
	var P = C.player
	if P.on_broom or G.camera == null:
		return P.yaw
	var f: Vector3 = -G.camera.global_basis.z
	return atan2(f.x, f.z)


## The attack and its projected ink share a rounded corridor. Outside
## the ink, a late slide or a ricochet cannot manufacture an extra hit.
static func _route(e: Foe, goal: Vector3, reach: float, width: float, hue: Color) -> void:
	var axis := CombatAttacks.flat_dir(e.pos, goal)
	var span: float = C.fx.accents.tells.route(C, e, axis, reach, width, hue)
	e.data["run_start"] = e.pos
	e.data["run_axis"] = axis
	e.data["run_span"] = span
	e.data["run_width"] = width


static func in_route(e: Foe, point: Vector3) -> bool:
	var v: Vector3 = point - e.data.run_start
	v.y = 0.0
	var axis: Vector3 = e.data.run_axis
	var span: float = e.data.run_span
	var width: float = e.data.run_width
	var d := v.dot(axis)
	if d < 0.0 or d > span:
		return false
	var cap := minf(span * 0.5, width)
	v -= axis * clampf(d, cap, span - cap)
	return v.length_squared() <= width * width


## Horizontal exponential drag while airborne (Foe.step). Stop at the
## leading paws rather than aiming for the player's centre of mass.
static func _flight_time(origin: Vector3, target: Vector3) -> float:
	var along := maxf(0.4, Vector2(target.x - origin.x, target.z - origin.z).length() - 1.69)
	return clampf(-log(maxf(0.5, 1.0 - 0.6 * along / 16.0)) / 0.6, 0.16, 0.70)


static func wolf_think(e: Foe, dt: float) -> void:
	var D := e.data
	if e.burning and not (e.fear_t > 0.0):
		CombatTypes.scare(e, 1.6)
	# Test the bite in flight. front() consumes the entire recovery, by
	# which time a wolf may already have passed through the attack arc.
	if float(D.get("bite", 0.0)) > 0.0:
		D.bite = maxf(0.0, D.bite - dt)
		if e.atk != null and e.atk.fired and G.mode == "play" and C.player_alive():
			if in_route(e, C.player.pos) and CombatAttacks.in_arc(C, e, 1.46, 0.81):
				D.bite = 0.0
				C.fx.accents.claw(e, Color("#ff8c49"), 1.78)
				var dealt := CombatAttacks.hurt_player(C, e, 13.0, {"knock": 6.0})
				if dealt > 0.0:
					C.fx.burst("hit_earth", C.player.pos + Vector3.UP, {"scale": 0.9})
			else:
				var old: Vector3 = C._shots.dodge_origin()
				if old.is_finite() and in_route(e, old) and CombatAttacks.in_arc_at(C, e, old, 1.46, 0.81) \
						and CombatPacing.perfect_dodge(C, e):
					D.bite = 0.0
					C.fx.accents.claw(e, Color("#7fdcff"), 1.78)
	D["fire_t"] = float(D.get("fire_t", randf())) - dt
	if D.fire_t <= 0.0:
		D.fire_t = 0.5
		var es = G.sys("elements")
		if es and es.has_method("is_burning_at") and es.is_burning_at(e.pos.x, e.pos.z):
			CombatTypes.scare(e, 1.2)
	if CombatTypes.front(e, dt) != "fight":
		return
	var P = C.player
	var d := CombatTypes.dist_p(e)
	e.cd -= CombatTypes.haste_dt(e, dt)
	# the pack: who is alive, who is the bait (lowest id), who is lunging
	var pack = _pack_of(e)
	var bait := e
	var lunging := 0
	var n := 0
	var rank := 0
	for o in C.enemies:
		if o.dead or o.type != "wolf" or not o.aggro or _pack_of(o) != pack:
			continue
		n += 1
		if o.id < bait.id:
			bait = o
		if o.id < e.id:
			rank += 1
		if o != e and (o.atk != null or float(o.data.get("bite", 0.0)) > 0.0):
			lunging += 1
	var fy := _her_facing()
	var to_e := CombatAttacks.flat_dir(P.pos, e.pos)
	var facing := to_e.x * sin(fy) + to_e.z * cos(fy)
	var is_bait := bait == e or n < 2
	if e.cd <= 0.0 and lunging == 0:
		D["ready"] = float(D.get("ready", 0.0)) + dt
	else:
		D["ready"] = 0.0
	if e.cd <= 0.0 and lunging == 0 and d > 2.5 and d < 11.0 and ((facing < 0.55 or D.ready > 1.2) if is_bait else facing < 0.2):
		e.cd = 2.8 + randf() * 1.4
		var tg := {"p": P.pos, "stride": false}
		var quick := not is_bait
		# At the edge of the lane a flight takes 0.70 s. Keep the
		# recovery alive through touchdown, including one physics tick.
		var recover := maxf(0.70, _flight_time(e.pos, P.pos) + 0.16)
		e.attack("lunge", 0.5 if quick else 0.7, recover, func(en, _a):
			var dir := CombatAttacks.flat_dir(en.pos, tg.p)
			# Meet the marked height with the forepaws. A fixed upward kick
			# previously put the body above a downhill target at contact.
			var flight := _flight_time(en.pos, tg.p)
			var rise: float = clampf((tg.p.y - en.pos.y) * 0.75, -1.35, 1.35)
			var launch := clampf(Foe.GRAV * 0.5 * flight + (rise + 0.18) / flight, 1.85, 8.25)
			en.vel = Vector3(dir.x * 16.0, launch, dir.z * 16.0)
			en.reach_hold = 0.95
			en.yaw = atan2(dir.x, dir.z)
			C.fx.accents.wake(en, Color("#ff9246"), 1.08)
			en.data["bite"] = flight + 0.14
			C.sfx("growl", {"pos": en.pos, "pitch": 1.2}), {
			"tell": func(en):
				tg.p = P.pos
				_route(en, tg.p, minf(11.0, en.pos.distance_to(tg.p) + 1.42), 1.36, Color("#ff582d"))
				C.fx.burst("charge_done", en.head_pos(0.75), {"color": Color("#ffb070"), "scale": 0.5})
				C.sfx("growl", {"pos": en.pos}),
			"during": func(en, a, ddt):
				if not a.fired:
					en.face(tg.p.x, tg.p.z, ddt, 12.0)
					if not tg.stride:
						# Start the crouch in the tell. The Gallop_Jump clip
						# leaves the ground at .40 and lands at .89 seconds.
						var rate := clampf(0.49 / _flight_time(en.pos, tg.p), 0.94, 2.08)
						if a.windup - a.t <= 0.40 / rate:
							tg.stride = true
							en.play("leap", {"once": true, "speed": rate, "fade": 0.08, "next": "idle"})})
		return
	if D.get("pack_leader", false) and not D.get("howled", false):
		D["howled"] = true
		C.sfx("growl", {"pos": e.pos, "pitch": 0.7, "vol": 1.0})
		for o in C.enemies:
			if o.type == "wolf" and not o.dead and _pack_of(o) == pack:
				o.haste = maxf(o.haste, 1.2)
	var sp := CombatTypes.speed_of(e)
	if is_bait:
		if d > 10.0:
			CombatTypes.go_toward(e, P.pos.x, P.pos.z, sp, dt, 7.0)
		else:
			CombatTypes.circle(e, 7.0, sp * 0.45, dt, 1.0 if (int(floor(C.time / 3.0)) + e.id) % 2 else -1.0)
	else:
		var side := 1.0 if rank % 2 else -1.0
		# after a howl they come straight from behind
		var ang := fy + PI + side * (0.28 if CombatTricks.quick(e) else 0.75 + 0.25 * (rank >> 1))
		CombatTypes.go_toward(e, P.pos.x + sin(ang) * 6.5, P.pos.z + cos(ang) * 6.5, sp * (1.0 if d > 14.0 else 0.85), dt, 0.8)
		e.face(P.pos.x, P.pos.z, dt, 6.0)
	CombatTypes.anim(e, e.move.length_squared() > 0.2, true)


static func wolf_damaged(e: Foe, _n: float, info: Dictionary) -> void:
	if e.dead:
		return
	if info.get("element") == "fire":
		CombatTypes.scare(e, 1.6)
	var dir = info.get("dir")
	if info.get("element") == "wind" and dir is Vector3:
		var f := Vector3(dir.x, 0, dir.z)
		if f.length_squared() > 1e-4:
			e.vel += f.normalized() * 7.0
			e.vel.y = maxf(e.vel.y, 3.0)
	if e.data.get("pack_leader", false) and not e.data.get("called", false) and e.hp < e.max_hp * 0.5:
		e.data["called"] = true
		C.sfx("growl", {"pos": e.pos, "pitch": 0.6, "vol": 1.0})
		for i in 2:
			var a := randf() * TAU
			var w: Foe = C.spawn("wolf", C.encounters.place("wolf", e.pos.x + cos(a) * 18.0, e.pos.z + sin(a) * 18.0), {"aggro": true, "camp": e.camp})
			if w:
				w.encounter = e.encounter


# ---- 啄星蝠 -----------------------------------------------------------------------------------------------------------

static func moth_think(e: Foe, dt: float) -> void:
	var D := e.data
	if CombatTypes.front(e, dt) != "fight":
		D["dy"] = 0.0
		return
	var P = C.player
	var d := CombatTypes.dist_p(e)
	var gy: float = C.ground_at(e.pos.x, e.pos.z, e.pos.y + 1.0)
	var on_broom: bool = P.on_broom
	e.cd -= CombatTypes.haste_dt(e, dt)
	if float(D.get("dive", 0.0)) > 0.0:
		D.dive -= dt
		e.move = D.dive_v
		D.wing_t -= dt
		if D.wing_t <= 0.0:
			D.wing_t = 0.084
			C.fx.accents.wake(e, Color("#a67aff"), 1.24)
		# Commit to the point from the tell. Skim just in front of it,
		# then climb over the traveller instead of bisecting the torso.
		var remaining: float = (D.dive_target - e.pos).dot(D.dive_v) / 22.0
		var approach := smoothstep(0.0, 1.0, 1.0 - (remaining - 2.7) / maxf(0.6, D.dive_run - 2.7))
		var pull_up := smoothstep(0.0, 1.0, (2.13 - remaining) / 2.25)
		var dip := lerpf(D.dive_start, D.dive_y, approach) + 1.99 * pull_up
		# A player can run across the flight path early. Only allow
		# an extra upward fold, never home the attack toward them.
		var gap := Vector2(P.pos.x - e.pos.x, P.pos.z - e.pos.z).length()
		if gap < 1.85 and absf(P.pos.y + 1.2 - dip) < 1.5:
			dip = maxf(dip, P.pos.y + 0.55 + 1.94 * smoothstep(0.0, 1.18, 1.85 - gap))
		var height := maxf(gy + 0.30, dip)
		var aim := Vector3(e.pos.x, height + e.height * 0.55, e.pos.z)
		if not C.clear_segment(e.center(), aim + e.move * (dt + 0.026)):
			# A tree or a wall cuts a dive short, including the pull-up.
			e.stop_attack()
			e.cd = 1.85
			return
		e.pos.y = height
		D["dy"] = e.pos.y - gy - e.hover
		var her: Vector3 = P.pos + Vector3(0, 1, 0)
		if not D.get("bit", false) and e.center().distance_to(her) < 1.9 and C.clear_segment(e.center(), her):
			D["bit"] = true
			C.fx.accents.claw(e, Color("#c496ff"), 1.43)
			var dealt := CombatAttacks.hurt_player(C, e, 6.0, {"knock": 0.0})
			if dealt > 0.0 and float(P.mana) > 30.0:
				P.mana = maxf(30.0, float(P.mana) - 7.0)
			if dealt > 0.0:
				C.fx.burst("hit_wind", her, {"scale": 0.7})
		if D.dive <= 0.0:
			e.cd = 1.8 + randf() * 1.6
		return
	var want_y: float = P.pos.y + 1.2 + sin(C.time * 1.3 + e.id) * 1.5 if on_broom else P.pos.y + 3.2
	D["dy"] = clampf(want_y - gy - e.hover, -e.hover + 0.5, 60.0)
	if e.cd <= 0.0 and d > 3.2 and d < (16.0 if on_broom else 11.0):
		var target := Vector3(P.pos.x + P.vel.x * 0.35, P.pos.y + 1.0, P.pos.z + P.vel.z * 0.35)
		e.attack("dive", 0.5, 0.15, func(en, _a):
			var dd: Vector3 = target - en.pos
			dd.y = 0.0
			var L := maxf(0.1, dd.length())
			en.data["wing_t"] = 0.0
			en.data["dive_v"] = Vector3(dd.x / L * 22.0, 0, dd.z / L * 22.0)
			en.data["dive_target"] = target
			en.data["dive_run"] = L
			en.data["dive_start"] = en.pos.y
			en.data["dive_y"] = target.y - 0.4
			en.data["dive"] = minf(0.8, (L + 4.0) / 22.0)
			en.data["bit"] = false
			en.play("attack", {"once": true})
			C.sfx("wing_flap", {"pos": en.pos, "pitch": 1.6}), {
			"tell": func(en):
				if not on_broom:
					C.fx.accents.tells.disc(C, en, target, 1.9, Color("#ee9cff"))
				C.fx.burst("charge_done", en.head_pos(0.6), {"color": Color("#ff8a6a"), "scale": 0.55})
				C.sfx("wing_flap", {"pos": en.pos, "pitch": 1.3, "vol": 0.8}),
			"during": func(en, _a, ddt): en.face(target.x, target.z, ddt, 12.0)})
		return
	if on_broom:
		var off := (e.id % 5) * 1.3 - 2.6
		var hx := sin(P.yaw)
		var hz := cos(P.yaw)
		CombatTypes.go_toward(e, P.pos.x - hx * 5.0 + hz * off * 2.0, P.pos.z - hz * 5.0 - hx * off * 2.0, 13.0, dt, 0.5)
		e.face(P.pos.x, P.pos.z, dt, 8.0)
	else:
		CombatTypes.circle(e, 8.0, CombatTypes.speed_of(e) * 0.8, dt, 1.0 if e.id % 2 else -1.0)
	CombatTypes.anim(e, true)


static func moth_damaged(e: Foe, info: Dictionary) -> void:
	if e.dead:
		return
	if info.get("element") == "wind" or info.get("element") == "thunder":
		e.stun(1.5)
		e.data["dive"] = 0.0
		e.vel.y = -2.0


# ---- 迷路的灯火 -------------------------------------------------------------------------------------------------------

static func wisp_think(e: Foe, dt: float) -> void:
	var core = e.parts.get("core")
	if core is Node3D:
		var p := 1.0 + sin(C.time * 7.0 + e.id) * 0.06 + (0.4 * clampf(e.atk.t / e.atk.windup, 0.0, 1.0) if e.atk != null else 0.0)
		core.scale = Vector3.ONE * p
	if CombatTypes.front(e, dt) != "fight":
		return
	var P = C.player
	var d := CombatTypes.dist_p(e)
	if d < 3.4 and absf(P.pos.y - e.pos.y) < 3.0:
		e.attack("burst", 1.0, 0.1, func(en, _a):
			var c: Vector3 = en.center()
			G.emit("element:applied", {"element": "fire", "pos": c, "radius": 2.2, "power": 1.0, "team": "enemy", "source": en})
			C.fx.burst("explosion", c, {"color": Color("#ffa040"), "scale": 1.0})
			C.sfx("explosion", {"pos": c})
			CombatAttacks.shockwave(C, en, c, 3.4, 16.0, {"color": Color("#ff7a2a"), "burst": "hit_fire", "jumpable": false, "knock": 7.0, "shake": 0.28})
			C.kill(en, "self", {"no_drop": true}), {
			"tell": func(en):
				C.fx.accents.tells.disc(C, en, en.pos, 3.4, Color("#ff7a2a"))
				C.sfx("ignite", {"pos": en.pos})})
		return
	CombatTypes.go_toward(e, P.pos.x, P.pos.z, CombatTypes.speed_of(e), dt, 2.5)
	e.data["dy"] = clampf(P.pos.y - C.land_at(e.pos.x, e.pos.z) - 0.2, 0.0, 20.0)


# ---- 隘口石卫 ---------------------------------------------------------------------------------------------------------

static func golem_think(e: Foe, dt: float) -> void:
	if CombatTypes.front(e, dt) != "fight":
		return
	var P = C.player
	var d := CombatTypes.dist_p(e)
	e.cd -= CombatTypes.haste_dt(e, dt)
	var col := Color("#d6c3a0")
	if d < 5.2 and e.cd <= 0.0:
		e.cd = 3.2 + randf()
		e.attack("slam", 1.15, 1.1, func(en, _a):
			CombatAttacks.shockwave(C, en, en.pos, 5.4, 22.0, {"burst": "shatter_rock", "shake": 0.5, "knock": 9.0, "color": col})
			C.fx.burst("crater", en.pos, {"scale": 0.27})
			C.sfx("quake", {"pos": en.pos})
			C.hitstop(0.05), {
			"tell": func(en):
				C.fx.accents.tells.disc(C, en, en.pos, 5.4, Color("#ff9b41"))
				en.play("attack", {"once": true, "speed": 0.75})
				C.sfx("rumble", {"pos": en.pos, "vol": 0.7}),
			"during": func(en, _a, ddt): en.face(P.pos.x, P.pos.z, ddt, 3.0)})
		return
	if d > 5.2 and d < 26.0 and e.cd <= 0.0:
		e.cd = 4.2 + randf() * 1.6
		e.attack("barrage", 0.8, 1.6, func(en, _a):
			C._shots.rock_barrage(CombatTypes.ctx(en), P, {"n": 5, "rise": 0.8, "speed": 22.0, "damage": 11.0, "ring": 2.8}), {
			"tell": func(en):
				C.fx.burst("charge_done", en.head_pos(1.0), {"color": col, "scale": 1.2})
				C.sfx("rumble", {"pos": en.pos})
				en.play("attack", {"once": true, "speed": 0.6}),
			"during": func(en, _a, ddt): en.face(P.pos.x, P.pos.z, ddt, 4.0)})
		return
	CombatTypes.go_toward(e, P.pos.x, P.pos.z, CombatTypes.speed_of(e), dt, 3.5)
	CombatTypes.anim(e, d > 3.5)


static func golem_scale(e: Foe, info: Dictionary) -> float:
	if not (e.armor > 0.0):
		return 1.0
	var el = info.get("element")
	return 0.8 if el == "thunder" or el == "earth" or info.get("shatter", false) else 0.3


static func golem_damaged(e: Foe, n: float, info: Dictionary) -> void:
	if not (e.armor > 0.0):
		return
	var el = info.get("element")
	var breaker: bool = el == "thunder" or el == "earth" or info.get("shatter", false) or info.get("heavy", false)
	e.armor -= n * (2.5 if breaker else 0.25) + (45.0 if C.time - e._shatter_t < 0.05 else 0.0)
	if e.armor <= 0.0:
		e.armor = 0.0
		var at: Vector3 = e.center() + Vector3(0, 0.6, 0)
		C.fx.burst("shatter_rock", at, {"scale": 1.6})
		C.fx.burst("shatter_ice", at, {"scale": 1.2, "color": Color("#9fd8ff")})
		C.sfx("shatter_crystal", {"pos": at})
		C.ctext.text(at, G.t("combat.armorBreak"), {"kind": "word", "target": e, "color": Color("#9fd8ff"), "size": 1.2})
		var sh = e.parts.get("shards")
		if sh is Node3D:
			sh.visible = false
		e.stun(1.6)
		C.hitstop(0.08)


# ---- 霜角鹿 -----------------------------------------------------------------------------------------------------------

## Shared by the live decision and the repeatable charge take.
static func stag_charge(e: Foe) -> void:
	var P = C.player
	e.cd = 4.0 + randf()
	var tg := {"p": P.pos}
	e.attack("charge", 0.85, 0.3, func(en, _a):
		var dir := CombatAttacks.flat_dir(en.pos, tg.p)
		en.data["charge_v"] = Vector3(dir.x * 17.0, 0, dir.z * 17.0)
		en.data["wake"] = 0.0
		en.data["charge"] = minf(1.3, (en.pos.distance_to(tg.p) + 5.0) / 17.0)
		en.data["hit"] = false
		en.reach_hold = float(en.data.charge) + 0.16
		en.busy = false
		en.play("run", {"fade": 0.10, "speed": 1.42, "restart": true})
		en.yaw = atan2(dir.x, dir.z)
		C.sfx("hit_earth", {"pos": en.pos}), {
		"tell": func(en):
			_route(en, tg.p, minf(22.1, en.pos.distance_to(tg.p) + 5.0), 1.53, Color("#46caff"))
			en.play("kick", {"once": true, "speed": 0.8})
			C.sfx("growl", {"pos": en.pos, "pitch": 0.8}),
		"during": func(en, a, ddt):
			if not a.fired:
				en.face(tg.p.x, tg.p.z, ddt, 10.0)})


static func stag_think(e: Foe, dt: float) -> void:
	var D := e.data
	var P = C.player
	var ice := Color("#bfefff")
	if float(D.get("charge", 0.0)) > 0.0:
		D.charge -= dt
		e.move = D.charge_v
		D["wake"] = float(D.get("wake", 0.0)) - dt
		if D.wake <= 0.0:
			D.wake = 0.105
			C.fx.accents.wake(e, Color("#47ccff"), 1.53)
		if not D.get("hit", false) and in_route(e, P.pos) and CombatAttacks.in_arc(C, e, 1.65, 0.83):
			D["hit"] = true
			C.fx.accents.claw(e, Color("#64dcff"), 2.12)
			if CombatAttacks.hurt_player(C, e, 18.0, {"knock": 9.0}) > 0.0:
				C.fx.burst("hit_ice", P.pos + Vector3.UP, {"scale": 1.1})
			# Recover off the antlers. Running in place made the next
			# cycle of the gallop pass through a stationary defender.
			D.charge = 0.0
			e.vel -= D.charge_v * 0.12
		if D.charge <= 0.0:
			e.move = Vector3.ZERO
			e.cd = 1.6
		CombatTypes.anim(e, D.charge > 0.0, true)
		return
	if CombatTypes.front(e, dt) != "fight":
		return
	var d := CombatTypes.dist_p(e)
	e.cd -= CombatTypes.haste_dt(e, dt)
	if e.cd <= 0.0 and d > 6.0 and d < 20.0 and (D.get("charge_next", false) or randf() < 0.6):
		D["charge_next"] = false
		stag_charge(e)
		return
	if e.cd <= 0.0 and d < 6.5:
		e.cd = 3.4 + randf()
		e.attack("stomp", 0.95, 0.9, func(en, _a):
			CombatAttacks.shockwave(C, en, en.pos, 6.0, 12.0, {"burst": "shatter_ice", "shake": 0.3, "knock": 6.0, "color": ice, "element": "ice", "power": 0.8})
			C.sfx("ice_shatter", {"pos": en.pos}), {
			"tell": func(en):
				C.fx.accents.tells.disc(C, en, en.pos, 6.0, Color("#57caff"))
				en.play("attack", {"once": true, "speed": 0.7})
				C.sfx("crystal", {"pos": en.pos})})
		return
	if e.cd <= 0.0 and d < 24.0:
		e.cd = 3.0 + randf()
		e.attack("lances", 0.7, 0.6, func(en, _a):
			C._shots.volley(CombatTypes.ctx(en, func(): return en.head_pos(1.05)), P,
				{"n": 3, "fan": 0.3, "gap": 0.12, "el": "ice", "shape": "lance", "speed": 24.0, "size": 0.5, "damage": 9.0, "turn": 0.25, "rise": 0.04}), {
			"tell": func(en):
				C.fx.burst("charge_done", en.head_pos(1.05), {"color": ice, "scale": 0.9})
				C.sfx("crystal", {"pos": en.pos, "pitch": 1.2}),
			"during": func(en, _a, ddt): en.face(P.pos.x, P.pos.z, ddt, 8.0)})
		return
	if d > 9.0:
		CombatTypes.go_toward(e, P.pos.x, P.pos.z, CombatTypes.speed_of(e), dt, 8.0)
	else:
		CombatTypes.circle(e, 9.0, CombatTypes.speed_of(e) * 0.6, dt, 1.0 if e.id % 2 else -1.0)
	CombatTypes.anim(e, true, d > 12.0)


# ---- 余烬蛇 -----------------------------------------------------------------------------------------------------------

static func snake_think(e: Foe, dt: float) -> void:
	if CombatTypes.front(e, dt) != "fight":
		return
	var P = C.player
	var d := CombatTypes.dist_p(e)
	var fire := Color("#ff8a3a")
	e.cd -= CombatTypes.haste_dt(e, dt)
	if e.cd <= 0.0 and d < 4.2:
		e.cd = 2.6 + randf()
		# Include the last 150 ms of the clip in the interruptible windup.
		# A sidestep across the marked sector now avoids the actual bite.
		var aim: Vector3 = P.pos
		var yaw := atan2(aim.x - e.pos.x, aim.z - e.pos.z)
		e.attack("bite", 0.75, 0.55, func(en, _a):
			en.yaw = yaw
			CombatAttacks.melee(C, en, 3.4, 1.0, 15.0, {"burst": "hit_fire", "color": fire, "knock": 6.0, "element": "fire"}), {
			"tell": func(en):
				C.fx.accents.tells.sector(C, en, yaw, 3.8, 1.0, fire)
				C.sfx("steam", {"pos": en.pos, "pitch": 1.4}),
			"during": func(en, a, ddt):
				if not a.fired:
					en.face(aim.x, aim.z, ddt, 9.0)
					if a.t >= 0.60 and not a.get("snap", false):
						a["snap"] = true
						en.play("attack", {"once": true, "speed": 1.3})})
		return
	if e.cd <= 0.0 and d < 7.0 and randf() < 0.4:
		e.cd = 4.0 + randf()
		e.attack("ring", 1.0, 0.8, func(en, _a):
			CombatAttacks.shockwave(C, en, en.pos, 5.0, 13.0, {"burst": "hit_fire", "color": fire, "element": "fire", "power": 0.7, "knock": 6.0, "shake": 0.25})
			C.sfx("ignite", {"pos": en.pos}), {
			"tell": func(en):
				C.fx.accents.tells.disc(C, en, en.pos, 5.0, fire)
				en.play("leap", {"once": true, "speed": 0.8})})
		return
	if e.cd <= 0.0 and d < 22.0:
		e.cd = 3.2 + randf()
		e.attack("spit", 0.7, 0.6, func(en, _a):
			for i in 3:
				C.after(i * 0.16, func():
					if en.dead or not C.player_alive():
						return
					var o: Vector3 = en.head_pos(0.95)
					var t := Vector3(P.pos.x + ((randf() - 0.5) * 5.0 if i else 0.0), P.pos.y, P.pos.z + ((randf() - 0.5) * 5.0 if i else 0.0))
					var dist := Vector2(t.x - o.x, t.z - o.z).length()
					var T := dist / 15.0
					var v := Vector3((t.x - o.x) / maxf(0.1, T), (t.y - o.y) / maxf(0.1, T) + 0.5 * 9.0 * T, (t.z - o.z) / maxf(0.1, T))
					var L := v.length()
					C._shots.bolt(CombatTypes.ctx(en), o, v / L, {"el": "fire", "speed": L, "gravity": 9.0, "size": 0.42, "damage": 10.0, "splash": 1.4, "turn": 0.0, "life": 3.0})
					en.play("attack", {"once": true, "speed": 1.6}), en)
			C.sfx("cast_fire", {"pos": en.pos}), {
			"tell": func(en):
				C.fx.burst("charge_done", en.head_pos(0.95), {"color": fire, "scale": 0.8})
				C.sfx("steam", {"pos": en.pos, "pitch": 1.1}),
			"during": func(en, _a, ddt): en.face(P.pos.x, P.pos.z, ddt, 8.0)})
		return
	if d > 8.0:
		CombatTypes.go_toward(e, P.pos.x, P.pos.z, CombatTypes.speed_of(e), dt, 6.0)
	else:
		CombatTypes.circle(e, 7.0, CombatTypes.speed_of(e) * 0.5, dt, 1.0 if e.id % 2 else -1.0)
	CombatTypes.anim(e, e.move.length_squared() > 0.1)
