// Park ground: grass / dirt / gravel paths / paving plazas, blended by a baked splat mask.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_rgh : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// R = gravel path, G = paving, B = bare dirt / mud
uniform sampler2D splat : filter_linear, repeat_disable;
uniform vec2 splat_origin = vec2(-160.0);
uniform float splat_size = 320.0;
uniform vec3 grass_tint : source_color = vec3(0.86, 0.92, 0.78);

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 4; i++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return s;
}
mat2 rot(float a) { return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec4 m = texture(splat, (p - splat_origin) / splat_size);
	float n1 = fbm(p * 0.08);
	float n2 = fbm(p * 0.9);

	// Grass: two scales + rotation to hide tiling.
	vec2 g1 = p * 0.32, g2 = rot(1.1) * p * 0.11;
	vec3 gc = mix(texture(grass_col, g1).rgb, texture(grass_col, g2).rgb, smoothstep(0.3, 0.7, n1));
	gc *= grass_tint * mix(0.78, 1.12, fbm(p * 0.025 + 3.0));
	gc = mix(gc, gc * vec3(1.08, 1.0, 0.7), smoothstep(0.55, 0.8, fbm(p * 0.05 + 9.0)) * 0.6); // dry patches
	vec3 gn = mix(texture(grass_nrm, g1).rgb, texture(grass_nrm, g2).rgb, 0.5);

	vec2 d1 = p * 0.25;
	vec3 dc = texture(dirt_col, d1).rgb * 0.9;
	vec3 dn = texture(dirt_nrm, d1).rgb;
	// Natural bare patches + worn edge around masked dirt.
	float dirt = clamp(m.b + smoothstep(0.66, 0.8, n1 + n2 * 0.15) * 0.8, 0.0, 1.0);
	dirt = smoothstep(0.35, 0.65, dirt + (n2 - 0.5) * 0.4);

	vec2 r1 = p * 0.4;
	vec3 rc = texture(gravel_col, r1).rgb;
	vec3 rn = texture(gravel_nrm, r1).rgb;
	float grav = smoothstep(0.4, 0.62, m.r + (n2 - 0.5) * 0.35);

	vec2 v1 = p * 0.25;
	vec3 vc = texture(paving_col, v1).rgb * mix(0.85, 1.05, n1);
	vec3 vn = texture(paving_nrm, v1).rgb;
	float pav = smoothstep(0.45, 0.55, m.g);

	vec3 col = mix(gc, dc, dirt);
	vec3 nrm = mix(gn, dn, dirt);
	float rough = mix(0.95, 0.9, dirt);
	// Worn dirt fringe along gravel edges.
	float fringe = smoothstep(0.15, 0.4, m.r) * (1.0 - grav);
	col = mix(col, dc * 0.95, fringe * 0.7);
	col = mix(col, rc, grav);
	nrm = mix(nrm, rn, grav);
	rough = mix(rough, 0.92, grav);
	col = mix(col, vc, pav);
	nrm = mix(nrm, vn, pav);
	rough = mix(rough, texture(paving_rgh, v1).g, pav);

	ALBEDO = col;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
}
