// Hash functions and value noise shared by the demo shaders.

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float value_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(
		mix(
			mix(hash13(cell), hash13(cell + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash13(cell + vec3(0.0, 1.0, 0.0)), hash13(cell + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(
			mix(hash13(cell + vec3(0.0, 0.0, 1.0)), hash13(cell + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash13(cell + vec3(0.0, 1.0, 1.0)), hash13(cell + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z);
}

// Turns each octave so that the noise grid never lines up with itself.
const mat3 OCTAVE_TURN = mat3(vec3(0.00, 0.80, 0.60), vec3(-0.80, 0.36, -0.48), vec3(-0.60, -0.48, 0.64));

// Returns 0..1. Octaves finer than the pixel footprint fade to their mean, which prevents shimmer.
float fbm(vec3 p, int octaves, float footprint) {
	float total = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < octaves; i++) {
		float visible = 1.0 - smoothstep(0.35, 1.0, footprint);
		if (visible <= 0.0) {
			total += amplitude;
			break;
		}
		total += amplitude * mix(0.5, value_noise(p), visible);
		amplitude *= 0.5;
		footprint *= 2.03;
		p = OCTAVE_TURN * p * 2.03 + 19.19;
	}
	return total;
}
