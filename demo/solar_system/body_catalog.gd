extends RefCounted
## Names, display sizes and rotation axes of the bodies in the solar system demo.

# IDs 0-7 match AstroPlanets.Planet and can be cast directly.
enum Body {
	MERCURY, VENUS, EARTH, MARS, JUPITER, SATURN, URANUS, NEPTUNE,
	SUN, MOON,
}

const NONE: int = -1
const PLANET_COUNT: int = 8
const BODY_COUNT: int = 10

## Order used by the left and right arrow keys, from the Sun outward.
const SELECT_ORDER: Array[int] = [
	Body.SUN, Body.MERCURY, Body.VENUS, Body.EARTH, Body.MOON,
	Body.MARS, Body.JUPITER, Body.SATURN, Body.URANUS, Body.NEPTUNE,
]

const NAMES: Array[String] = [
	"Mercury", "Venus", "Earth", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune", "Sun", "Moon",
]

const COLORS: Array[Color] = [
	Color(0.76, 0.72, 0.68),
	Color(0.96, 0.84, 0.60),
	Color(0.45, 0.70, 1.00),
	Color(1.00, 0.55, 0.36),
	Color(0.94, 0.76, 0.56),
	Color(0.95, 0.85, 0.62),
	Color(0.60, 0.90, 0.95),
	Color(0.44, 0.60, 1.00),
	Color(1.00, 0.80, 0.45),
	Color(0.80, 0.82, 0.88),
]

## Illustrative radii in scene units. Order of sizes is real, ratios are compressed.
const DISPLAY_RADII: Array[float] = [0.45, 0.92, 1.0, 0.62, 3.6, 3.0, 1.9, 1.85, 5.5, 0.27]

## Polar radius divided by equatorial radius.
const FLATTENING: Array[float] = [1.0, 1.0, 0.9966, 0.9941, 0.9351, 0.9020, 0.9771, 0.9829, 1.0, 1.0]

const PERIODS_DAYS: Array[float] = [
	87.97, 224.70, 365.25, 686.97, 4332.59, 10759.22, 30688.5, 60182.0, 0.0, 27.32,
]

## North pole right ascension and declination, J2000 (IAU Working Group on Cartographic Coordinates).
const POLE_RA_DEC_DEG: Array[Vector2] = [
	Vector2(281.01, 61.42), Vector2(272.76, 67.16), Vector2(0.0, 90.0), Vector2(317.68, 52.89),
	Vector2(268.06, 64.50), Vector2(40.59, 83.54), Vector2(257.31, -15.18), Vector2(299.36, 43.46),
	Vector2(286.13, 63.87), Vector2(269.99, 66.54),
]

## Prime meridian angle at J2000 (x) and its daily rate (y), same source.
const PRIME_MERIDIAN_DEG: Array[Vector2] = [
	Vector2(329.60, 6.1385), Vector2(160.20, -1.4814), Vector2(190.147, 360.9856235), Vector2(176.63, 350.8919823),
	Vector2(284.95, 870.5360), Vector2(38.90, 810.7939), Vector2(203.81, -501.1601), Vector2(253.18, 536.3128),
	Vector2(84.18, 14.1844), Vector2(38.32, 13.1764),
]

## Calm spin shown on screen, because real rates blur at simulated speeds.
const DISPLAY_SPIN_DEG_PER_SEC: Array[float] = [0.3, -0.5, 1.0, 1.0, 2.0, 2.0, -1.4, 1.4, 0.35, 0.0]

## Camera distance in body radii for close-ups.
const CLOSEUP_RADII: Array[float] = [4.3, 4.3, 4.3, 4.3, 4.5, 7.4, 5.0, 4.6, 5.0, 4.6]
