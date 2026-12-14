class_name CelestialState
## Read-only sky snapshot produced by CelestialBody for consumption by lighting and sky systems.
extends RefCounted


#region Sun
var sun_direction: Vector3  ## Unit vector toward the Sun (Y-up world space)
var sun_azimuth: float  ## Degrees, N=0 E=90
var sun_altitude: float  ## Degrees, negative below horizon
var sun_distance_au: float  ## Earth-Sun distance (AU)
var sun_energy: float  ## Suggested 0..1 light intensity derived from altitude
#endregion

#region Moon
var moon_direction: Vector3  ## Unit vector toward the Moon (Y-up world space)
var moon_azimuth: float  ## Degrees, N=0 E=90
var moon_altitude: float  ## Degrees
var moon_distance_km: float  ## Earth-Moon distance (km)
var moon_phase_deg: float  ## 0=new, 90=first quarter, 180=full, 270=third quarter
var moon_phase_name: String  ## Human-readable moon phase name
var moon_illumination: float  ## 0..1 illuminated fraction of visible disk
var moon_diameter_deg: float  ## Apparent angular diameter (degrees)
#endregion

#region Sky Condition
var is_day: bool  ## Sun altitude > 0
var is_civil_twilight: bool  ## Sun between 0 and -6 deg
var is_nautical_twilight: bool  ## Sun between -6 and -12 deg
var is_astronomical_twilight: bool  ## Sun between -12 and -18 deg
var is_night: bool  ## Sun altitude <= -18 deg
var sky_darkness: float  ## 0 (day) to 1 (full night)
#endregion

#region Time & Planets
var sidereal_time: float  ## GAST (hours)
var julian_day: float  ## Julian Day (UT)
var planet_directions: Dictionary = {}  ## { "Mercury": Vector3, ... }
var planet_altitudes: Dictionary = {}  ## { "Mercury": float, ... }
#endregion


## Convert azimuth and altitude (degrees) to Y-up, -Z north, +X east unit direction vector.
static func az_alt_to_direction(az_deg: float, alt_deg: float) -> Vector3:
	var az_rad: float = deg_to_rad(az_deg)
	var alt_rad: float = deg_to_rad(alt_deg)
	var cos_alt: float = cos(alt_rad)
	return Vector3(
		cos_alt * sin(az_rad),
		sin(alt_rad),
		-cos_alt * cos(az_rad),
	).normalized()


## Map Sun altitude (degrees) to a smooth 0..1 light energy curve from -18 deg to +10 deg.
static func altitude_to_energy(alt_deg: float) -> float:
	if alt_deg >= 10.0:
		return 1.0
	if alt_deg <= -18.0:
		return 0.0
	return clampf((alt_deg + 18.0) / 28.0, 0.0, 1.0)


## Map Sun altitude (degrees) to a 0..1 darkness factor across twilight (0 deg to -18 deg).
static func altitude_to_darkness(alt_deg: float) -> float:
	if alt_deg >= 0.0:
		return 0.0
	if alt_deg <= -18.0:
		return 1.0
	return clampf(-alt_deg / 18.0, 0.0, 1.0)


## Map Moon phase angle (0..360 deg) to its standard English phase name.
static func phase_name(phase_deg: float) -> String:
	if phase_deg < 11.25:
		return "New Moon"
	if phase_deg < 78.75:
		return "Waxing Crescent"
	if phase_deg < 101.25:
		return "First Quarter"
	if phase_deg < 168.75:
		return "Waxing Gibbous"
	if phase_deg < 191.25:
		return "Full Moon"
	if phase_deg < 258.75:
		return "Waning Gibbous"
	if phase_deg < 281.25:
		return "Third Quarter"
	if phase_deg < 348.75:
		return "Waning Crescent"
	return "New Moon"


## Map Moon phase angle (degrees) to illuminated disk fraction in [0, 1].
static func phase_to_illumination(phase_deg: float) -> float:
	return (1.0 - cos(deg_to_rad(phase_deg))) / 2.0
