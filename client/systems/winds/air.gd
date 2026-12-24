extends RefCounted
## air — how the air over the island goes up and down, in numbers (docs/systems/winds.md): ground the sun has warmed, slopes
## the breeze runs into, the brooks' valleys, cold water after dark. Pure: winds.gd asks the world and hands in what it found.
## Lift is in m/s, up is positive.

const CORE := 8.5            # in the middle of a column at its best (a radius out nothing is left)
const SWIRL := 0.22          # share of it that goes round
const RIDGE := 4.5           # the most a slope can give
const RIDGE_FROM := 0.16     # flatter ground than this turns no wind up
const RIDGE_HIGH := 45.0     # m over the ground where it is gone
const LEE := -1.2            # behind the crest the air comes down
const COLD := -2.0           # over cold water at night
const COLD_HIGH := 40.0
const VALLEY := 1.6          # along a brook: up its valley by day, down to the sea by night
const VALLEY_WIDE := 130.0
const BROOM_UP := 8.0        # what the broom takes of it at most, either way
const BROOM_DOWN := -1.0
const REFRESH := 3.0         # m/s of lift that give mana back
const MANA := 4.0            # per second
const BREATH := 8.0          # stamina a second her wings get in the same lift: twice what they cost, so the way up is free
const DRAW := 2.4             # m/s towards the middle while she circles
const RING := 0.5             # of a column's radius: there she goes round
const TIGHT := 1.9            # rad/s, the tightest turn
const STAND := 0.5            # a broom that stands in the air gets this share of the lift
const TOP := 0.80            # of a column's height: from here on she is at its top


## How much a warm spot gives at that hour, 0…1. Bare ground follows the sun an hour behind it and wants an open sky; what
## is warm by itself (a kiln, a spring, a mountain with fire in it: `own`) gives all day and night, less under rain.
static func warmth(hour: float, cover: float, rain: float, own := false) -> float:
	var sun := smoothstep(8.4, 10.8, hour) * (1.0 - smoothstep(15.8, 18.2, hour))
	sun *= (1.0 - 0.9 * smoothstep(0.45, 0.8, cover)) * (1.0 - smoothstep(0.04, 0.3, rain))
	return maxf(sun, 0.75 * (1.0 - 0.6 * smoothstep(0.1, 0.8, rain))) if own else sun


## Lift where the breeze meets the ground: wind and slope are both (x, z), the slope in metres up per metre.
static func ridge(wind: Vector2, slope: Vector2, above: float) -> float:
	var steep := slope.length()
	if steep < RIDGE_FROM:
		return 0.0
	var push := wind.dot(slope) * smoothstep(RIDGE_FROM, RIDGE_FROM * 2.0, steep)
	var near := 1.0 - smoothstep(RIDGE_HIGH * 0.4, RIDGE_HIGH, above)
	return clampf(push * 1.25, LEE, RIDGE) * near


## Cold water after dark: the air over it lies down and takes with it what flies low.
static func sink(night: float, above: float) -> float:
	return COLD * smoothstep(0.35, 0.9, night) * (1.0 - smoothstep(COLD_HIGH * 0.35, COLD_HIGH, above))


## The wind of a valley, (x, z): `down` is the way its brook runs, `off` how far from it she is.
static func valley(down: Vector2, off: float, night: float) -> Vector2:
	return -down * VALLEY * (1.0 - 2.0 * night) * (1.0 - smoothstep(VALLEY_WIDE * 0.4, VALLEY_WIDE, off))


## What the broom takes of the lift: little near the ground (a landing stays a landing), little while it is told to go down,
## half of it when it stands: one has to fly to be carried.
static func broom(lift: float, speed: float, above: float, down: bool) -> float:
	var share := lerpf(STAND, 1.0, smoothstep(2.0, 9.0, absf(speed))) * (0.15 if down else 1.0) if lift > 0.0 else 1.0
	return clampf(lift, BROOM_DOWN, BROOM_UP) * smoothstep(1.0, 7.0, above) * share


## A wind pushes the broom aside and never along: it has no part in how long a way takes.
static func aside(wind: Vector2, course: float) -> Vector2:
	var way := Vector2(sin(course), cos(course))
	return wind - way * wind.dot(way)


## The air that goes up is fed from the sides: it draws in what circles in it. to = from her to the middle, (x, z).
static func draw(to: Vector2, r: float) -> Vector2:
	var d := to.length()
	return to / maxf(d, 0.01) * DRAW * smoothstep(r * 0.10, r * 0.45, d)


## The turn (rad/s) that takes a flight of that speed round the middle of a column, on the side she leans to (+1 her right).
## Too far in it opens the circle, too far out it closes it, and it never turns her the other way. to = from her to the middle.
static func round_turn(to: Vector2, course: float, speed: float, r: float, side: float) -> float:
	var ring := r * RING
	var v := maxf(absf(speed), 6.0)
	var along := atan2(to.x, to.y) + side * (PI * 0.5 - atan(0.7 * (to.length() - ring) / ring))
	var turn := angle_difference(along, course) * side
	if turn < -1.75:                 # the short way would be against her lean: round the long one
		turn += TAU
	return clampf(v / ring + 3.0 * turn, 0.25, maxf(TIGHT, v / ring * 1.25))


## How fast she goes round: as slow as the circle is small.
static func round_speed(r: float) -> float:
	return clampf(r * RING, 6.0, 12.5)
