// Saturn's rings as a function of radius, measured in planet radii.

const float RING_INNER = 1.11;
const float RING_OUTER = 2.27;

float ring_wave(float x) {
	float cell = floor(x);
	float f = x - cell;
	f = f * f * (3.0 - 2.0 * f);
	return mix(fract(sin(cell * 127.1) * 43758.5453), fract(sin((cell + 1.0) * 127.1) * 43758.5453), f);
}

float ringlets(float radius, float footprint) {
	float total = 0.5;
	float frequency = 28.0;
	float amplitude = 0.42;
	for (int i = 0; i < 6; i++) {
		float visible = 1.0 - smoothstep(0.25, 0.9, footprint * frequency);
		total += amplitude * visible * (ring_wave(radius * frequency + float(i) * 7.7) - 0.5);
		frequency *= 2.35;
		amplitude *= 0.72;
	}
	return clamp(total, 0.0, 1.0);
}

float ring_band(float radius, float inner, float outer, float edge) {
	return smoothstep(inner - edge, inner + edge, radius) * (1.0 - smoothstep(outer - edge, outer + edge, radius));
}

// Fraction of light the rings block at this radius.
float ring_density(float radius, float footprint) {
	float edge = max(footprint, 0.004);
	float fine = ringlets(radius, footprint);
	float d_ring = ring_band(radius, RING_INNER, 1.24, 0.03) * 0.04;
	float c_ring = ring_band(radius, 1.239, 1.526, edge) * mix(0.08, 0.32, fine);
	float b_ring = ring_band(radius, 1.526, 1.950, edge) * mix(0.62, 1.0, fine) * mix(0.82, 1.0, smoothstep(1.55, 1.72, radius));
	float cassini = ring_band(radius, 1.950, 2.025, edge) * mix(0.02, 0.18, fine);
	float a_ring = ring_band(radius, 2.025, RING_OUTER, edge) * mix(0.45, 0.72, fine);
	a_ring *= 1.0 - 0.9 * ring_band(radius, 2.211, 2.218, max(edge * 0.6, 0.0015));
	return clamp(d_ring + c_ring + b_ring + cassini + a_ring, 0.0, 1.0);
}
