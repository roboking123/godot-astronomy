class_name AstroTime
## Time system: Julian Day, Delta T, and astronomical constants.
## Ported from cosinekitty/astronomy (MIT License).


## Shared astronomical time object passed across all calculation functions.
## Nutation, sidereal time, and rotation matrices are lazily cached on first access.
## Create a new Moment via make_time() or time_from_days() when time changes.
class Moment extends RefCounted:
	var ut: float  ## J2000 UT days
	var tt: float  ## Terrestrial Time (TT)
	var psi: float  ## Longitude nutation (lazy cache, arcseconds)
	var eps: float  ## Obliquity nutation (lazy cache, arcseconds)
	var st: float  ## Sidereal time (lazy cache, hours)
	var _prec_from_2000: Array[float] = []
	var _prec_into_2000: Array[float] = []
	var _nut_from_2000: Array[float] = []
	var _nut_into_2000: Array[float] = []


#region Constants
const DEG2RAD: float = 0.017453292519943296
const RAD2DEG: float = 57.295779513082321
const HOUR2RAD: float = 0.2617993877991494365
const RAD2HOUR: float = 3.819718634205488

const KM_PER_AU: float = 1.4959787069098932e+8
const SUN_RADIUS_KM: float = 695700.0
const EARTH_EQUATORIAL_RADIUS_KM: float = 6378.1366
const EARTH_FLATTENING: float = 0.996647180302104
const MOON_MEAN_RADIUS_KM: float = 1737.4

## Earth equatorial radius in AU.
const EARTH_EQUATORIAL_RADIUS_AU: float = EARTH_EQUATORIAL_RADIUS_KM / KM_PER_AU

## Arcseconds in a full circle.
const ASEC360: float = 1296000.0
## Arcseconds to radians.
const ASEC2RAD: float = 4.848136811095359935899141e-6
## Arcseconds per radian (= 3600 * 180 / pi).
const ARC: float = 206264.80624709636
## Speed of light in AU/day for light-time correction.
const C_AUDAY: float = 173.1446326846693
## Mean synodic month in days.
const MEAN_SYNODIC_MONTH: float = 29.530588
## Tropical year in days.
const DAYS_PER_TROPICAL_YEAR: float = 365.24217

## Moon axis inclination in radians.
const MOON_AXIS_INCLINATION_RADIANS: float = DEG2RAD * 1.543
#endregion


## Create a Moment from UTC calendar date and time.
static func make_time(
	year: int, month: int, day: int,
	hour: int, minute: int, sec: float,
) -> Moment:
	var t := Moment.new()
	t.ut = _julian_day(year, month, day, hour, minute, sec)
	t.tt = _terrestrial_time(t.ut)
	t.psi = NAN
	t.eps = NAN
	t.st = NAN
	return t


## Create a Moment directly from J2000 UT days.
static func time_from_days(p_ut: float) -> Moment:
	var t := Moment.new()
	t.ut = p_ut
	t.tt = _terrestrial_time(p_ut)
	t.psi = NAN
	t.eps = NAN
	t.st = NAN
	return t


## Days relative to J2000 (2000-01-01 12:00 UTC) via Fliegel & Van Flandern (1968).
static func _julian_day(
	year: int, month: int, day: int,
	hour: int, minute: int, sec: float,
) -> float:
	@warning_ignore("integer_division")
	var f: int = (14 - month) / 12

	# Integer arithmetic with intentional truncation avoids floating-point drift on ancient dates.
	@warning_ignore("integer_division")
	var y2000: int = (
		(day - 365972956)
		+ (1461 * (year + 1000000 - f)) / 4
		+ (367 * (month - 2 + 12 * f)) / 12
		- (3 * ((year + 1000100 - f) / 100)) / 4
	)
	return (y2000 - 0.5) + (hour / 24.0) + (minute / 1440.0) + (sec / 86400.0)


## Convert UT to Terrestrial Time (TT = ut + Delta_T / 86400).
static func _terrestrial_time(ut: float) -> float:
	return ut + _delta_t(ut) / 86400.0


## Evaluate polynomial c[0] + c[1]*u + c[2]*u^2 + ... using Horner's method.
static func _eval_poly(u: float, coeffs: PackedFloat64Array) -> float:
	var acc: float = 0.0
	for i: int in range(coeffs.size() - 1, -1, -1):
		acc = acc * u + coeffs[i]
	return acc


## Espenak & Meeus piecewise Delta T polynomial (seconds), covering -500 to ~2150 CE.
static func _delta_t(ut: float) -> float:
	var y: float = 2000.0 + ((ut - 14.0) / DAYS_PER_TROPICAL_YEAR)

	if y < -500.0:
		var u: float = (y - 1820.0) / 100.0
		return -20.0 + (32.0 * u * u)
	if y < 500.0:
		return _eval_poly(y / 100.0, PackedFloat64Array([
			10583.6, -1014.41, 33.78311, -5.952053,
			-0.1798452, 0.022174192, 0.0090316521,
		]))
	if y < 1600.0:
		return _eval_poly((y - 1000.0) / 100.0, PackedFloat64Array([
			1574.2, -556.01, 71.23472, 0.319781,
			-0.8503463, -0.005050998, 0.0083572073,
		]))
	if y < 1700.0:
		return _eval_poly(y - 1600.0, PackedFloat64Array([
			120.0, -0.9808, -0.01532, 1.0 / 7129.0,
		]))
	if y < 1800.0:
		return _eval_poly(y - 1700.0, PackedFloat64Array([
			8.83, 0.1603, -0.0059285, 0.00013336, -1.0 / 1174000.0,
		]))
	if y < 1860.0:
		return _eval_poly(y - 1800.0, PackedFloat64Array([
			13.72, -0.332447, 0.0068612, 0.0041116,
			-0.00037436, 0.0000121272, -0.0000001699, 0.000000000875,
		]))
	if y < 1900.0:
		return _eval_poly(y - 1860.0, PackedFloat64Array([
			7.62, 0.5737, -0.251754, 0.01680668, -0.0004473624, 1.0 / 233174.0,
		]))
	if y < 1920.0:
		return _eval_poly(y - 1900.0, PackedFloat64Array([
			-2.79, 1.494119, -0.0598939, 0.0061966, -0.000197,
		]))
	if y < 1941.0:
		return _eval_poly(y - 1920.0, PackedFloat64Array([
			21.20, 0.84493, -0.076100, 0.0020936,
		]))
	if y < 1961.0:
		return _eval_poly(y - 1950.0, PackedFloat64Array([
			29.07, 0.407, -1.0 / 233.0, 1.0 / 2547.0,
		]))
	if y < 1986.0:
		return _eval_poly(y - 1975.0, PackedFloat64Array([
			45.45, 1.067, -1.0 / 260.0, -1.0 / 718.0,
		]))
	if y < 2005.0:
		return _eval_poly(y - 2000.0, PackedFloat64Array([
			63.86, 0.3345, -0.060374, 0.0017275, 0.000651814, 0.00002373599,
		]))
	if y < 2050.0:
		var u: float = y - 2000.0
		return 62.92 + 0.32217 * u + 0.005589 * u * u
	if y < 2150.0:
		var u: float = (y - 1820.0) / 100.0
		return -20.0 + 32.0 * u * u - 0.5628 * (2150.0 - y)

	var u_extrap: float = (y - 1820.0) / 100.0
	return -20.0 + (32.0 * u_extrap * u_extrap)


## Return fractional part: x - floor(x).
static func frac(x: float) -> float:
	return x - floor(x)


## Normalize angle to [0, 360).
static func normalize_longitude(lon: float) -> float:
	var result: float = fmod(lon, 360.0)
	if result < 0.0:
		result += 360.0
	return result


## Normalize angle offset to (-180, +180] in O(1) time.
static func longitude_offset(diff: float) -> float:
	var offset: float = fmod(diff, 360.0)
	if offset <= -180.0:
		offset += 360.0
	elif offset > 180.0:
		offset -= 360.0
	return offset
