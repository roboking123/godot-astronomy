shader_type spatial;
render_mode unshaded;
// Earth: day and night maps, ocean glint, drifting clouds and their shadows. The Sun is at the world origin.

#include "noise.gdshaderinc"
#include "globe.gdshaderinc"

uniform sampler2D day_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D night_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloud_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 city_light_color : source_color = vec3(1.0, 0.68, 0.36);
uniform float city_light_strength = 2.2;
uniform float exposure = 1.35;
uniform float cloud_drift_deg_per_sec = 0.12;

varying vec3 object_dir;
varying vec3 world_position;

void vertex() {
	object_dir = VERTEX;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float cloud_cover(vec3 dir) {
	return sample_globe(cloud_map, dir).r;
}

void fragment() {
	vec3 dir = normalize(object_dir);
	vec3 normal = normalize(MODEL_NORMAL_MATRIX * dir);
	vec3 to_sun = normalize(-world_position);
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - world_position);
	float sun_height = dot(normal, to_sun);

	vec3 day = sample_globe(day_map, dir).rgb;
	float ocean = smoothstep(0.10, 0.40, (day.b - max(day.r, day.g)) / (day.b + 0.01));
	vec3 land = pow(day, vec3(0.88)) * 1.05;
	vec3 water = day * vec3(0.7, 0.85, 0.8) + vec3(0.003, 0.014, 0.036);
	vec3 surface = mix(land, water, ocean);

	float drift = radians(cloud_drift_deg_per_sec) * TIME;
	mat3 cloud_turn = mat3(vec3(cos(drift), 0.0, -sin(drift)), vec3(0.0, 1.0, 0.0), vec3(sin(drift), 0.0, cos(drift)));
	vec3 cloud_dir = cloud_turn * dir;
	vec3 sun_local = cloud_turn * normalize(inverse(mat3(MODEL_MATRIX)) * to_sun);
	vec3 along_surface = sun_local - cloud_dir * dot(sun_local, cloud_dir);

	float clouds = cloud_cover(cloud_dir);
	vec3 wisp_point = cloud_dir * 170.0;
	float wisps = fbm(wisp_point, 5, length(fwidth(wisp_point)));
	clouds = clamp(clouds + (wisps - 0.48) * 0.55 * smoothstep(0.02, 0.35, clouds) * (1.0 - clouds * 0.6), 0.0, 1.0);
	float cloud_toward_sun = cloud_cover(normalize(cloud_dir + along_surface * 0.0045));
	float cloud_shadow = cloud_cover(normalize(cloud_dir + along_surface * 0.008));

	float daylight = smoothstep(-0.06, 0.16, sun_height);
	float light = max(sun_height + 0.04, 0.0) * daylight;
	vec3 sunset = mix(vec3(1.0, 0.42, 0.18), vec3(1.0, 0.97, 0.93), smoothstep(-0.02, 0.32, sun_height));

	vec3 half_vector = normalize(to_sun + to_camera);
	float glint_angle = max(dot(normal, half_vector), 0.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - max(dot(to_camera, half_vector), 0.0), 5.0);
	float glint = (pow(glint_angle, 38.0) * 1.3 + pow(glint_angle, 260.0) * 2.6) * (0.35 + fresnel * 6.0);

	vec3 lit = surface * light * (1.0 - 0.62 * cloud_shadow * smoothstep(0.0, 0.25, sun_height));
	lit += vec3(1.0, 0.92, 0.78) * glint * ocean * daylight * 0.11;
	float cloud_relief = clamp(1.0 + (clouds - cloud_toward_sun) * 0.9, 0.55, 1.35);
	vec3 cloud_light = vec3(0.92, 0.95, 1.0) * light * cloud_relief;
	vec3 color = mix(lit, cloud_light, clouds * 0.94) * sunset * exposure;

	float cities = sample_globe(night_map, dir).r;
	float darkness = 1.0 - smoothstep(-0.24, -0.05, sun_height);
	color += city_light_color * pow(cities, 1.5) * city_light_strength * darkness * (1.0 - clouds * 0.85);
	color += (surface * vec3(0.5, 0.7, 1.0) + clouds * 0.12) * 0.006;
	ALBEDO = color;
}
