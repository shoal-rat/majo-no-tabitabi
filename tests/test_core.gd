extends RefCounted


func run(t) -> void:
	await t.boot()
	var g = t.root.get_node("G")
	t.ok(g.booted_ok, "G booted")
	t.ok(g.version != "", "version set")
	t.ok(g.has_sys("debug"), "debug system registered")
	var got = []
	g.on("probe", func(p): got.append(p))
	g.emit("probe", 7)
	t.eq(got, [7], "event bus delivers")
	t.eq(g.t("no.such.key"), "no.such.key", "missing text key returns the key")
