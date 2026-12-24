extends RefCounted
## A trap of the engine's shader translator: a function of an include whose parameter or local has the name of a uniform of the
## shader that includes it reads (and writes) the uniform instead. It mostly compiles, and the colours are quietly wrong. So no
## name in the shared includes may be the name of a uniform where it is used. And a limit: the Compatibility renderer (web, Android)
## carries 16 varyings from the vertices to the pixels. A shader with one more does not compile there, and what wears it is grey.

## (the clouds hand their pixel's width on under the uniform's own name: the same number either way)
const SAME := {"systems/weather/cloud_view.gdshader": "px", "systems/weather/cloud_keep.gdshader": "px"}
const ROOTS := ["res://render", "res://systems", "res://ui", "res://actors", "res://core"]
const VARYINGS := 16

var _type := RegEx.create_from_string("\\b(?:float|int|uint|bool|[iu]?vec[234]|mat[234]|sampler\\w+)\\s+([^;{}]*)")
var _head := RegEx.create_from_string("(?m)^[ \\t]*\\w+\\s+(\\w+)\\s*\\(([^)]*)\\)\\s*\\{")
var _call := RegEx.create_from_string("\\b(\\w+)\\s*\\(")
var _include := RegEx.create_from_string("#include\\s+\"(res://[^\"]+)\"")
var _uniform := RegEx.create_from_string("(?m)^\\s*(?:instance\\s+)?uniform\\s+([^;:=]+)")
var _varying := RegEx.create_from_string("(?m)^\\s*varying\\s")
var _word := RegEx.create_from_string("\\w+")
var _files := {}                               # include -> {"in": [includes], "fn": {function: [its names, what it calls]}}


func run(t) -> void:
	var shaders := []
	for root: String in ROOTS:
		_walk(root, shaders)
	t.ok(shaders.size() > 80, "%d shaders" % shaders.size())
	var bad := []
	var full := []
	for path: String in shaders:
		var code := _read(path)
		var uniforms := _uniforms(code)
		var all := {}
		var seen := {}
		for m in _include.search_all(code):
			_gather(m.get_string(1), seen, all)
		for path_in: String in seen:       # (render/terrain_body.gdshaderinc: a body two shaders share has its own)
			uniforms.merge(_files[path_in].uniforms)
		var carried := _varying.search_all(code).size()
		for q: String in seen:
			carried += _files[q].varyings
		if carried > VARYINGS:
			full.append("%s: %d" % [path.trim_prefix("res://"), carried])
		var open := []
		var used := {}
		for stage in ["vertex", "fragment", "light"]:
			if all.has(stage):
				used[stage] = true
				open.append(stage)
		for m in _call.search_all(code):
			if all.has(m.get_string(1)) and not used.has(m.get_string(1)):
				used[m.get_string(1)] = true
				open.append(m.get_string(1))
		while open.size():
			var name: String = open.pop_back()
			for n: String in all[name][0]:
				if uniforms.has(n) and SAME.get(path.trim_prefix("res://"), "") != n:
					bad.append("%s: %s in %s()" % [path.trim_prefix("res://"), n, name])
			for c: String in all[name][1]:
				if all.has(c) and not used.has(c):
					used[c] = true
					open.append(c)
	t.ok(bad.is_empty(), "no shared function reads a uniform by accident (%s)" % ", ".join(bad.slice(0, 6)))
	t.ok(full.is_empty(), "no shader carries more than %d varyings (%s)" % [VARYINGS, ", ".join(full)])


func _uniforms(code: String) -> Dictionary:
	var out := {}
	for m in _uniform.search_all(code):
		var words := _word.search_all(m.get_string(1).get_slice("[", 0))
		if words.size():
			out[words[-1].get_string()] = true
	return out


func _walk(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gdshader"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_walk(dir.path_join(d), out)


func _read(path: String) -> String:
	var out := PackedStringArray()
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var i := line.find("//")
		while i > 0 and line[i - 1] == ":":
			i = line.find("//", i + 2)
		out.append(line if i < 0 else line.substr(0, i))
	return "\n".join(out)


func _gather(path: String, seen: Dictionary, all: Dictionary) -> void:
	if seen.has(path):
		return
	seen[path] = true
	if not _files.has(path):
		_files[path] = _scan(_read(path))
	all.merge(_files[path].fn)
	for q: String in _files[path].in:
		_gather(q, seen, all)


func _scan(code: String) -> Dictionary:
	var row := {"in": [], "fn": {}, "uniforms": _uniforms(code), "varyings": _varying.search_all(code).size()}
	for m in _include.search_all(code):
		row.in.append(m.get_string(1))
	for m in _head.search_all(code):
		var depth := 1
		var i := m.get_end()
		while depth and i < code.length():
			depth += int(code[i] == "{") - int(code[i] == "}")
			i += 1
		var body := code.substr(m.get_end(), i - m.get_end())
		var names := {}
		for p in m.get_string(2).split(","):
			var words := _word.search_all(p)
			if words.size():
				names[words[-1].get_string()] = true
		for d in _type.search_all(body):
			var at := 0
			var part := ""
			for ch in d.get_string(1) + ",":
				at += int(ch in "([") - int(ch in ")]")
				if at < 0:
					break
				if ch == "," and at == 0:
					var words := _word.search_all(part)
					if words.size():
						names[words[0].get_string()] = true
					part = ""
				else:
					part += ch
		var calls := {}
		for c in _call.search_all(body):
			calls[c.get_string(1)] = true
		row.fn[m.get_string(1)] = [names.keys(), calls.keys()]
	return row
