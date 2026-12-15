extends Node
## Local feedback only. All victims take their own damage, flash and recoil.
## After spells and physics have resolved, the strongest contact drives one
## lens impulse, one confirmation sound, one reticle mark and one pad pulse.
const Book := preload("res://systems/spells/book.gd")
const PITCH := {"fire": 0.90, "earth": 0.76, "ice": 1.28, "water": 1.08, "thunder": 1.16,
	"wind": 1.21, "moon": 0.95, "sun": 1.03}
const CADENCE := [1.0, 1.122462, 1.189207]   # A, B, C above the opening of the battle cue
var C
var _rank := 0
var _kind := ""
var _amount := 0.0
var _dir := Vector3.ZERO
var _color := Color.WHITE
var _beam := false
var _next := -1.0
var _last_rank := 0
var _defense_at := -1.0
var _deny_at := -1.0


func setup(combat) -> void:
	C = combat
	process_priority = 90
	set_process(false)
	G.on("spell:gesture", _spell)
	G.on("enemy:read", _read)
	G.on("spell:clash", _clash)
	G.on("beam:guard", _beam_guard)
	G.on("player:damaged", _hurt)
	G.mode_changed.connect(_mode)


func _mode(m: String) -> void:
	if m != "play":
		clear()


func clear() -> void:
	_rank = 0
	_next = -1.0
	_last_rank = 0
	_defense_at = -1.0
	_deny_at = -1.0
	set_process(false)


func _pulse(weak: float, strong: float, sec: float, priority: int) -> void:
	var input = G.sys("input")
	if input and input.has_method("pulse"):
		input.pulse(weak, strong, sec, priority)


func _mark(kind: String, tint: Color, strength: float, direction := Vector3.ZERO) -> void:
	G.emit("combat:cue", {"kind": kind, "color": tint, "strength": strength, "direction": direction})


func cover() -> void:
	if G.mode == "play" and C.rt >= _deny_at:
		_deny_at = C.rt + 0.24
		_mark("cover", Color("#fbd68b"), 0.5)
		C.sfx("ui_cancel_soft", {"vol": 0.40})
		_pulse(0.08, 0.04, 0.032, 1)


func _spell(ev: Dictionary) -> void:
	if G.mode != "play":
		return
	var phase: String = ev.phase
	var id: String = ev.id
	var big: bool = ev.form == "big" or id == "kinkan"
	var tint: Color = ev.color
	var tone: float = PITCH.get(id, 1.0)
	match phase:
		"denied":
			if C.rt < _deny_at:
				return
			_deny_at = C.rt + 0.18
			C.sfx("wand_empty")
			_pulse(0.09, 0.06, 0.034, 1)
			tint = Color("#ff846e")
		"rise":
			C.sfx("wand_lift", {"pitch": tone})
			return
		"ready":
			_pulse(0.26, 0.05, 0.045, 2)
		"windup":
			if big:
				C.sfx("wand_lift", {"pitch": tone * 0.72, "vol": 1.22})
		"release":
			if id == "guard":
				_pulse(0.12, 0.04, 0.028, 1)
				return
			var power := 1.0 if big else (0.25 if id == "charm" else 0.56)
			if id == "charm":
				tone = CADENCE[int(ev.beat)]
			C.sfx("wand_snap", {"vol": 0.56 + power * 0.52, "pitch": tone * (0.78 if big else 1.0)})
			var dir: Vector3 = ev.dir
			CombatPacing.cam_beat(-dir + Vector3.UP * 0.23, 0.118 * power)
			_pulse(0.29 * power, 0.14 * power, 0.024 + 0.036 * power, 2)
			_mark(phase, tint, power)
			return
	_mark(phase, tint, 1.0 if big else 0.5)


## Called after the immunity, ward and damage filters, before death removes
## the target. Keep value types only, never a reference to a pooled foe.
func contact(e: Foe, n: float, info: Dictionary, exposed: bool, broke: bool) -> void:
	if G.mode != "play" or info.get("dot", false) or info.get("silent_hit", false):
		return
	if info.get("kind") == "field" or not C.mine(info.get("source")):
		return
	var kind := "hit"
	var rank := 2
	if e.hp <= 0.0 and e.type != "fran_spar":
		kind = "finish"
		rank = 6
	elif broke or info.get("shatter", false):
		kind = "break"
		rank = 5
	elif e.ward != null and e.ward.hp > 0.0:
		kind = "ward"
		rank = 1
	elif exposed or float(info.get("mult", 1.0)) > 1.01 or info.get("fusion", false):
		kind = "weak"
		rank = 4
	elif n >= 30.0 or info.get("heavy", false):
		kind = "heavy"
		rank = 3
	_queue(kind, rank, n, e.pos - C.player_pos(), str(info.get("element", "")), info.get("kind") == "beam")


func _queue(kind: String, rank: int, n: float, dir: Vector3, element: String, beam: bool) -> void:
	if rank < _rank or (rank == _rank and n <= _amount) or (C.rt < _next and rank <= _last_rank):
		return
	_rank = rank
	_kind = kind
	_amount = n
	_dir = dir
	_dir.y = 0.0
	_color = Book.color(element)
	_beam = beam
	set_process(true)


func _process(_dt: float) -> void:
	set_process(false)
	if _rank == 0:
		return
	var rank := _rank
	_rank = 0
	_last_rank = rank
	_next = C.rt + (0.19 if _beam else 0.09)
	var weight := clampf(_amount / 56.0, 0.22, 1.0)
	if rank >= 5:
		weight = 1.0
	elif _beam:
		weight *= 0.52
	elif rank == 4:
		weight = maxf(weight, 0.64)
	if _kind == "ward":
		C.sfx("ward_tick")
		_color = Color("#9ddfff")
		_pulse(0.2, 0.04, 0.036, 3)
	else:
		var strong := rank >= 3 and not _beam
		var sound := "resonance" if strong else "strike"
		C.sfx(sound, {"vol": 0.68 + 0.32 * weight, "pitch": 1.14 - 0.25 * weight})
		if _kind == "break":
			C.sfx("glass_break")
		elif rank >= 4:
			C.sfx("crystal_pair", {"pitch": 1.17 if rank == 6 else 1.0, "vol": 0.94 if rank >= 5 else 0.66})
		if strong:
			C.fx.shake(0.07 + 0.095 * weight, 0.18)
		var push := 0.26 + 0.34 * weight if strong else 0.0
		CombatPacing.cam_beat(_dir, 0.031 + 0.125 * weight, push)
		_pulse(0.14 + weight * 0.35, weight * 0.53, 0.03 + 0.068 * weight, rank + 2)
	_mark(_kind, _color, weight)


func _read(ev: Dictionary) -> void:
	_defense("parry" if ev.get("parry", false) else "dodge")


func _clash(ev: Dictionary) -> void:
	if ev.get("a") == "guard":
		# A tutor can also raise a shield. Her block is an outgoing
		# ward contact, never a successful defense by the player.
		if ev.has("defender") and not C.mine(ev.defender):
			if G.mode == "play" and ev.defender is Foe and ev.get("result") == "block":
				_queue("ward", 1, 0.0, Vector3.ZERO, "guard", false)
			return
		if ev.get("result") == "reflect":
			_defense("parry")
		elif ev.get("result") == "block":
			_defense("block")


func _beam_guard(_ev) -> void:
	_defense("block")


func _defense(kind: String) -> void:
	if G.mode != "play" or (kind == "block" and C.rt < _defense_at):
		return
	_defense_at = C.rt + 0.12
	var perfect := kind != "block"
	var tint := Color("#8be4ff") if kind == "dodge" else Color("#ffdb82")
	if perfect:
		C.sfx("slipstream" if kind == "dodge" else "crystal_pair", {"pitch": 1.0 if kind == "dodge" else 0.92})
		_pulse(0.53, 0.29, 0.079, 8)
	else:
		C.sfx("ward_tick", {"pitch": 0.76})
		_pulse(0.17, 0.26, 0.047, 4)
	_mark(kind, tint, 1.0 if perfect else 0.44)


func _hurt(ev) -> void:
	if G.mode != "play" or not (ev is Dictionary) or ev.get("dot", false):
		return
	if ev.get("guarded", false):
		_defense("block")
		return
	var amount := float(ev.get("amount", 0.0))
	if amount < 3.0:
		return
	var k := clampf(amount / 28.0, 0.28, 1.0)
	_pulse(0.23 * k, 0.2 + 0.45 * k, 0.045 + 0.06 * k, 7)
	var from = ev.get("from")
	if not (from is Vector3):
		from = C._pos_of(ev.get("source"))
	if from is Vector3:
		var d: Vector3 = from - C.player_pos()
		d.y = 0.0
		if d.length_squared() > 0.001:
			_mark("hurt", Color("#ff6d62"), k, d.normalized())
