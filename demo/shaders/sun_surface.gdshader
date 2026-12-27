shader_type spatial;
render_mode unshaded;

#include "noise.gdshaderinc"

uniform float brightness = 1.9;
uniform vec3 spot_color = vec3(0.30, 0.045, 0.008);
uniform vec3 plasma_color = vec3(1.0, 0.36, 0.07);
uniform vec3 hot_color = vec3(1.0, 0.78, 0.40);

varying vec3 object_dir;
varying vec3 world_position;

void vertex() {
	object_dir = VERTEX;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Distance to the nearest cell border: bright granules separated by dark lanes.
float granules(vec3 p, float footprint) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	float nearest = 8.0;
	float second = 8.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 offset = vec3(float(x), float(y), float(z));
				vec3 seed = hash33(cell + offset);
				vec3 delta = offset + 0.5 + 0.38 * sin(TIME * (0.25 + 0.3 * seed) + TAU * seed) - f;
				float squared = dot(delta, delta);
				second = min(second, max(squared, nearest));
				nearest = min(nearest, squared);
			}
		}
	}
	float pattern = smoothstep(0.0, 0.42, sqrt(second) - sqrt(nearest));
	return mix(pattern, 0.62, smoothstep(0.3, 0.9, footprint));
}

void fragment() {
	vec3 dir = normalize(object_dir);
	vec3 normal = normalize(MODEL_NORMAL_MATRIX * dir);
	float facing = clamp(dot(normal, normalize(CAMERA_POSITION_WORLD - world_position)), 0.0, 1.0);
	float footprint = length(fwidth(dir));
	float time = TIME * 0.02;

	vec3 warp = vec3(
		fbm(dir * 3.1 + time, 4, footprint * 3.1),
		fbm(dir * 3.1 + 17.0 - time, 4, footprint * 3.1),
		fbm(dir * 3.1 + 43.0 + time, 4, footprint * 3.1)) - 0.5;
	vec3 flowing = dir + warp * 0.34;
	float convection = fbm(flowing * 7.0 + time * 1.4, 6, footprint * 8.0);
	float filaments = 1.0 - abs(2.0 * fbm(flowing * 11.0 - time, 5, footprint * 12.0) - 0.97);
	float cells = granules((dir + warp * 0.05) * 68.0, footprint * 68.0);

	float activity_belt = exp(-pow((abs(dir.y) - 0.30) / 0.20, 2.0));
	float activity = fbm(dir * 2.6 + 60.0, 3, footprint * 2.6) * (0.55 + 0.45 * activity_belt);
	float spots = smoothstep(0.64, 0.72, fbm(flowing * 7.5 + 9.0, 4, footprint * 7.5)) * activity_belt;
	float plage = smoothstep(0.44, 0.62, activity) * smoothstep(0.55, 1.0, filaments);

	float heat = 0.30 + 0.38 * smoothstep(0.26, 0.74, convection) + 0.20 * (cells - 0.6) + 0.14 * (filaments - 0.7) + 0.55 * plage;
	heat = clamp(heat - 0.75 * spots, 0.0, 1.25);
	vec3 color = mix(spot_color, plasma_color, smoothstep(0.0, 0.48, heat));
	color = mix(color, hot_color, smoothstep(0.55, 1.2, heat));

	float limb = 1.0 - 0.60 * (1.0 - facing);
	vec3 rim = vec3(1.0, 0.30, 0.05) * pow(1.0 - facing, 3.0) * 0.8;
	ALBEDO = (color * (0.45 + 0.95 * heat) * limb + rim) * brightness;
}
