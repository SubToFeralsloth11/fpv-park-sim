shader_type canvas_item;
// FPV camera lens: the 3D view is rendered rectilinear with a wide FOV, then
// remapped toward an equidistant fisheye (corners stay corners), with lateral
// chromatic aberration, vignette and a little sensor noise, like an HD FPV feed.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float strength : hint_range(0.0, 1.0) = 0.5;
uniform float src_vfov_deg = 100.0;
uniform float aberration = 0.004;
uniform float vignette : hint_range(0.0, 1.0) = 0.45;
uniform float grain : hint_range(0.0, 0.2) = 0.018;
uniform float saturation = 1.06;
uniform float contrast = 1.04;

vec2 lens_uv(vec2 uv, float aspect, float scale) {
	vec2 p = (uv - 0.5) * 2.0;
	p.x *= aspect;
	float r = length(p);
	if (r < 1e-5) {
		return uv;
	}
	float f_src = 1.0 / tan(radians(src_vfov_deg) * 0.5);
	float corner = sqrt(aspect * aspect + 1.0);
	float f_fish = corner / atan(corner / f_src);
	float r_fish = f_src * tan(min(r / f_fish, 1.5));
	float r_src = mix(r, r_fish, strength) * scale;
	vec2 q = p * (r_src / r);
	q.x /= aspect;
	return q * 0.5 + 0.5;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	float aspect = size.x / size.y;
	vec2 uv = SCREEN_UV;
	vec3 col;
	col.r = texture(screen_tex, clamp(lens_uv(uv, aspect, 1.0), 0.0, 1.0)).r;
	col.g = texture(screen_tex, clamp(lens_uv(uv, aspect, 1.0 - aberration * 0.5), 0.0, 1.0)).g;
	col.b = texture(screen_tex, clamp(lens_uv(uv, aspect, 1.0 - aberration), 0.0, 1.0)).b;

	vec2 c = (uv - 0.5) * vec2(aspect, 1.0);
	float r2 = dot(c, c) / (aspect * aspect * 0.25 + 0.25);
	col *= mix(1.0, smoothstep(1.35, 0.15, r2), vignette);

	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(luma), col, saturation);
	col = (col - 0.5) * contrast + 0.5;
	float n = hash(uv * size + fract(TIME * 7.13) * 91.7) - 0.5;
	col += n * grain;
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
