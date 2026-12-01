// World-space triplanar PBR with procedural grime/stains. Used for building shells, slabs, rubble.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float scale = 0.35;            // texture repeats per metre
uniform float rough_offset = 0.0;
uniform float normal_strength = 1.0;
uniform float metallic = 0.0;
uniform float grime = 0.0;             // 0..1 dirt amount
uniform float floor_height = 3.6;      // for dirt accumulation at the base of each storey
uniform vec3 grime_color : source_color = vec3(0.16, 0.14, 0.11);
uniform float puddles = 0.0;
uniform float specular = 0.5;          // F0 scale; floors seen at grazing angles want less          // 0..1 wet patches on up-facing surfaces

varying vec3 wpos;
varying vec3 wnrm;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
// Value-noise lookups (baked seamless FBM texture: 8 features per tile).
float vnoise(vec2 p) { return textureLod(noise_tex, p * 0.125, 0.0).g; }
float fbm(vec2 p) { return textureLod(noise_tex, p * 0.125, 0.0).r; }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 b = pow(abs(n), vec3(6.0));
	b /= (b.x + b.y + b.z);
	vec2 ux = wpos.zy * scale, uy = wpos.xz * scale, uz = wpos.xy * scale;
	vec3 cx = texture(albedo_tex, ux).rgb, cy = texture(albedo_tex, uy).rgb, cz = texture(albedo_tex, uz).rgb;
	vec3 col = cx * b.x + cy * b.y + cz * b.z;
	float r = texture(rough_tex, ux).g * b.x + texture(rough_tex, uy).g * b.y + texture(rough_tex, uz).g * b.z;
	vec3 tx = texture(normal_tex, ux).xyz * 2.0 - 1.0;
	vec3 ty = texture(normal_tex, uy).xyz * 2.0 - 1.0;
	vec3 tz = texture(normal_tex, uz).xyz * 2.0 - 1.0;
	tx.z = sqrt(max(1.0 - dot(tx.xy, tx.xy), 0.0)); ty.z = sqrt(max(1.0 - dot(ty.xy, ty.xy), 0.0)); tz.z = sqrt(max(1.0 - dot(tz.xy, tz.xy), 0.0));
	tx.xy *= normal_strength; ty.xy *= normal_strength; tz.xy *= normal_strength;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	vec3 wn = normalize(tx.zyx * b.x + ty.xzy * b.y + tz.xyz * b.z);

	// Macro colour variation and grime.
	float macro = fbm(wpos.xz * 0.11 + wpos.y * 0.07);
	col *= tint * mix(0.85, 1.12, macro);
	if (grime > 0.0) {
		float vertical = 1.0 - b.y;
		// Rain streaks running down walls.
		float streak = fbm(vec2((wpos.x + wpos.z) * 2.2, wpos.y * 0.18));
		streak = smoothstep(0.45, 0.8, streak) * vertical;
		// Dirt at the base of every storey and in patches.
		float fh = mod(wpos.y + 0.3, floor_height);
		float base_dirt = (1.0 - smoothstep(0.0, 0.9, fh)) * vertical;
		float patches = smoothstep(0.45, 0.75, fbm(wpos.xz * 0.35 + wpos.y * 0.2));
		float d = clamp((streak * 0.8 + base_dirt * 0.7 + patches * 0.6) * grime, 0.0, 0.9);
		col = mix(col, grime_color * (0.7 + macro * 0.6), d);
		r = mix(r, 0.95, d * 0.5);
		// Floors: dust, tyre/foot wear and dark stains.
		float up = b.y * step(0.0, n.y);
		float stain = smoothstep(0.4, 0.75, fbm(wpos.xz * 0.21 + 3.7)) * up;
		float wear = smoothstep(0.3, 0.7, fbm(wpos.xz * 0.06 + 11.0));
		col = mix(col, grime_color * mix(0.6, 1.1, wear), clamp(stain * grime, 0.0, 0.85));
		col *= mix(1.0, mix(0.7, 1.0, wear), up * grime);
	}
	if (puddles > 0.0) {
		float up = b.y * step(0.0, n.y);
		float pz = smoothstep(0.74, 0.79, fbm(wpos.xz * 0.23 + 7.0)) * up * puddles;
		col = mix(col, col * 0.45, pz);
		r = mix(r, 0.18, pz);
		wn = normalize(mix(wn, n, pz));
	}
	ALBEDO = col;
	ROUGHNESS = clamp(r + rough_offset, 0.04, 1.0);
	METALLIC = metallic;
	SPECULAR = specular;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
