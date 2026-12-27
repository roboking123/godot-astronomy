shader_type sky;
render_mode use_half_res_pass, use_quarter_res_pass;
// Sky seen from the ground: scattering, Sun, Moon with its real phase, planets, stars and Milky Way.
// Directions come from CelestialState (Y-up, -Z north).

#include "noise.gdshaderinc"
#include "globe.gdshaderinc"
#include "starfield.gdshaderinc"

uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 celestial_north = vec3(0.0, 0.42, -0.91);
uniform float moon_illumination = 0.0;
/// Rotates world directions into the ecliptic frame used by the star map.
uniform mat3 world_to_ecliptic;
/// 0 by day, 1 when the Sun is far enough below the horizon to see faint stars.
uniform float night = 0.0;
uniform float scatter_gain = 1.0;
uniform vec4 planet_directions[7];
uniform vec3 planet_colors[7] : source_color;
uniform sampler2D moon_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

/// Drawn larger than in reality so that the discs read well on screen.
uniform float sun_radius_deg = 0.75;
uniform float moon_radius_deg = 1.5;

const float PLANET_RADIUS_KM = 6360.0;
const float AIR_TOP_KM = 6440.0;
const float RAYLEIGH_HEIGHT_KM = 8.0;
const float MIE_HEIGHT_KM = 1.2;
const vec3 RAYLEIGH_PER_KM = vec3(0.0058, 0.0135, 0.0331);
const float MIE_PER_KM = 0.0035;
const vec3 OZONE_PER_KM = vec3(0.00065, 0.00188, 0.000085);
const float SUN_INTENSITY = 13.0;
const int VIEW_STEPS = 20;

float air_mass(float height_km, float mu, float scale_km) {
	float grazing = sqrt(1.5708 * PLANET_RADIUS_KM / scale_km);
	float column = scale_km * exp(-height_km / scale_km);
	if (mu >= 0.0) {
		return column * grazing / ((grazing - 1.0) * mu + 1.0);
	}
	float lowest_km = (PLANET_RADIUS_KM + height_km) * sqrt(max(1.0 - mu * mu, 0.0)) - PLANET_RADIUS_KM;
	float tangent_column = scale_km * exp(-max(lowest_km, -scale_km * 6.0) / scale_km);
	return 2.0 * tangent_column * grazing - column * grazing / ((1.0 - grazing) * mu + 1.0);
}

vec3 transmittance(float height_km, float mu) {
	float rayleigh = air_mass(height_km, mu, RAYLEIGH_HEIGHT_KM);
	float mie = air_mass(height_km, mu, MIE_HEIGHT_KM);
	return exp(-((RAYLEIGH_PER_KM + OZONE_PER_KM) * rayleigh + MIE_PER_KM * 1.1 * mie));
}

vec3 scattered_sunlight(vec3 ray) {
	vec3 origin = vec3(0.0, PLANET_RADIUS_KM + 0.2, 0.0);
	float descent = dot(origin, ray);
	float path_km = -descent + sqrt(descent * descent - dot(origin, origin) + AIR_TOP_KM * AIR_TOP_KM);
	vec3 rayleigh_light = vec3(0.0);
	vec3 mie_light = vec3(0.0);
	vec3 optical_depth = vec3(0.0);
	vec3 scattering_column = vec3(0.0);
	float previous_km = 0.0;
	for (int i = 0; i < VIEW_STEPS; i++) {
		// Quadratic spacing puts more samples in the dense lower air.
		float portion = float(i + 1) / float(VIEW_STEPS);
		float next_km = path_km * portion * portion;
		float step_km = next_km - previous_km;
		vec3 p = origin + ray * (previous_km + step_km * 0.5);
		previous_km = next_km;
		float r = length(p);
		float height_km = max(r - PLANET_RADIUS_KM, 0.0);
		float rayleigh = exp(-height_km / RAYLEIGH_HEIGHT_KM) * step_km;
		float mie = exp(-height_km / MIE_HEIGHT_KM) * step_km;
		vec3 step_depth = (RAYLEIGH_PER_KM + OZONE_PER_KM) * rayleigh + vec3(MIE_PER_KM * 1.1 * mie);
		vec3 light = transmittance(height_km, dot(p, sun_direction) / r) * exp(-(optical_depth + step_depth * 0.5));
		rayleigh_light += light * rayleigh;
		mie_light += light * mie;
		scattering_column += exp(-optical_depth) * rayleigh;
		optical_depth += step_depth;
	}
	float mu = dot(ray, sun_direction);
	float rayleigh_phase = 0.0597 * (1.0 + mu * mu);
	const float G = 0.78;
	float mie_phase = 0.1194 * (1.0 - G * G) * (1.0 + mu * mu) / ((2.0 + G * G) * pow(1.0 + G * G - 2.0 * G * mu, 1.5));
	vec3 single = rayleigh_light * RAYLEIGH_PER_KM * rayleigh_phase + mie_light * MIE_PER_KM * mie_phase;
	// Light scattered more than once: near-white by day, blue after sunset because ozone removes the red.
	float sun_altitude_deg = degrees(asin(clamp(sun_direction.y, -1.0, 1.0)));
	vec3 dome_color = mix(vec3(0.34, 0.50, 1.0), vec3(0.85, 0.92, 1.0), smoothstep(-2.0, 20.0, sun_altitude_deg));
	float dome_light = exp(min(sun_altitude_deg - 4.0, 0.0) / 2.6);
	vec3 multiple = scattering_column * RAYLEIGH_PER_KM * dome_color * dome_light * 0.032;
	return (single + multiple) * SUN_INTENSITY;
}

// Returns color in rgb and coverage in a.
vec4 moon_disc(vec3 ray, float pixel_angle) {
	float radius = radians(moon_radius_deg);
	vec3 left = normalize(cross(celestial_north, moon_direction));
	vec3 up = cross(moon_direction, left);
	vec2 disc = vec2(dot(ray, left), dot(ray, up)) / radius;
	float rim = length(disc);
	if (dot(ray, moon_direction) < 0.0 || rim > 1.0 + pixel_angle / radius) {
		return vec4(0.0);
	}
	float depth = sqrt(max(1.0 - rim * rim, 0.0));
	vec3 normal = normalize(left * disc.x + up * disc.y - moon_direction * depth);
	vec3 near_side_dir = vec3(-disc.x, disc.y, depth);
	vec3 surface = pow(textureLod(moon_map, globe_uv(normalize(near_side_dir)), 2.0).rgb, vec3(1.3));
	float light = smoothstep(-0.02, 0.22, dot(normal, sun_direction));
	float coverage = 1.0 - smoothstep(1.0 - pixel_angle / radius, 1.0 + pixel_angle / radius, rim);
	return vec4(surface * (light * 2.4 + 0.012), coverage);
}

void sky() {
	vec3 ray = normalize(vec3(EYEDIR.x, max(EYEDIR.y, 0.0), EYEDIR.z));
	if (AT_QUARTER_RES_PASS) {
		COLOR = scattered_sunlight(ray) * scatter_gain;
		ALPHA = 1.0;
	} else if (AT_HALF_RES_PASS) {
		COLOR = night > 0.0 ? milky_way(world_to_ecliptic * ray) : vec3(0.0);
		ALPHA = 1.0;
	} else {
		vec3 clear_air = transmittance(0.0, ray.y);
		float horizon = pow(1.0 - ray.y, 4.0);
		vec3 airglow = vec3(0.0026, 0.0042, 0.0085) * (1.0 + 1.6 * horizon);
		float moonlight = moon_illumination * smoothstep(-0.05, 0.25, moon_direction.y);
		airglow += vec3(0.006, 0.011, 0.024) * moonlight * (1.0 + horizon);
		vec3 color = QUARTER_RES_COLOR.rgb + airglow * night;
		if (!AT_CUBEMAP_PASS) {
			float pixel_angle = length(fwidth(EYEDIR)) * 0.7;
			vec4 moon = moon_disc(EYEDIR, pixel_angle);
			vec3 space = vec3(0.0);
			if (night > 0.0) {
				float contrast = 1.0 - 0.55 * moonlight;
				space += stars(world_to_ecliptic * ray, pixel_angle) * 1.8 * night * contrast;
				space += HALF_RES_COLOR.rgb * 0.12 * night * night * contrast;
			}
			for (int i = 0; i < 7; i++) {
				float angle = acos(clamp(dot(EYEDIR, planet_directions[i].xyz), -1.0, 1.0)) / max(pixel_angle * 1.5, 0.0012);
				space += planet_colors[i] * planet_directions[i].w * exp(-angle * angle) * smoothstep(0.0, 0.35, night);
			}
			color += mix(space, vec3(0.0), moon.a) * clear_air;
			color += moon.rgb * moon.a * clear_air * mix(0.35, 1.0, night);

			float sun_angle_deg = degrees(acos(clamp(dot(EYEDIR, sun_direction), -1.0, 1.0)));
			float sun_disc = 1.0 - smoothstep(sun_radius_deg - 0.04, sun_radius_deg + 0.04, sun_angle_deg);
			color += sun_disc * clear_air * vec3(1.0, 0.92, 0.82) * 26.0;
		}
		COLOR = color * smoothstep(-0.35, 0.0, EYEDIR.y + 0.35);
	}
}
