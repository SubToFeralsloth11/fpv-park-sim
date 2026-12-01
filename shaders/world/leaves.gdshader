// Alpha-scissor leaf-cluster cards with canopy normals, translucency and wind.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(0.62, 0.72, 0.5);
uniform float wind_strength = 1.0;

varying float vshade;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float t = TIME;
	float phase = hash(root.xz) * 6.28;
	// COLOR.r = normalised height in tree, COLOR.g = per-card random, COLOR.b = canopy depth (0 inside)
	float h = COLOR.r;
	float sway = (sin(t * 0.9 + phase) * 0.6 + sin(t * 1.7 + phase * 1.3) * 0.3) * h * h * 0.18 * wind_strength;
	float flutter = sin(t * 7.0 + COLOR.g * 40.0 + VERTEX.x * 3.0) * 0.025 * wind_strength;
	VERTEX.x += sway + flutter;
	VERTEX.z += sway * 0.5 + flutter;
	VERTEX.y += flutter * 0.5;
	vshade = mix(0.55, 1.0, COLOR.b) * mix(0.85, 1.12, COLOR.g);
	vshade *= mix(0.85, 1.1, hash(root.xz + 3.0));
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec4 c = texture(leaf_tex, UV);
	ALBEDO = c.rgb * tint * vshade;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.45;
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
	BACKLIGHT = vec3(0.45, 0.55, 0.2) * vshade;
	AO = vshade;
	AO_LIGHT_AFFECT = 0.4;
}
