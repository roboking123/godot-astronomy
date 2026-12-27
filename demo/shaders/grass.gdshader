shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "noise.gdshaderinc"
#include "landscape.gdshaderinc"

uniform vec3 root_color : source_color = vec3(0.24, 0.29, 0.12);
uniform vec3 tip_color : source_color = vec3(0.48, 0.50, 0.23);
uniform float wind_strength = 0.16;
/// Blades shrink to nothing between these distances from the camera, in meters.
uniform float fade_start_m = 28.0;
uniform float fade_end_m = 46.0;

varying float height_01;
varying float shade;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	height_01 = UV.y;
	shade = hash13(floor(root * 91.0));
	float fade = 1.0 - smoothstep(fade_start_m, fade_end_m, distance(CAMERA_POSITION_WORLD.xz, root.xz));
	VERTEX.y *= fade;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world.y += terrain_height(root.xz);
	float gust = value_noise(vec3(root.xz * 0.16 - TIME * 0.7, TIME * 0.12)) - 0.35;
	float flutter = sin(TIME * 2.6 + shade * 40.0) * 0.22;
	world.xz += vec2(0.8, 0.6) * (gust + flutter) * wind_strength * height_01 * height_01;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	// Blades take the light of the ground they stand on.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = mix(root_color, tip_color, height_01 * height_01) * mix(0.70, 1.20, shade);
	BACKLIGHT = tip_color * 0.35 * height_01;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}
