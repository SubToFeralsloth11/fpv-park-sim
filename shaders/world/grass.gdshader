// Procedural lawn: every chunk shares one MultiMesh of identity transforms; blade clumps are
// scattered here from INSTANCE_ID, placed on the terrain heightmap and culled by the splat mask.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D heightmap : filter_linear, repeat_disable;
uniform sampler2D splat : filter_linear, repeat_disable;
uniform sampler2D grass_col : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 map_origin = vec2(-160.0);
uniform float map_size = 320.0;
uniform float chunk_size = 8.0;
uniform int grid = 28;
uniform float fade_start = 26.0;
uniform float fade_end = 38.0;
uniform vec3 grass_tint : source_color = vec3(0.86, 0.92, 0.78);

varying vec3 base_col;
varying float hfac;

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
	vec3 chunk = MODEL_MATRIX[3].xyz;
	int id = INSTANCE_ID;
	vec2 cell = vec2(float(id % grid), float(id / grid));
	vec2 seed = cell + chunk.xz * 0.731;
	vec2 jitter = vec2(hash(seed), hash(seed + 17.3));
	vec2 local = (cell + jitter) * (chunk_size / float(grid));
	vec2 world = chunk.xz + local;
	vec2 muv = (world - map_origin) / map_size;
	float h = textureLod(heightmap, muv, 0.0).r;
	vec4 m = textureLod(splat, muv, 0.0);
	float density = fbm(world * 0.15);
	float keep = 1.0 - smoothstep(0.15, 0.35, max(max(m.r, m.g), m.b * 1.3));
	float dist = length(world - CAMERA_POSITION_WORLD.xz);
	float fade = 1.0 - smoothstep(fade_start, fade_end, dist);
	float hscale = keep * fade * mix(0.55, 1.35, density) * mix(0.75, 1.2, hash(seed + 3.1));
	if (hash(seed + 7.7) < 0.12 * (1.0 - density)) hscale *= 0.4;
	hfac = UV.y;
	vec3 v = VERTEX;
	v.xz = rot(hash(seed + 5.0) * 6.283) * v.xz;
	v.y *= hscale;
	v.xz *= mix(1.0, 0.0, step(hscale, 0.001));
	// Wind: gusts travelling across the lawn, stronger at the tips.
	float t = TIME;
	float gust = fbm(world * 0.08 + vec2(t * 0.35, t * 0.12));
	float bend = (sin(t * 2.3 + world.x * 0.7 + world.y * 0.4) * 0.25 + gust * 1.3) * UV.y * UV.y;
	v.x += bend * 0.18 * hscale;
	v.z += bend * 0.07 * hscale;
	VERTEX = v + vec3(local.x, h - chunk.y, local.y);
	vec3 gc = textureLod(grass_col, world * 0.32, 4.0).rgb;
	gc *= grass_tint * mix(0.78, 1.12, fbm(world * 0.025 + 3.0));
	gc = mix(gc, gc * vec3(1.08, 1.0, 0.7), smoothstep(0.55, 0.8, fbm(world * 0.05 + 9.0)) * 0.6);
	base_col = gc * mix(0.85, 1.15, hash(seed + 11.0));
	// Soft, upward normals so the lawn shades like a continuous surface.
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.75));
}

void fragment() {
	float ao = mix(0.35, 1.0, hfac);
	vec3 tip = base_col * vec3(1.15, 1.18, 0.9);
	ALBEDO = mix(base_col * 0.75, tip, hfac) * ao;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	BACKLIGHT = vec3(0.25, 0.32, 0.12) * hfac;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
