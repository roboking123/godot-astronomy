// Procedural stars and Milky Way in ecliptic space (+Y = ecliptic north, +X = March equinox).

const vec3 GALACTIC_NORTH = vec3(-0.8677, 0.4971, -0.0003);
const vec3 GALACTIC_CENTER = vec3(-0.0549, -0.0965, 0.9938);

vec3 star_color(float seed) {
	vec3 cool = vec3(1.0, 0.68, 0.42);
	vec3 white = vec3(1.0, 0.96, 0.90);
	vec3 hot = vec3(0.62, 0.76, 1.0);
	return seed < 0.45 ? mix(cool, white, smoothstep(0.0, 0.45, seed)) : mix(white, hot, smoothstep(0.55, 1.0, seed));
}

// One star per cell on a cube-mapped grid.
vec3 star_layer(vec3 dir, float cells, float fill, float pixel_angle, float layer_seed) {
	vec3 size = abs(dir);
	int axis = size.x > size.y && size.x > size.z ? 0 : (size.y > size.z ? 1 : 2);
	vec2 face = axis == 0 ? dir.yz / size.x : (axis == 1 ? dir.xz / size.y : dir.xy / size.z);
	float facing = sign(dir[axis]);
	float face_id = float(axis) * 2.0 + step(0.0, facing);

	vec2 cell = floor((face * 0.5 + 0.5) * cells);
	vec3 seed = hash33(vec3(cell, face_id * 17.0 + layer_seed));
	vec3 traits = hash33(vec3(cell.yx + 61.0, face_id * 29.0 + layer_seed));
	if (traits.x > fill) {
		return vec3(0.0);
	}
	vec2 spot = (cell + mix(vec2(0.2), vec2(0.8), seed.xy)) / cells * 2.0 - 1.0;
	vec3 star_dir = axis == 0 ? vec3(facing, spot) : (axis == 1 ? vec3(spot.x, facing, spot.y) : vec3(spot, facing));
	float angle = distance(dir, normalize(star_dir));
	float spread = max(pixel_angle * 0.62, 0.00022);
	float profile = exp(-angle * angle / (spread * spread));
	// Stars cover a larger angle at low resolution, so they dim to keep the sky equally bright.
	float dilution = clamp(0.00026 / spread, 0.3, 1.0);
	float magnitude = 0.10 + 0.35 * seed.z * seed.z + pow(seed.z, 14.0) * 7.0;
	return star_color(traits.y) * profile * magnitude * dilution;
}

vec3 stars(vec3 dir, float pixel_angle) {
	float galactic_latitude = dot(dir, GALACTIC_NORTH);
	float crowding = exp(-abs(galactic_latitude) * 3.6);
	vec3 light = star_layer(dir, 13.0, 0.55, pixel_angle, 3.0) * 1.5;
	light += star_layer(dir, 38.0, 0.38 + 0.3 * crowding, pixel_angle, 11.0) * 0.55;
	light += star_layer(dir, 95.0, 0.22 + 0.6 * crowding, pixel_angle, 23.0) * 0.26;
	light += star_layer(dir, 210.0, 0.10 + 0.85 * crowding, pixel_angle, 41.0) * 0.13;
	light += star_layer(dir, 430.0, 0.9 * crowding * crowding, pixel_angle, 59.0) * 0.10;
	return light;
}

vec3 milky_way(vec3 dir) {
	vec3 side = cross(GALACTIC_NORTH, GALACTIC_CENTER);
	vec3 p = vec3(dot(dir, GALACTIC_CENTER), dot(dir, GALACTIC_NORTH), dot(dir, side));
	float toward_center = 0.5 + 0.5 * p.x;
	vec3 warp = vec3(fbm(p * 3.0, 4, 0.0), fbm(p * 3.0 + 31.0, 4, 0.0), fbm(p * 3.0 + 57.0, 4, 0.0)) - 0.48;
	vec3 q = p + warp * 0.15;

	float latitude = p.y + warp.y * 0.05;
	float width = mix(0.085, 0.17, pow(toward_center, 3.0));
	float disk = exp(-pow(abs(latitude) / width, 1.35));
	float bulge = exp(-(p.y * p.y * 38.0 + p.z * p.z * 9.0)) * step(0.0, p.x);
	float clumps = 0.55 + 0.9 * smoothstep(0.22, 0.78, fbm(OCTAVE_TURN * q * 7.0 + 5.0, 7, 0.0));

	float lanes = fbm(OCTAVE_TURN * vec3(q.x * 4.5, q.y * 9.0, q.z * 4.5) + 80.0, 6, 0.0);
	float dust = smoothstep(0.36, 0.64, lanes) * exp(-pow(abs(latitude + 0.012) / (width * 0.62), 2.0));
	vec3 dust_transmission = exp(-dust * vec3(2.0, 2.7, 3.6) * mix(0.55, 1.15, toward_center));

	vec3 arm_color = mix(vec3(0.42, 0.52, 0.80), vec3(0.92, 0.78, 0.62), pow(toward_center, 2.0));
	vec3 light = arm_color * disk * clumps * mix(0.22, 0.85, pow(toward_center, 1.6));
	light += vec3(1.0, 0.82, 0.62) * bulge * clumps * 0.42;
	light *= dust_transmission;

	// Unresolved stars give the band its grain.
	light *= 0.72 + 0.56 * fbm(p * 60.0, 4, 0.0);

	float nebula = smoothstep(0.60, 0.80, fbm(q * 13.0 + 120.0, 4, 0.0)) * disk;
	light += vec3(0.95, 0.22, 0.32) * nebula * 0.22;
	float haze = smoothstep(0.35, 0.85, fbm(p * 2.2 + 200.0, 4, 0.0));
	light += vec3(0.16, 0.22, 0.42) * haze * 0.035;
	return light;
}
