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

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
// Value-noise lookups (baked seamless FBM texture: 8 features per tile).
float vnoise(vec2 p) { return textureLod(noise_tex, p * 0.125, 0.0).g; }
float fbm(vec2 p) { return textureLod(noise_tex, p * 0.125, 0.0).r; }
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

	// Natural bare patches + worn edge around masked dirt.
	float dirt = clamp(m.b + smoothstep(0.66, 0.8, n1 + n2 * 0.15) * 0.8, 0.0, 1.0);
	dirt = smoothstep(0.35, 0.65, dirt + (n2 - 0.5) * 0.4);
	float grav = smoothstep(0.4, 0.62, m.r + (n2 - 0.5) * 0.35);
	float fringe = smoothstep(0.1, 0.45, m.r) * (1.0 - grav);
	float pav = smoothstep(0.45, 0.55, m.g);
	vec3 col = gc;
	vec3 nrm = gn;
	float rough = 0.95;
	// Only sample the layers that contribute (coherent branches are cheap on tile GPUs).
	if (dirt + fringe > 0.001) {
		vec2 d1 = p * 0.25;
		vec3 dc = texture(dirt_col, d1).rgb * 0.9;
		col = mix(col, dc, dirt);
		nrm = mix(nrm, texture(dirt_nrm, d1).rgb, dirt);
		col = mix(col, dc * 0.95, fringe * 0.75);
		rough = mix(rough, 0.9, dirt);
	}
	if (grav > 0.001) {
		vec2 r1 = p * 0.4;
		col = mix(col, texture(gravel_col, r1).rgb * vec3(0.42, 0.4, 0.36), grav);
		nrm = mix(nrm, texture(gravel_nrm, r1).rgb, grav);
		rough = mix(rough, 0.92, grav);
	}
	if (pav > 0.001) {
		vec2 v1 = p * 0.25;
		col = mix(col, texture(paving_col, v1).rgb * mix(0.85, 1.05, n1), pav);
		nrm = mix(nrm, texture(paving_nrm, v1).rgb, pav);
		rough = mix(rough, texture(paving_rgh, v1).g, pav);
	}

	ALBEDO = col;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
}
