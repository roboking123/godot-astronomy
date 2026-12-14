class_name DirectionalLightAdapter
## Example SkyAdapter driving DirectionalLight3D nodes from a CelestialState snapshot.
extends SkyAdapter

const _POLE_Y_THRESHOLD: float = 0.99
const _SUN_DAY_ALT_DEG: float = 10.0
const _SUN_HORIZON_ALT_DEG: float = -2.0
const _SUN_TRANSITION_RANGE_DEG: float = 12.0
const _MOON_FADE_BELOW_DEG: float = 5.0

@export var sun_light_path: NodePath
@export var moon_light_path: NodePath

@export var sun_color_day: Color = Color(1.0, 0.95, 0.9)
@export var sun_color_sunset: Color = Color(1.0, 0.6, 0.3)
@export var sun_max_energy: float = 1.0

@export var moon_color: Color = Color(0.6, 0.65, 0.8)
@export var moon_max_energy: float = 0.15

var _sun_light: DirectionalLight3D
var _moon_light: DirectionalLight3D
var _resolved: bool = false


func apply(state: CelestialState) -> void:
	if _needs_resolution():
		_resolve_lights()

	if is_instance_valid(_sun_light):
		_apply_sun(state)
	if is_instance_valid(_moon_light):
		_apply_moon(state)


static func _safe_up_vector(direction: Vector3) -> Vector3:
	if absf(direction.y) > _POLE_Y_THRESHOLD:
		return Vector3.FORWARD
	return Vector3.UP


func _needs_resolution() -> bool:
	if not _resolved:
		return true
	if not sun_light_path.is_empty() and not is_instance_valid(_sun_light):
		return true
	if not moon_light_path.is_empty() and not is_instance_valid(_moon_light):
		return true
	return false


func _apply_sun(state: CelestialState) -> void:
	_sun_light.look_at_from_position(
		_sun_light.global_position,
		_sun_light.global_position - state.sun_direction,
		_safe_up_vector(state.sun_direction),
	)
	if state.sun_altitude > _SUN_DAY_ALT_DEG:
		_sun_light.light_color = sun_color_day
	elif state.sun_altitude > _SUN_HORIZON_ALT_DEG:
		var t: float = clampf((state.sun_altitude - _SUN_HORIZON_ALT_DEG) / _SUN_TRANSITION_RANGE_DEG, 0.0, 1.0)
		_sun_light.light_color = sun_color_sunset.lerp(sun_color_day, t)
	else:
		_sun_light.light_color = sun_color_sunset
	_sun_light.light_energy = state.sun_energy * sun_max_energy
	_sun_light.visible = state.sun_energy > 0.01


func _apply_moon(state: CelestialState) -> void:
	_moon_light.look_at_from_position(
		_moon_light.global_position,
		_moon_light.global_position - state.moon_direction,
		_safe_up_vector(state.moon_direction),
	)
	var moon_energy: float = state.moon_illumination * moon_max_energy
	if state.moon_altitude < 0.0:
		moon_energy *= clampf((state.moon_altitude + _MOON_FADE_BELOW_DEG) / _MOON_FADE_BELOW_DEG, 0.0, 1.0)
	_moon_light.light_energy = moon_energy
	_moon_light.light_color = moon_color
	_moon_light.visible = moon_energy > 0.001 and state.moon_altitude > -_MOON_FADE_BELOW_DEG


func _resolve_lights() -> void:
	# SkyAdapter is a Resource without scene tree access; resolve paths lazily against current_scene.
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return
	var root: Node = tree.current_scene
	if not sun_light_path.is_empty():
		_sun_light = root.get_node_or_null(sun_light_path) as DirectionalLight3D
	if not moon_light_path.is_empty():
		_moon_light = root.get_node_or_null(moon_light_path) as DirectionalLight3D
	_resolved = true
