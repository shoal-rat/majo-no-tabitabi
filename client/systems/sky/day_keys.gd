extends RefCounted
## The sky's colours through the day, keyed by the sun's height (docs/systems/sky.md "The day's colours"): the dome toward
## the sun and away from it, and the clouds from crown to foot. Linear scene light, chosen by the display colour each
## gives through the game's tone curve and that hour's grade (the first column is the clear day's own dome).
##   at(row, y)   the colour of a row with the sun at height y (its sine)
##   evening(y)   0 by day .. 1: how far the low sun's dome has taken over from the day's

## day · gold (16.6 h) · sunset (17.5 h) · afterglow (18.2 h) · last light (18.9 h) · night
const Y: Array[float] = [0.30, 0.17, 0.06, -0.03, -0.11, -0.19]
const ROWS := {
	"zen": [Vector3(0.006, 0.160, 0.675), Vector3(0.026, 0.084, 0.714), Vector3(0.060, 0.082, 0.289), Vector3(0.041, 0.046, 0.137), Vector3(0.018, 0.020, 0.050), Vector3(0.011, 0.013, 0.025)],
	"low_sun": [Vector3(0.171, 0.685, 1.330), Vector3(3.701, 1.975, 0.076), Vector3(1.978, 0.893, 0.000), Vector3(1.321, 0.184, 0.000), Vector3(0.389, 0.086, 0.069), Vector3(0.033, 0.043, 0.079)],
	"low_away": [Vector3(0.171, 0.685, 1.330), Vector3(0.926, 1.190, 1.842), Vector3(0.940, 0.482, 0.750), Vector3(0.206, 0.144, 0.301), Vector3(0.049, 0.046, 0.106), Vector3(0.033, 0.043, 0.079)],
	"high_sun": [Vector3(0.090, 0.460, 1.050), Vector3(0.327, 0.597, 1.165), Vector3(1.868, 0.288, 0.056), Vector3(0.521, 0.119, 0.138), Vector3(0.113, 0.049, 0.103), Vector3(0.019, 0.023, 0.045)],
	"high_away": [Vector3(0.090, 0.460, 1.050), Vector3(0.222, 0.389, 0.907), Vector3(0.270, 0.237, 0.571), Vector3(0.109, 0.090, 0.250), Vector3(0.029, 0.024, 0.074), Vector3(0.019, 0.023, 0.045)],
	"lit": [Vector3(5.800, 5.450, 3.700), Vector3(4.400, 3.219, 0.772), Vector3(2.605, 0.875, 0.097), Vector3(1.078, 0.227, 0.150), Vector3(0.139, 0.087, 0.151), Vector3(0.124, 0.146, 0.253)],
	"mid": [Vector3(1.540, 2.500, 4.000), Vector3(2.370, 1.304, 1.049), Vector3(1.279, 0.316, 0.252), Vector3(0.326, 0.124, 0.193), Vector3(0.067, 0.054, 0.107), Vector3(0.056, 0.066, 0.125)],
	"sh": [Vector3(0.457, 0.722, 1.299), Vector3(0.457, 0.459, 0.900), Vector3(0.235, 0.166, 0.380), Vector3(0.092, 0.070, 0.166), Vector3(0.035, 0.033, 0.067), Vector3(0.028, 0.032, 0.061)],
	"rim": [Vector3(5.200, 4.700, 3.000), Vector3(4.400, 2.844, 0.432), Vector3(2.831, 1.410, 0.036), Vector3(1.580, 0.366, 0.058), Vector3(0.188, 0.116, 0.174), Vector3(0.335, 0.409, 0.733)],
	"belly": [Vector3(0.181, 0.307, 0.632), Vector3(0.232, 0.252, 0.540), Vector3(0.121, 0.095, 0.236), Vector3(0.054, 0.046, 0.107), Vector3(0.023, 0.024, 0.045), Vector3(0.019, 0.022, 0.036)],
	"sun": [Vector3(1, 1, 1), Vector3(1.06, 0.88, 0.64), Vector3(1.10, 0.70, 0.38), Vector3(1.0, 0.52, 0.42), Vector3(0.8, 0.55, 0.7), Vector3(1, 1, 1)],
	"fill": [Vector3(1, 1, 1), Vector3(0.96, 0.95, 1.04), Vector3(0.92, 0.84, 1.08), Vector3(0.80, 0.80, 1.14), Vector3(0.62, 0.78, 1.20), Vector3(0.50, 0.78, 1.30)],
}


static func at(row: String, y: float) -> Vector3:
	var c: Array = ROWS[row]
	if y >= Y[0]:
		return c[0]
	for i in Y.size() - 1:
		if y >= Y[i + 1]:
			return (c[i] as Vector3).lerp(c[i + 1], smoothstep(0.0, 1.0, (Y[i] - y) / (Y[i] - Y[i + 1])))
	return c[-1]


static func evening(y: float) -> float:
	return 1.0 - smoothstep(Y[1], Y[0], y)
