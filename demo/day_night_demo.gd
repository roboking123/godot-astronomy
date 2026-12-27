extends Node3D
## Day and night above a stone circle, driven by a CelestialBody node.

const ObserverSky := preload("res://demo/day_night/observer_sky.gd")

const TIME_SCALES: Array[float] = [1.0, 60.0, 600.0, 3600.0, 86400.0]
const SCALE_NAMES: Array[String] = ["Real-time", "1 min/sec", "10 min/sec", "1 hr/sec", "1 day/sec"]
const HOUR_IN_DAYS: float = 1.0 / 24.0
const J2000_JULIAN_DAY: float = 2451545.0
const J2000_UNIX_SECONDS: float = 946728000.0
const SECONDS_PER_DAY: float = 86400.0

const INFO_INTERVAL_SEC: float = 0.15
const EVENT_SECONDS: float = 3.0

const CAMERA_SPEED_M_PER_SEC: float = 8.0
const CAMERA_FAST_FACTOR: float = 4.0
const CAMERA_DEG_PER_PIXEL: float = 0.15
const CAMERA_MIN_HEIGHT_M: float = 0.6
const CAMERA_RANGE_M: float = 60.0

@onready var _celestial: CelestialBody = $CelestialBody
@onready var _sky: ObserverSky = $ObserverSky
@onready var _camera: Camera3D = $Camera3D
@onready var _date_label: Label = %DateLabel
@onready var _speed_label: Label = %SpeedLabel
@onready var _info_label: RichTextLabel = %InfoLabel
@onready var _event_label: Label = %EventLabel

var _scale_index: int = 3
var _info_cooldown_sec: float = 0.0
var _event_remaining_sec: float = 0.0
var _camera_start: Transform3D


func _ready() -> void:
	_camera_start = _camera.transform
	_set_scale(_scale_index)
	_celestial.sunrise.connect(_show_event.bind("Sunrise"))
	_celestial.sunset.connect(_show_event.bind("Sunset"))
	_celestial.sun_light.light_angular_distance = 0.5
	_celestial.sun_light.directional_shadow_max_distance = 120.0
	_celestial.moon_light.shadow_enabled = true
	_celestial.moon_light.directional_shadow_max_distance = 80.0


# Runs after CelestialBody (see process_priority), so the state is from this frame.
func _process(delta: float) -> void:
	var state: CelestialState = _celestial.state
	_sky.apply(state, _celestial.latitude, _celestial.longitude)
	_block_light_from_below(state)
	_move_camera(delta)
	_update_event(delta)
	_info_cooldown_sec -= delta
	if _info_cooldown_sec <= 0.0:
		_info_cooldown_sec = INFO_INTERVAL_SEC
		_update_info(state)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
			_turn_camera(motion.relative)
	elif event is InputEventKey and event.is_pressed():
		_handle_key((event as InputEventKey).keycode)


func _handle_key(keycode: Key) -> void:
	match keycode:
		KEY_LEFT:
			_celestial.advance_time(-HOUR_IN_DAYS)
		KEY_RIGHT:
			_celestial.advance_time(HOUR_IN_DAYS)
		KEY_DOWN:
			_celestial.advance_time(-1.0)
		KEY_UP:
			_celestial.advance_time(1.0)
		KEY_SPACE:
			_celestial.paused = not _celestial.paused
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			_set_scale(keycode - KEY_1)
		KEY_R:
			_reset()
		KEY_BACKSPACE:
			_on_back_pressed()


## Return to the current system time and the starting view.
func _reset() -> void:
	_celestial.set_datetime(2026, 1, 1)
	_celestial.use_system_time = true
	_camera.transform = _camera_start


func _set_scale(index: int) -> void:
	_scale_index = index
	_celestial.time_scale = TIME_SCALES[index]


# CelestialBody keeps some sunlight through twilight. Here the sky supplies that glow,
# so direct light ends when the disc sets.
func _block_light_from_below(state: CelestialState) -> void:
	_celestial.sun_light.light_energy *= smoothstep(-1.0, 4.0, state.sun_altitude)
	_celestial.sun_light.visible = state.sun_altitude > -1.0
	_celestial.moon_light.light_energy *= state.sky_darkness * smoothstep(0.0, 5.0, state.moon_altitude)


func _turn_camera(relative_px: Vector2) -> void:
	var angles: Vector3 = _camera.rotation_degrees
	angles.y -= relative_px.x * CAMERA_DEG_PER_PIXEL
	angles.x = clampf(angles.x - relative_px.y * CAMERA_DEG_PER_PIXEL, -89.0, 89.0)
	_camera.rotation_degrees = angles


func _move_camera(delta: float) -> void:
	var direction := Vector3(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		0.0,
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	direction = _camera.basis * direction
	direction.y += float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
	if direction.is_zero_approx():
		return
	var speed: float = CAMERA_SPEED_M_PER_SEC
	if Input.is_key_pressed(KEY_SHIFT):
		speed *= CAMERA_FAST_FACTOR
	var target: Vector3 = _camera.position + direction.normalized() * speed * delta
	var ground := Vector2(target.x, target.z).limit_length(CAMERA_RANGE_M)
	_camera.position = Vector3(ground.x, clampf(target.y, CAMERA_MIN_HEIGHT_M, CAMERA_RANGE_M), ground.y)


func _show_event(text: String) -> void:
	_event_label.text = text
	_event_remaining_sec = EVENT_SECONDS


func _update_event(delta: float) -> void:
	_event_remaining_sec = maxf(_event_remaining_sec - delta, 0.0)
	_event_label.modulate.a = smoothstep(0.0, 1.0, _event_remaining_sec)


func _update_info(state: CelestialState) -> void:
	var unix_seconds: int = int((state.julian_day - J2000_JULIAN_DAY) * SECONDS_PER_DAY + J2000_UNIX_SECONDS)
	_date_label.text = "%s UTC" % Time.get_datetime_string_from_unix_time(unix_seconds, true).left(16)
	var speed: String = "Paused" if _celestial.paused else SCALE_NAMES[_scale_index]
	_speed_label.text = "JD %.4f   |   %.1f°N, %.1f°E   |   %s" % [
		state.julian_day, _celestial.latitude, _celestial.longitude, speed]

	_info_label.text = (
		_heading("Sun", "#ffcc73")
		+ _row("Altitude", "%.2f°" % state.sun_altitude)
		+ _row("Azimuth", "%.2f°" % state.sun_azimuth)
		+ _row("Distance", "%.6f AU" % state.sun_distance_au)
		+ _row("Energy", "%.0f%%" % (state.sun_energy * 100.0))
		+ _heading("\nMoon", "#ccd1e0")
		+ _row("Phase", "%s (%.1f°)" % [state.moon_phase_name, state.moon_phase_deg])
		+ _row("Illuminated", "%.1f%%" % (state.moon_illumination * 100.0))
		+ _row("Altitude", "%.2f°" % state.moon_altitude)
		+ _row("Azimuth", "%.2f°" % state.moon_azimuth)
		+ _row("Distance", "%.0f km" % state.moon_distance_km)
		+ _heading("\nSky", "#73b3ff")
		+ _row("Condition", _sky_condition(state))
		+ _row("Darkness", "%.0f%%" % (state.sky_darkness * 100.0))
		+ _row("Sidereal time", "%.4f h" % state.sidereal_time)
		+ _heading("\nPlanets above horizon", "#c4a0e8")
		+ _planet_rows(state))


static func _planet_rows(state: CelestialState) -> String:
	var rows: String = ""
	for planet: String in state.planet_altitudes:
		var altitude_deg: float = state.planet_altitudes[planet]
		if altitude_deg > 0.0:
			rows += _row(planet, "%.1f°" % altitude_deg)
	return rows if not rows.is_empty() else "[color=#8a93a8]None[/color]\n"


static func _sky_condition(state: CelestialState) -> String:
	if state.is_day:
		return "Day"
	if state.is_civil_twilight:
		return "Civil twilight"
	if state.is_nautical_twilight:
		return "Nautical twilight"
	if state.is_astronomical_twilight:
		return "Astronomical twilight"
	return "Night"


static func _heading(title: String, color: String) -> String:
	return "[color=%s]%s[/color]\n" % [color, title]


static func _row(title: String, value: String) -> String:
	return "[color=#8a93a8]%s[/color]  %s\n" % [title, value]


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://demo/main_menu.tscn")
