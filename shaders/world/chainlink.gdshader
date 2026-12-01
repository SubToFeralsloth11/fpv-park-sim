// Procedural galvanised chain-link mesh (alpha scissor diamonds).
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float u = (wpos.x + wpos.z) / 0.06;
	float v = wpos.y / 0.06;
	vec2 g = vec2(u + v, u - v);
	vec2 f = abs(fract(g) - 0.5);
	float wire = 1.0 - smoothstep(0.38, 0.46, min(f.x, f.y) + 0.0);
	wire = max(step(0.42, max(f.x, f.y)), 0.0);
	ALPHA = wire;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.5;
	ALBEDO = vec3(0.58, 0.6, 0.6);
	METALLIC = 0.85;
	ROUGHNESS = 0.45;
}
