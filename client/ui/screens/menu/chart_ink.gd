extends RefCounted
## What the map page draws over its painted sheet (menu/map.gd, docs/systems/ui.md "Map"), all of it in ink and
## watercolour: little pictures of the sights, pins, the dashed line to a mark, the scale, the compass.
const Fonts := preload("res://ui/theme/mv_fonts.gd")
const D_ := preload("res://ui/widgets/mv_draw.gd")
const INK := Color("2f1a10")
const PAPER := Color("fcf0d4")
const RED := Color("a3202b")
const OCHRE := Color("c5842a")
const BLUE := Color("3a659c")
const LEAF := Color("567a3c")
## landmark kind -> its picture assets/ui/mark_<name>.webp (else the hill)
const Symbols := {
	"ancientTree":"grove", "swingTree":"grove", "fallenGiant":"grove", "snags":"grove", "apiary":"flower", "flowerValley":"flower",
	"pier":"wave", "tarn":"wave", "cragFalls":"wave", "boathouse":"wave", "cove":"wave",
	"bridgeRuin":"arch", "aqueduct":"arch", "trilithons":"ring", "stoneCircle":"ring", "dolmen":"ring", "stoneCrown":"ring",
	"watchtower":"spire", "lighthouse":"spire", "beaconKeep":"spire", "windmills":"mill", "windmill":"mill",
	"farmstead":"roof", "farm":"roof", "chapelRuin":"roof", "shepherdHut":"roof", "hermitCottage":"roof", "wayShrine":"roof",
	"charcoalCamp":"cart", "camp":"cart", "well":"cart",
}


static func text(ci: CanvasItem, p: Vector2, s: String, size: int, col: Color, width := 86.0) -> void:
	var f := Fonts.face("display",600,0.035,size)
	ci.draw_string_outline(f,p-Vector2(width*0.5,0),s,HORIZONTAL_ALIGNMENT_CENTER,width,size,5,Color(PAPER,0.72))
	ci.draw_string(f,p-Vector2(width*0.5,0),s,HORIZONTAL_ALIGNMENT_CENTER,width,size,col)


## A sight: its picture on a dab of body colour. One she has only read about is a question mark in a ring.
static func sight(ci: CanvasItem, key: String, r: float, hover: bool, rumour: bool) -> void:
	var d := r * (3.4 if hover else 2.95)
	D_.dab(ci, Vector2(0, r * 0.1), d * (0.95 if rumour else 1.2), Color(PAPER, 0.66), key.length(), key.length() * 0.7)
	if hover:
		D_.arc(ci, Vector2.ZERO, d * 0.60, -0.7, TAU - 0.35, 1.7, RED)
	if rumour:
		D_.arc(ci, Vector2.ZERO, r * 1.02, -1.2, TAU - 1.0, 1.4, RED)
		text(ci, Vector2(0, r * 0.56), "?", int(r * 1.6), RED, 40.0)
		return
	D_.paint(ci, "mark_" + str(Symbols.get(key, "hill")), Rect2(-d * 0.5, -d * 0.5, d, d))


## A pin cut out of paper and painted: `rim` the paper, `body` the paint on it.
static func pin(ci: CanvasItem, rim: PackedVector2Array, body: PackedVector2Array, col: Color) -> void:
	var sh := PackedVector2Array()
	for p in rim:
		sh.append(p + Vector2(1.0, 1.8))
	ci.draw_colored_polygon(sh, Color(INK, 0.30))
	ci.draw_colored_polygon(rim, PAPER)
	var top := 0.0
	for p in body:
		top = minf(top, p.y)
	var cs := PackedColorArray()
	for p in body:
		cs.append(col.lightened(0.20).lerp(col.darkened(0.16), clampf(1.0 - p.y / minf(top, -1.0), 0.0, 1.0)))
	ci.draw_polygon(body, cs)
	var line := rim.duplicate()
	line.append(rim[0])
	ci.draw_polyline(line, Color(INK, 0.86), 1.05, true)


## The compass rose of the sheet in `r`, its red point north, the letter over it.
static func compass(ci: CanvasItem, r: Rect2) -> void:
	D_.dab(ci, r.get_center(), r.size.x * 1.18, Color(PAPER, 0.5), 1)
	D_.paint(ci, "compass", r)
	text(ci, Vector2(r.get_center().x, r.position.y + 1.0), G.t("chart.north"), 13, RED, 30.0)


## A round length on the ground, in four strokes of ink and paper, its number beside it.
static func ruler(ci: CanvasItem, scale: float, h: float) -> void:
	var metre := 50
	for n in [1000,500,250,100]:
		if n*scale < 113:
			metre=n
			break
	var p := Vector2(28,h-27)
	var w := metre*scale
	D_.swash(ci, Rect2(p.x-17,p.y-14,w+86,27), Color(PAPER,0.78), 1)
	for i in 4:
		var x := p.x + w*i*0.25
		if i%2==0:
			ci.draw_rect(Rect2(x,p.y-2.4,w*0.25,4.8),Color(INK,0.9))
	for y: float in [-2.6, 2.6]:
		D_.pen(ci, p+Vector2(-2,y), p+Vector2(w+2,y), 0.95, INK, 2.0, 0.25)
	for i in 5:
		var x := p + Vector2(w*i*0.25,0)
		D_.pen(ci, x+Vector2(0,-6.5 if i%2==0 else -4.0), x+Vector2(0,3.0), 0.95, INK, 1.0, 0.1)
	text(ci,p+Vector2(w+32,4.6),G.t("chart.m",{"n":metre}),12,INK,56)


## Short strokes of the pen from a to b, none quite like the next; `bow` swings the line out to one side (u).
static func dashed(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, spacing := 9.0, w := 2.2, bow := 0.0) -> void:
	var len := a.distance_to(b)
	if len < 2:
		return
	var d := (b-a)/len
	var side := d.orthogonal()
	var n := mini(ceili(len/spacing), 400)
	for pass_i in 2:
		for i in n:
			var s := i*spacing
			var e := minf(len,s+spacing*0.6)
			var k0 := s/len
			var k1 := e/len
			var j := sin(i*2.13)*0.55
			var p := a+d*s+side*(bow*4.0*k0*(1.0-k0)+j)
			var q := a+d*e+side*(bow*4.0*k1*(1.0-k1)-j*0.6)
			if pass_i==0:
				ci.draw_line(p,q,Color(PAPER,0.55),w+2.4,true)
			else:
				ci.draw_line(p,q,col,w*(0.9+0.18*sin(i*3.7)),true)
