@tool
extends WorldEnvironment
## Feeds the sky shader from a CelestialState.

const Ephemeris := preload("res://demo/solar_system/solar_ephemeris.gd")

const PLANET_NAMES: Array[String] = ["Mercury", "Venus", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune"]
const PLANET_COLORS: Array[Color] = [
	Color(0.90, 0.82, 0.74), Color(1.00, 0.96, 0.86), Color(1.00, 0.56, 0.36), Color(1.00, 0.92, 0.78),
	Color(0.98, 0.88, 0.62), Color(0.62, 0.88, 0.94), Color(0.52, 0.66, 1.00),
]
## Peak brightness on screen; follows the order of the real magnitudes.
const PLANET_BRIGHTNESS: Array[float] = [1.6, 7.0, 3.0, 5.0, 2.4, 0.5, 0.3]

const STARS_APPEAR_ALTITUDE_DEG: float = -4.0
const FULL_NIGHT_ALTITUDE_DEG: float = -15.0
const DUSK_START_ALTITUDE_DEG: float = 5.0
const MAX_TWILIGHT_GAIN: float = 40.0
## Fill light that keeps the ground readable once the sky alone is too dim.
const DUSK_FILL_COLOR := Color(0.66, 0.60, 0.82)
const NIGHT_FILL_COLOR := Color(0.42, 0.56, 0.90)
const DUSK_FILL_ENERGY: float = 0.75
const NIGHT_FILL_ENERGY: float = 0.22
const MOONLIT_FILL_ENERGY: float = 0.12
const NIGHT_EXPOSURE: float = 1.6

var _material: ShaderMaterial


func _ready() -> void:
	_material = environment.sky.sky_material as ShaderMaterial
	_material.set_shader_parameter("planet_colors", PackedColorArray(PLANET_COLORS))


func apply(state: CelestialState, latitude_deg: float, longitude_deg: float) -> void:
	var world_to_equatorial: Basis = _world_to_equatorial(state.sidereal_time, latitude_deg, longitude_deg)
	var night: float = smoothstep(STARS_APPEAR_ALTITUDE_DEG, FULL_NIGHT_ALTITUDE_DEG, state.sun_altitude)
	_material.set_shader_parameter("sun_direction", state.sun_direction)
	_material.set_shader_parameter("moon_direction", state.moon_direction)
	_material.set_shader_parameter("moon_illumination", state.moon_illumination)
	_material.set_shader_parameter("celestial_north", world_to_equatorial.inverse() * Vector3(0.0, 0.0, 1.0))
	_material.set_shader_parameter("world_to_ecliptic", Basis(
		Ephemeris.j2000_to_scene(world_to_equatorial.x),
		Ephemeris.j2000_to_scene(world_to_equatorial.y),
		Ephemeris.j2000_to_scene(world_to_equatorial.z)))
	_material.set_shader_parameter("night", night)
	# Eyes and cameras adapt to dusk, so the fading twilight is lifted.
	var adaptation: float = clampf(inverse_lerp(DUSK_START_ALTITUDE_DEG, FULL_NIGHT_ALTITUDE_DEG, state.sun_altitude), 0.0, 1.0)
	_material.set_shader_parameter("scatter_gain", pow(MAX_TWILIGHT_GAIN, adaptation))
	_material.set_shader_parameter("planet_directions", _planet_directions(state))
	environment.ambient_light_sky_contribution = 1.0 - 0.8 * smoothstep(0.0, 0.5, adaptation)
	environment.ambient_light_color = DUSK_FILL_COLOR.lerp(NIGHT_FILL_COLOR, night)
	environment.ambient_light_energy = (
		lerpf(DUSK_FILL_ENERGY, NIGHT_FILL_ENERGY, night)
		+ MOONLIT_FILL_ENERGY * night * state.moon_illumination * smoothstep(0.0, 15.0, state.moon_altitude))
	environment.tonemap_exposure = lerpf(1.0, NIGHT_EXPOSURE, night)


func _planet_directions(state: CelestialState) -> PackedVector4Array:
	var directions := PackedVector4Array()
	for i: int in PLANET_NAMES.size():
		var direction: Vector3 = state.planet_directions.get(PLANET_NAMES[i], Vector3.DOWN)
		var brightness: float = PLANET_BRIGHTNESS[i] if direction.y > 0.0 else 0.0
		directions.append(Vector4(direction.x, direction.y, direction.z, brightness))
	return directions


## Columns are the world axes (east, up, south) in equatorial coordinates.
static func _world_to_equatorial(sidereal_hours: float, latitude_deg: float, longitude_deg: float) -> Basis:
	var local_sidereal_rad: float = deg_to_rad(sidereal_hours * 15.0 + longitude_deg)
	var latitude_rad: float = deg_to_rad(latitude_deg)
	var east := Vector3(-sin(local_sidereal_rad), cos(local_sidereal_rad), 0.0)
	var up := Vector3(
		cos(latitude_rad) * cos(local_sidereal_rad),
		cos(latitude_rad) * sin(local_sidereal_rad),
		sin(latitude_rad))
	return Basis(east, up, east.cross(up))
