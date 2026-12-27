shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

#include "saturn_rings.gdshaderinc"

uniform vec3 inner_color : source_color = vec3(0.62, 0.54, 0.44);
uniform vec3 outer_color : source_color = vec3(0.93, 0.85, 0.72);
uniform float exposure = 0.85;

varying vec3 local_position;
varying vec3 world_position;

void vertex() {
	local_position = VERTEX;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float radius = length(local_position.xz);
	float footprint = fwidth(radius);
	float density = ring_density(radius, footprint);

	vec3 to_sun = normalize(-world_position);
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - world_position);
	mat3 to_local = inverse(mat3(MODEL_MATRIX));
	vec3 sun_local = normalize(to_local * to_sun);
	vec3 camera_local = normalize(to_local * to_camera);

	// The planet's shadow: distance from its center to the ray toward the Sun.
	float along = dot(-local_position, sun_local);
	float miss = length(local_position + sun_local * max(along, 0.0));
	float sunlight = along > 0.0 ? smoothstep(0.985, 1.015, miss) : 1.0;

	bool lit_side = sun_local.y * camera_local.y > 0.0;
	// Seen from the dark side, thin regions pass more light than dense ones.
	float brightness = lit_side ? mix(0.45, 1.0, density) : 0.42 * (1.0 - density * 0.85);
	float forward = pow(max(dot(-to_sun, to_camera), 0.0), 12.0);
	brightness += forward * 0.9 * (1.0 - density);

	vec3 color = mix(inner_color, outer_color, smoothstep(1.25, 1.85, radius));
	color *= mix(0.68, 1.15, ringlets(radius * 1.7 + 3.0, footprint * 1.7));
	ALBEDO = color * exposure * (brightness * sunlight + 0.004);
	ALPHA = density;
}
