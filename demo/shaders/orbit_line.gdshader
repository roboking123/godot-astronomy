shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Camera-facing ribbon with constant pixel width that brightens behind the body.

uniform vec3 line_color : source_color = vec3(0.5, 0.7, 1.0);
uniform float width_px = 1.6;
uniform float brightness = 1.0;
/// Position of the body along the orbit, in turns.
uniform float head_turns = 0.0;
uniform vec3 body_position_world;
/// The line fades out this close to the body so that it does not cut through close-ups.
uniform float clearance = 2.0;

varying float side;
varying float turns;
varying vec3 world_position;

void vertex() {
	side = UV.y;
	turns = UV.x;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip_tangent = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(NORMAL, 0.0);
	vec2 along = (clip_tangent.xy * clip.w - clip.xy * clip_tangent.w) * VIEWPORT_SIZE;
	vec2 across = normalize(vec2(-along.y, along.x) + vec2(1e-9));
	clip.xy += across * side * (width_px * VIEWPORT_SIZE.y / 1080.0 + 1.0) / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	float behind = fract(head_turns - turns);
	float trail = 0.13 + 0.87 * pow(1.0 - behind, 3.5);
	float edge = 1.0 - smoothstep(0.35, 1.0, abs(side));
	float near_body = smoothstep(clearance * 1.15, clearance * 3.5, distance(world_position, body_position_world));
	ALBEDO = line_color * trail * edge * near_body * brightness;
}
