shader_type spatial;
render_mode unshaded;
// Rocky and gaseous planets lit by a Sun at the world origin.

#include "noise.gdshaderinc"
#include "globe.gdshaderinc"
#include "saturn_rings.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float exposure : hint_range(0.0, 4.0) = 1.0;
uniform float contrast : hint_range(0.5, 2.0) = 1.0;
/// Width of the day/night transition. Near 0 for airless bodies, larger for thick atmospheres.
uniform float terminator_softness : hint_range(0.0, 0.5) = 0.02;
uniform vec3 terminator_tint : source_color = vec3(1.0);
/// 0 = Lambert, 1 = lunar regolith, which stays bright toward the limb.
uniform float regolith : hint_range(0.0, 1.0) = 0.0;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.0;
uniform float detail_scale = 90.0;
/// Horizontal stretch of the detail noise, used for wind-blown cloud decks.
uniform float detail_stretch = 1.0;

group_uniforms relief;
uniform sampler2D height_map : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform float relief_strength = 0.0;

group_uniforms rings;
uniform bool has_rings = false;

varying vec3 object_dir;
varying vec3 world_position;

void vertex() {
	object_dir = VERTEX;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 dir = normalize(object_dir);
	vec3 to_sun = normalize(-world_position);
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - world_position);

	vec3 relief_dir = dir;
	if (relief_strength > 0.0) {
		vec3 east = normalize(vec3(dir.z, 0.0, -dir.x));
		vec3 north = cross(dir, east);
		float step_size = max(length(fwidth(dir)), 0.003);
		float slope_east = sample_globe(height_map, normalize(dir + east * step_size)).r
				- sample_globe(height_map, normalize(dir - east * step_size)).r;
		float slope_north = sample_globe(height_map, normalize(dir + north * step_size)).r
				- sample_globe(height_map, normalize(dir - north * step_size)).r;
		relief_dir = normalize(dir - (east * slope_east + north * slope_north) * relief_strength / (2.0 * step_size));
	}
	vec3 smooth_normal = normalize(MODEL_NORMAL_MATRIX * dir);
	vec3 normal = normalize(MODEL_NORMAL_MATRIX * relief_dir);

	vec3 surface = sample_globe(albedo_map, dir).rgb * tint;
	surface = pow(max(surface, vec3(0.0)), vec3(contrast));
	if (detail_strength > 0.0) {
		vec3 detail_point = dir * detail_scale * vec3(1.0, detail_stretch, 1.0);
		float detail = fbm(detail_point, 5, length(fwidth(detail_point)));
		surface *= 1.0 + detail_strength * (detail - 0.48) * 2.0;
	}

	float sun_height = dot(normal, to_sun);
	float view_height = max(dot(smooth_normal, to_camera), 0.0);
	float lambert = max((sun_height + terminator_softness) / (1.0 + terminator_softness), 0.0);
	float lunar = 2.0 * max(sun_height, 0.0) / (max(sun_height, 0.0) + view_height + 0.05);
	float light = mix(lambert, min(lunar, 1.2) * 0.8, regolith);
	light *= smoothstep(-terminator_softness - 0.015, terminator_softness + 0.03, dot(smooth_normal, to_sun));

	if (has_rings) {
		vec3 sun_local = normalize(inverse(mat3(MODEL_MATRIX)) * to_sun);
		float travel = -dir.y / sun_local.y;
		float radius = length((dir + sun_local * travel).xz);
		float shadow = ring_density(radius, clamp(fwidth(radius), 0.006, 0.1));
		light *= 1.0 - 0.88 * shadow * step(0.0, travel);
	}

	vec3 light_color = mix(terminator_tint, vec3(1.0), smoothstep(0.0, 0.35, sun_height));
	ALBEDO = surface * (light * light_color * exposure + 0.0025);
}
