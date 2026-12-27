extends RefCounted
## Turns the add-on's J2000 positions into scene positions.
##
## Scene axes: +X = March equinox, +Y = ecliptic north, distances from the Sun.

const Catalog := preload("res://demo/solar_system/body_catalog.gd")

const OBLIQUITY_J2000_DEG: float = 23.4392911
## Scene units per square root of an AU. The root keeps all eight orbits in one view.
const ORBIT_SCALE: float = 24.0
const MOON_DISPLAY_DISTANCE: float = 4.2
const MOON_MEAN_DISTANCE_AU: float = 0.00257
const PLANET_ORBIT_SAMPLES: int = 180
const MOON_ORBIT_SAMPLES: int = 60

var time: AstroTime.Moment
var helio_j2000_au: Array[Vector3] = []
var moon_geo: AstroMoon.GeoMoonResult
var sun_geo_j2000_au: Vector3


func _init() -> void:
	helio_j2000_au.resize(Catalog.PLANET_COUNT)


func update(moment: AstroTime.Moment) -> void:
	time = moment
	sun_geo_j2000_au = AstroSun.sun_position(moment)
	for planet: int in Catalog.PLANET_COUNT:
		helio_j2000_au[planet] = _helio_position(planet, moment)
	moon_geo = AstroMoonMeeus.geo_moon(moment)


func scene_position(body: int) -> Vector3:
	if body == Catalog.Body.SUN:
		return Vector3.ZERO
	if body == Catalog.Body.MOON:
		return scene_position(Catalog.Body.EARTH) + _moon_scene_offset(moon_geo.j2000)
	return compress_distance(j2000_to_scene(helio_j2000_au[body]))


## Position along the orbit in turns, matching the values stored in orbit samples.
func orbit_turns(body: int) -> float:
	if body == Catalog.Body.MOON:
		return _turns(j2000_to_scene(moon_geo.j2000))
	return _turns(j2000_to_scene(helio_j2000_au[body]))


## One full orbit as scene points. The Moon's orbit is relative to Earth.
static func sample_orbit(body: int, start_ut: float) -> PackedVector3Array:
	var is_moon: bool = body == Catalog.Body.MOON
	var samples: int = MOON_ORBIT_SAMPLES if is_moon else PLANET_ORBIT_SAMPLES
	var points := PackedVector3Array()
	points.resize(samples)
	for i: int in samples:
		var moment: AstroTime.Moment = AstroTime.time_from_days(
			start_ut + Catalog.PERIODS_DAYS[body] * float(i) / float(samples))
		if is_moon:
			points[i] = _moon_scene_offset(AstroMoonMeeus.geo_moon(moment).j2000)
		else:
			points[i] = compress_distance(j2000_to_scene(_helio_position(body, moment)))
	return points


## Rotation that places the pole and prime meridian of a globe mesh (+Y pole, +Z prime meridian).
static func body_orientation(body: int, ut: float) -> Basis:
	var pole_deg: Vector2 = Catalog.POLE_RA_DEC_DEG[body]
	var pole: Vector3 = j2000_to_scene(_direction(pole_deg.x, pole_deg.y))
	var node: Vector3 = j2000_to_scene(_direction(pole_deg.x + 90.0, 0.0))
	var meridian: Vector2 = Catalog.PRIME_MERIDIAN_DEG[body]
	var angle_rad: float = deg_to_rad(fposmod(meridian.x + meridian.y * ut, 360.0))
	var prime: Vector3 = node.rotated(pole, angle_rad)
	return Basis(pole.cross(prime), pole, prime).orthonormalized()


static func j2000_to_scene(j2000: Vector3) -> Vector3:
	var ecliptic: Vector3 = j2000.rotated(Vector3.RIGHT, -deg_to_rad(OBLIQUITY_J2000_DEG))
	return Vector3(ecliptic.x, ecliptic.z, -ecliptic.y)


static func compress_distance(position_au: Vector3) -> Vector3:
	return position_au.normalized() * sqrt(position_au.length()) * ORBIT_SCALE


static func _helio_position(planet: int, moment: AstroTime.Moment) -> Vector3:
	if planet == Catalog.Body.EARTH:
		return -AstroSun.sun_position(moment)
	return AstroPlanets.helio_position(planet as AstroPlanets.Planet, moment)


static func _moon_scene_offset(geo_j2000: Vector3) -> Vector3:
	return j2000_to_scene(geo_j2000) * MOON_DISPLAY_DISTANCE / MOON_MEAN_DISTANCE_AU


static func _turns(scene_vector: Vector3) -> float:
	return fposmod(atan2(-scene_vector.z, scene_vector.x) / TAU, 1.0)


static func _direction(ra_deg: float, dec_deg: float) -> Vector3:
	var ra_rad: float = deg_to_rad(ra_deg)
	var dec_rad: float = deg_to_rad(dec_deg)
	return Vector3(cos(dec_rad) * cos(ra_rad), cos(dec_rad) * sin(ra_rad), sin(dec_rad))
