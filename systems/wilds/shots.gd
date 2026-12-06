extends Node
## Off-screen wilds captures beside the web's reference stills (tools/wilds/export-sites.js, SHOTS): a stray star and
## one puzzle of each kind, from the same cameras (camera at `at + off`, looking at `at + lookUp`; she waits 60 m off).
## Saved as .tmp/shots/wilds_<name>.png. When the web stills are in .tmp/wilds/web/web_<name>.png it also writes the
## contact sheet .tmp/wilds/sheet.jpg: web | Godot pairs, three to a row. Run (renders off-screen, nothing on the
## desktop, writes no save):
##   tools/godot.sh --path . --resolution 1x1 --position -30000,-30000 -- --offscreen --size=960x540 --play --wilds-shots
## `--wilds-shots=beacon,circle` takes only those.

const VIEWS := [
	["star", "star", "st_well_mouth", "p", Vector3(2.2, 0.9, 2.2), 0.0],
	["beacon", "pz", "pz_beacon_keep", "chest", Vector3(5, 3.5, 6), 2.5],
	["bramble", "pz", "pz_hermit_briar", "pos", Vector3(4.5, 2.6, 4.5), 0.8],
	["rubble", "pz", "pz_pass_rubble", "pos", Vector3(4.5, 2.6, 4.5), 0.8],
	["drift", "pz", "pz_tarn_drift", "center", Vector3(7, 4, 7), 0.0],
	["ember", "pz", "pz_charcoal_ember", "pos", Vector3(3.5, 2.2, 3.5), 0.4],
	["circle", "pz", "pz_moor_circle", "pos", Vector3(15, 7, 15), 1.0],
	["wheel", "pz", "pz_mill_wheel", "pos", Vector3(4.5, 2.8, 4.5), 2.0],
	["lantern", "pz", "pz_tor_south_lantern", "home", Vector3(3.2, 1.8, 3.2), 0.8],
]
const CELL := Vector2i(400, 225)
const GAP := 8
const PAIR_GAP := 20

var only: Array = []


func _ready() -> void:
	var v := str(G.params.get("wilds-shots", ""))
	if v != "" and v != "1":
		only = Array(v.split(","))
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _at(kind: String, id: String, key: String):
	var sites: Dictionary = G.data("wilds_sites", {})
	for r in sites.get("stars" if kind == "star" else "puzzles", []):
		if str(r.id) == id and r.get(key) is Array:
			var a: Array = r[key]
			return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return null


func _run() -> void:
	while G.mode != "play":
		await get_tree().process_frame
	var P = G.sys("player")
	var W = G.sys("world")
	var D = G.sys("debug")
	var cam = G.sys("camera")
	var ui = G.sys("ui")
	if ui and "layers" in ui and ui.layers.has("hud"):
		ui.layers.hud.visible = false
	var sky = G.sys("sky")
	if sky:
		print("[wilds-shots] hour %.2f" % sky.hour())
	await _frames(30)
	for v in VIEWS:
		if not only.is_empty() and not only.has(v[0]):
			continue
		var at = _at(v[1], v[2], v[3])
		if at == null:
			push_warning("[wilds-shots] no site for %s" % v[2])
			continue
		var her := Vector3(at.x + 60.0, 0.0, at.z + 60.0)
		W.settle(at)
		W.settle(her)
		P.teleport(Vector3(her.x, W.height_at(her.x, her.z) + 0.1, her.z))
		await _frames(30)
		cam.cinematic(at + v[4], at + Vector3(0, v[5], 0), 0.0)
		await _frames(40)
		D.capture("wilds_" + v[0])
	_sheet()
	print("[wilds-shots] done")
	get_tree().quit()


func _img(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	if img == null:
		return null
	img.convert(Image.FORMAT_RGB8)
	img.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
	return img


## web | Godot pairs, three pairs to a row
func _sheet() -> void:
	var web_dir := ProjectSettings.globalize_path("res://.tmp/wilds/web")
	var shot_dir := ProjectSettings.globalize_path("res://.tmp/shots")
	var pairs := []
	for v in VIEWS:
		var a := _img("%s/web_%s.png" % [web_dir, v[0]])
		var b := _img("%s/wilds_%s.png" % [shot_dir, v[0]])
		if a != null and b != null:
			pairs.append([a, b])
	if pairs.is_empty():
		print("[wilds-shots] no web stills in %s: no sheet" % web_dir)
		return
	var cols := 3
	var rows := int(ceil(pairs.size() / float(cols)))
	var pw := CELL.x * 2 + GAP
	var size := Vector2i(PAIR_GAP + cols * (pw + PAIR_GAP), PAIR_GAP + rows * (CELL.y + PAIR_GAP))
	var sheet := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.11, 0.11, 0.12))
	for i in pairs.size():
		var x := PAIR_GAP + (i % cols) * (pw + PAIR_GAP)
		var y := PAIR_GAP + (i / cols) * (CELL.y + PAIR_GAP)
		sheet.blit_rect(pairs[i][0], Rect2i(Vector2i.ZERO, CELL), Vector2i(x, y))
		sheet.blit_rect(pairs[i][1], Rect2i(Vector2i.ZERO, CELL), Vector2i(x + CELL.x + GAP, y))
	var out := ProjectSettings.globalize_path("res://.tmp/wilds/sheet.jpg")
	sheet.save_jpg(out, 0.88)
	print("[wilds-shots] sheet saved: %s (%dx%d, %d pairs)" % [out, size.x, size.y, pairs.size()])
