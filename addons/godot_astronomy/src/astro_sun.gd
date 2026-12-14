class_name AstroSun
## Sun position using the VSOP87 Earth model.
## Ported from cosinekitty/astronomy (MIT License).

#region VSOP87 Earth Series
# Each entry = [amplitude, phase, frequency]

## Ecliptic longitude L0 (28 terms)
const _VSOP_LON_0: Array = [
	[1.75347045673, 0.00000000000, 0.00000000000],
	[0.03341656453, 4.66925680415, 6283.07584999140],
	[0.00034894275, 4.62610242189, 12566.15169998280],
	[0.00003417572, 2.82886579754, 3.52311834900],
	[0.00003497056, 2.74411783405, 5753.38488489680],
	[0.00003135899, 3.62767041756, 77713.77146812050],
	[0.00002676218, 4.41808345438, 7860.41939243920],
	[0.00002342691, 6.13516214446, 3930.20969621960],
	[0.00001273165, 2.03709657878, 529.69096509460],
	[0.00001324294, 0.74246341673, 11506.76976979360],
	[0.00000901854, 2.04505446477, 26.29831979980],
	[0.00001199167, 1.10962946234, 1577.34354244780],
	[0.00000857223, 3.50849152283, 398.14900340820],
	[0.00000779786, 1.17882681962, 5223.69391980220],
	[0.00000990250, 5.23268072088, 5884.92684658320],
	[0.00000753141, 2.53339052847, 5507.55323866740],
	[0.00000505267, 4.58292599973, 18849.22754997420],
	[0.00000492392, 4.20505711826, 775.52261132400],
	[0.00000356672, 2.91954114478, 0.06731030280],
	[0.00000284125, 1.89869240932, 796.29800681640],
	[0.00000242879, 0.34481445893, 5486.77784317500],
	[0.00000317087, 5.84901948512, 11790.62908865880],
	[0.00000271112, 0.31486255375, 10977.07880469900],
	[0.00000206217, 4.80646631478, 2544.31441988340],
	[0.00000205478, 1.86953770281, 5573.14280143310],
	[0.00000202318, 2.45767790232, 6069.77675455340],
	[0.00000126225, 1.08295459501, 20.77539549240],
	[0.00000155516, 0.83306084617, 213.29909543800],
]

## Ecliptic longitude L1 (3 terms)
const _VSOP_LON_1: Array = [
	[6283.07584999140, 0.00000000000, 0.00000000000],
	[0.00206058863, 2.67823455808, 6283.07584999140],
	[0.00004303419, 2.63512233481, 12566.15169998280],
]

## Ecliptic longitude L2 (1 term)
const _VSOP_LON_2: Array = [
	[0.00008721859, 1.07253635559, 6283.07584999140],
]

## Ecliptic latitude B1 (2 terms; B0 has no terms)
const _VSOP_LAT_1: Array = [
	[0.00227777722, 3.41376620530, 6283.07584999140],
	[0.00003805678, 3.37063423795, 12566.15169998280],
]

## Radius vector R0 (14 terms)
const _VSOP_RAD_0: Array = [
	[1.00013988784, 0.00000000000, 0.00000000000],
	[0.01670699632, 3.09846350258, 6283.07584999140],
	[0.00013956024, 3.05524609456, 12566.15169998280],
	[0.00003083720, 5.19846674381, 77713.77146812050],
	[0.00001628463, 1.17387558054, 5753.38488489680],
	[0.00001575572, 2.84685214877, 7860.41939243920],
	[0.00000924799, 5.45292236722, 11506.76976979360],
	[0.00000542439, 4.56409151453, 3930.20969621960],
	[0.00000472110, 3.66100022149, 5884.92684658320],
	[0.00000085831, 1.27079125277, 161000.68573767410],
	[0.00000057056, 2.01374292245, 83996.84731811189],
	[0.00000055736, 5.24159799170, 71430.69561812909],
	[0.00000174844, 3.01193636733, 18849.22754997420],
	[0.00000243181, 4.27349530790, 11790.62908865880],
]

## Radius vector R1 (2 terms)
const _VSOP_RAD_1: Array = [
	[0.00103018607, 1.10748968172, 6283.07584999140],
	[0.00001721238, 1.06442300386, 12566.15169998280],
]

## Radius vector R2 (1 term)
const _VSOP_RAD_2: Array = [
	[0.00004359385, 5.78455133808, 6283.07584999140],
]
#endregion

const _DAYS_PER_MILLENNIUM: float = 365250.0
const _LIGHT_TIME_MAX_ITERS: int = 10
const _LIGHT_TIME_TOLERANCE_DAYS: float = 1.0e-9  # ~86 microseconds


## Evaluate a single VSOP series: sum of A * cos(P + t * F).
static func _vsop_formula(series: Array, t: float) -> float:
	var result: float = 0.0
	for term: Array in series:
		result += term[0] * cos(term[1] + t * term[2])
	return result


## Convert VSOP spherical coordinates (radians, AU) to Cartesian ecliptic Vector3.
static func _vsop_sphere_to_rect(lon: float, lat: float, radius: float) -> Vector3:
	var r_coslat: float = radius * cos(lat)
	return Vector3(
		r_coslat * cos(lon),
		r_coslat * sin(lon),
		radius * sin(lat),
	)


## Rotate from VSOP ecliptic frame to J2000 equatorial frame.
static func _vsop_rotate(ecl: Vector3) -> Vector3:
	return Vector3(
		ecl.x + 0.000000440360 * ecl.y - 0.000000190919 * ecl.z,
		-0.000000479966 * ecl.x + 0.917482137087 * ecl.y - 0.397776982902 * ecl.z,
		0.397776982902 * ecl.y + 0.917482137087 * ecl.z,
	)


## Heliocentric Earth position in J2000 equatorial AU (without light-time correction).
static func calc_earth(time: AstroTime.Moment) -> Vector3:
	var t: float = time.tt / _DAYS_PER_MILLENNIUM

	var lon: float = _vsop_formula(_VSOP_LON_0, t)
	lon += _vsop_formula(_VSOP_LON_1, t) * t
	lon += _vsop_formula(_VSOP_LON_2, t) * t * t
	lon = fmod(lon, TAU)

	var lat: float = _vsop_formula(_VSOP_LAT_1, t) * t

	var rad: float = _vsop_formula(_VSOP_RAD_0, t)
	rad += _vsop_formula(_VSOP_RAD_1, t) * t
	rad += _vsop_formula(_VSOP_RAD_2, t) * t * t

	var ecl: Vector3 = _vsop_sphere_to_rect(lon, lat, rad)
	return _vsop_rotate(ecl)


## Geocentric Sun position in J2000 equatorial AU with iterative light-time correction.
static func sun_position(time: AstroTime.Moment) -> Vector3:
	var ltime: AstroTime.Moment = time
	var pos: Vector3 = Vector3.ZERO
	for _iter: int in _LIGHT_TIME_MAX_ITERS:
		pos = -calc_earth(ltime)
		var dist: float = pos.length()
		var next_time: AstroTime.Moment = AstroTime.time_from_days(time.ut - dist / AstroTime.C_AUDAY)
		if absf(next_time.tt - ltime.tt) < _LIGHT_TIME_TOLERANCE_DAYS:
			break
		ltime = next_time
	return pos


## Heliocentric Earth-Sun distance in AU without light-time correction.
static func helio_distance(time: AstroTime.Moment) -> float:
	return calc_earth(time).length()
