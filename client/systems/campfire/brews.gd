extends RefCounted
## What two things in one kettle become: a row of data/brews.json. Rules only, nothing of the running game in it.


## The row for a and b in either order; two things that have nothing to say to each other make a plain stew.
static func of(data: Dictionary, a: String, b: String) -> Dictionary:
	var same: Dictionary = data.get("same", {})
	var x: String = same.get(a, a)
	var y: String = same.get(b, b)
	for row: Dictionary in data.get("BREWS", []):
		if row.pair.has(x) and row.pair.has(y) and x != y:
			return row
	return data.get("PLAIN", {"id": "plain"})


static func row(data: Dictionary, id: String) -> Dictionary:
	for r: Dictionary in data.get("BREWS", []) + [data.get("PLAIN", {})]:
		if r.get("id") == id:
			return r
	return {}


static func lasts(data: Dictionary, r: Dictionary) -> float:
	return 0.0 if r.get("id") == "plain" else float(r.get("sec", data.get("SEC", 600.0)))


## The hours she can sleep to from `now`, the nearest first: [[id, hours from now], …]. One that is less than an hour off is
## tomorrow's.
static func rests(now: float) -> Array:
	var out := []
	for r in [["dawn", 6.0], ["noon", 12.0], ["dusk", 18.0], ["night", 22.0]]:
		var h := fposmod(r[1] - now, 24.0)
		out.append([r[0], h if h >= 1.0 else h + 24.0])
	out.sort_custom(func(p, q): return p[1] < q[1])
	return out
