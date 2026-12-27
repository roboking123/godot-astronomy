// Terrain height shared by the ground and the grass, in meters.

float hill_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(cell + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(cell + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(cell + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float terrain_height(vec2 position_m) {
	float distance_m = length(position_m);
	float rolling = 0.0;
	float ridges = 0.0;
	float amplitude = 0.5;
	vec2 p = position_m / 210.0 + 7.3;
	for (int i = 0; i < 5; i++) {
		float value = hill_noise(p);
		rolling += amplitude * value;
		ridges += amplitude * (1.0 - abs(2.0 * value - 1.0));
		amplitude *= 0.48;
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.1;
	}
	float plain = smoothstep(35.0, 260.0, distance_m) * (rolling - 0.42) * 34.0;
	float mountains = smoothstep(330.0, 900.0, distance_m) * pow(ridges, 1.8) * 175.0;
	return plain + mountains;
}
