@tool
class_name CelestialBody
## Main astronomy node driving Sun, Moon, planet positions, and optional directional lights.
extends Node3D

const _EDITOR_UPDATE_INTERVAL_SEC: float = 0.5
const _SECONDS_PER_DAY: float = 86400.0
const _J2000_JD_OFFSET: float = 2451545.0
const _POLE_Y_THRESHOLD: float = 0.99
const _SUN_DAY_ALT_DEG: float = 10.0
const _SUN_HORIZON_ALT_DEG: float = -2.0
const _SUN_TRANSITION_RANGE_DEG: float = 12.0
const _MOON_FADE_BELOW_DEG: float = 5.0
const _PLANET_NAMES: PackedStringArray = [
	"Mercury", "Venus", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune",
]
const _PLANET_ENUMS: PackedInt32Array = [
	AstroPlanets.Planet.MERCURY,
	AstroPlanets.Planet.VENUS,
	AstroPlanets.Planet.MARS,
	AstroPlanets.Planet.JUPITER,
	AstroPlanets.Planet.SATURN,
	AstroPlanets.Planet.URANUS,
	AstroPlanets.Planet.NEPTUNE,
]

#region Exports
@export_group("Location")
@export_range(-180.0, 180.0, 0.01, "suffix:°") var longitude: float = 121.56:
	set(v):
		longitude = v
		_dirty = true
@export_range(-90.0, 90.0, 0.01, "suffix:°") var latitude: float = 25.03:
	set(v):
		latitude = v
		_dirty = true
@export_range(0.0, 10000.0, 1.0, "suffix:m") var elevation: float = 0.0:
	set(v):
		elevation = v
		_dirty = true

@export_group("Lighting")
## Automatically create Sun and Moon DirectionalLight3D nodes when none are assigned.
@export var auto_create_lights: bool = true
## Optional manual Sun DirectionalLight3D (overrides auto-create).
@export var sun_light: DirectionalLight3D
## Optional manual Moon DirectionalLight3D (overrides auto-create).
@export var moon_light: DirectionalLight3D
## Sun color at high altitude.
@export var sun_color_day: Color = Color(1.0, 0.95, 0.9)
## Sun color near horizon.
@export var sun_color_horizon: Color = Color(1.0, 0.6, 0.3)
## Sun maximum light energy.
@export_range(0.0, 10.0, 0.1) var sun_max_energy: float = 1.0
## Moon light color.
@export var moon_color: Color = Color(0.6, 0.65, 0.8)
## Moon maximum light energy at full moon and high altitude.
@export_range(0.0, 2.0, 0.01) var moon_max_energy: float = 0.15

@export_group("Time")
## Use system UTC clock as the time source.
@export var use_system_time: bool = true
## Starting date/time used when use_system_time is false.
@export var start_year: int = 2026
@export var start_month: int = 1
@export var start_day: int = 1
@export var start_hour: int = 12
@export var start_minute: int = 0
## Time multiplier (1.0 = realtime, 60.0 = 1 min/sec, 3600.0 = 1 hr/sec).
@export_range(-86400.0, 86400.0, 1.0) var time_scale: float = 1.0
## Pause simulated time progression.
@export var paused: bool = false

@export_group("Options")
## Compute Mercury through Neptune directions and altitudes each update.
@export var compute_planets: bool = false:
	set(v):
		compute_planets = v
		_dirty = true
## Optional SkyAdapter resources invoked after each state update.
@export var adapters: Array[SkyAdapter] = []

@export_group("Live Status (read-only)")
@export_subgroup("Sun")
@export var _sun_altitude: String = ""
@export var _sun_azimuth: String = ""
@export var _sun_distance: String = ""
@export var _sun_energy: String = ""
@export_subgroup("Moon")
@export var _moon_phase: String = ""
@export var _moon_altitude: String = ""
@export var _moon_azimuth: String = ""
@export var _moon_distance: String = ""
@export var _moon_diameter: String = ""
@export var _moon_illumination: String = ""
@export_subgroup("Sky")
@export var _sky_condition: String = ""
@export var _sky_darkness: String = ""
@export var _sky_sidereal_time: String = ""
@export var _sky_julian_day: String = ""
@export_subgroup("Planets")
@export var _planets_visible: String = ""
#endregion

signal sunrise
signal sunset
signal moon_phase_changed(phase_name: String)

## Current sky snapshot updated each tick.
var state: CelestialState = CelestialState.new()

var _elapsed_days: float = 0.0
var _base_ut: float = 0.0
var _dirty: bool = true
var _prev_sun_above: bool = false
var _prev_phase_name: String = ""
var _initialized: bool = false
var _editor_update_timer: float = 0.0


func _ready() -> void:
	_reset_base_time()
	if not Engine.is_editor_hint():
		_ensure_lights()
		# Seed previous sunrise/phase state on the initial frame without firing false transitions.
		_update_state()
		_apply_lights()
		_initialized = true


func _ensure_lights() -> void:
	if not auto_create_lights:
		return
	if sun_light == null:
		sun_light = DirectionalLight3D.new()
		sun_light.name = "SunLight"
		sun_light.shadow_enabled = true
		sun_light.shadow_bias = 0.1
		sun_light.directional_shadow_max_distance = 200.0
		sun_light.shadow_normal_bias = 2.0
		add_child(sun_light)
	if moon_light == null:
		moon_light = DirectionalLight3D.new()
		moon_light.name = "MoonLight"
		moon_light.shadow_enabled = false
		add_child(moon_light)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		_editor_update_timer += delta
		if _editor_update_timer < _EDITOR_UPDATE_INTERVAL_SEC and not _dirty:
			return
		_editor_update_timer = 0.0
		_update_state()
		_update_status_strings()
		return

	var time_advancing: bool = use_system_time or (not paused and time_scale != 0.0)
	if not time_advancing and not _dirty:
		return

	if not paused:
		_elapsed_days += delta * time_scale / _SECONDS_PER_DAY

	_update_state()
	_apply_lights()


#region Public API
## Set date/time programmatically and switch off system clock tracking.
func set_datetime(
	year: int, month: int, day: int,
	hour: int = 12, minute: int = 0, sec: float = 0.0,
) -> void:
	use_system_time = false
	start_year = year
	start_month = month
	start_day = day
	start_hour = hour
	start_minute = minute
	_base_ut = AstroTime.make_time(year, month, day, hour, minute, sec).ut
	_elapsed_days = 0.0
	_dirty = true


## Jump forward or backward in simulated time by days.
func advance_time(days: float) -> void:
	_elapsed_days += days
	_dirty = true


## Return the current simulated UTC moment.
func get_moment() -> AstroTime.Moment:
	return AstroTime.time_from_days(_current_ut())
#endregion


#region State Updates
func _reset_base_time() -> void:
	if use_system_time:
		_base_ut = 0.0
	else:
		_base_ut = AstroTime.make_time(
			start_year, start_month, start_day,
			start_hour, start_minute, 0.0,
		).ut
	_elapsed_days = 0.0
	_dirty = true


func _current_ut() -> float:
	if use_system_time:
		var now: Dictionary = Time.get_datetime_dict_from_system(true)
		var sys_time: AstroTime.Moment = AstroTime.make_time(
			now.year, now.month, now.day,
			now.hour, now.minute, float(now.second),
		)
		return sys_time.ut + _elapsed_days
	return _base_ut + _elapsed_days


func _to_horizon(body_j2000: Vector3, observer_j2000: Vector3, time: AstroTime.Moment) -> AstroCoords.HorizonCoord:
	var ofdate: Vector3 = AstroCoords.j2000_to_ofdate(body_j2000 - observer_j2000, time)
	var rd: AstroCoords.RaDec = AstroCoords.vector2radec(ofdate)
	return AstroCoords.horizon(time, latitude, longitude, rd.ra, rd.dec)


func _update_state() -> void:
	var time: AstroTime.Moment = AstroTime.time_from_days(_current_ut())
	var observer_j2000: Vector3 = AstroCoords.geo_pos(time, latitude, longitude, elevation)

	var sun_j2000: Vector3 = _update_sun_state(time, observer_j2000)
	_update_moon_state(time, observer_j2000, sun_j2000)
	_update_sky_condition(time)
	if compute_planets:
		_update_planets_state(time, observer_j2000)
	_emit_transition_signals()

	for adapter: SkyAdapter in adapters:
		if adapter != null:
			adapter.apply(state)
	_dirty = false


func _update_sun_state(time: AstroTime.Moment, observer_j2000: Vector3) -> Vector3:
	var sun_j2000: Vector3 = AstroSun.sun_position(time)
	var sun_hor: AstroCoords.HorizonCoord = _to_horizon(sun_j2000, observer_j2000, time)
	state.sun_azimuth = sun_hor.azimuth
	state.sun_altitude = sun_hor.altitude
	state.sun_distance_au = sun_j2000.length()
	state.sun_direction = CelestialState.az_alt_to_direction(sun_hor.azimuth, sun_hor.altitude)
	state.sun_energy = CelestialState.altitude_to_energy(sun_hor.altitude)
	return sun_j2000


func _update_moon_state(time: AstroTime.Moment, observer_j2000: Vector3, sun_j2000: Vector3) -> void:
	var geo: AstroMoon.GeoMoonResult = AstroMoonMeeus.geo_moon(time)
	var moon_hor: AstroCoords.HorizonCoord = _to_horizon(geo.j2000, observer_j2000, time)
	var lib: AstroMoon.LibrationResult = AstroMoon.libration(time, geo.ecliptic, geo.tobl)

	state.moon_azimuth = moon_hor.azimuth
	state.moon_altitude = moon_hor.altitude
	state.moon_distance_km = lib.dist_km
	state.moon_diameter_deg = lib.diam_deg
	state.moon_direction = CelestialState.az_alt_to_direction(moon_hor.azimuth, moon_hor.altitude)

	var phase: float = AstroEngine.moon_phase(sun_j2000, geo.j2000, time)
	state.moon_phase_deg = phase
	state.moon_phase_name = CelestialState.phase_name(phase)
	state.moon_illumination = CelestialState.phase_to_illumination(phase)


func _update_sky_condition(time: AstroTime.Moment) -> void:
	var alt: float = state.sun_altitude
	state.is_day = alt > 0.0
	state.is_civil_twilight = alt <= 0.0 and alt > -6.0
	state.is_nautical_twilight = alt <= -6.0 and alt > -12.0
	state.is_astronomical_twilight = alt <= -12.0 and alt > -18.0
	state.is_night = alt <= -18.0
	state.sky_darkness = CelestialState.altitude_to_darkness(alt)
	state.sidereal_time = AstroCoords.sidereal_time(time)
	state.julian_day = time.ut + _J2000_JD_OFFSET


func _update_planets_state(time: AstroTime.Moment, observer_j2000: Vector3) -> void:
	state.planet_directions.clear()
	state.planet_altitudes.clear()
	for i: int in _PLANET_NAMES.size():
		var planet_enum: AstroPlanets.Planet = _PLANET_ENUMS[i] as AstroPlanets.Planet
		var planet_j2000: Vector3 = AstroPlanets.geo_position(planet_enum, time)
		var phor: AstroCoords.HorizonCoord = _to_horizon(planet_j2000, observer_j2000, time)
		var pname: String = _PLANET_NAMES[i]
		state.planet_directions[pname] = CelestialState.az_alt_to_direction(phor.azimuth, phor.altitude)
		state.planet_altitudes[pname] = phor.altitude


func _emit_transition_signals() -> void:
	if Engine.is_editor_hint():
		return
	var sun_above: bool = state.sun_altitude > 0.0
	if _initialized:
		if sun_above and not _prev_sun_above:
			sunrise.emit()
		elif not sun_above and _prev_sun_above:
			sunset.emit()
		if state.moon_phase_name != _prev_phase_name and not _prev_phase_name.is_empty():
			moon_phase_changed.emit(state.moon_phase_name)
	_prev_sun_above = sun_above
	_prev_phase_name = state.moon_phase_name
#endregion


#region Lights & Inspector Status
static func _safe_up_vector(direction: Vector3) -> Vector3:
	if absf(direction.y) > _POLE_Y_THRESHOLD:
		return Vector3.FORWARD
	return Vector3.UP


func _apply_lights() -> void:
	if is_instance_valid(sun_light):
		_apply_sun_light()
	if is_instance_valid(moon_light):
		_apply_moon_light()


func _apply_sun_light() -> void:
	sun_light.basis = Basis.looking_at(-state.sun_direction, _safe_up_vector(state.sun_direction))
	if state.sun_altitude > _SUN_DAY_ALT_DEG:
		sun_light.light_color = sun_color_day
	elif state.sun_altitude > _SUN_HORIZON_ALT_DEG:
		var t: float = clampf((state.sun_altitude - _SUN_HORIZON_ALT_DEG) / _SUN_TRANSITION_RANGE_DEG, 0.0, 1.0)
		sun_light.light_color = sun_color_horizon.lerp(sun_color_day, t)
	else:
		sun_light.light_color = sun_color_horizon
	sun_light.light_energy = state.sun_energy * sun_max_energy
	sun_light.visible = state.sun_energy > 0.01


func _apply_moon_light() -> void:
	moon_light.basis = Basis.looking_at(-state.moon_direction, _safe_up_vector(state.moon_direction))
	var energy: float = state.moon_illumination * moon_max_energy
	if state.moon_altitude < 0.0:
		energy *= clampf((state.moon_altitude + _MOON_FADE_BELOW_DEG) / _MOON_FADE_BELOW_DEG, 0.0, 1.0)
	moon_light.light_energy = energy
	moon_light.light_color = moon_color
	moon_light.visible = energy > 0.001 and state.moon_altitude > -_MOON_FADE_BELOW_DEG


func _resolve_sky_condition_label() -> String:
	if state.is_day:
		return "Day"
	if state.is_civil_twilight:
		return "Civil Twilight"
	if state.is_nautical_twilight:
		return "Nautical Twilight"
	if state.is_astronomical_twilight:
		return "Astronomical Twilight"
	return "Night"


func _update_status_strings() -> void:
	_sun_altitude = "%.2f°" % state.sun_altitude
	_sun_azimuth = "%.2f°" % state.sun_azimuth
	_sun_distance = "%.6f AU" % state.sun_distance_au
	_sun_energy = "%.0f%%" % (state.sun_energy * 100.0)

	_moon_phase = "%s (%.1f°)" % [state.moon_phase_name, state.moon_phase_deg]
	_moon_altitude = "%.2f°" % state.moon_altitude
	_moon_azimuth = "%.2f°" % state.moon_azimuth
	_moon_distance = "%.0f km" % state.moon_distance_km
	_moon_diameter = "%.4f°" % state.moon_diameter_deg
	_moon_illumination = "%.1f%%" % (state.moon_illumination * 100.0)

	_sky_condition = _resolve_sky_condition_label()
	_sky_darkness = "%.0f%%" % (state.sky_darkness * 100.0)
	_sky_sidereal_time = "%.4f h" % state.sidereal_time
	_sky_julian_day = "%.4f" % state.julian_day

	var visible_list := PackedStringArray()
	for pname: String in state.planet_altitudes:
		var alt: float = float(state.planet_altitudes[pname])
		if alt > 0.0:
			visible_list.append("%s %.1f°" % [pname, alt])
	if visible_list.is_empty():
		_planets_visible = "(none above horizon)"
	else:
		_planets_visible = ", ".join(visible_list)
#endregion
