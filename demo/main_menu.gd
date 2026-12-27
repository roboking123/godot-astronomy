extends Control
## Demo launcher with a sunrise over Earth in the background.

const EARTH_SPIN_DEG_PER_SEC: float = 0.35

@onready var _earth: Node3D = %Earth


func _process(delta: float) -> void:
	_earth.rotate_object_local(Vector3.UP, deg_to_rad(EARTH_SPIN_DEG_PER_SEC) * delta)


func _on_solar_system_pressed() -> void:
	get_tree().change_scene_to_file("res://demo/solar_system_view.tscn")


func _on_day_night_pressed() -> void:
	get_tree().change_scene_to_file("res://demo/day_night_demo.tscn")
