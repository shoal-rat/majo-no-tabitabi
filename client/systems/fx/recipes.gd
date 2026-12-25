extends RefCounted
## fx recipes: every named burst and emitter (web src/fx/recipes.js B / EM), as step lists fx.gd plays.
##
## Burst steps (nominal radius 1 unless noted; o.scale multiplies every size):
##   ["p", spec, count, size = 1, color = -1, aim = 0]   particles. color: -1 the spec's own (or the caller's colour when
##        the spec takes one), C2 the caller's color2, an sRGB hex = default the caller's colour replaces, hex | FIXED =
##        always that. aim: 0 the surface normal (up by default), 1 o.dir, 2 world up.
##   ["light", color, candela, dur, range]  ["shake", amount, dur]  ["ring", radius, color, dur, delay]
##        (light: the web X.light numbers in candela; lights.gd flash_cd budgets them and caps the reach)
##   ["disc", radius, color, dur, energy]  ["sigil", radius, color, dur]  ["mark", radius, kind, life_s]
##   ["shape", kind, radius, color, life, grow, alpha, height]  ["arc", n, length, color, dur]
##   ["later", t, name, dx, dy, dz, scale]  ["bloom", radius, big]  a fireball bloom of flame cards (flames.gd bloom)
##   ["trails", radius, count]  ballistic impact trails (ribbons.gd impact_trails, web fireVolumes.js)
##   ["shock", radius, color, dur, width, I]  the web kit.shock: a thin ring running out round the burst, facing its
##        normal (in the air too: the web gates it on nothing), its band `width` of the radius wide
## Step flags after "@" in the first element: g = only when the burst sits on the ground ("ring@g", "mark@g", "p@g"),
## t = only when the burst is thermal (fire-coloured or no colour: web recipes.js thermal()), n = only when it is not.
## Emitters: name -> layers [spec, rate, tinted (takes o.color), sized ("r" radius / "rh" radius + height / "")].

const FIXED := 0x1000000
const C2 := -2

const BURSTS := {
	# ---- elemental hits ----
	"hit_charm": [["p", "flash", 1, 0.52, 0xffc674], ["p", "sparks", 5, 0.86, 0xffdf8f], ["p", "motes", 3, 0.64, 0x7ceeff],
		["p", "glitter", 3, 0.76, 0xffe6a8], ["light", 0xffcd6b, 14.0, 0.135, 5.0]],
	"damp": [["p", "droplets", 4, 0.72], ["p", "spray", 5, 0.83]],
	"wash": [["p", "crown", 12, 0.72], ["p", "spray", 8], ["p", "ripple", 1, 0.88], ["p", "mist", 1, 0.78]],
	"hit_sun": [["p", "flash", 1, 1.1, 0xffe6a8], ["p", "star", 1, 1.0, 0xfff3c4], ["p", "rays", 5, 0.8, 0xffd27a], ["p", "sparks", 8, 1.0, 0xfff0b8],
		["p", "motes", 6, 1.0, 0xffe6a8], ["p", "glitter", 4, 1.0, 0xffd27a], ["p", "pring", 1, 1.0, 0xffd27a], ["light", 0xffd27a, 30.0, 0.18, 8.0],
		["sigil@g", 1.4, 0xffc24a, 0.9]],
	"hit_dark": [["p", "flash", 1, 1.2, 0xa060ff], ["p", "ink", 5], ["p", "wisps", 6], ["p", "sparks", 7, 1.0, 0xff5a9a], ["p", "pring", 1, 1.5, 0xb070ff],
		["p", "motes", 4, 1.0, 0x8a3cff], ["light", 0x8a3cff, 25.0, 0.2, 8.0]],
	"hit_fire": [["p", "flash", 1, 1.3, 0xff9a40], ["p", "fire_puff", 5, 0.7], ["p", "flame_lick", 4], ["p", "embers", 6], ["p", "sparks", 5],
		["p", "smoke", 1], ["light", 0xff8a3a, 32.0, 0.22, 8.0], ["mark@g", 0.75, "scorch", 5.0]],
	"hit_water": [["p", "flash", 1, 1.1, 0x8fd8ff], ["p@g", "crown", 18, 0.7], ["p", "droplets", 8], ["p", "spray", 6], ["p@g", "ripple", 1],
		["p", "mist", 3], ["p", "bubble", 3], ["p", "shock", 1, 0.5, 0x9fe0ff], ["mark@g", 1.3, "wet", 6.0]],
	"hit_ice": [["p", "star", 1, 0.9, 0xffffff], ["p", "shards", 6], ["p", "glitter", 6, 1.0, 0xe6fbff], ["p", "ice_mist", 2], ["p", "snow", 3],
		["light", 0xaee9ff, 30.0, 0.2, 8.0], ["mark@g", 1.4, "frost", 7.0]],
	"hit_wind": [["p", "slash", 3], ["p", "spiral", 1], ["p", "streaks", 10, 1.0, -1, 1], ["p", "leaves", 4], ["p", "wind_dust", 3]],
	"hit_thunder": [["p", "flash", 1, 0.9, 0xb98cff], ["p", "crackle", 3], ["p", "forks", 2, 0.8], ["p", "sparks", 9, 1.0, 0xd8c0ff],
		["p", "glitter", 4, 1.0, 0xe6d8ff], ["arc", 3, 1.5, 0xc9a0ff, 0.16], ["light", 0xb98cff, 60.0, 0.2, 12.0], ["p", "pring", 1, 1.0, 0xbda1ff],
		["ring@g", 2.2, 0xb98cff, 0.4, 0.0], ["mark@g", 0.9, "scorch", 5.0]],
	"hit_earth": [["p", "flash", 1, 0.7, 0xffe0b0], ["p", "chunks", 8], ["p", "pebbles", 8], ["p", "dust", 6], ["p@g", "dust_ring", 6],
		["p", "rock_glitter", 5], ["mark@g", 1.2, "crack", 6.0]],
	"hit_moon": [["p", "flash", 1, 1.3, 0xcfe0ff], ["p", "pring", 1, 0.8, 0xbcd2ff], ["p", "crescents", 6], ["p", "motes", 8, 1.0, 0xdfe9ff],
		["p", "twinkle", 3, 1.0, 0xdfe9ff], ["p", "glitter", 3, 1.0, 0xe6eeff], ["light", 0xa9c4ff, 30.0, 0.22, 8.0]],
	# ---- reactions ----
	"purify": [["p", "flash", 1, 2.0, 0xfff3c4], ["p", "rays", 10, 1.2], ["p", "ash", 12], ["p", "wisps", 6, 1.0, 0x2a1050 | FIXED], ["p", "twinkle", 8, 1.0, 0xffe6a8],
		["p", "petals", 10, 1.0, 0xffe39a], ["ring@g", 2.4, 0xffd98a, 0.5, 0.0], ["light", 0xffd98a, 50.0, 0.3, 10.0], ["sigil@g", 2.2, 0xffd98a, 1.2]],
	"steam": [["p", "steam_puff", 8], ["p", "steam_jet", 4], ["p", "droplets", 6, 0.6], ["p", "mist", 3]],
	"splash": [["p", "crown", 22], ["p", "column", 10], ["p", "spray", 14], ["p", "ripple", 2, 1.4], ["p", "mist", 5], ["p", "bubble", 4]],
	"crown": [["p", "crown", 28, 1.2], ["p", "spray", 8], ["p", "ripple", 1, 1.2], ["p", "mist", 2]],
	"shatter_ice": [["p", "star", 1, 1.2, 0xffffff], ["p", "shards", 12, 1.2], ["p", "shards", 6, 0.6], ["p", "glitter", 8, 1.0, 0xe6fbff], ["p", "ice_mist", 1],
		["p", "shock", 1, 0.8, 0x94cbdc], ["light", 0xaee9ff, 60.0, 0.25, 12.0], ["mark@g", 1.5, "frost", 8.0]],
	"shatter_rock": [["p", "flash", 1, 0.8, 0xffe0b0], ["p", "chunks", 16, 1.2], ["p", "pebbles", 10], ["p", "dust", 9, 1.5], ["p@g", "dust_ring", 8, 1.5],
		["p", "rock_glitter", 12], ["p", "star", 1, 0.6, 0xfff0d8], ["shake", 0.15, 0.25], ["mark@g", 1.4, "crack", 8.0]],
	"wood_break": [["p", "splinters", 12], ["p", "splinters", 6, 0.5], ["p", "dust", 5, 0.8]],
	"dust": [["p", "dust", 6], ["p", "pebbles", 3]],
	"dust_ring": [["p", "dust_ring", 9], ["p", "pebbles", 5, 0.7]],
	"debris": [["p", "chunks", 12], ["p", "pebbles", 8], ["p", "dust", 4]],
	# earth thrown out of a blast: clods and stones only, no dust cloud (web throwEarth spawns physics clods)
	"earth": [["p", "chunks", 12], ["p", "pebbles", 8]],
	"smoke": [["p", "smoke", 8]],
	"snow": [["p", "snow", 14], ["p", "glitter", 4, 1.0, 0xe6fbff]],
	"spark": [["p", "flash", 1, 0.45, 0xffe0a0], ["p", "sparks", 8, 0.8]],
	"leaves": [["p", "leaves", 12]],
	# a paper sprite coming apart (combat falls.gd): its pages flutter down
	"pages": [["p", "paper", 16, 1.3], ["p", "paper", 8, 0.8], ["p", "motes", 5, 1.0, 0xfff1c4]],
	"feathers": [["p", "feathers", 10], ["p", "motes", 4, 1.0, 0xffffff]],
	"petals": [["p", "petals", 14]],
	"embers": [["p", "embers", 8], ["p", "sparks", 4, 0.8]],
	"ignite": [["p", "flash", 1, 0.8, 0xffc060], ["p", "embers", 4], ["p", "sparks", 4], ["p", "flame_lick", 3], ["p", "fire_puff", 2, 0.5],
		["light", 0xff8a3a, 25.0, 0.2, 7.0]],
	"extinguish": [["p", "smoke", 6, 1.0], ["p", "steam_puff", 3], ["p", "embers", 4]],
	# ---- explosions (explosion radius 3, explosion_big 7, crater 9) ----
	# a fire (or colourless) blast is thermal (web thermal() → thermalBlast): no white core, glow sprite, star, fireball
	# or dome, only a bloom of flame cards (web elements/flames.js burst: fat tongues rising out of it, tongues licking
	# round it, smoke rolling off the top; radius 1.42 x the blast scale, x 2.1 for the big one), embers and sparks at the
	# caller's scale, a dust ring, a shock ring and a scorch; the other colours keep the blast + kit layers (@n)
	"explosion": [["p@n", "flash", 1, 5.0, 0xfff0c0], ["p@n", "glow", 1, 7.0, 0xffa040], ["p@n", "star", 1, 2.4, 0xfff3d0], ["p@n", "fire_heart", 5, 2.2],
		["p@n", "fire_puff", 14, 1.9], ["p@n", "sparks", 22, 1.4], ["p@n", "embers", 10, 1.4], ["p@n", "soot", 6, 1.5], ["p@ng", "dust_ring", 10, 2.0],
		["shape@n", "fireball", 1.1, 0xffa040, 0.55, 2.0, 0.8, 0.0], ["shape@n", "dome", 2.6, 0xffc890, 0.45, 1.7, 0.3, 0.0],
		["ring@ng", 4.5, 0xffa040, 0.45, 0.0], ["disc@ng", 4.0, 0xff8a3a, 0.5, 1.6], ["mark@ng", 2.4, "scorch", 8.0],
		["bloom@t", 1.42, 0], ["trails@t", 1.55, 8], ["p@t", "ex_embers", 9], ["p@t", "ex_sparks", 5],
		["p@tg", "dust_ring", 3, 2.0], ["shock@t", 2.4, 0xffa04a, 0.28, 0.055, 0.8], ["mark@tg", 1.05, "scorch", 6.0],
		["light", 0xffa040, 160.0, 0.35, 22.0], ["shake", 0.35, 0.35]],
	"explosion_big": [["p@n", "flash", 1, 10.0, 0xfff0c0], ["p@n", "glow", 1, 15.0, 0xffa040], ["p@n", "star", 1, 5.0, 0xfff3d0], ["p@n", "fire_heart", 6, 4.2],
		["p@n", "fire_puff", 16, 3.8], ["p@n", "sparks", 24, 3.0], ["p@n", "embers", 16, 2.8], ["p@n", "soot", 8, 3.0], ["p@n", "chunks", 12, 2.0],
		["p@ng", "dust_ring", 12, 4.0], ["shape@n", "fireball", 2.3, 0xffa040, 0.8, 2.0, 0.8, 0.0], ["shape@n", "dome", 5.5, 0xffc890, 0.55, 1.8, 0.6, 0.0],
		["ring@ng", 10.0, 0xffa040, 0.55, 0.0], ["ring@ng", 14.0, 0xffd9a0, 0.8, 0.1], ["disc@ng", 9.0, 0xff8a3a, 0.8, 0.8], ["mark@ng", 5.0, "scorch", 12.0],
		["bloom@t", 2.98, 1], ["trails@t", 3.26, 12], ["p@t", "ex_embers", 17], ["p@t", "ex_sparks", 9],
		["p@tg", "dust_ring", 6, 2.0], ["p@tg", "chunks", 3, 1.3], ["shock@t", 5.0, 0xffa04a, 0.28, 0.055, 0.8], ["mark@tg", 2.2, "scorch", 9.0],
		["light", 0xffa040, 240.0, 0.5, 40.0], ["shake", 0.6, 0.5]],
	"crater": [["p", "flash", 1, 14.0, 0xfff0c0], ["p", "glow", 1, 20.0, 0xffa040], ["p", "fire_heart", 6, 5.8], ["p", "fire_puff", 16, 5.0],
		["p", "sparks", 24, 4.0], ["p", "chunks", 26, 3.0], ["p", "chunks", 16, 1.6], ["p", "embers", 20, 3.0], ["p", "soot", 8, 4.5],
		["p@g", "dust_ring", 12, 6.0], ["shape", "fireball", 3.0, 0xffa040, 0.9, 2.0, 0.8, 0.0], ["shape", "dome", 8.0, 0xffd9a0, 0.6, 1.8, 0.6, 0.0],
		["ring@g", 12.0, 0xffa040, 0.6, 0.0], ["ring@g", 20.0, 0xf0e0c8 | FIXED, 1.0, 0.1], ["disc@g", 10.0, 0xff8a3a, 1.2, 0.9],
		["light", 0xffb060, 260.0, 0.6, 50.0], ["shake", 1.0, 0.8], ["mark@g", 7.0, "char", 0.0]],
	# ---- clashes (color / color2 = the two sides) ----
	"clash": [["p", "flash", 1, 1.6, 0xffffff], ["p", "star", 1, 1.7, 0xffffff], ["p", "star", 1, 1.2, C2], ["p", "shock", 1, 0.8, 0xffffff],
		["p", "sparks", 16, 1.0, 0xffffff], ["p", "sparks", 16, 1.0, C2], ["p", "motes", 6, 1.0, 0xffffff], ["p", "glitter", 7, 1.0, 0xffffff],
		["p", "glitter", 6, 1.0, C2], ["light", 0xffffff | FIXED, 90.0, 0.15, 14.0], ["shake", 0.2, 0.2]],
	"clash_big": [["p", "flash", 1, 4.2, 0xffffff], ["p", "star", 1, 4.4, 0xfff3d0], ["p", "shock", 1, 2.0, 0xffffff], ["p", "shock", 1, 2.6, C2],
		["p", "forks", 6, 2.0], ["p", "sparks", 22, 1.6, 0xffffff], ["p", "sparks", 22, 1.6, C2], ["p", "motes", 20, 1.6, 0xffffff],
		["p", "glitter", 14, 1.4, 0xffffff], ["p", "glitter", 10, 1.4, C2], ["arc", 6, 4.5, 0xffffff, 0.22],
		["shape", "dome", 4.5, 0xfff3d0, 0.45, 1.6, 0.5, 0.0], ["ring@g", 9.0, 0xffffff, 0.6, 0.0], ["light", 0xffffff | FIXED, 220.0, 0.4, 36.0],
		["shake", 0.7, 0.5], ["mark@g", 3.5, "crack", 10.0]],
	# ---- ceremony ----
	"charge_done": [["p", "pring", 1, 1.2, 0xfff0c0], ["p", "star", 1, 1.4, 0xfff0c0], ["p", "twinkle", 6, 1.0, 0xffffff], ["p", "glitter", 8, 1.0, 0xffffff]],
	# Keep the space above the broom clear for the wrist and the tip.
	"broom_call": [["sigil", 1.29, 0xffd99e, 0.83, 0.81], ["p", "twinkle", 8, 0.72, 0xfff6d2 | FIXED],
		["p", "motes", 9, 0.71, 0x8bece8 | FIXED], ["light", 0xffdb96, 3.0, 0.27, 3.0]],
	"summon": [["sigil", 1.6, 0xdfe9ff, 1.2], ["p", "star", 1, 1.0, 0xfff8e6], ["p", "pillar", 8, 0.6, 0xfff8e6], ["p", "paper", 10], ["p", "puff", 8],
		["p", "twinkle", 10, 1.0, 0xdfe9ff], ["light", 0xfff8e6, 40.0, 0.35, 10.0]],
	# something small of the story found, caught or put right beside her: no pillar, the talk that follows looks through it
	"find": [["p", "star", 1, 0.8, 0xfff8e6], ["p", "pring", 1, 0.7, 0xfff8e6], ["p", "twinkle", 10, 1.0, 0xdfe9ff],
		["p", "motes", 9, 1.0, 0xfff8e6], ["light", 0xfff8e6, 24.0, 0.35, 8.0]],
	"sparkle_hang": [["p", "hang_twinkle", 18], ["p", "hang_dot", 26]],   # web B.sparkle_hang (after a big cast)
	"magic_circle": [["sigil", 2.0, 0xffd98a, 1.7], ["disc@g", 2.4, 0xffd98a, 1.5, 0.5], ["p", "runes", 10], ["p", "rise", 14, 1.0, 0xffd98a]],
	# ---- movement / pickups (extras the player and ui may use) ----
	"land": [["p", "dust_ring", 10, 0.6], ["p", "pebbles", 5, 0.5]],
	"jump": [["p", "dust_ring", 5, 0.45], ["p", "pebbles", 2, 0.4]],
	"dash": [["p", "streaks", 10, 0.8, 0xffffff, 1], ["p", "motes", 6, 1.0, 0xfff3c4]],
	"pickup": [["p", "star", 1, 0.5, 0xfff3c4], ["p", "pring", 1, 0.6, 0xffe6a8], ["p", "motes", 8, 1.0, 0xffe6a8], ["p", "twinkle", 4, 1.0, 0xffe6a8]],
	"heal": [["p", "glow", 1, 1.8, 0x9dffc0], ["p", "rise", 14, 0.6, 0x8dffb0], ["disc@g", 1.5, 0x8dffb0, 0.8, 1.2]],
	"levelup": [["p", "flash", 1, 2.5, 0xfff3c4], ["p", "pillar", 14, 1.0, 0xffe6a8], ["p", "rise", 24, 1.0, 0xffe6a8], ["p", "twinkle", 12, 1.0, 0xffe6a8],
		["sigil", 2.0, 0xffd98a, 1.4], ["ring@g", 4.5, 0xffd98a, 0.7, 0.0], ["ring@g", 6.5, 0xfff3c4, 0.9, 0.22], ["light", 0xffd98a, 90.0, 0.5, 16.0]],
	# a lantern catching (web B.lantern_ignite: lanGlow, fireLick 3, lanSparks 10, lanMotes 8, lanRing, a warm light)
	"lantern_ignite": [["p", "flash", 1, 1.6, 0xffb155], ["p", "flame_lick", 3], ["p", "sparks", 10, 0.8, 0xffb155],
		["p", "motes", 8, 1.0, 0xffe2a8], ["p", "pring", 1, 0.6, 0xffc880], ["light", 0xffb155, 50.0, 0.5, 10.0]],
	# slow silver motes (web B.moon_motes: aMoonMote 6 + aMoonCrescent 2; a stray star taken, a sky lantern caught)
	"moon_motes": [["p", "motes", 6, 0.7, 0xdfe9ff | FIXED, 2], ["p", "crescents", 2, 0.45, -1, 2]],
	# ---- the fallback for an unknown name ----
	"_puff": [["p", "puff", 6, 0.6], ["p", "motes", 4, 1.0, 0xffffff]],
}

## Nominal reach of a burst in units of its scale (distance LOD and visibility measure in this).
const BIG := {"explosion": 3.0, "explosion_big": 7.0, "crater": 9.0, "clash_big": 4.0, "magic_circle": 2.0, "levelup": 2.0, "summon": 1.6}

const EMITTERS := {
	"charge": [["e_charge_motes", 1.0, true, ""], ["e_charge_streak", 1.0, true, ""], ["e_charge_glow", 1.0, true, ""]],
	"flames": [["e_flame", 1.0, false, "rh"], ["e_flame_core", 1.0, false, "rh"], ["e_flame_smoke", 1.0, false, "rh"], ["e_embers", 0.6, false, "r"]],
	"smoke": [["e_smoke", 1.0, false, "r"]],
	"steam": [["e_steam", 1.0, true, "rh"]],
	"rain": [["e_rain", 1.0, true, "rh"], ["e_rain_splash", 1.0, false, "r"], ["e_rain_hop", 1.0, false, "r"]],
	"hail": [["e_hail", 1.0, true, "rh"], ["e_rain_splash", 0.5, false, "r"]],
	"sparks": [["e_sparks", 1.0, true, "r"], ["e_sparks_fork", 1.0, true, "r"]],
	"drips": [["e_drips", 1.0, true, "r"]],
	"frost": [["e_frost", 1.0, true, "r"], ["e_frost_mist", 1.0, false, "r"]],
	"tornado": [["e_tornado_body", 1.0, true, "rh"], ["e_tornado_streak", 1.0, true, "rh"], ["e_tornado_debris", 1.0, false, "rh"]],
	"meteor_trail": [["e_meteor_fire", 1.0, false, ""], ["e_meteor_sparks", 1.0, false, ""], ["e_meteor_smoke", 1.0, false, ""]],
	"motes": [["e_motes", 1.0, true, "r"]],
	"bubble": [["e_bubble_motes", 1.0, true, "r"], ["e_bubble_moons", 1.0, true, "r"]],
	"embers": [["e_embers", 1.0, false, "r"]],
}

## Extra tornado layers for fused whirls (o.el).
const TORNADO_EL := {"fire": "e_tornado_fire", "thunder": "e_tornado_fork", "ice": "e_tornado_snow", "water": "e_tornado_water"}
