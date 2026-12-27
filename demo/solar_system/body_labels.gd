extends Control
## Draws body names and the selection bracket over the 3D view.

const Catalog := preload("res://demo/solar_system/body_catalog.gd")

const FONT_SIZE: int = 13
const LABEL_GAP_PX: float = 8.0
const MIN_MARKER_RADIUS_PX: float = 9.0
const PICK_MARGIN_PX: float = 12.0
## Bodies that fill this much of the view need no name next to them.
const LARGE_BODY_VIEW_FRACTION: float = 0.12
const HIDDEN: Vector3 = Vector3(0.0, 0.0, -1.0)

var selected: int = Catalog.NONE
## Screen areas taken by panels; names keep out of them.
var reserved_areas: Array[Rect2] = []

# Per body: screen center in xy, apparent radius in z, negative when out of view.
var _markers: Array[Vector3] = []


func _init() -> void:
	_markers.resize(Catalog.BODY_COUNT)
	_markers.fill(HIDDEN)


func update_markers(camera: Camera3D, positions: Array[Vector3]) -> void:
	for body: int in Catalog.BODY_COUNT:
		_markers[body] = _project(camera, positions[body], Catalog.DISPLAY_RADII[body])
	for body: int in Catalog.BODY_COUNT:
		if _is_covered(body, camera, positions):
			_markers[body] = HIDDEN
	queue_redraw()


func body_at(screen_position: Vector2) -> int:
	var best: int = Catalog.NONE
	var best_distance: float = INF
	for body: int in Catalog.BODY_COUNT:
		var marker: Vector3 = _markers[body]
		if marker.z < 0.0:
			continue
		var gap: float = screen_position.distance_to(Vector2(marker.x, marker.y)) - marker.z
		if gap < PICK_MARGIN_PX and gap < best_distance:
			best = body
			best_distance = gap
	return best


func _draw() -> void:
	var occupied: Array[Rect2] = reserved_areas.duplicate()
	for marker: Vector3 in _markers:
		if marker.z > 0.0:
			occupied.append(Rect2(marker.x, marker.y, 0.0, 0.0).grow(marker.z * 0.8))
	if selected != Catalog.NONE and _markers[selected].z >= 0.0:
		_draw_bracket(selected)
		_draw_name(selected, occupied)
	for body: int in Catalog.SELECT_ORDER:
		if body != selected and _markers[body].z >= 0.0:
			_draw_name(body, occupied)


func _project(camera: Camera3D, world_position: Vector3, radius: float) -> Vector3:
	if camera.is_position_behind(world_position):
		return HIDDEN
	var center: Vector2 = camera.unproject_position(world_position)
	var depth: float = camera.global_position.distance_to(world_position)
	var radius_px: float = radius / depth / tan(deg_to_rad(camera.fov) * 0.5) * size.y * 0.5
	if not Rect2(Vector2.ZERO, size).grow(radius_px).has_point(center):
		return HIDDEN
	return Vector3(center.x, center.y, radius_px)


func _is_covered(body: int, camera: Camera3D, positions: Array[Vector3]) -> bool:
	var eye: Vector3 = camera.global_position
	var to_body: Vector3 = positions[body] - eye
	for other: int in Catalog.BODY_COUNT:
		if other == body or eye.distance_to(positions[other]) >= to_body.length():
			continue
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(positions[other], eye, positions[body])
		if closest.distance_to(positions[other]) < Catalog.DISPLAY_RADII[other]:
			return true
	return false


func _draw_name(body: int, occupied: Array[Rect2]) -> void:
	var marker: Vector3 = _markers[body]
	if marker.z > size.y * LARGE_BODY_VIEW_FRACTION:
		return
	var font: Font = get_theme_default_font()
	var text: String = Catalog.NAMES[body]
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var reach: float = maxf(marker.z, MIN_MARKER_RADIUS_PX if body == selected else 3.0) + LABEL_GAP_PX
	var center := Vector2(marker.x, marker.y)
	var candidates: Array[Vector2] = [
		center + Vector2(reach, -text_size.y * 0.5),
		center + Vector2(-reach - text_size.x, -text_size.y * 0.5),
		center + Vector2(-text_size.x * 0.5, reach),
		center + Vector2(-text_size.x * 0.5, -reach - text_size.y),
	]
	for corner: Vector2 in candidates:
		var area := Rect2(corner, text_size)
		if not get_rect().encloses(area) or occupied.any(area.intersects):
			continue
		occupied.append(area.grow(3.0))
		var baseline: Vector2 = corner + Vector2(0.0, font.get_ascent(FONT_SIZE))
		draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, Color(0.0, 0.0, 0.0, 0.55))
		draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(Catalog.COLORS[body], 0.95))
		return


func _draw_bracket(body: int) -> void:
	var marker: Vector3 = _markers[body]
	if marker.z > size.y * LARGE_BODY_VIEW_FRACTION:
		return
	var half: float = maxf(marker.z + 6.0, MIN_MARKER_RADIUS_PX)
	var arm: float = half * 0.45
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var tip: Vector2 = Vector2(marker.x, marker.y) + corner * half
		var points := PackedVector2Array([
			tip - Vector2(corner.x * arm, 0.0), tip, tip - Vector2(0.0, corner.y * arm)])
		draw_polyline(points, Color(1.0, 1.0, 1.0, 0.75), 1.5, true)
