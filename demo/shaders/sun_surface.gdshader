shader_type spatial;
render_mode unshaded;

#include "noise.gdshaderinc"

uniform float brightness = 1.5;
uniform vec3 spot_color = vec3(0.10, 0.012, 0.003);
uniform vec3 plasma_color = vec3(1.0, 0.27, 0.035);
uniform vec3 hot_color = vec3(1.0, 0.66, 0.24);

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
	float pattern = smoothstep(-0.12, 0.55, sqrt(second) - sqrt(nearest));
	return mix(pattern, 0.58, smoothstep(0.3, 0.9, footprint));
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
	float cells = granules((dir + warp * 0.05) * 105.0, footprint * 105.0);

	float activity_belt = exp(-pow((abs(dir.y) - 0.30) / 0.20, 2.0));
	float activity = fbm(dir * 2.6 + 60.0, 3, footprint * 2.6) * (0.55 + 0.45 * activity_belt);
	float spot_field = fbm(dir * 8.5 + warp * 0.8 + 9.0, 5, footprint * 8.5) * (0.80 + 0.20 * activity_belt);
	float penumbra = smoothstep(0.645, 0.690, spot_field);
	float umbra = smoothstep(0.675, 0.720, spot_field);
	float plage = smoothstep(0.42, 0.62, activity) * smoothstep(0.50, 1.0, filaments);

	float heat = 0.34 + 0.44 * smoothstep(0.24, 0.76, convection) + 0.26 * (cells - 0.58) + 0.34 * (filaments - 0.75);
	heat += 0.45 * plage;
	heat = clamp(heat - 0.30 * penumbra - 0.55 * umbra, 0.0, 1.25);
	vec3 color = mix(spot_color, plasma_color, smoothstep(0.0, 0.42, heat));
	color = mix(color, hot_color, smoothstep(0.36, 1.05, heat));

	float limb = 1.0 - 0.68 * (1.0 - facing);
	vec3 rim = vec3(1.0, 0.30, 0.05) * pow(1.0 - facing, 3.0) * 0.8;
	ALBEDO = (color * (0.45 + 0.95 * heat) * limb + rim) * brightness;
}
