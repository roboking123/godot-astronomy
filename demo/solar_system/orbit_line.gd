extends MeshInstance3D
## Draws one orbit as a ribbon that the shader keeps at constant pixel width.

const LINE_SHADER: Shader = preload("res://demo/shaders/orbit_line.gdshader")
const SUBDIVISIONS: int = 4

var _material := ShaderMaterial.new()


func setup(color: Color, clearance: float) -> void:
	_material.shader = LINE_SHADER
	_material.set_shader_parameter("line_color", color)
	_material.set_shader_parameter("clearance", clearance)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_head(turns: float, body_position_world: Vector3) -> void:
	_material.set_shader_parameter("head_turns", turns)
	_material.set_shader_parameter("body_position_world", body_position_world)


func set_brightness(brightness: float) -> void:
	_material.set_shader_parameter("brightness", brightness)


## Rebuild the ribbon from evenly timed samples of one closed orbit.
func build(samples: PackedVector3Array) -> void:
	var count: int = samples.size() * SUBDIVISIONS
	var vertices := PackedVector3Array()
	var tangents := PackedVector3Array()
	var uvs := PackedVector2Array()
	var turns: float = _turns_at(samples[0])
	for i: int in count + 1:
		var point: Vector3 = _spline_point(samples, i)
		var tangent: Vector3 = (_spline_point(samples, i + 1) - _spline_point(samples, i - 1)).normalized()
		turns += wrapf(_turns_at(point) - turns, -0.5, 0.5)
		for side: float in [-1.0, 1.0]:
			vertices.append(point)
			tangents.append(tangent)
			uvs.append(Vector2(turns, side))

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	mesh = ribbon


static func _spline_point(samples: PackedVector3Array, index: int) -> Vector3:
	var size: int = samples.size()
	var wrapped: int = posmod(index, size * SUBDIVISIONS)
	var segment: int = floori(float(wrapped) / SUBDIVISIONS)
	var weight: float = float(wrapped % SUBDIVISIONS) / SUBDIVISIONS
	return samples[segment].cubic_interpolate(
		samples[(segment + 1) % size],
		samples[posmod(segment - 1, size)],
		samples[(segment + 2) % size],
		weight)


static func _turns_at(point: Vector3) -> float:
	return atan2(-point.z, point.x) / TAU
