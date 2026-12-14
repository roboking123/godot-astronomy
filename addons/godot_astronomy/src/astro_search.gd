class_name AstroSearch
## Astronomical event search: rise/set times, moon phases, and generic ascending root-finding.
## Ported from cosinekitty/astronomy (MIT License).

const _SECONDS_PER_DAY: float = 86400.0
const _SOLAR_DAYS_PER_SIDEREAL_DAY: float = 1.00273781191135448
const _REFRACTION_NEAR_HORIZON_DEG: float = 34.0 / 60.0
const _SUN_RADIUS_AU: float = AstroTime.SUN_RADIUS_KM / AstroTime.KM_PER_AU
const _MOON_RADIUS_AU: float = AstroTime.MOON_MEAN_RADIUS_KM / AstroTime.KM_PER_AU
const _RISE_SET_STEP_DAYS: float = 0.42  # ~10 hours, Nyquist-safe for 22-hour period
const _MAX_SEARCH_ITERS: int = 20
const _MAX_ASCENT_DEPTH: int = 17
const _EVENT_TOLERANCE_SEC: float = 0.1
const _MOON_PHASE_UNCERTAINTY_DAYS: float = 1.5

enum Direction { RISE = 1, SET = -1 }
enum Body { SUN, MOON, MERCURY, VENUS, MARS, JUPITER, SATURN, URANUS, NEPTUNE }

const _BODY_TO_PLANET: Dictionary = {
	Body.MERCURY: AstroPlanets.Planet.MERCURY,
	Body.VENUS: AstroPlanets.Planet.VENUS,
	Body.MARS: AstroPlanets.Planet.MARS,
	Body.JUPITER: AstroPlanets.Planet.JUPITER,
	Body.SATURN: AstroPlanets.Planet.SATURN,
	Body.URANUS: AstroPlanets.Planet.URANUS,
	Body.NEPTUNE: AstroPlanets.Planet.NEPTUNE,
}

# Maximum [dRA/dt, dDec/dt] in deg/day for branch pruning in _find_ascent().
const _MAX_BODY_DERIVS: Dictionary = {
	Body.MOON: Vector2(4.5, 8.2),
	Body.SUN: Vector2(0.8, 0.5),
	Body.MERCURY: Vector2(-1.6, 1.0),
	Body.VENUS: Vector2(-0.8, 0.6),
	Body.MARS: Vector2(-0.5, 0.4),
}
const _OUTER_PLANET_DERIV := Vector2(-0.2, 0.2)


#region Root-Finding
## Generic ascending root search combining quadratic interpolation with bisection fallback.
## func_callback takes (AstroTime.Moment) -> float; returns AstroTime.Moment or null.
static func search(
	func_callback: Callable,
	t1: AstroTime.Moment, t2: AstroTime.Moment,
	dt_tolerance_seconds: float,
) -> Variant:
	var dt_days: float = absf(dt_tolerance_seconds / _SECONDS_PER_DAY)
	var f1: float = func_callback.call(t1)
	var f2: float = func_callback.call(t2)

	for _iter: int in _MAX_SEARCH_ITERS:
		var dt: float = (t2.ut - t1.ut) / 2.0
		var tmid: AstroTime.Moment = AstroTime.time_from_days(t1.ut + dt)
		if absf(dt) < dt_days:
			return tmid

		var fmid: float = func_callback.call(tmid)
		var quad_step: Dictionary = _try_quadratic_step(
			func_callback, t1, t2, tmid, dt, dt_days, f1, fmid, f2
		)
		if quad_step.has("root"):
			return quad_step["root"]
		if quad_step.has("bracket"):
			var bracket: Array = quad_step["bracket"]
			t1 = bracket[0]
			t2 = bracket[1]
			f1 = bracket[2]
			f2 = bracket[3]
			continue

		if f1 < 0.0 and fmid >= 0.0:
			t2 = tmid
			f2 = fmid
		elif fmid < 0.0 and f2 >= 0.0:
			t1 = tmid
			f1 = fmid
		else:
			return null

	return null


## Attempt one quadratic interpolation narrowing step; returns {"root": ...}, {"bracket": [...]}, or {}.
static func _try_quadratic_step(
	func_callback: Callable,
	t1: AstroTime.Moment, t2: AstroTime.Moment, tmid: AstroTime.Moment,
	dt: float, dt_days: float,
	f1: float, fmid: float, f2: float,
) -> Dictionary:
	var q_result: Variant = _quad_interp(tmid.ut, t2.ut - tmid.ut, f1, fmid, f2)
	if q_result == null:
		return {}

	var q_ut: float = q_result[0]
	var q_df_dt: float = q_result[1]
	if q_df_dt == 0.0:
		return {}

	var tq: AstroTime.Moment = AstroTime.time_from_days(q_ut)
	var fq: float = func_callback.call(tq)
	var dt_guess: float = absf(fq / q_df_dt)
	if dt_guess < dt_days:
		return {"root": tq}

	dt_guess *= 1.2
	if dt_guess >= dt / 10.0:
		return {}

	var tleft: AstroTime.Moment = AstroTime.time_from_days(tq.ut - dt_guess)
	var tright: AstroTime.Moment = AstroTime.time_from_days(tq.ut + dt_guess)
	var left_inside: bool = (tleft.ut - t1.ut) * (tleft.ut - t2.ut) < 0.0
	var right_inside: bool = (tright.ut - t1.ut) * (tright.ut - t2.ut) < 0.0
	if not left_inside or not right_inside:
		return {}

	var fleft: float = func_callback.call(tleft)
	var fright: float = func_callback.call(tright)
	if fleft < 0.0 and fright >= 0.0:
		return {"bracket": [tleft, tright, fleft, fright]}
	return {}


## Quadratic interpolation helper returning [root_ut, derivative] or null.
static func _quad_interp(
	tm: float, dt: float,
	fa: float, fm: float, fb: float,
) -> Variant:
	var q_coeff: float = (fb + fa) / 2.0 - fm
	var r_coeff: float = (fb - fa) / 2.0
	var s_coeff: float = fm

	if absf(q_coeff) < 1.0e-20:
		if absf(r_coeff) < 1.0e-20:
			return null
		var linear_x: float = -s_coeff / r_coeff
		if linear_x < -1.0 or linear_x > 1.0:
			return null
		return [tm + linear_x * dt, r_coeff / dt]

	var u: float = r_coeff / (2.0 * q_coeff)
	var disc: float = u * u - s_coeff / q_coeff
	if disc < 0.0:
		return null
	var ru: float = sqrt(disc)
	var x1: float = -u + ru
	var x2: float = -u - ru
	var x1_valid: bool = -1.0 <= x1 and x1 <= 1.0
	var x2_valid: bool = -1.0 <= x2 and x2 <= 1.0

	var root_x: float
	if x1_valid and x2_valid:
		root_x = x1 if absf(x1) <= absf(x2) else x2
	elif x1_valid:
		root_x = x1
	elif x2_valid:
		root_x = x2
	else:
		return null

	var t: float = tm + root_x * dt
	var df_dt: float = (2.0 * q_coeff * root_x + r_coeff) / dt
	return [t, df_dt]
#endregion


#region Moon Phase Search
## Search for the moment when the Moon reaches target_lon (0=new, 90=Q1, 180=full, 270=Q3).
## Returns AstroTime.Moment or null if outside limit_days.
static func search_moon_phase(
	target_lon: float,
	start_time: AstroTime.Moment,
	limit_days: float,
) -> Variant:
	var ya: float = _moon_offset(target_lon, start_time)
	var dt1: float
	var dt2: float

	if limit_days < 0.0:
		if ya < 0.0:
			ya += 360.0
		var est_dt: float = -(AstroTime.MEAN_SYNODIC_MONTH * ya) / 360.0
		dt2 = est_dt + _MOON_PHASE_UNCERTAINTY_DAYS
		if dt2 < limit_days:
			return null
		dt1 = maxf(limit_days, est_dt - _MOON_PHASE_UNCERTAINTY_DAYS)
	else:
		if ya > 0.0:
			ya -= 360.0
		var est_dt: float = -(AstroTime.MEAN_SYNODIC_MONTH * ya) / 360.0
		dt1 = est_dt - _MOON_PHASE_UNCERTAINTY_DAYS
		if dt1 > limit_days:
			return null
		dt2 = minf(limit_days, est_dt + _MOON_PHASE_UNCERTAINTY_DAYS)

	var t1: AstroTime.Moment = AstroTime.time_from_days(start_time.ut + dt1)
	var t2: AstroTime.Moment = AstroTime.time_from_days(start_time.ut + dt2)
	return search(_moon_offset_callable(target_lon), t1, t2, _EVENT_TOLERANCE_SEC)


## Moon ecliptic longitude offset from target_lon in (-180, +180].
static func _moon_offset(target_lon: float, time: AstroTime.Moment) -> float:
	var phase: float = AstroEngine.moon_phase(
		AstroSun.sun_position(time),
		AstroMoonMeeus.geo_moon(time).j2000,
		time,
	)
	return AstroTime.longitude_offset(phase - target_lon)


static func _moon_offset_callable(target_lon: float) -> Callable:
	return func(time: AstroTime.Moment) -> float:
		return _moon_offset(target_lon, time)
#endregion


#region Rise/Set Search
## Search for the next rise or set of a celestial body within limit_days.
## Returns AstroTime.Moment or null.
static func search_rise_set(
	body: Body, direction: Direction,
	lat: float, lon: float, height: float,
	start_time: AstroTime.Moment, limit_days: float,
) -> Variant:
	var body_radius_au: float = 0.0
	if body == Body.SUN:
		body_radius_au = _SUN_RADIUS_AU
	elif body == Body.MOON:
		body_radius_au = _MOON_RADIUS_AU

	var atmos: float = _atmosphere_density(height)
	var altitude: float = -(_REFRACTION_NEAR_HORIZON_DEG * atmos)

	return _search_altitude(
		body, direction, lat, lon, height,
		start_time, limit_days, body_radius_au, altitude,
	)


## U.S. Standard Atmosphere density relative to sea level for elevation-adjusted refraction.
static func _atmosphere_density(elevation_meters: float) -> float:
	var p0: float = 101325.0
	var t0: float = 288.15
	var t1: float = 216.65
	var pressure: float
	var temperature: float

	if elevation_meters <= 11000.0:
		temperature = t0 - 0.0065 * elevation_meters
		pressure = p0 * pow(t0 / temperature, -5.25577)
	elif elevation_meters <= 20000.0:
		temperature = t1
		pressure = 22632.0 * exp(-0.00015768832 * (elevation_meters - 11000.0))
	else:
		temperature = t1 + 0.001 * (elevation_meters - 20000.0)
		pressure = 5474.87 * pow(t1 / temperature, 34.16319)

	return (pressure / temperature) / (p0 / t0)


## Maximum altitude slope in deg/day for branch pruning in _find_ascent().
static func _max_altitude_slope(body: Body, latitude: float) -> float:
	var deriv: Vector2 = _MAX_BODY_DERIVS.get(body, _OUTER_PLANET_DERIV)
	var latrad: float = deg_to_rad(latitude)
	var ra_term: float = ((360.0 / _SOLAR_DAYS_PER_SIDEREAL_DAY) - deriv.x) * cos(latrad)
	var dec_term: float = deriv.y * sin(latrad)
	return absf(ra_term) + absf(dec_term)


## Signed altitude difference for rise/set root-finding (positive when past target).
static func _altdiff(
	body: Body, direction: Direction,
	lat: float, lon: float, height: float,
	body_radius_au: float, target_altitude: float,
	time: AstroTime.Moment,
) -> float:
	var geo_pos: Vector3
	match body:
		Body.SUN:
			geo_pos = AstroSun.sun_position(time)
		Body.MOON:
			geo_pos = AstroMoonMeeus.geo_moon(time).j2000
		_:
			geo_pos = AstroPlanets.geo_position(_BODY_TO_PLANET[body] as AstroPlanets.Planet, time)

	var dist: float = geo_pos.length()
	var observer: Vector3 = AstroCoords.geo_pos(time, lat, lon, height)
	var ofdate: Vector3 = AstroCoords.j2000_to_ofdate(geo_pos - observer, time)
	var rd: AstroCoords.RaDec = AstroCoords.vector2radec(ofdate)
	var hor: AstroCoords.HorizonCoord = AstroCoords.horizon(time, lat, lon, rd.ra, rd.dec)

	var altitude: float = hor.altitude
	if body_radius_au > 0.0 and dist > 0.0:
		altitude += rad_to_deg(asin(minf(body_radius_au / dist, 1.0)))

	return float(direction) * (altitude - target_altitude)


## Recursively locate an ascending zero-crossing bracket [t1, t2, a1, a2] or null.
static func _find_ascent(
	depth: int,
	body: Body, direction: Direction,
	lat: float, lon: float, height: float,
	body_radius_au: float, target_altitude: float, max_deriv: float,
	t1: AstroTime.Moment, t2: AstroTime.Moment,
	a1: float, a2: float,
) -> Variant:
	if a1 < 0.0 and a2 >= 0.0:
		return [t1, t2, a1, a2]
	if a1 >= 0.0 and a2 < 0.0:
		return null
	if depth > _MAX_ASCENT_DEPTH:
		return null

	var dt: float = t2.ut - t1.ut
	if dt * _SECONDS_PER_DAY < 1.0:
		return null
	if minf(absf(a1), absf(a2)) > max_deriv * (dt / 2.0):
		return null

	var tmid: AstroTime.Moment = AstroTime.time_from_days((t1.ut + t2.ut) / 2.0)
	var amid: float = _altdiff(body, direction, lat, lon, height, body_radius_au, target_altitude, tmid)

	var left: Variant = _find_ascent(
		depth + 1, body, direction, lat, lon, height,
		body_radius_au, target_altitude, max_deriv,
		t1, tmid, a1, amid,
	)
	if left != null:
		return left
	return _find_ascent(
		depth + 1, body, direction, lat, lon, height,
		body_radius_au, target_altitude, max_deriv,
		tmid, t2, amid, a2,
	)


## Scan in Nyquist-safe steps to bracket an altitude crossing, then refine via search().
static func _search_altitude(
	body: Body, direction: Direction,
	lat: float, lon: float, height: float,
	start_time: AstroTime.Moment, limit_days: float,
	body_radius_au: float, target_altitude: float,
) -> Variant:
	var max_deriv: float = _max_altitude_slope(body, lat)
	var backward: bool = limit_days < 0.0
	var limit_ut: float = start_time.ut + limit_days

	var t1: AstroTime.Moment = start_time
	var t2: AstroTime.Moment = start_time
	var a1: float = _altdiff(body, direction, lat, lon, height, body_radius_au, target_altitude, t1)
	var a2: float = a1

	var max_steps: int = ceili(absf(limit_days) / _RISE_SET_STEP_DAYS) + 2
	for _step: int in max_steps:
		if backward:
			t1 = AstroTime.time_from_days(t2.ut - _RISE_SET_STEP_DAYS)
			a1 = _altdiff(body, direction, lat, lon, height, body_radius_au, target_altitude, t1)
		else:
			t2 = AstroTime.time_from_days(t1.ut + _RISE_SET_STEP_DAYS)
			a2 = _altdiff(body, direction, lat, lon, height, body_radius_au, target_altitude, t2)

		var ascent: Variant = _find_ascent(
			0, body, direction, lat, lon, height,
			body_radius_au, target_altitude, max_deriv,
			t1, t2, a1, a2,
		)
		if ascent != null:
			var callback: Callable = func(time: AstroTime.Moment) -> float:
				return _altdiff(body, direction, lat, lon, height, body_radius_au, target_altitude, time)
			var result: Variant = search(callback, ascent[0], ascent[1], _EVENT_TOLERANCE_SEC)
			if result == null:
				return null
			if (backward and result.ut < limit_ut) or (not backward and result.ut > limit_ut):
				return null
			return result

		if backward:
			if t1.ut < limit_ut:
				return null
			t2 = t1
			a2 = a1
		else:
			if t2.ut > limit_ut:
				return null
			t1 = t2
			a1 = a2
	return null
#endregion
