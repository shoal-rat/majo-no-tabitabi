extends RefCounted
## fx particle specs: every particle layer the bursts and emitters use (web src/fx/recipes.js P + the spec factories),
## as data for the process shader (fx_particles.gdshader) and the draw shader (fx_sprite.gdshader).
##
## Keys (missing keys take D): sprite (S id) · n (most particles one fire asks for) · life [s, s] · size [m, m] · grow
## (size x at death) · speed [m/s] · cone (deg around the aim; 180 = all ways) · up [m/s] extra world-up · out 0..1
## (launch away from the centre) · g (m/s² down) · drag (1/s) · spin [rad/s] · r (emission radius m) · h (column height
## or y offset m) · shape (0 ball 1 ring 2 disc 3 column 4 shell) · I [birth, death] intensity · fade [in, out] (the
## web's fadeIn / fadeOut: the fade-in share of life, and the life fraction where the fade-out starts) · add [birth, death] additive share (1 light, 0 soft alpha) · lit (soft share takes the sky light) ·
## turb [m/s², freq] · wind (1/s) · swirl (rad/s) · pull (1/s²) · flicker · funnel · col / col2 (sRGB hex, random
## between) · end (sRGB hex the colour drifts to) + end_k · tint (takes the caller's colour) · mode (0 facing,
## 1 velocity streak, 2 flat) · stretch (streak length / width) · delay (s the emission spreads over) · cont (emitter).

const S := {
	"GLOW": 0, "DOT": 1, "STAR4": 2, "SPARK": 3, "SMOKE": 4, "RING": 5, "PUFF_RING": 6, "SHARD": 7, "CHUNK": 8,
	"LEAF": 9, "FLAME": 10, "FORK": 11, "CRESCENT": 12, "SNOW": 13, "SLASH": 14, "SPIRAL": 15, "FEATHER": 16,
	"PAPER": 17, "PETAL": 18, "BUBBLE": 19, "RAY": 20, "RUNE": 21,
}

const D := {
	"sprite": 0, "n": 8, "life": [0.5, 1.0], "size": [0.2, 0.3], "grow": 1.0, "speed": [0.0, 0.0], "cone": 180.0,
	"up": [0.0, 0.0], "out": 0.0, "g": 0.0, "drag": 0.0, "spin": [0.0, 0.0], "r": 0.0, "h": 0.0, "shape": 0,
	"I": [1.0, 1.0], "fade": [0.04, 0.45], "add": [1.0, 1.0], "lit": 0.0, "turb": [0.0, 0.0], "wind": 0.0,
	"swirl": 0.0, "pull": 0.0, "flicker": 0.0, "funnel": 0.0, "col": 0xffffff, "col2": -1, "end": -1, "end_k": 1.0,
	"tint": true, "mode": 0, "stretch": 1.0, "delay": 0.0, "cont": false, "cc": 1.0,
}

const SMOKE_COL := 0x3a302c
const DUST := 0xc4a882

const SPECS := {
	# ---- light ----
	"flash": {"sprite": 0, "n": 1, "life": [0.14, 0.14], "size": [1.0, 1.0], "grow": 1.5, "I": [5.0, 0.0], "fade": [0.0, 0.0]},
	"glow": {"sprite": 0, "n": 1, "life": [0.32, 0.32], "size": [1.0, 1.0], "grow": 1.4, "I": [2.5, 0.0], "fade": [0.0, 0.2]},
	"star": {"sprite": 2, "n": 1, "life": [0.22, 0.22], "size": [0.7, 0.7], "grow": 1.8, "I": [4.0, 0.0], "fade": [0.0, 0.2], "spin": [0.4, 1.6]},
	"rays": {"sprite": 20, "n": 12, "life": [0.25, 0.45], "size": [0.7, 1.3], "grow": 1.9, "I": [3.5, 0.0], "fade": [0.05, 0.3], "mode": 1, "stretch": 4.0, "speed": [0.6, 1.2], "drag": 6.0, "col": 0xffe6a8, "col2": 0xfff3c4},
	"sparks": {"sprite": 3, "n": 24, "life": [0.3, 0.7], "size": [0.06, 0.11], "mode": 1, "stretch": 6.0, "speed": [4.0, 11.0], "g": 9.0, "drag": 1.4, "I": [6.0, 2.0], "fade": [0.0, 0.5], "col": 0xffe0a0, "col2": 0xffc060, "end": 0xff4a1a},
	"motes": {"sprite": 1, "n": 16, "life": [0.7, 1.4], "size": [0.06, 0.12], "speed": [0.3, 1.2], "up": [0.2, 0.8], "drag": 1.5, "I": [3.0, 0.0], "flicker": 0.5, "turb": [0.15, 2.5], "fade": [0.1, 0.5], "wind": 0.5},
	"twinkle": {"sprite": 2, "n": 12, "life": [0.5, 1.1], "size": [0.14, 0.3], "grow": 0.6, "speed": [0.5, 2.5], "drag": 2.5, "I": [4.0, 0.0], "flicker": 0.85, "spin": [0.5, 2.0], "fade": [0.05, 0.5]},
	# web recipes.js hangTwinkle / hangDot: anime sparkle hanging in the air after a big moment (GOLD, the caller's tint)
	"hang_twinkle": {"sprite": 2, "n": 18, "life": [1.5, 2.8], "size": [0.18, 0.34], "grow": 0.6, "speed": [0.3, 1.4], "up": [0.1, 0.6], "r": 1.3, "drag": 2.4, "g": 0.12, "I": [3.2, 0.4], "flicker": 0.85, "spin": [0.5, 2.0], "turb": [0.25, 1.1], "fade": [0.1, 0.55], "delay": 0.35, "col": 0xffe6a8, "col2": 0xfff3c4},
	"hang_dot": {"sprite": 1, "n": 26, "life": [1.6, 3.0], "size": [0.06, 0.11], "speed": [0.1, 0.8], "up": [0.05, 0.5], "r": 1.5, "drag": 1.8, "I": [3.0, 0.3], "flicker": 0.7, "turb": [0.3, 1.3], "fade": [0.1, 0.5], "wind": 0.5, "delay": 0.4, "col": 0xffd27a, "col2": 0xfff3c4},
	"glitter": {"sprite": 2, "n": 14, "life": [0.6, 1.3], "size": [0.08, 0.16], "grow": 0.7, "speed": [1.0, 3.5], "drag": 2.2, "g": 1.2, "I": [4.0, 0.5], "flicker": 0.8, "spin": [1.0, 3.0], "fade": [0.0, 0.5]},
	"pring": {"sprite": 5, "n": 1, "life": [0.24, 0.24], "size": [0.4, 0.4], "grow": 6.0, "I": [1.8, 0.0], "fade": [0.0, 0.3]},
	"shock": {"sprite": 6, "n": 1, "life": [0.3, 0.3], "size": [0.5, 0.5], "grow": 5.0, "I": [2.2, 0.0], "fade": [0.0, 0.3]},
	"pillar": {"sprite": 20, "n": 14, "life": [0.6, 1.0], "size": [2.5, 5.0], "grow": 1.5, "I": [3.0, 0.0], "fade": [0.12, 0.35], "mode": 1, "stretch": 4.5, "speed": [0.2, 0.3], "cone": 0.0, "r": 0.5, "shape": 2, "delay": 0.25},
	# ---- fire ----
	"fire_puff": {"cc": 1.5, "sprite": 4, "n": 16, "life": [0.8, 1.4], "size": [0.6, 1.0], "grow": 2.2, "speed": [0.8, 2.6], "up": [0.8, 2.0], "drag": 2.0, "spin": [0.3, 1.2], "I": [1.7, 0.75], "fade": [0.03, 0.45], "add": [1.0, 0.0], "lit": 1.0, "wind": 0.6, "r": 0.3, "col": 0xffb050, "col2": 0xff6a20, "end": 0x1c1614, "end_k": 1.0, "tint": false},
	"fire_heart": {"cc": 1.5, "sprite": 4, "n": 6, "life": [0.9, 1.4], "size": [0.75, 1.0], "grow": 1.7, "speed": [0.3, 1.2], "up": [0.8, 1.8], "drag": 2.0, "spin": [0.3, 1.2], "I": [4.0, 0.75], "fade": [0.03, 0.45], "add": [1.0, 0.0], "lit": 1.0, "wind": 0.6, "r": 0.4, "col": 0xffb050, "col2": 0xff6a20, "end": 0x1c1614, "end_k": 1.0, "tint": false},
	"flame_lick": {"cc": 0.7, "sprite": 10, "n": 8, "life": [0.35, 0.7], "size": [0.35, 0.6], "grow": 0.4, "up": [1.2, 2.4], "speed": [0.0, 0.4], "I": [2.6, 1.2], "fade": [0.15, 0.5], "r": 0.15, "wind": 0.5, "turb": [0.05, 5.0], "col": 0xffd080, "col2": 0xffb050, "end": 0xe0401a, "end_k": 0.8, "tint": false},
	"embers": {"sprite": 1, "n": 20, "life": [0.9, 1.7], "size": [0.05, 0.09], "speed": [0.3, 1.2], "up": [0.6, 1.8], "g": -1.2, "drag": 1.5, "I": [3.5, 0.0], "flicker": 0.5, "turb": [0.3, 2.5], "fade": [0.1, 0.5], "wind": 0.5, "col": 0xffa040, "col2": 0xffc870, "tint": false},
	"smoke": {"sprite": 4, "n": 10, "life": [1.0, 1.9], "size": [0.5, 0.9], "grow": 2.4, "speed": [0.4, 1.6], "up": [0.6, 1.6], "drag": 1.6, "spin": [0.15, 0.7], "I": [0.7, 0.55], "fade": [0.12, 0.35], "add": [0.0, 0.0], "lit": 1.0, "wind": 0.8, "r": 0.25, "col": SMOKE_COL, "col2": 0x2a2422, "tint": false},
	# a thermal blast's own sparks / embers (web exSparks / exEmbers: faster, longer and thrown outward; drawn at the
	# caller's scale, not the blast radius)
	"ex_sparks": {"sprite": 3, "n": 12, "life": [0.5, 1.0], "size": [0.07, 0.13], "mode": 1, "stretch": 6.0, "speed": [8.0, 18.0], "cone": 80.0, "out": 0.6, "r": 0.22, "g": 10.0, "drag": 1.2, "I": [7.0, 2.0], "fade": [0.0, 0.5], "col": 0xfff0c0, "col2": 0xffd080, "end": 0xff4a1a, "tint": false},
	"ex_embers": {"sprite": 1, "n": 20, "life": [1.2, 2.2], "size": [0.05, 0.1], "speed": [2.0, 7.0], "up": [1.0, 4.0], "cone": 80.0, "out": 0.6, "r": 0.22, "g": -2.5, "drag": 1.0, "I": [4.0, 0.0], "flicker": 0.5, "turb": [0.15, 2.5], "fade": [0.1, 0.5], "wind": 0.5, "col": 0xffa040, "col2": 0xffc870, "tint": false},
	# a fireball bloom's smoke (web flames.js burst SMOKE, per metre of bloom radius: born .9 R up, puffs 1.3-1.9 R
	# that rise 1.4-2 R/s and slow to a stop, dark soot grey lit by the sky, peak alpha .62); fired late (recipes)
	"soot": {"sprite": 4, "n": 8, "life": [1.6, 2.6], "size": [0.9, 1.4], "grow": 2.6, "speed": [0.5, 1.5], "up": [1.5, 3.0], "drag": 1.4, "spin": [0.1, 0.5], "I": [0.6, 0.5], "fade": [0.15, 0.4], "add": [0.0, 0.0], "lit": 1.0, "wind": 0.8, "r": 0.8, "col": 0x2c2522, "col2": 0x4a3e38, "tint": false, "delay": 0.2},
	# ---- water ----
	"droplets": {"sprite": 3, "n": 20, "life": [0.5, 1.0], "size": [0.07, 0.13], "mode": 1, "stretch": 3.0, "speed": [3.0, 8.0], "cone": 50.0, "g": 15.0, "drag": 0.6, "I": [1.6, 1.0], "fade": [0.0, 0.7], "add": [0.45, 0.2], "col": 0xc8ecff, "col2": 0x6ec0ff},
	"crown": {"sprite": 3, "n": 28, "life": [0.7, 1.2], "size": [0.08, 0.14], "mode": 1, "stretch": 3.0, "speed": [1.5, 3.0], "cone": 12.0, "up": [5.0, 8.0], "out": 0.9, "shape": 1, "r": 0.5, "g": 15.0, "drag": 0.6, "I": [1.8, 1.0], "fade": [0.0, 0.6], "add": [0.5, 0.25], "col": 0xc8ecff, "col2": 0x8fd0ff},
	"column": {"sprite": 3, "n": 12, "life": [0.8, 1.3], "size": [0.09, 0.16], "mode": 1, "stretch": 3.0, "speed": [7.0, 11.0], "cone": 12.0, "g": 15.0, "drag": 0.6, "I": [1.6, 1.0], "fade": [0.0, 0.7], "add": [0.45, 0.2], "col": 0xc8ecff, "col2": 0x6ec0ff},
	"spray": {"sprite": 1, "n": 16, "life": [0.35, 0.7], "size": [0.05, 0.1], "speed": [2.0, 6.0], "cone": 63.0, "g": 12.0, "drag": 1.2, "I": [1.0, 0.6], "fade": [0.0, 0.6], "add": [0.4, 0.1], "col": 0xffffff, "col2": 0xe0f4ff},
	"ripple": {"sprite": 6, "n": 2, "life": [0.5, 0.75], "size": [0.6, 0.6], "grow": 5.0, "I": [0.9, 0.0], "fade": [0.0, 0.25], "add": [0.5, 0.3], "mode": 2, "h": 0.04, "col": 0xf2fbff, "tint": false, "delay": 0.15},
	"mist": {"sprite": 4, "n": 6, "life": [0.6, 1.1], "size": [0.4, 0.7], "grow": 2.3, "speed": [0.4, 1.6], "up": [0.3, 1.0], "drag": 1.6, "spin": [0.15, 0.7], "I": [0.38, 0.2], "fade": [0.12, 0.4], "add": [0.15, 0.0], "lit": 1.0, "wind": 0.8, "r": 0.25, "col": 0xf2fbff, "col2": 0xdff0fa, "tint": false},
	"bubble": {"sprite": 19, "n": 6, "life": [0.5, 0.9], "size": [0.08, 0.16], "speed": [0.5, 2.0], "up": [0.5, 1.5], "drag": 2.0, "I": [1.4, 0.8], "turb": [0.1, 4.0], "fade": [0.05, 0.7], "add": [0.5, 0.5], "col": 0xe8f8ff},
	"steam_puff": {"sprite": 4, "n": 12, "life": [0.9, 1.6], "size": [0.4, 0.7], "grow": 2.8, "speed": [0.3, 1.2], "up": [1.6, 3.2], "drag": 1.2, "spin": [0.15, 0.6], "I": [0.55, 0.25], "fade": [0.1, 0.4], "add": [0.25, 0.0], "lit": 1.0, "wind": 0.8, "r": 0.3, "col": 0xffffff, "col2": 0xf2f6fa, "tint": false},
	"steam_jet": {"sprite": 4, "n": 6, "life": [0.35, 0.6], "size": [0.2, 0.35], "grow": 2.5, "speed": [3.0, 5.0], "cone": 30.0, "drag": 2.5, "I": [0.5, 0.2], "fade": [0.05, 0.4], "add": [0.3, 0.0], "lit": 1.0, "r": 0.1, "col": 0xffffff, "tint": false},
	# ---- ice ----
	"shards": {"sprite": 7, "n": 14, "life": [0.6, 1.1], "size": [0.14, 0.32], "speed": [4.0, 10.0], "g": 14.0, "drag": 0.8, "spin": [3.0, 10.0], "I": [1.8, 1.2], "fade": [0.0, 0.7], "add": [0.5, 0.3], "col": 0xe6fbff, "col2": 0x9fdcff},
	"snow": {"sprite": 13, "n": 10, "life": [0.7, 1.3], "size": [0.16, 0.3], "speed": [0.8, 2.5], "drag": 2.5, "g": 1.0, "spin": [0.5, 2.5], "I": [2.6, 0.0], "fade": [0.05, 0.5], "col": 0xffffff, "col2": 0xd8f6ff},
	"ice_mist": {"sprite": 4, "n": 6, "life": [0.9, 1.5], "size": [0.5, 0.8], "grow": 2.3, "speed": [0.5, 1.8], "up": [0.05, 0.3], "g": 0.5, "drag": 1.6, "spin": [0.15, 0.6], "I": [0.42, 0.2], "fade": [0.12, 0.4], "add": [0.2, 0.0], "lit": 1.0, "r": 0.3, "col": 0xe8f6ff, "col2": 0xd4ecfa, "tint": false},
	# ---- wind ----
	"slash": {"sprite": 14, "n": 4, "life": [0.2, 0.32], "size": [0.9, 1.4], "grow": 1.6, "spin": [4.0, 8.0], "I": [2.4, 0.0], "fade": [0.05, 0.3], "r": 0.2, "col": 0xe6fff0, "col2": 0xc8f8dc},
	"spiral": {"sprite": 15, "n": 1, "life": [0.32, 0.32], "size": [0.6, 0.6], "grow": 2.6, "spin": [12.0, 16.0], "I": [2.2, 0.0], "fade": [0.05, 0.3], "col": 0xdcffe8},
	"streaks": {"sprite": 3, "n": 14, "life": [0.2, 0.42], "size": [0.1, 0.16], "mode": 1, "stretch": 7.0, "cone": 43.0, "speed": [8.0, 16.0], "drag": 5.0, "I": [2.6, 0.6], "fade": [0.05, 0.4], "r": 0.3, "col": 0xf0fff6, "col2": 0xc8f8dc},
	"leaves": {"sprite": 9, "n": 14, "life": [0.9, 1.8], "size": [0.1, 0.17], "speed": [3.0, 7.0], "g": 2.2, "drag": 1.8, "spin": [0.8, 3.0], "turb": [0.25, 2.2], "wind": 1.0, "I": [1.0, 1.0], "fade": [0.02, 0.75], "add": [0.0, 0.0], "lit": 1.0, "col": 0x8ccf5a, "col2": 0x6fbf4f, "tint": false},
	"wind_dust": {"sprite": 4, "n": 4, "life": [0.5, 0.9], "size": [0.4, 0.7], "grow": 2.3, "speed": [1.5, 4.0], "up": [0.1, 0.5], "drag": 3.0, "I": [0.3, 0.12], "fade": [0.12, 0.35], "add": [0.2, 0.0], "lit": 1.0, "col": 0xf2fff6, "tint": false},
	# ---- thunder ----
	"forks": {"sprite": 11, "n": 6, "life": [0.1, 0.18], "size": [1.0, 1.7], "grow": 1.15, "I": [2.4, 1.0], "flicker": 0.8, "fade": [0.0, 0.6], "r": 0.15, "spin": [0.0, 0.0], "col": 0xe0ccff, "col2": 0xc9a0ff},
	"crackle": {"sprite": 11, "n": 6, "life": [0.07, 0.13], "size": [0.4, 0.8], "I": [3.0, 1.2], "flicker": 0.8, "fade": [0.0, 0.6], "r": 0.8, "delay": 0.35, "col": 0xe0ccff, "col2": 0xb98cff},
	# ---- earth / wood ----
	"chunks": {"sprite": 8, "n": 16, "life": [0.8, 1.4], "size": [0.1, 0.28], "speed": [4.0, 10.0], "cone": 57.0, "g": 18.0, "drag": 0.4, "spin": [4.0, 12.0], "I": [1.0, 1.0], "fade": [0.0, 0.8], "add": [0.0, 0.0], "lit": 1.0, "col": 0x8a8791, "col2": 0x7a6a5c, "tint": false},
	"pebbles": {"sprite": 1, "n": 12, "life": [0.6, 1.1], "size": [0.04, 0.08], "speed": [3.0, 9.0], "cone": 63.0, "g": 18.0, "drag": 0.5, "I": [1.0, 1.0], "fade": [0.0, 0.8], "add": [0.0, 0.0], "lit": 1.0, "col": 0x6f6258, "col2": 0x55504c, "tint": false},
	"dust": {"sprite": 4, "n": 10, "life": [0.7, 1.3], "size": [0.4, 0.7], "grow": 2.3, "speed": [0.4, 1.6], "up": [0.2, 0.8], "drag": 1.6, "spin": [0.15, 0.7], "I": [0.6, 0.4], "fade": [0.12, 0.35], "add": [0.0, 0.0], "lit": 1.0, "wind": 0.8, "r": 0.25, "col": DUST, "col2": 0xd2bc98, "tint": false},
	"dust_ring": {"sprite": 4, "n": 12, "life": [0.5, 0.9], "size": [0.35, 0.55], "grow": 2.3, "speed": [2.5, 4.5], "cone": 75.0, "out": 1.0, "up": [0.2, 0.6], "drag": 3.5, "spin": [0.15, 0.7], "I": [0.6, 0.4], "fade": [0.1, 0.35], "add": [0.0, 0.0], "lit": 1.0, "shape": 1, "r": 0.3, "col": DUST, "col2": 0xb39570, "tint": false},
	"splinters": {"sprite": 17, "n": 14, "life": [0.7, 1.2], "size": [0.12, 0.26], "speed": [3.0, 8.0], "cone": 69.0, "g": 14.0, "drag": 0.6, "spin": [5.0, 14.0], "I": [0.9, 0.9], "fade": [0.0, 0.8], "add": [0.0, 0.0], "lit": 1.0, "col": 0xc49a6c, "col2": 0x8b5a3c, "tint": false},
	"rock_glitter": {"sprite": 2, "n": 12, "life": [0.5, 1.0], "size": [0.06, 0.12], "speed": [1.5, 5.0], "g": 3.0, "drag": 2.0, "I": [2.5, 0.0], "flicker": 0.7, "fade": [0.0, 0.5], "col": 0xfff0d8, "col2": 0xe8d8c0, "tint": false},
	# ---- moon / dark / sun / ceremony ----
	"crescents": {"sprite": 12, "n": 8, "life": [0.5, 0.9], "size": [0.22, 0.4], "speed": [1.2, 3.5], "drag": 2.6, "spin": [1.0, 4.0], "I": [3.5, 0.0], "fade": [0.05, 0.5], "r": 0.15, "col": 0xdfe9ff, "col2": 0xbcd2ff},
	"ink": {"sprite": 4, "n": 6, "life": [0.5, 0.9], "size": [0.4, 0.7], "grow": 2.0, "speed": [0.6, 2.0], "up": [0.1, 0.6], "drag": 1.6, "spin": [0.3, 1.0], "I": [1.2, 0.7], "fade": [0.1, 0.4], "add": [0.35, 0.0], "lit": 0.5, "col": 0x4a1c8a, "col2": 0x5a24a0, "end": 0x0b0718, "end_k": 0.9, "tint": false},
	"wisps": {"sprite": 15, "n": 8, "life": [0.4, 0.8], "size": [0.5, 0.9], "grow": 1.6, "speed": [1.0, 3.0], "drag": 2.5, "spin": [3.0, 6.0], "I": [1.6, 0.8], "fade": [0.05, 0.4], "add": [0.6, 0.0], "r": 0.2, "col": 0x8a3cff, "col2": 0x6a2ad8, "end": 0x1a1030, "end_k": 0.8},
	"petals": {"sprite": 18, "n": 14, "life": [1.2, 2.2], "size": [0.08, 0.14], "speed": [1.5, 4.0], "g": 1.5, "drag": 1.8, "spin": [1.0, 3.0], "turb": [0.3, 2.0], "wind": 0.8, "I": [1.4, 1.0], "fade": [0.02, 0.6], "add": [0.3, 0.1], "lit": 0.6, "col": 0xffd8e8, "col2": 0xfff0f4},
	"feathers": {"sprite": 16, "n": 12, "life": [1.4, 2.6], "size": [0.14, 0.24], "speed": [1.5, 5.0], "g": 2.2, "drag": 1.8, "spin": [0.8, 3.0], "turb": [0.25, 2.2], "wind": 1.0, "I": [1.1, 1.0], "fade": [0.02, 0.75], "add": [0.15, 0.0], "lit": 0.8, "col": 0xffffff, "col2": 0xf2ecdf},
	"paper": {"sprite": 17, "n": 12, "life": [0.9, 1.6], "size": [0.12, 0.2], "speed": [2.0, 5.0], "up": [1.0, 2.0], "g": 2.5, "drag": 1.6, "spin": [2.0, 6.0], "turb": [0.3, 2.5], "I": [1.3, 1.0], "fade": [0.02, 0.6], "add": [0.2, 0.0], "lit": 0.7, "col": 0xfffaf0, "tint": false},
	"runes": {"sprite": 21, "n": 12, "life": [0.9, 1.5], "size": [0.18, 0.3], "speed": [0.0, 0.4], "up": [0.8, 1.8], "drag": 1.2, "I": [3.0, 0.0], "fade": [0.15, 0.5], "shape": 1, "r": 1.6, "spin": [0.0, 0.0], "delay": 0.4, "col": 0xffd98a},
	"rise": {"sprite": 1, "n": 24, "life": [1.0, 1.8], "size": [0.06, 0.12], "speed": [0.0, 0.4], "up": [2.0, 4.5], "drag": 1.0, "I": [3.5, 0.0], "turb": [0.3, 2.5], "fade": [0.1, 0.5], "shape": 2, "r": 1.0, "delay": 0.5, "col": 0xffe6a8, "col2": 0xfff3c4},
	"ash": {"sprite": 1, "n": 14, "life": [0.8, 1.5], "size": [0.08, 0.14], "speed": [0.3, 1.2], "up": [1.0, 2.5], "drag": 1.2, "I": [2.5, 0.0], "turb": [0.2, 3.0], "fade": [0.1, 0.5], "wind": 0.5, "r": 0.7, "col": 0x8a3cff, "end": 0xffd98a, "end_k": 0.8, "tint": false},
	"puff": {"sprite": 4, "n": 10, "life": [0.5, 0.9], "size": [0.3, 0.5], "grow": 2.2, "speed": [1.0, 2.5], "drag": 3.0, "spin": [0.2, 0.8], "I": [0.8, 0.5], "fade": [0.08, 0.4], "add": [0.3, 0.0], "lit": 0.8, "r": 0.3, "col": 0xffffff, "col2": 0xf0f0f8, "tint": false},

	# ---- emitters (cont; "n" = particles per second at rate 1) ----
	"e_charge_motes": {"cont": true, "sprite": 1, "n": 30, "life": [0.5, 0.8], "size": [0.05, 0.1], "shape": 4, "r": 1.5, "speed": [0.0, 0.3], "pull": 7.0, "I": [3.0, 4.0], "fade": [0.3, 0.8]},
	"e_charge_streak": {"cont": true, "sprite": 3, "n": 14, "life": [0.35, 0.5], "size": [0.04, 0.07], "mode": 1, "stretch": 7.0, "shape": 4, "r": 1.8, "pull": 12.0, "I": [2.0, 3.0], "fade": [0.3, 0.7]},
	"e_charge_glow": {"cont": true, "sprite": 0, "n": 10, "life": [0.25, 0.35], "size": [0.35, 0.45], "grow": 1.4, "I": [1.6, 0.0], "fade": [0.2, 0.5]},
	"e_flame": {"cont": true, "sprite": 10, "n": 22, "life": [0.4, 0.8], "size": [0.4, 0.75], "grow": 0.5, "up": [1.5, 3.0], "speed": [0.0, 0.3], "shape": 2, "r": 0.5, "I": [2.4, 1.0], "fade": [0.15, 0.5], "wind": 0.6, "turb": [0.1, 4.0], "col": 0xffd080, "col2": 0xffb050, "end": 0xe0401a, "end_k": 0.8, "tint": false},
	"e_flame_core": {"cont": true, "sprite": 0, "n": 6, "life": [0.3, 0.5], "size": [0.6, 0.9], "grow": 0.8, "up": [0.6, 1.2], "shape": 2, "r": 0.3, "I": [1.2, 0.0], "fade": [0.2, 0.5], "col": 0xffa040, "tint": false},
	"e_flame_smoke": {"cont": true, "sprite": 4, "n": 2, "life": [1.6, 2.6], "size": [0.6, 0.9], "grow": 2.6, "up": [1.8, 2.8], "h": 1.0, "shape": 2, "r": 0.4, "drag": 0.8, "I": [0.6, 0.45], "fade": [0.2, 0.6], "add": [0.0, 0.0], "lit": 1.0, "wind": 0.8, "col": SMOKE_COL, "tint": false},
	"e_embers": {"cont": true, "sprite": 1, "n": 10, "life": [1.0, 1.8], "size": [0.04, 0.08], "up": [1.0, 2.2], "g": -0.8, "drag": 1.2, "shape": 2, "r": 0.6, "I": [3.5, 0.0], "flicker": 0.5, "turb": [0.4, 2.5], "fade": [0.1, 0.5], "wind": 0.6, "col": 0xffa040, "col2": 0xff7a28, "tint": false},
	"e_smoke": {"cont": true, "sprite": 4, "n": 7, "life": [2.2, 3.4], "size": [0.4, 0.7], "grow": 3.0, "up": [1.2, 2.2], "speed": [0.2, 0.6], "drag": 0.5, "spin": [0.1, 0.4], "shape": 2, "r": 0.4, "I": [0.55, 0.3], "fade": [0.35, 0.65], "add": [0.0, 0.0], "lit": 1.0, "wind": 0.6, "turb": [0.3, 0.6], "col": 0x6a6a70, "col2": 0x5c5c62, "end": 0x9a9aa0, "end_k": 1.0, "tint": false},
	"e_steam": {"cont": true, "sprite": 4, "n": 10, "life": [1.2, 2.0], "size": [0.6, 0.9], "grow": 2.8, "up": [1.2, 2.4], "drag": 0.9, "spin": [0.1, 0.4], "shape": 2, "r": 0.8, "I": [0.5, 0.22], "fade": [0.12, 0.55], "add": [0.2, 0.0], "lit": 1.0, "wind": 0.9, "col": 0xffffff, "col2": 0xeef4f8},
	"e_rain": {"cont": true, "sprite": 3, "n": 480, "life": [0.74, 0.8], "size": [0.05, 0.06], "mode": 1, "stretch": 14.0, "up": [-19.0, -17.0], "shape": 2, "r": 18.0, "h": 14.0, "I": [0.9, 0.9], "fade": [0.05, 0.95], "add": [0.6, 0.6], "col": 0xc8dcf0, "col2": 0xe0ecf8},
	"e_rain_splash": {"cont": true, "sprite": 6, "n": 60, "life": [0.25, 0.4], "size": [0.12, 0.2], "grow": 2.5, "mode": 2, "shape": 2, "r": 18.0, "h": 0.04, "I": [0.7, 0.0], "fade": [0.0, 0.6], "add": [0.5, 0.5], "col": 0xe8f4ff},
	"e_rain_hop": {"cont": true, "sprite": 1, "n": 40, "life": [0.2, 0.35], "size": [0.03, 0.05], "speed": [1.0, 2.2], "cone": 30.0, "g": 12.0, "shape": 2, "r": 18.0, "h": 0.05, "I": [1.0, 0.6], "fade": [0.0, 0.5], "add": [0.5, 0.3], "col": 0xe8f4ff},
	"e_hail": {"cont": true, "sprite": 7, "n": 60, "life": [0.9, 1.0], "size": [0.06, 0.12], "up": [-15.0, -12.0], "g": 4.0, "spin": [3.0, 8.0], "shape": 2, "r": 6.0, "h": 14.0, "I": [1.4, 1.2], "fade": [0.02, 0.9], "add": [0.4, 0.4], "col": 0xf0fbff, "col2": 0xcfeeff},
	"e_sparks": {"cont": true, "sprite": 3, "n": 14, "life": [0.15, 0.35], "size": [0.04, 0.07], "mode": 1, "stretch": 6.0, "speed": [3.0, 7.0], "drag": 4.0, "g": 4.0, "shape": 0, "r": 0.5, "I": [4.0, 1.0], "fade": [0.0, 0.5], "col": 0xffffff, "col2": 0xd8c0ff},
	"e_sparks_fork": {"cont": true, "sprite": 11, "n": 7, "life": [0.07, 0.13], "size": [0.35, 0.7], "shape": 0, "r": 0.5, "h": 0.8, "I": [2.6, 1.0], "flicker": 0.8, "fade": [0.0, 0.4], "col": 0xe0ccff, "col2": 0xb98cff},
	"e_drips": {"cont": true, "sprite": 3, "n": 6, "life": [0.4, 0.7], "size": [0.03, 0.05], "mode": 1, "stretch": 3.0, "g": 12.0, "shape": 0, "r": 0.4, "h": 0.9, "I": [1.4, 1.0], "fade": [0.05, 0.7], "add": [0.5, 0.3], "col": 0xc8ecff, "col2": 0x8fd0ff},
	"e_frost": {"cont": true, "sprite": 13, "n": 8, "life": [0.9, 1.5], "size": [0.06, 0.12], "speed": [0.1, 0.4], "g": 0.4, "drag": 1.5, "spin": [0.5, 2.0], "shape": 0, "r": 0.5, "h": 0.8, "I": [2.4, 0.0], "flicker": 0.5, "fade": [0.15, 0.5], "col": 0xffffff, "col2": 0xd8f6ff},
	"e_frost_mist": {"cont": true, "sprite": 4, "n": 2, "life": [1.0, 1.6], "size": [0.4, 0.6], "grow": 2.0, "g": 0.3, "drag": 1.5, "shape": 0, "r": 0.4, "h": 0.4, "I": [0.35, 0.15], "fade": [0.2, 0.6], "add": [0.2, 0.0], "lit": 1.0, "col": 0xe8f6ff, "tint": false},
	"e_tornado_body": {"cont": true, "sprite": 4, "n": 26, "life": [1.0, 1.6], "size": [0.8, 1.3], "grow": 1.8, "up": [3.0, 5.5], "shape": 3, "r": 3.0, "h": 10.0, "funnel": 0.65, "swirl": 3.2, "drag": 0.4, "spin": [0.5, 1.5], "I": [0.75, 0.3], "fade": [0.15, 0.6], "add": [0.35, 0.15], "lit": 0.8, "col": 0xe6fff0, "col2": 0xc8f0d8},
	"e_tornado_streak": {"cont": true, "sprite": 3, "n": 40, "life": [0.5, 0.9], "size": [0.05, 0.09], "mode": 1, "stretch": 9.0, "up": [2.0, 5.0], "shape": 3, "r": 3.0, "h": 10.0, "funnel": 0.65, "swirl": 3.6, "I": [2.4, 0.8], "fade": [0.1, 0.6], "col": 0xf0fff6, "col2": 0xb6f5d0},
	"e_tornado_debris": {"cont": true, "sprite": 9, "n": 12, "life": [1.0, 1.8], "size": [0.1, 0.18], "up": [1.5, 4.0], "shape": 3, "r": 2.4, "h": 4.0, "funnel": 0.4, "swirl": 3.0, "spin": [2.0, 6.0], "I": [1.0, 1.0], "fade": [0.05, 0.6], "add": [0.0, 0.0], "lit": 1.0, "col": 0x8ccf5a, "col2": 0x9a8468, "tint": false},
	"e_tornado_fire": {"cont": true, "sprite": 10, "n": 30, "life": [0.5, 0.9], "size": [0.5, 0.9], "grow": 0.6, "up": [3.0, 6.0], "shape": 3, "r": 2.6, "h": 9.0, "funnel": 0.6, "swirl": 3.4, "I": [2.4, 0.8], "fade": [0.1, 0.6], "col": 0xffd080, "col2": 0xffb050, "end": 0xe0401a, "end_k": 0.8, "tint": false},
	"e_tornado_fork": {"cont": true, "sprite": 11, "n": 10, "life": [0.08, 0.14], "size": [0.8, 1.6], "shape": 3, "r": 2.6, "h": 9.0, "funnel": 0.6, "I": [2.8, 1.2], "flicker": 0.8, "fade": [0.0, 0.4], "col": 0xe0ccff, "col2": 0xb98cff},
	"e_tornado_snow": {"cont": true, "sprite": 13, "n": 24, "life": [0.8, 1.4], "size": [0.12, 0.22], "up": [2.0, 4.5], "shape": 3, "r": 2.8, "h": 9.0, "funnel": 0.6, "swirl": 3.4, "spin": [1.0, 3.0], "I": [2.4, 0.4], "fade": [0.1, 0.6], "col": 0xffffff, "col2": 0xd8f6ff},
	"e_tornado_water": {"cont": true, "sprite": 3, "n": 30, "life": [0.6, 1.0], "size": [0.06, 0.1], "mode": 1, "stretch": 4.0, "up": [3.0, 5.0], "shape": 3, "r": 2.8, "h": 9.0, "funnel": 0.6, "swirl": 3.4, "I": [1.6, 0.8], "fade": [0.05, 0.6], "add": [0.5, 0.3], "col": 0xc8ecff, "col2": 0x6ec0ff},
	"e_meteor_fire": {"cont": true, "sprite": 4, "n": 40, "life": [0.5, 0.9], "size": [0.8, 1.3], "grow": 1.8, "speed": [0.5, 2.0], "drag": 2.0, "r": 0.6, "I": [2.2, 0.7], "fade": [0.02, 0.6], "add": [1.0, 0.0], "lit": 1.0, "col": 0xffb050, "col2": 0xff6a20, "end": 0x2a201c, "end_k": 1.0, "tint": false},
	"e_meteor_sparks": {"cont": true, "sprite": 3, "n": 30, "life": [0.3, 0.6], "size": [0.06, 0.1], "mode": 1, "stretch": 6.0, "speed": [2.0, 6.0], "g": 6.0, "drag": 1.5, "r": 0.5, "I": [5.0, 1.5], "fade": [0.0, 0.5], "col": 0xffe0a0, "col2": 0xffc060, "end": 0xff4a1a, "tint": false},
	"e_meteor_smoke": {"cont": true, "sprite": 4, "n": 14, "life": [1.4, 2.2], "size": [1.0, 1.5], "grow": 2.4, "speed": [0.2, 0.8], "drag": 1.0, "r": 0.6, "I": [0.6, 0.45], "fade": [0.1, 0.6], "add": [0.0, 0.0], "lit": 1.0, "wind": 0.5, "col": 0x3a302c, "tint": false},
	"e_motes": {"cont": true, "sprite": 1, "n": 10, "life": [1.0, 1.8], "size": [0.05, 0.1], "speed": [0.1, 0.4], "up": [0.1, 0.5], "drag": 1.0, "shape": 0, "r": 0.8, "I": [3.0, 0.0], "flicker": 0.5, "turb": [0.3, 2.5], "fade": [0.2, 0.5], "col": 0xfff3c4},
	"e_bubble_motes": {"cont": true, "sprite": 1, "n": 18, "life": [1.4, 2.4], "size": [0.05, 0.1], "speed": [0.1, 0.3], "drag": 1.0, "shape": 0, "r": 4.0, "I": [2.6, 0.0], "flicker": 0.6, "turb": [0.2, 1.5], "fade": [0.25, 0.5], "col": 0xdfe9ff, "col2": 0xb9a8ff},
	"e_bubble_moons": {"cont": true, "sprite": 12, "n": 4, "life": [1.6, 2.6], "size": [0.18, 0.3], "speed": [0.1, 0.3], "spin": [0.3, 1.0], "shape": 4, "r": 3.6, "I": [2.4, 0.0], "fade": [0.25, 0.5], "col": 0xdfe9ff, "col2": 0xb9a8ff},
}

## A spec with every key (D filled in).
static func get_spec(name: String) -> Dictionary:
	var s: Dictionary = SPECS.get(name, {})
	if s.is_empty():
		return {}
	var out := D.duplicate()
	for k in s:
		out[k] = s[k]
	return out
