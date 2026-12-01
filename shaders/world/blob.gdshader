// Cheap contact shadow: multiplies the ground under a prop with a soft radial falloff.
shader_type spatial;
render_mode blend_mul, unshaded, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float strength = 0.55;

void fragment() {
	vec2 d = (UV - 0.5) * 2.0;
	float r = dot(d, d);
	float shade = 1.0 - strength * (1.0 - smoothstep(0.15, 1.0, r));
	ALBEDO = vec3(shade);
}
