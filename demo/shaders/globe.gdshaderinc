// Shared helpers for unlit globes. The Sun is always at the world origin.

vec2 globe_uv(vec3 dir) {
	return vec2(atan(dir.x, dir.z) / TAU + 0.5, acos(clamp(dir.y, -1.0, 1.0)) / PI);
}

// Equirectangular lookup with gradients that stay continuous across the date line.
vec4 sample_globe(sampler2D map, vec3 dir) {
	vec2 uv = globe_uv(dir);
	float wrapped_u = fract(uv.x + 0.5);
	vec2 du = vec2(dFdx(uv.x), dFdy(uv.x));
	vec2 du_wrapped = vec2(dFdx(wrapped_u), dFdy(wrapped_u));
	if (dot(du_wrapped, du_wrapped) < dot(du, du)) {
		du = du_wrapped;
	}
	return textureGrad(map, uv, vec2(du.x, dFdx(uv.y)), vec2(du.y, dFdy(uv.y)));
}

float luminance(vec3 color) {
	return dot(color, vec3(0.2126, 0.7152, 0.0722));
}
