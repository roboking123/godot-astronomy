@tool
extends Node3D
## 3D solar system. Directions and orbits come from the add-on; sizes and distances are compressed.

const Catalog := preload("res://demo/solar_system/body_catalog.gd")
const Ephemeris := preload("res://demo/solar_system/solar_ephemeris.gd")
const OrbitLine := preload("res://demo/solar_system/orbit_line.gd")
const OrbitCamera := preload("res://demo/solar_system/orbit_camera.gd")
const BodyLabels := preload("res://demo/solar_system/body_labels.gd")
const BodyInfo := preload("res://demo/solar_system/body_info.gd")

const TIME_SPEEDS_DAYS_PER_SEC: Array[float] = [0.0, 1.0, 7.0, 30.0, 365.0]
const SPEED_NAMES: Array[String] = ["Paused", "1 day/sec", "1 week/sec", "1 month/sec", "1 year/sec"]
const TIME_STEP_DAYS: float = 30.0

const J2000_JULIAN_DAY: float = 2451545.0
const J2000_UNIX_SECONDS: float = 946728000.0
const SECONDS_PER_DAY: float = 86400.0

const OVERVIEW_DISTANCE: float = 245.0
const OVERVIEW_PITCH_DEG: float = 26.0
const OVERVIEW_YAW_DEG: float = 20.0
const OVERVIEW_MIN_DISTANCE: float = 12.0
## Angle between the Sun and the camera as seen from the subject; keeps the night side in view.
const CLOSEUP_PHASE_DEG: float = 52.0
const CLOSEUP_PITCH_DEG: float = 9.0
const SATURN_PITCH_DEG: float = 17.0
const CLUTTER_CONE_DEG: float = 36.0
const CLOSEST_RADII: float = 1.7
const ZOOM_STEP: float = 1.12
## Orbit lines step back in close-ups so that they do not compete with the body.
const CLOSEUP_ORBIT_BRIGHTNESS: float = 0.22
const ORBIT_FADE_SEC: float = 1.2
const CLICK_SLOP_PX: float = 5.0

const INFO_INTERVAL_SEC: float = 0.2
## Orbits drift slowly, so the lines are rebuilt only after this much simulated time.
const PLANET_ORBIT_LIFETIME_DAYS: float = 7300.0
const MOON_ORBIT_LIFETIME_DAYS: float = 20.0
const ORBIT_REBUILD_INTERVAL_SEC: float = 0.25

## Observer used for the azimuth and altitude rows.
@export_range(-90.0, 90.0, 0.01, "suffix:°") var observer_latitude: float = 25.03
@export_range(-180.0, 180.0, 0.01, "suffix:°") var observer_longitude: float = 121.56

@onready var _camera: OrbitCamera = %OrbitCamera
@onready var _labels: BodyLabels = %BodyLabels
@onready var _date_label: Label = %DateLabel
@onready var _speed_label: Label = %SpeedLabel
@onready var _info_panel: PanelContainer = %InfoPanel
@onready var _info_label: RichTextLabel = %InfoLabel

var _ephemeris := Ephemeris.new()
var _time_offset_days: float = 0.0
var _speed_index: int = 1
var _selected: int = Catalog.NONE

var _bodies: Array[Node3D] = []
var _orientations: Array[Basis] = []
var _spin_deg: Array[float] = []
var _positions: Array[Vector3] = []

var _orbits: Dictionary[int, OrbitLine] = {}
var _orbit_built_ut: Dictionary[int, float] = {}
var _orbit_brightness: float = 1.0
var _orbit_cooldown_sec: float = 0.0
var _info_cooldown_sec: float = 0.0
var _drag_distance_px: float = 0.0


func _ready() -> void:
	_ephemeris.update(_current_moment())
	_positions.resize(Catalog.BODY_COUNT)
	for body: int in Catalog.BODY_COUNT:
		_bodies.append(get_node("Bodies/" + Catalog.NAMES[body]) as Node3D)
		_orientations.append(Ephemeris.body_orientation(body, _ephemeris.time.ut))
		_spin_deg.append(0.0)
	_create_orbits()
	_place_bodies()
	set_process(not Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		_deselect()
		_camera.snap()


func _process(delta: float) -> void:
	_time_offset_days += TIME_SPEEDS_DAYS_PER_SEC[_speed_index] * delta
	var moment: AstroTime.Moment = _current_moment()
	if moment.ut != _ephemeris.time.ut:
		_ephemeris.update(moment)
	_refresh_orbits(delta)
	for body: int in Catalog.BODY_COUNT:
		_spin_deg[body] = fposmod(_spin_deg[body] + Catalog.DISPLAY_SPIN_DEG_PER_SEC[body] * delta, 360.0)
	_place_bodies()

	_fade_orbits(delta)

	_camera.track(_subject_position(), delta)
	_labels.reserved_areas = _reserved_areas()
	_labels.update_markers(_camera, _positions)
	_update_time_labels()
	_info_cooldown_sec -= delta
	if _selected != Catalog.NONE and _info_cooldown_sec <= 0.0:
		_update_info()


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
			_drag_distance_px += motion.relative.length()
			_camera.drag(motion.relative)
	elif event is InputEventKey and event.is_pressed():
		_handle_key((event as InputEventKey).keycode)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			_camera.zoom(1.0 / ZOOM_STEP)
		MOUSE_BUTTON_WHEEL_DOWN:
			_camera.zoom(ZOOM_STEP)
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				_drag_distance_px = 0.0
			elif _drag_distance_px < CLICK_SLOP_PX:
				_select_at(event.position)


func _handle_key(keycode: Key) -> void:
	match keycode:
		KEY_LEFT:
			_select_neighbor(-1)
		KEY_RIGHT:
			_select_neighbor(1)
		KEY_UP:
			_time_offset_days += TIME_STEP_DAYS
		KEY_DOWN:
			_time_offset_days -= TIME_STEP_DAYS
		KEY_SPACE:
			_speed_index = (_speed_index + 1) % TIME_SPEEDS_DAYS_PER_SEC.size()
		KEY_HOME:
			_time_offset_days = 0.0
		KEY_R:
			_time_offset_days = 0.0
			_speed_index = 0
		KEY_ESCAPE:
			_deselect()
		KEY_BACKSPACE:
			_on_back_pressed()


func _select_at(screen_position: Vector2) -> void:
	var body: int = _labels.body_at(screen_position)
	if body == Catalog.NONE:
		_deselect()
	elif body != _selected:
		_select(body)


func _select_neighbor(step: int) -> void:
	if _selected == Catalog.NONE:
		_select(Catalog.Body.EARTH)
		return
	var index: int = Catalog.SELECT_ORDER.find(_selected) + step
	_select(Catalog.SELECT_ORDER[posmod(index, Catalog.SELECT_ORDER.size())])


func _select(body: int) -> void:
	_selected = body
	_labels.selected = body
	var radius: float = Catalog.DISPLAY_RADII[body]
	var subject: Vector3 = _positions[body]
	_camera.min_distance = radius * CLOSEST_RADII
	_camera.travel_to(
		subject, _clearest_closeup_yaw(body), _closeup_pitch(body), radius * Catalog.CLOSEUP_RADII[body])
	_info_panel.visible = true
	_update_info()


## Saturn is framed from the sunlit side of its rings, which changes every 15 years.
func _closeup_pitch(body: int) -> float:
	if body != Catalog.Body.SATURN:
		return CLOSEUP_PITCH_DEG
	var ring_north: Vector3 = _orientations[body].y
	return -SATURN_PITCH_DEG if ring_north.dot(_positions[body]) > 0.0 else SATURN_PITCH_DEG


## Both sides of the Sun line show the same phase; pick the one with less behind the subject.
func _clearest_closeup_yaw(body: int) -> float:
	var sun_yaw_deg: float = OrbitCamera.sun_yaw_from(_positions[body])
	var best_yaw_deg: float = sun_yaw_deg + CLOSEUP_PHASE_DEG
	var least_clutter: float = INF
	for side: float in [1.0, -1.0]:
		var yaw_deg: float = sun_yaw_deg + side * CLOSEUP_PHASE_DEG
		var view_direction: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(yaw_deg))
		var clutter: float = 0.0
		for other: int in Catalog.BODY_COUNT:
			var offset: Vector3 = _positions[other] - _positions[body]
			if other != body and view_direction.angle_to(offset) < deg_to_rad(CLUTTER_CONE_DEG):
				clutter += Catalog.DISPLAY_RADII[other] / offset.length()
		if clutter < least_clutter:
			least_clutter = clutter
			best_yaw_deg = yaw_deg
	return best_yaw_deg


func _deselect() -> void:
	_selected = Catalog.NONE
	_labels.selected = Catalog.NONE
	_info_panel.visible = false
	_camera.min_distance = OVERVIEW_MIN_DISTANCE
	_camera.travel_to(Vector3.ZERO, OVERVIEW_YAW_DEG, OVERVIEW_PITCH_DEG, OVERVIEW_DISTANCE)


func _subject_position() -> Vector3:
	if _selected == Catalog.NONE:
		return Vector3.ZERO
	return _positions[_selected]


func _reserved_areas() -> Array[Rect2]:
	var areas: Array[Rect2] = [%Header.get_global_rect(), %Footer.get_global_rect()]
	if _info_panel.visible:
		areas.append(_info_panel.get_global_rect())
	return areas


func _current_moment() -> AstroTime.Moment:
	var now_days: float = (floorf(Time.get_unix_time_from_system()) - J2000_UNIX_SECONDS) / SECONDS_PER_DAY
	return AstroTime.time_from_days(now_days + _time_offset_days)


func _place_bodies() -> void:
	for body: int in Catalog.BODY_COUNT:
		_positions[body] = _ephemeris.scene_position(body)
		var radius: float = Catalog.DISPLAY_RADII[body]
		var body_scale := Vector3(radius, radius * Catalog.FLATTENING[body], radius)
		var spun: Basis = _orientations[body] * Basis(Vector3.UP, deg_to_rad(_spin_deg[body]))
		if body == Catalog.Body.MOON:
			spun = _earth_facing_basis()
		_bodies[body].transform = Transform3D(spun.scaled_local(body_scale), _positions[body])
	for body: int in _orbits:
		_orbits[body].set_head(_ephemeris.orbit_turns(body), _positions[body])
	_orbits[Catalog.Body.MOON].position = _positions[Catalog.Body.EARTH]


## The Moon always shows the same side to Earth; +Z of the globe is the near side.
func _earth_facing_basis() -> Basis:
	var to_earth: Vector3 = (_positions[Catalog.Body.EARTH] - _positions[Catalog.Body.MOON]).normalized()
	var east: Vector3 = Vector3.UP.cross(to_earth).normalized()
	return Basis(east, to_earth.cross(east), to_earth)


func _create_orbits() -> void:
	for body: int in Catalog.BODY_COUNT:
		if body == Catalog.Body.SUN:
			continue
		var line := OrbitLine.new()
		line.setup(Catalog.COLORS[body], Catalog.DISPLAY_RADII[body])
		$Orbits.add_child(line)
		_orbits[body] = line
		_build_orbit(body)


func _build_orbit(body: int) -> void:
	_orbits[body].build(Ephemeris.sample_orbit(body, _ephemeris.time.ut))
	_orbit_built_ut[body] = _ephemeris.time.ut


## Rebuild at most one outdated orbit per interval to keep frame times even.
func _refresh_orbits(delta: float) -> void:
	_orbit_cooldown_sec -= delta
	if _orbit_cooldown_sec > 0.0:
		return
	for body: int in _orbits:
		var lifetime: float = MOON_ORBIT_LIFETIME_DAYS if body == Catalog.Body.MOON else PLANET_ORBIT_LIFETIME_DAYS
		if absf(_ephemeris.time.ut - _orbit_built_ut[body]) > lifetime:
			_build_orbit(body)
			_orbit_cooldown_sec = ORBIT_REBUILD_INTERVAL_SEC
			return


func _fade_orbits(delta: float) -> void:
	var goal: float = 1.0 if _selected == Catalog.NONE else CLOSEUP_ORBIT_BRIGHTNESS
	_orbit_brightness = move_toward(_orbit_brightness, goal, delta / ORBIT_FADE_SEC)
	for line: OrbitLine in _orbits.values():
		line.set_brightness(_orbit_brightness)


func _update_time_labels() -> void:
	var ut: float = _ephemeris.time.ut
	var date: String = Time.get_datetime_string_from_unix_time(int(ut * SECONDS_PER_DAY + J2000_UNIX_SECONDS), true)
	_date_label.text = "%s UTC" % date.left(16)
	_speed_label.text = "JD %.2f   |   %+.0f days   |   %s" % [
		ut + J2000_JULIAN_DAY, _time_offset_days, SPEED_NAMES[_speed_index]]


func _update_info() -> void:
	_info_cooldown_sec = INFO_INTERVAL_SEC
	_info_label.text = BodyInfo.describe(_selected, _ephemeris, observer_latitude, observer_longitude)


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://demo/main_menu.tscn")
