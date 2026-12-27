shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Turns a subdivided 1 m cube into a weathered block with rounded edges.

#include "noise.gdshaderinc"

uniform vec3 stone_color : source_color = vec3(0.50, 0.48, 0.44);
uniform vec3 lichen_color : source_color = vec3(0.62, 0.60, 0.42);
uniform vec3 moss_color : source_color = vec3(0.24, 0.29, 0.14);
uniform float edge_radius_m = 0.22;
uniform float erosion_m = 0.20;

varying vec3 stone_point;
varying vec3 world_position;

float rough_height(vec3 p, float footprint) {
	return fbm(p * 3.2, 6, footprint * 3.2) + 0.35 * fbm(p * vec3(9.0, 2.5, 9.0) + 31.0, 4, footprint * 9.0);
}

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 metric = VERTEX * size;
	vec3 core = clamp(metric, -size * 0.5 + edge_radius_m, size * 0.5 - edge_radius_m);
	vec3 outward = normalize(metric - core);
	stone_point = metric + MODEL_MATRIX[3].xyz * 1.7;
	float bulge = fbm(stone_point * 0.9, 4, 0.0) - 0.5;
	metric = core + outward * (edge_radius_m + bulge * erosion_m * 2.0);
	VERTEX = metric / size;
	NORMAL = normalize(outward * size);
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float footprint = length(fwidth(stone_point));
	const float STEP_M = 0.02;
	float here = rough_height(stone_point, footprint);
	vec3 gradient = vec3(
		rough_height(stone_point + vec3(STEP_M, 0.0, 0.0), footprint) - here,
		rough_height(stone_point + vec3(0.0, STEP_M, 0.0), footprint) - here,
		rough_height(stone_point + vec3(0.0, 0.0, STEP_M), footprint) - here) / STEP_M;
	vec3 carved = normalize(normal - gradient * 0.28);

	float mottling = fbm(stone_point * 1.3 + 7.0, 5, footprint * 1.3);
	float lichen = smoothstep(0.56, 0.64, fbm(stone_point * 2.7 + 50.0, 5, footprint * 2.7));
	float moss = smoothstep(0.50, 0.75, fbm(stone_point * 1.9 + 90.0, 4, footprint * 1.9) + normal.y * 0.22 - world_position.y * 0.07);
	vec3 color = stone_color * mix(0.62, 1.28, mottling);
	color = mix(color, lichen_color, lichen * 0.55);
	color = mix(color, moss_color, moss * 0.8);
	color *= mix(0.55, 1.10, smoothstep(0.35, 0.85, here));

	NORMAL = normalize((VIEW_MATRIX * vec4(carved, 0.0)).xyz);
	ALBEDO = color;
	AO = smoothstep(-0.2, 1.4, world_position.y) * 0.6 + 0.4;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
