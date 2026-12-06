extends RefCounted
## Element data (web src/elements/consts.js + catalog.js): statuses, materials, timings, reaction multipliers, the ground
## fire automaton and the 29 combos of 元素交织. Preload this script and read its constants.

const ELEMENTS := ["fire", "water", "ice", "wind", "thunder", "earth", "sun", "moon"]
const STATUSES := ["burning", "wet", "frozen", "shocked", "lit", "muddy", "chilled"]
## what the ui shows, strongest first (web STATUS_SHOWN)
const STATUS_SHOWN := ["frozen", "burning", "shocked", "wet", "muddy", "chilled"]

## flammable 0..1 · burn_time s of fuel · conductive (carries thunder dry) · freezable · living (burning ends by itself)
const MATERIALS := {
	"grass": {"flammable": 1.0, "burn_time": 4.0, "conductive": false, "freezable": true, "living": false},
	"wood": {"flammable": 0.8, "burn_time": 16.0, "conductive": false, "freezable": true, "living": false},
	"paper": {"flammable": 1.0, "burn_time": 4.0, "conductive": false, "freezable": true, "living": false},
	"cloth": {"flammable": 0.9, "burn_time": 7.0, "conductive": false, "freezable": true, "living": false},
	"stone": {"flammable": 0.0, "burn_time": 0.0, "conductive": false, "freezable": true, "living": false},
	"metal": {"flammable": 0.0, "burn_time": 0.0, "conductive": true, "freezable": true, "living": false},
	"ice": {"flammable": 0.0, "burn_time": 0.0, "conductive": false, "freezable": false, "living": false},
	"crystal": {"flammable": 0.0, "burn_time": 0.0, "conductive": false, "freezable": false, "living": false},
	"water": {"flammable": 0.0, "burn_time": 0.0, "conductive": true, "freezable": true, "living": false},
	"flesh": {"flammable": 0.45, "burn_time": 4.0, "conductive": false, "freezable": true, "living": true},
	"spirit": {"flammable": 0.25, "burn_time": 3.0, "conductive": false, "freezable": false, "living": true},
	"shade": {"flammable": 0.7, "burn_time": 4.0, "conductive": false, "freezable": true, "living": true},
}

const WET := 12.0          # water soaks for 12 s
const FREEZE := 6.0        # ice on a wet creature
const FREEZE_DRY := 2.5    # ice blast (power >= 2) on something dry
const SHOCK := 1.4
const LIT := 6.0
const THAW_WET := 5.0      # after thawing a thing stays wet this long
const CHAIN_RANGE := 8.0   # thunder hops this far between conductors
const CHAIN_MAX := 24
const SPREAD_EVERY := 0.4  # a burning reactor tries to spread this often
const MUDDY := 5.0
const CHILL := 4.0
const MUD_SLOW := 0.45
const CHILL_SLOW := 0.7

## damage multipliers of the reactions (hinfo.mult)
const MULT := {"steam": 1.3, "melt": 2.0, "shatter": 3.0, "conduct": 1.6, "overload": 1.5}

## ground fire
const FIRE_CELL := 2.0       # m
const FIRE_CAP := 420        # burning cells at once
const FIRE_TICK := 0.2       # automaton step (s)
const FIRE_LIFE := [4.2, 6.4]
const FIRE_CATCH := 0.55     # s before a fresh cell can spread
const FIRE_RATE := 0.75      # ignition attempts / s / neighbour (before wind)
const FIRE_DECAY := 0.055    # strength lost per generation
const FIRE_REGROW := 150.0   # s before burnt grass burns again
const FIRE_WET_GROUND := 25.0
const HEAT_CELL := 6.0

const COMBOS := {
	"conduct": {"kind": "reaction", "els": ["water", "thunder"], "mult": 1.6},
	"steam": {"kind": "reaction", "els": ["fire", "water"], "mult": 1.3},
	"freeze": {"kind": "reaction", "els": ["water", "ice"]},
	"melt": {"kind": "reaction", "els": ["ice", "fire"], "mult": 2.0},
	"shatter": {"kind": "reaction", "els": ["ice", "earth"], "mult": 3.0},
	"overload": {"kind": "reaction", "els": ["fire", "thunder"], "mult": 1.5},
	"fan": {"kind": "reaction", "els": ["fire", "wind"]},
	"mire": {"kind": "reaction", "els": ["water", "earth"]},
	"charged": {"kind": "field", "els": ["water", "thunder"]},
	"icesheet": {"kind": "field", "els": ["water", "ice"]},
	"steamcloud": {"kind": "field", "els": ["water", "fire"]},
	"mud": {"kind": "field", "els": ["water", "earth"]},
	"lava": {"kind": "field", "els": ["earth", "fire"]},
	"thawground": {"kind": "field", "els": ["ice", "fire"]},
	"quench": {"kind": "field", "els": ["earth", "fire", "water"]},
	"rime": {"kind": "field", "els": ["water", "fire", "ice"]},
	"chargedfog": {"kind": "field", "els": ["water", "fire", "thunder"], "mult": 1.6},
	"firewhirl": {"kind": "fusion", "els": ["wind", "fire"], "big": true},
	"thunderwhirl": {"kind": "fusion", "els": ["wind", "thunder"], "big": true},
	"frostwhirl": {"kind": "fusion", "els": ["wind", "ice"], "big": true},
	"waterspout": {"kind": "fusion", "els": ["wind", "water"], "big": true},
	"thunderstorm": {"kind": "fusion", "els": ["water", "thunder"], "big": true},
	"hailstorm": {"kind": "fusion", "els": ["water", "ice"], "big": true},
	"squall": {"kind": "fusion", "els": ["water", "wind"]},
	"warmfog": {"kind": "fusion", "els": ["water", "fire"]},
	"fanfire": {"kind": "fusion", "els": ["wind", "fire"]},
	"lightningrod": {"kind": "fusion", "els": ["earth", "thunder"], "big": true},
	"steamblast": {"kind": "fusion", "els": ["ice", "fire"], "mult": 1.5, "big": true},
	"tidal": {"kind": "fusion", "els": ["earth", "water"], "big": true},
}
