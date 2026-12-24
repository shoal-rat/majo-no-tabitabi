class_name CombatGuild
## The 古物商 guild (web src/combat/antiquarians.js, after Mortis77's PR #63): village rigs that pass for ordinary
## merchants until her witch's robe (outfit "elaina") comes within 10.2 m, one of her spells is cast within 14 m, or they
## are hurt. Revealed, they put on the guild's colours, keep to an 18 m leash round their stall (2.8 m height gate) and
## toss a telegraphed trap at her feet (r 1.65 m, 0.7 s wind-up, every 5.5–8 s within 8.5 m); they never chase her
## across the journey, and calm stands them down.
##   antiquarian        char_villager_b  hp 95   toss 10  speed 3.25
##   antiquarian_guard  char_villager_a  hp 125  toss 12  speed 3.45
##   antiquarian_lead   char_town_a      hp 175  toss 15  speed 3.35   (hat + band)
## Events: encounter:revealed {faction, enemy} (+ guild:reveal {enemy}, docs/systems/combat.md),
## encounter:trapResolved {faction, enemy, pos, hit}. Listens to spell:cast {caster, spell, form, pos, dir, team}.
## The costume is built on the body on the first reveal (CombatRogues.wear) and hidden again on spawn and disposal,
## so a pooled body never carries a revealed outfit into a fresh encounter. Camp placement: encounters.gd.

static var C
static var _cast_fn := Callable()

const GUILD := "antiquarian"
const WITCH_RANGE := 10.2
const SPELL_RANGE := 14.0
const LEASH := 18.0
const HEIGHT := 2.8
const WINDUP := 0.7
const RADIUS := 1.65
const GOLD := Color("#e7bd66")
const COSTUMES := {
	"antiquarian": {"cloak": 0x605775, "scarf": 0xe5dac9, "hat": null, "wand": false},
	"antiquarian_guard": {"cloak": 0x473d63, "scarf": 0xcbbed7, "hat": null, "wand": false},
	"antiquarian_lead": {"cloak": 0x67507e, "scarf": 0xf0e3c9, "hat": 0x4e3e68, "band": 0xb99558, "wand": false},
}
## [id, asset, hp, toss damage, speed]
const VARIANTS := [
	["antiquarian", "char_villager_b", 95, 10, 3.25],
	["antiquarian_guard", "char_villager_a", 125, 12, 3.45],
	["antiquarian_lead", "char_town_a", 175, 15, 3.35],
]


static func install(T: Dictionary) -> void:
	C = CombatTypes.C
	for v in VARIANTS:
		T[v[0]] = {"faction": GUILD, "disguise": true, "humanoid": true, "asset": v[1], "tint": v[0], "hp": v[2], "toss_damage": v[3],
			"speed": v[4], "radius": 0.44, "height": 1.66, "sight": WITCH_RANGE, "material": "flesh", "ranged": true, "poise": 30,
			"drops": {"stardust": [5, 9], "heart": 0.35},
			"on_spawn": func(e): on_spawn(e), "on_damaged": func(e, _n, _info): on_damaged(e), "think": func(e, dt): think(e, dt)}
	if _cast_fn.is_valid():
		G.off("spell:cast", _cast_fn)
	_cast_fn = func(ev): _on_cast(ev)
	G.on("spell:cast", _cast_fn)


static func on_spawn(e: Foe) -> void:
	e.data.merge({"x": e.pos.x, "z": e.pos.z, "tx": e.pos.x, "tz": e.pos.z, "revealed": false, "wander": 0.0,
		"cooldown": 1.5 + randf() * 2.0, "attack_token": 0, "costume": []}, true)
	CombatRogues.strip(e)    # whatever this pooled body wore last (guild colours, a rogue's hat, a rider's broom)
	e.own(func(): CombatRogues.strip(e))


static func on_damaged(e: Foe) -> void:
	if e.hp > 0.0:
		expose(e)


## The robe is off: costume on (built once per body), hostile, announced once per camp.
static func expose(e: Foe) -> void:
	if e.data.get("revealed", false) or e.dead:
		return
	e.data["revealed"] = true
	e.aggro = true
	_set_visible(e, true)
	var a := CombatRogues.rig(e)
	if a:
		a.play("cast_raise", {"layer": "upper", "restart": true})
	C.fx.burst("charge_done", e.center(), {"color": GOLD, "scale": 0.85})
	G.emit("enemy:aggro", {"enemy": e})
	G.emit("encounter:revealed", {"faction": GUILD, "enemy": e})
	G.emit("guild:reveal", {"enemy": e})
	var camp = e.camp
	if not (camp is Dictionary and camp.get("guild_announced", false)):
		if camp is Dictionary:
			camp["guild_announced"] = true
		C.toast(G.t("combat.antiquarian.revealed"), {"dur": 2.6})


static func _set_visible(e: Foe, revealed: bool) -> void:
	var a := CombatRogues.rig(e)
	if a == null or a.skeleton == null:
		return
	if revealed and e.data.costume.is_empty():
		e.data["costume"] = CombatRogues.wear(e, e.type, COSTUMES.get(e.type, COSTUMES.antiquarian))
	for p in e.data.costume:
		if is_instance_valid(p):
			p.visible = revealed


static func think(e: Foe, dt: float) -> void:
	var P = C.player
	var D := e.data
	if D.revealed and D.costume.is_empty():
		_set_visible(e, true)    # a rig that came in after the reveal
	if D.has("quits"):
		C.goals.quit(e, dt)
		return
	if not C.player_alive() or G.mode != "play" or C.calm:
		if e.aggro:
			e.aggro = false
			D.attack_token += 1
		e.move = Vector3.ZERO
		_idle(e)
		return
	var near_ground: bool = absf(P.pos.y - e.pos.y) < HEIGHT
	var d := Vector2(P.pos.x - e.pos.x, P.pos.z - e.pos.z).length()
	var in_reach: bool = near_ground and Vector2(P.pos.x - D.x, P.pos.z - D.z).length() < LEASH
	if not D.revealed and in_reach and _outfit() == "elaina" and d < WITCH_RANGE:
		expose(e)
	if not D.revealed or not in_reach:
		if e.aggro:
			e.aggro = false
			D.attack_token += 1
		D.wander -= dt
		if D.wander <= 0.0:
			var yaw := randf() * TAU
			D.tx = D.x + 1.8 * sin(yaw)
			D.tz = D.z + 1.8 * cos(yaw)
			D.wander = 2.5 + randf() * 3.0
		_walk(e, D.tx, D.tz, 1.25, dt)
		return
	# an already revealed guard resumes if approached again; they never pursue across the journey
	e.aggro = true
	D.cooldown -= dt
	if D.cooldown <= 0.0 and d < 8.5:
		_toss(e)
		return
	if d > 3.3:
		_walk(e, P.pos.x, P.pos.z, float(e.def.speed), dt)
	else:
		e.move = Vector3.ZERO
		e.face(P.pos.x, P.pos.z, dt, 7.0)
		_idle(e)


static func _idle(e: Foe) -> void:
	if e._anim != "idle":
		e.play("idle")


static func _walk(e: Foe, x: float, z: float, speed: float, dt: float) -> void:
	var dx := x - e.pos.x
	var dz := z - e.pos.z
	var d := sqrt(dx * dx + dz * dz)
	if d > 0.55:
		var s := speed * e.speed_mul * e.slow / d
		e.move = Vector3(dx * s, 0, dz * s)
		e.face(x, z, dt, 6.0)
	else:
		e.move = Vector3.ZERO


## A trap at her feet: the spot is fixed at the throw, so stepping out of the gold ring dodges it.
static func _toss(e: Foe) -> void:
	var P = C.player
	var D := e.data
	D.cooldown = 5.5 + randf() * 2.5
	e.move = Vector3.ZERO
	var at: Vector3 = P.pos
	at.y = C.ground_at(at.x, at.z, at.y + 0.75)
	D.attack_token += 1
	var turn: int = D.attack_token
	var a := CombatRogues.rig(e)
	if a:
		a.play("cast_throw", {"layer": "upper", "restart": true})
	CombatAttacks.warn_at(C, at, RADIUS, WINDUP, GOLD)
	C.sfx("charge", {"pos": e.pos, "vol": 0.5})
	C.after(WINDUP, func(): _trap(e, turn, at), e)


static func _trap(e: Foe, turn: int, at: Vector3) -> void:
	if turn != int(e.data.attack_token) or e.dead or not e.aggro or not C.player_alive() or G.mode != "play" or _calm():
		return
	C.fx.burst("dust", at, {"color": GOLD, "scale": 0.9})    # web dust_ring
	C.fx.ring(at, RADIUS, 0.45, GOLD, 0.08)
	var p: Vector3 = C.player.pos
	var hit := 0.0
	if absf(p.y - at.y) < 1.1 and Vector2(p.x - at.x, p.z - at.z).length() <= RADIUS:
		hit = CombatAttacks.hurt_player(C, e, float(e.def.toss_damage), {"element": "earth", "from": at})
	G.emit("encounter:trapResolved", {"faction": GUILD, "enemy": e, "pos": at, "hit": hit})


## Her own cast within 14 m (and her height band) gives every disguised merchant away.
static func _on_cast(ev) -> void:
	if not (ev is Dictionary) or C == null or C.player == null:
		return
	var P = C.player
	var cs = ev.get("caster")
	var hers := false
	if cs is String:
		hers = cs == "player"
	elif cs is Object:
		hers = cs == P
	var pos = ev.get("pos")
	if not hers or ev.get("team") != "player" or not (pos is Vector3) or G.mode != "play" or _calm():
		return
	for e in C.enemies.duplicate():
		if e.dead or e.def.get("faction") != GUILD or e.data.get("revealed", false):
			continue
		if absf(e.pos.y - P.pos.y) < HEIGHT and Vector2(e.pos.x - pos.x, e.pos.z - pos.z).length() < SPELL_RANGE:
			expose(e)


static func _calm() -> bool:
	var en = C.encounters
	if en != null and en.has_method("calm"):
		return bool(en.calm())
	return C.calm


static func _outfit() -> String:
	var o = C.player.get("outfit") if C.player else null
	return o if o is String and o != "" else "apprentice"
