extends Node
## play_clock — active play time per chapter, kept in the save (state.story.clock = {<chapter quest id> | "free":
## seconds}). It counts only while a journey is being played: G.mode play / talk / cutscene, the tree not paused, and an
## input in the last IDLE_LIMIT seconds (keys, mouse, pad, touch, the input system's virtual presses and stick). Title,
## boot, menus (mode "menu"), the credits ("ending"), a paused tree and a player who has left the controls alone for a
## minute are not counted. The time is the game's frame time (Engine.time_scale 1 in play), so a test drives it
## deterministically. docs/systems/story.md "Play clock".
##
## At each chapter's end (quest:completed of a chapter quest) one log line: `[clock] chapter <n> <quest>: <s> s active`.
## Debug: --playclock prints the clock every minute of play and shows it on F8 (text: story.clock.debug in
## data/locales_client.json); without the flag F8 only prints. Nothing shows a number to the player otherwise.
##
##   var K = G.sys("story").clock
##   K.seconds(quest) → float · K.table() → {quest: s} · K.active → counting this frame · K.poke() (an input now)
##   K.report() → String (the log line of every chapter) · K.idle_limit (60 s)

const IDLE_LIMIT := 60.0
const MODES := ["play", "talk", "cutscene"]

var S   # the story system
var idle_limit := IDLE_LIMIT
var active := false
var since_input := 0.0
var _tick := 0.0
var _hooked := false
var _verbose := false


func _init(story) -> void:
	S = story
	name = "play_clock"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_verbose = G.params.has("playclock")
	G.on("quest:completed", _on_completed)
	var w := get_tree().root if get_tree() else null
	if w and not _hooked:
		w.window_input.connect(_on_window_input)
		_hooked = true


## A journey starts (load or new): the clock waits for the first input of this session.
func start(_loaded: bool) -> void:
	since_input = 0.0
	_tick = 0.0
	_table()


func _table() -> Dictionary:
	var ss: Dictionary = S.story_state() if S else {}
	if not (ss.get("clock") is Dictionary):
		ss["clock"] = {}
	return ss.clock


## The chapter the time goes to: the first chapter quest not done, or "free" after the last.
func key() -> String:
	var ch: Array = S.layer.chapter_list() if S and S.layer else ["apprentice", "mages", "flowers"]
	var i: int = S.layer.chapter_index() if S and S.layer else 0
	return ch[i] if i < ch.size() else "free"


func seconds(q: String) -> float:
	return float(_table().get(q, 0.0))


func table() -> Dictionary:
	return _table().duplicate()


func poke() -> void:
	since_input = 0.0


func _on_window_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).relative.length() < 2.0:
		return   # a resting hand's jitter is not play
	if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_F8 and not (e as InputEventKey).echo:
		_show()
	poke()


func _inputs() -> bool:
	if Input.is_anything_pressed():
		return true
	var inp = G.sys("input")
	if inp == null:
		return false
	return bool(inp.get("any_pressed")) or absf(float(inp.get("move_x"))) > 0.01 or absf(float(inp.get("move_y"))) > 0.01


func _process(dt: float) -> void:
	var sv = G.sys("save")
	active = false
	if sv == null or not sv.started or get_tree().paused or not MODES.has(G.mode):
		return
	if _inputs():
		since_input = 0.0
	else:
		since_input += dt
	if since_input >= idle_limit:
		return
	active = true
	var t := _table()
	var k := key()
	t[k] = float(t.get(k, 0.0)) + dt
	if _verbose:
		_tick += dt
		if _tick >= 60.0:
			_tick = 0.0
			print("[clock] " + _line(k))


func _on_completed(e) -> void:
	if not (e is Dictionary):
		return
	var q := str(e.get("id", ""))
	var ch: Array = S.layer.chapter_list() if S and S.layer else []
	var i := ch.find(q)
	if i < 0:
		return
	var t := _table()
	var ends: Dictionary = S.story_state().get("clockEnd", {}) if S.story_state().get("clockEnd") is Dictionary else {}
	ends[q] = float(t.get(q, 0.0))
	S.story_state()["clockEnd"] = ends
	print("[clock] chapter %d %s: %.1f s active" % [i + 1, q, float(t.get(q, 0.0))])


func _line(k: String) -> String:
	var ch: Array = S.layer.chapter_list() if S and S.layer else []
	var i := ch.find(k)
	return "chapter %s %s: %.1f s active" % [str(i + 1) if i >= 0 else "-", k, seconds(k)]


## Every chapter's time, one line each (the debug key prints it).
func report() -> String:
	var lines: PackedStringArray = []
	var ch: Array = S.layer.chapter_list() if S and S.layer else []
	for q in ch + ["free"]:
		lines.append(_line(str(q)))
	return "\n".join(lines)


func _show() -> void:
	print("[clock]\n" + report())
	var ui = G.sys("ui")
	if _verbose and ui:
		var k := key()
		ui.toast(G.t("story.clock.debug", {"chapter": k, "min": "%.1f" % (seconds(k) / 60.0)}), {"dur": 4.0})
