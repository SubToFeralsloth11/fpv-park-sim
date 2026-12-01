// Opaque pond surface (stays in the opaque pass so SSR reflects trees and buildings).
// Water depth comes from the terrain heightmap: shallow edges turn muddy, deep water dark.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D heightmap : filter_linear, repeat_disable;
uniform vec2 map_origin = vec2(-160.0);
uniform float map_size = 320.0;
uniform float water_level = -0.35;
uniform sampler2D wave_a : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 deep_color : source_color = vec3(0.015, 0.035, 0.03);
uniform vec3 shallow_color : source_color = vec3(0.13, 0.12, 0.07);

global uniform vec4 drone_wash;

varying vec3 wpos;
varying float depth;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Depth from the terrain heightmap, per vertex (the disc is finely tessellated).
	depth = max(water_level - textureLod(heightmap, (wpos.xz - map_origin) / map_size, 0.0).r, 0.0);
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 t = vec2(TIME);
	vec3 na = texture(wave_a, p * 0.09 + t * vec2(0.012, 0.007)).rgb;
	vec3 nb = texture(wave_a, p * 0.23 - t * vec2(0.009, 0.015)).rgb;
	vec3 nm = mix(na, nb, 0.5);
	// Prop-wash ripples: rings running outward under the quad.
	vec2 dw = p - drone_wash.xz;
	float dl = length(dw);
	float wash = drone_wash.w * (1.0 - smoothstep(0.5, 4.0, dl));
	if (wash > 0.001) {
		float ring = sin(dl * 14.0 - TIME * 18.0) * exp(-dl * 0.6) * wash;
		nm.xy += (dw / max(dl, 0.05)) * ring * 0.35;
	}
	NORMAL_MAP = normalize(nm);
	NORMAL_MAP_DEPTH = 0.35;
	float murk = 1.0 - exp(-depth * 2.5);
	ALBEDO = mix(shallow_color, deep_color, murk);
	ROUGHNESS = mix(0.25, 0.03, smoothstep(0.0, 0.25, depth));
	SPECULAR = 0.5;
	METALLIC = 0.0;
}
