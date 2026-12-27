@tool
extends MultiMeshInstance3D
## Scatters grass blades around the stone circle. The shader places them on the terrain.

const BLADE_COUNT: int = 150000
const FIELD_RADIUS_M: float = 46.0
const BARE_CENTER_M: float = 5.0
const BLADE_SEGMENTS: int = 3
const RANDOM_SEED: int = 7


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = RANDOM_SEED
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.mesh = _create_blade()
	field.instance_count = BLADE_COUNT
	for i: int in BLADE_COUNT:
		var distance_m: float = lerpf(BARE_CENTER_M, FIELD_RADIUS_M, pow(rng.randf(), 0.7))
		var spot: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * distance_m
		# Short, trodden grass near the stones, taller farther out.
		var height_m: float = rng.randf_range(0.10, 0.24) * lerpf(0.55, 1.5, smoothstep(12.0, 30.0, distance_m))
		var blade := Basis(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.35, 0.35))
		field.set_instance_transform(i, Transform3D(blade.scaled_local(Vector3(1.0, height_m, 1.0)), spot))
	multimesh = field
	custom_aabb = AABB(Vector3(-50.0, -5.0, -50.0), Vector3(100.0, 12.0, 100.0))


## A tapered strip, 1 m tall before scaling; UV.y runs from root to tip.
static func _create_blade() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i: int in BLADE_SEGMENTS + 1:
		var along: float = float(i) / BLADE_SEGMENTS
		var half_width_m: float = lerpf(0.014, 0.002, along * along)
		for side: float in [-1.0, 1.0]:
			vertices.append(Vector3(side * half_width_m, along, along * along * 0.05))
			normals.append(Vector3.UP)
			uvs.append(Vector2(side * 0.5 + 0.5, along))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var blade := ArrayMesh.new()
	blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return blade
