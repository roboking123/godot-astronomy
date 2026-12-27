shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
// Single scattering through a thin shell. Object space is measured in planet radii.

uniform vec3 scatter_color = vec3(0.175, 0.41, 1.0);
uniform float density = 26.0;
uniform float scale_height = 0.0075;
uniform float shell_radius = 1.05;
uniform float forward_glow : hint_range(0.0, 1.0) = 0.35;
uniform float intensity = 1.0;

const int VIEW_STEPS = 12;

varying vec3 local_position;
varying vec3 world_position;

void vertex() {
	local_position = VERTEX;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Air mass toward the Sun relative to the vertical column (Chapman approximation).
float sun_air_mass(vec3 p, vec3 to_sun) {
	float r = length(p);
	float mu = dot(p, to_sun) / r;
	float grazing = sqrt(1.5708 / scale_height);
	float column = scale_height * exp(-(r - 1.0) / scale_height);
	if (mu >= 0.0) {
		return column * grazing / ((grazing - 1.0) * mu + 1.0);
	}
	float lowest = r * sqrt(max(1.0 - mu * mu, 0.0)) - 1.0;
	float tangent_column = scale_height * exp(-max(lowest, -5.0 * scale_height) / scale_height);
	return 2.0 * tangent_column * grazing - column * grazing / ((1.0 - grazing) * mu + 1.0);
}

void fragment() {
	mat3 to_local = inverse(mat3(MODEL_MATRIX));
	vec3 origin = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 ray = normalize(local_position - origin);
	vec3 to_sun = normalize(to_local * normalize(-world_position));

	float middle = -dot(origin, ray);
	float miss_squared = dot(origin, origin) - middle * middle;
	float half_shell = sqrt(max(shell_radius * shell_radius - miss_squared, 0.0));
	float start = max(middle - half_shell, 0.0);
	float end = middle + half_shell;
	if (miss_squared < 1.0) {
		end = middle - sqrt(1.0 - miss_squared);
	}

	vec3 extinction = scatter_color * density;
	float step_length = max(end - start, 0.0) / float(VIEW_STEPS);
	float view_column = 0.0;
	vec3 total = vec3(0.0);
	for (int i = 0; i < VIEW_STEPS; i++) {
		vec3 p = origin + ray * (start + (float(i) + 0.5) * step_length);
		float amount = exp(-max(length(p) - 1.0, 0.0) / scale_height) * step_length;
		view_column += amount * 0.5;
		total += amount * exp(-extinction * (view_column + max(sun_air_mass(p, to_sun), 0.0)));
		view_column += amount * 0.5;
	}

	float mu = dot(ray, to_sun);
	float rayleigh = 0.75 * (1.0 + mu * mu);
	float mie = 0.10 / pow(1.36 - 1.2 * mu, 1.5);
	vec3 scattered = total * extinction * rayleigh + total * density * forward_glow * mie;
	ALBEDO = scattered * intensity;
}
