shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "noise.gdshaderinc"
#include "landscape.gdshaderinc"

uniform vec3 grass_color : source_color = vec3(0.27, 0.33, 0.13);
uniform vec3 dry_color : source_color = vec3(0.50, 0.44, 0.24);
uniform vec3 soil_color : source_color = vec3(0.33, 0.27, 0.19);
uniform vec3 rock_color : source_color = vec3(0.38, 0.36, 0.34);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_position.y = terrain_height(world_position.xz);
	VERTEX.y = world_position.y;
}

void fragment() {
	float reach = max(length(fwidth(world_position.xz)), 0.6);
	float east = terrain_height(world_position.xz + vec2(reach, 0.0)) - terrain_height(world_position.xz - vec2(reach, 0.0));
	float south = terrain_height(world_position.xz + vec2(0.0, reach)) - terrain_height(world_position.xz - vec2(0.0, reach));
	vec3 normal = normalize(vec3(-east, 2.0 * reach, -south));

	vec3 ground_point = vec3(world_position.xz, 3.0);
	float footprint = length(fwidth(world_position.xz));
	float patches = fbm(ground_point * 0.07, 5, footprint * 0.07);
	float fine = fbm(ground_point * 2.3, 5, footprint * 2.3);
	float from_center = length(world_position.xz);
	float trodden = (1.0 - smoothstep(6.0, 21.0, from_center + 9.0 * (patches - 0.5))) * 0.65;

	vec3 color = mix(grass_color, dry_color, smoothstep(0.32, 0.68, patches));
	color = mix(color, soil_color, trodden * smoothstep(0.30, 0.65, fine));
	float steepness = 1.0 - normal.y;
	color = mix(color, rock_color, smoothstep(0.10, 0.34, steepness + (fine - 0.5) * 0.12));
	color *= mix(0.72, 1.22, fine);

	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
