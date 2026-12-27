shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Billboard whose brightness depends on how closely each view ray passes the Sun.

#include "noise.gdshaderinc"

uniform float intensity = 1.0;
/// Quad half-size in solar radii; the glow reaches zero there.
uniform float reach = 7.0;

varying vec3 world_position;

void vertex() {
	float solar_radius = length(MODEL_MATRIX[0].xyz);
	vec3 center = MODEL_MATRIX[3].xyz;
	world_position = center + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * solar_radius;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_position, 1.0);
}

void fragment() {
	float solar_radius = length(MODEL_MATRIX[0].xyz);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 ray = normalize(world_position - CAMERA_POSITION_WORLD);
	vec3 closest = CAMERA_POSITION_WORLD + ray * dot(center - CAMERA_POSITION_WORLD, ray) - center;
	float radius = length(closest) / solar_radius;
	vec3 outward = closest / max(length(closest), 0.0001);
	float height = max(radius - 1.0, 0.0);
	float footprint = length(fwidth(outward));
	float time = TIME * 0.025;

	float streamers = fbm(outward * 4.0 + vec3(0.0, 0.0, time) - outward * height * 0.35, 4, footprint * 4.0);
	float rays = fbm(outward * 17.0 + time * 0.7, 3, footprint * 17.0);
	// Up close the glow would fill the view, so it dims and smooths out as the camera approaches.
	float remoteness = smoothstep(3.6, 5.0, distance(CAMERA_POSITION_WORLD, center) / solar_radius);
	float structure = 0.35 + 1.5 * smoothstep(0.30, 0.75, streamers) * (0.55 + 0.9 * rays);
	structure = mix(0.75, structure, 0.25 + 0.75 * remoteness);

	float inner = exp(-height * 9.0) * 0.85;
	float middle = 0.22 * exp(-height * 2.1) * structure;
	float outer = 0.030 / (1.0 + height * height * 2.2) * structure;
	float fade = pow(clamp(1.0 - radius / reach, 0.0, 1.0), 1.5);

	// Prominences: ragged arcs that hug the limb over a few active longitudes.
	vec3 arc_point = outward * 9.0 + vec3(time * 2.0);
	float arcs = fbm(arc_point + closest / solar_radius * 3.0, 5, footprint * 9.0);
	float sites = smoothstep(0.55, 0.72, fbm(outward * 3.4 + 21.0 + time * 0.3, 3, footprint * 3.4));
	float loop_height = 0.03 + 0.13 * sites * arcs;
	float prominence = sites * smoothstep(0.38, 0.62, arcs) * (1.0 - smoothstep(loop_height * 0.4, loop_height, height));

	vec3 color = vec3(1.0, 0.55, 0.22) * inner + vec3(1.0, 0.70, 0.42) * middle + vec3(1.0, 0.82, 0.64) * outer;
	color += vec3(1.0, 0.24, 0.07) * prominence * 1.4;
	ALBEDO = color * fade * intensity * mix(0.35, 1.0, remoteness);
}
