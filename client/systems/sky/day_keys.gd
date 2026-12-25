extends RefCounted
## The sky's colours through the day, keyed by the sun's height (docs/systems/sky.md "The day's colours"): the dome (its
## height, the skyline where the sun goes down and the glow round that, the skyline away from it and the belt over that)
## and the clouds from crown to foot. Linear scene light, chosen by the display colour each gives through the game's tone
## curve and that hour's grade (the first column is the clear day's own dome).
##   at(row, y)   the colour of a row with the sun at height y (its sine)
##   evening(y)   0 by day .. 1: how far the low sun's dome has taken over from the day's
##   hour_at(s)   the hour (6 sunrise, 18 sunset) at s seconds of the journey clock (playTime + flags.journey_sun_offset)

## day · gold (16.6 h) · sunset (17.5 h) · afterglow (18.2 h) · last light (18.9 h) · night
const Y: Array[float] = [0.30, 0.17, 0.06, -0.03, -0.11, -0.19]
const ROWS := {
	"zen": [Vector3(0.006, 0.160, 0.675), Vector3(0.026, 0.084, 0.714), Vector3(0.062, 0.086, 0.330), Vector3(0.042, 0.051, 0.166), Vector3(0.020, 0.023, 0.056), Vector3(0.007, 0.009, 0.018)],
	"low_sun": [Vector3(0.171, 0.685, 1.330), Vector3(5.378, 3.209, 0.097), Vector3(2.683, 1.501, 0.000), Vector3(1.566, 0.460, 0.000), Vector3(0.570, 0.128, 0.056), Vector3(0.041, 0.062, 0.121)],
	"low_away": [Vector3(0.171, 0.685, 1.330), Vector3(0.694, 0.971, 1.682), Vector3(0.335, 0.283, 0.591), Vector3(0.125, 0.107, 0.263), Vector3(0.040, 0.037, 0.092), Vector3(0.041, 0.062, 0.121)],
	"high_sun": [Vector3(0.090, 0.460, 1.050), Vector3(2.239, 1.497, 0.956), Vector3(1.539, 0.302, 0.103), Vector3(0.600, 0.123, 0.112), Vector3(0.129, 0.053, 0.088), Vector3(0.019, 0.025, 0.051)],
	"high_away": [Vector3(0.090, 0.460, 1.050), Vector3(0.263, 0.475, 1.048), Vector3(0.600, 0.398, 0.743), Vector3(0.167, 0.121, 0.295), Vector3(0.031, 0.027, 0.076), Vector3(0.019, 0.025, 0.051)],
	"lit": [Vector3(5.800, 5.450, 3.700), Vector3(4.400, 3.219, 0.772), Vector3(2.605, 0.875, 0.097), Vector3(1.078, 0.227, 0.150), Vector3(0.139, 0.087, 0.151), Vector3(0.205, 0.250, 0.440)],
	"mid": [Vector3(1.543, 1.920, 2.899), Vector3(2.370, 1.304, 1.049), Vector3(1.279, 0.316, 0.252), Vector3(0.326, 0.124, 0.193), Vector3(0.067, 0.054, 0.107), Vector3(0.042, 0.052, 0.108)],
	"sh": [Vector3(0.462, 0.616, 1.123), Vector3(0.457, 0.459, 0.900), Vector3(0.235, 0.166, 0.380), Vector3(0.092, 0.070, 0.166), Vector3(0.035, 0.033, 0.067), Vector3(0.021, 0.025, 0.048)],
	"rim": [Vector3(5.200, 4.700, 3.000), Vector3(4.400, 2.844, 0.432), Vector3(2.831, 1.410, 0.036), Vector3(1.580, 0.366, 0.058), Vector3(0.188, 0.116, 0.174), Vector3(0.900, 1.120, 1.900)],
	"belly": [Vector3(0.231, 0.318, 0.651), Vector3(0.232, 0.252, 0.540), Vector3(0.121, 0.095, 0.236), Vector3(0.054, 0.046, 0.107), Vector3(0.023, 0.024, 0.045), Vector3(0.019, 0.022, 0.036)],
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


static func hour_at(seconds: float) -> float:
	return fposmod((0.85 + seconds * TAU / 1440.0) / PI * 12.0 + 6.0, 24.0)
