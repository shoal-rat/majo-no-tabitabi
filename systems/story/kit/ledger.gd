extends RefCounted
## ledger — the story kit's choice ledger (EXPANSION §3 K6): small story vars that later lines read. Defaults come from
## every chapter folder's data/story/<dir>/ledger.json {var: default} (merged by the layer); written values live in the
## save at state.story.ledger {var: value}. A var never written reads its default, so old saves and saves already past
## a scene read the default; nothing is migrated. docs/systems/story.md "Story kit".
##
##   var L = G.sys("story").layer.kit.ledger
##   L.get_var(v) · L.set_var(v, value) · L.add(v, n = 1) · L.all() · L.defaults() · L.has(v)
## Dialogue (registered by the kit): if "var:v" | "var:v=x" | "var:v!=x" | "var:v>=n" (> <= <) · do "set:v=x" | "add:v"
## | "add:v=n". Event "ledger:set" {var, value}.

var S   # the story system
var _warned: Dictionary = {}


func _init(story) -> void:
	S = story


func defaults() -> Dictionary:
	var L = S.get("layer") if S else null
	var d = L._data("ledger") if L else null   # the layer's merge of every folder's ledger.json (a static, via the node)
	if not (d is Dictionary):
		return {}
	if d.has("note"):
		d = d.duplicate()
		d.erase("note")
	return d


func _store() -> Dictionary:
	if S == null:
		return {}
	var ss: Dictionary = S.story_state()
	if not (ss.get("ledger") is Dictionary):
		ss["ledger"] = {}
	return ss.ledger


func has(v: String) -> bool:
	return defaults().has(v) or _store().has(v)


func get_var(v: String):
	var s := _store()
	if s.has(v):
		return s[v]
	var d := defaults()
	if d.has(v):
		return d[v]
	if not _warned.has(v):
		_warned[v] = true
		push_warning("[kit] ledger var %s is in no ledger.json" % v)
	return null


func set_var(v: String, value) -> void:
	if not defaults().has(v) and not _warned.has(v):
		_warned[v] = true
		push_warning("[kit] ledger var %s is in no ledger.json" % v)
	_store()[v] = value
	G.emit("ledger:set", {"var": v, "value": value})


func add(v: String, n: float = 1.0) -> void:
	var cur = get_var(v)
	var x := float(cur) if cur is int or cur is float else 0.0
	x += n
	set_var(v, int(x) if is_equal_approx(x, roundf(x)) else x)


## Defaults with the saved values over them (for {var} placeholders in lines).
func all() -> Dictionary:
	var out := defaults().duplicate()
	var s := _store()
	for k in s:
		out[k] = s[k]
	return out


## "true" / "false" / numbers / text, as written in a dialogue hook or a step's set row.
static func parse(s: String):
	var t := s.strip_edges()
	if t == "true":
		return true
	if t == "false":
		return false
	if t.is_valid_int():
		return int(t)
	if t.is_valid_float():
		return float(t)
	return t


static func truthy(v) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0
	return str(v) != ""


## A dialogue condition "v", "v=x", "v!=x", "v>=n", "v<=n", "v>n", "v<n".
func test(expr: String) -> bool:
	for op in ["!=", ">=", "<=", "=", ">", "<"]:
		var i := expr.find(op)
		if i <= 0:
			continue
		var v = get_var(expr.substr(0, i).strip_edges())
		var want = parse(expr.substr(i + op.length()))
		match op:
			"=":
				return _same(v, want)
			"!=":
				return not _same(v, want)
			_:
				var a: float = float(v) if v is int or v is float else 0.0
				var b: float = float(want) if want is int or want is float else 0.0
				match op:
					">=":
						return a >= b
					"<=":
						return a <= b
					">":
						return a > b
					"<":
						return a < b
	return truthy(get_var(expr.strip_edges()))


static func _same(a, b) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	return str(a) == str(b)
