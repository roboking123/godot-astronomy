extends Camera3D
## Camera that circles a subject and glides between subjects.

const TRAVEL_SECONDS: float = 1.8
const DRAG_DEG_PER_PIXEL: float = 0.25
const PITCH_LIMIT_DEG: float = 88.0
## Sun-relative framing is kept only while the light turns slower than this.
const MAX_FOLLOW_DEG_PER_SEC: float = 12.0

var yaw_deg: float = 0.0
var pitch_deg: float = 20.0
var distance: float = 100.0
var min_distance: float = 1.0
var max_distance: float = 600.0

var _travel_progress: float = 1.0
var _from_subject: Vector3 = Vector3.ZERO
var _from_yaw_deg: float = 0.0
var _from_pitch_deg: float = 0.0
var _from_distance: float = 0.0
var _subject: Vector3 = Vector3.ZERO
var _sun_yaw_deg: float = 0.0


## Glide from the current view to a new subject.
func travel_to(subject: Vector3, to_yaw_deg: float, to_pitch_deg: float, to_distance: float) -> void:
	var current_offset: Vector3 = global_position - _focus_point()
	_from_subject = _focus_point()
	_from_distance = maxf(current_offset.length(), near)
	_from_yaw_deg = rad_to_deg(atan2(current_offset.x, current_offset.z))
	_from_pitch_deg = rad_to_deg(asin(clampf(current_offset.y / _from_distance, -1.0, 1.0)))
	_travel_progress = 0.0
	_subject = subject
	_sun_yaw_deg = sun_yaw_from(subject)
	yaw_deg = to_yaw_deg
	pitch_deg = to_pitch_deg
	distance = to_distance


func snap() -> void:
	_travel_progress = 1.0
	_apply()


func track(subject: Vector3, delta: float) -> void:
	_subject = subject
	_travel_progress = minf(_travel_progress + delta / TRAVEL_SECONDS, 1.0)
	var sun_yaw: float = sun_yaw_from(subject)
	var turned_deg: float = wrapf(sun_yaw - _sun_yaw_deg, -180.0, 180.0)
	_sun_yaw_deg = sun_yaw
	if absf(turned_deg) <= MAX_FOLLOW_DEG_PER_SEC * delta:
		yaw_deg += turned_deg
	_apply()


func drag(relative_px: Vector2) -> void:
	yaw_deg -= relative_px.x * DRAG_DEG_PER_PIXEL
	pitch_deg = clampf(pitch_deg + relative_px.y * DRAG_DEG_PER_PIXEL, -PITCH_LIMIT_DEG, PITCH_LIMIT_DEG)


func zoom(factor: float) -> void:
	distance = clampf(distance * factor, min_distance, max_distance)


## Yaw of the direction from a subject toward the Sun at the origin.
static func sun_yaw_from(subject: Vector3) -> float:
	if subject.is_zero_approx():
		return 0.0
	return rad_to_deg(atan2(-subject.x, -subject.z))


func _eased_progress() -> float:
	return smoothstep(0.0, 1.0, smoothstep(0.0, 1.0, _travel_progress))


func _focus_point() -> Vector3:
	return _from_subject.lerp(_subject, _eased_progress())


func _apply() -> void:
	var weight: float = _eased_progress()
	var yaw_rad: float = lerp_angle(deg_to_rad(_from_yaw_deg), deg_to_rad(yaw_deg), weight)
	var pitch_rad: float = deg_to_rad(lerpf(_from_pitch_deg, pitch_deg, weight))
	var view_distance: float = distance
	if weight < 1.0:
		view_distance = exp(lerpf(log(_from_distance), log(distance), weight))
		view_distance += _from_subject.distance_to(_subject) * 0.35 * sin(PI * weight)
	var offset := Vector3(
		cos(pitch_rad) * sin(yaw_rad), sin(pitch_rad), cos(pitch_rad) * cos(yaw_rad)) * view_distance
	var focus: Vector3 = _focus_point()
	look_at_from_position(focus + offset, focus)
