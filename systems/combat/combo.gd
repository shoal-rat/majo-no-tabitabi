class_name CombatCombo
extends RefCounted
## Combo and fight rating (web src/combat/combo.js). Every hit of hers within 3 s extends the chain; style comes from
## mixing elements, reactions, broken wards, staggers, interrupts, reads and parries, knock-offs, reflects and
## clashes; getting hit breaks the chain. 3 s after a fight with a kill ends it is rated: rank ≥ 2 pays
## round(style × 0.09) stardust. Ranks need 25 / 60 / 110 / 175 / 250 style.

const RANKS := [0, 25, 60, 110, 175, 250]
const PAYOUT := 0.09
const WINDOW := 3.0

var count := 0
var style := 0
var rank := 0
var best := 0
var t := 99.0
var fight_style := 0
var kills := 0
var idle_t := 0.0
var rank_up_t := 0.0
var last_els: Array = []
var C


func _init(c) -> void:
	C = c
	G.on("enemy:hit", _on_hit)
	G.on("enemy:ward", func(ev): if ev is Dictionary and ev.get("state") == "break": add(5))
	G.on("enemy:stagger", func(_ev): add(3))
	G.on("enemy:knocked", func(_ev): add(4))
	G.on("enemy:interrupt", func(_ev): add(4))
	G.on("enemy:read", func(_ev): add(3))
	G.on("enemy:killed", func(ev):
		if ev is Dictionary and ev.get("by") != "self" and ev.get("by") != "split":
			kills += 1
			add(2))
	G.on("spell:clash", func(ev):
		if not (ev is Dictionary):
			return
		if ev.get("result") == "reflect" and (is_same(ev.get("defender"), C.player) or str(ev.get("defender", "")) == "player"):
			add(4)
		elif ev.get("result") != "block" and ev.get("result") != "reflect" and C.in_combat:
			add(2))
	G.on("player:damaged", func(ev):
		if ev is Dictionary and float(ev.get("amount", 0.0)) > 0.0 and not ev.get("dot", false):
			count = 0
			style = 0
			last_els.clear()
			t = 99.0)


func rank_of(s: int) -> int:
	var r := 0
	for i in RANKS.size():
		if s >= RANKS[i]:
			r = i
	return r


func rank_name(r: int) -> String:
	var a = G.raw("combat.combo.ranks")
	return str(a[r]) if a is Array and r >= 0 and r < a.size() else ""


func add(points: int) -> void:
	style += points
	fight_style += points
	var r := rank_of(fight_style)
	if r > rank:
		rank = r
		rank_up_t = 1.2
		G.emit("combat:rank", {"rank": r})


func _on_hit(ev) -> void:
	if not (ev is Dictionary) or ev.get("dot", false) or not C.mine(ev.get("by")):
		return
	if t > WINDOW:
		count = 0
		style = 0
		last_els.clear()
	count += 1
	t = 0.0
	best = maxi(best, count)
	var p := 1
	var el: String = str(ev.get("element")) if ev.get("element") != null else "charm"
	if not last_els.has(el):
		p += 2
	last_els.append(el)
	if last_els.size() > 5:
		last_els.pop_front()
	if ev.get("reaction") != null and str(ev.get("reaction")) != "":
		p += 3
	if ev.get("countered", false):
		p += 1
	if ev.get("exposed", false):
		p += 1
	if count % 10 == 0:
		p += 3
	add(p)


func update(dt: float) -> void:
	t += dt
	if rank_up_t > 0.0:
		rank_up_t -= dt
	if C.in_combat:
		idle_t = 0.0
		return
	if fight_style <= 0:
		return
	idle_t += dt
	if idle_t < 3.0:
		return
	var r := rank_of(fight_style)
	if kills > 0 and r >= 1 and C.trial == null:
		var name := rank_name(r)
		var n := roundi(fight_style * PAYOUT) if r >= 2 else 0
		if n > 0:
			C.spawn_pickup("stardust", C.player_pos(), n)
			C.toast(G.t("combat.combo.bonus", {"rank": name, "n": n}), {"dur": 3.0, "icon": "stardust"})
		else:
			C.toast(G.t("combat.combo.rating", {"rank": name}), {"dur": 2.5})
		G.emit("combat:rated", {"rank": r, "style": fight_style, "kills": kills, "bonus": n})
	fight_style = 0
	kills = 0
	rank = 0
	idle_t = 0.0


func reset() -> void:
	count = 0
	style = 0
	rank = 0
	fight_style = 0
	kills = 0
	t = 99.0
	last_els.clear()
