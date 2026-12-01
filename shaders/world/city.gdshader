// Distant apartment / office blocks: procedural storeys, window grid with reflective glass and
// varied blinds. Seen only through aerial-perspective fog, so cheap is fine.
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform float storey = 3.1;
uniform float bay = 2.6;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float bid = hash(root.xz);
	vec3 wall = mix(vec3(0.62, 0.58, 0.52), vec3(0.42, 0.40, 0.38), bid);
	if (bid > 0.7) wall = vec3(0.55, 0.36, 0.28);
	if (abs(wnrm.y) > 0.5) {
		ALBEDO = vec3(0.25);
		ROUGHNESS = 0.9;
	} else {
		float u = abs(wnrm.x) > 0.5 ? wpos.z : wpos.x;
		vec2 g = vec2(u / bay, wpos.y / storey);
		vec2 f = fract(g);
		vec2 c = floor(g);
		float win = step(0.18, f.x) * step(f.x, 0.82) * step(0.3, f.y) * step(f.y, 0.85);
		win *= step(1.0, c.y);
		float r = hash(c + root.xz);
		vec3 glass = mix(vec3(0.05, 0.07, 0.09), vec3(0.22, 0.2, 0.17), step(0.75, r) * step(f.y, 0.3 + r * 0.6));
		ALBEDO = mix(wall * mix(0.9, 1.05, hash(c.yy + bid)), glass, win);
		ROUGHNESS = mix(0.85, 0.08, win);
		METALLIC = 0.0;
		SPECULAR = mix(0.4, 0.8, win);
	}
}
