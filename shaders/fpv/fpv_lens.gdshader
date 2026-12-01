shader_type canvas_item;
// FPV camera lens, applied to the TextureRect showing the 3D view (TEXTURE).
// The 3D view is rendered rectilinear with a wide FOV, then remapped toward an
// equidistant fisheye (corners stay corners), with lateral chromatic
// aberration, vignette and a little sensor noise, like an HD FPV feed.
// The video link adds its own artefacts as the signal weakens: HD digital
// breaks into macroblocks, analog gets static, line jitter and sync roll.

uniform float strength : hint_range(0.0, 1.0) = 0.5;
uniform float src_vfov_deg = 100.0;
uniform float aberration = 0.004;
uniform float vignette : hint_range(0.0, 1.0) = 0.45;
uniform float grain : hint_range(0.0, 0.2) = 0.018;
uniform float saturation = 1.06;
uniform float contrast = 1.04;
uniform float analog = 0.0;  // 0 HD digital, 1 analog
uniform float breakup : hint_range(0.0, 1.0) = 0.0;  // 0 clean link, 1 lost
uniform float flash : hint_range(0.0, 1.0) = 0.0;  // crash glitch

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
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	float aspect = size.x / size.y;
	vec2 uv = UV;
	float frame = floor(TIME * 30.0);
	float trouble = max(breakup, flash);

	if (analog > 0.5) {
		// Analog: each scan line jitters sideways, more as the signal fades.
		float line = floor(uv.y * 288.0);
		uv.x += (hash(vec2(line, frame)) - 0.5) * (0.0015 + trouble * 0.04);
		uv.y = fract(uv.y + step(0.85, trouble) * TIME * 0.6);
	} else if (trouble > 0.05) {
		// Digital: blocks that stop updating and smear.
		float block = mix(8.0, 64.0, trouble);
		vec2 cell = floor(uv * size / block);
		if (hash(cell + frame) < trouble * 0.8) {
			uv = (cell + 0.5) * block / size;
		}
	}

	vec3 col;
	col.r = texture(TEXTURE, clamp(lens_uv(uv, aspect, 1.0), 0.0, 1.0)).r;
	col.g = texture(TEXTURE, clamp(lens_uv(uv, aspect, 1.0 - aberration * 0.5), 0.0, 1.0)).g;
	col.b = texture(TEXTURE, clamp(lens_uv(uv, aspect, 1.0 - aberration), 0.0, 1.0)).b;

	vec2 c = (UV - 0.5) * vec2(aspect, 1.0);
	float r2 = dot(c, c) / (aspect * aspect * 0.25 + 0.25);
	col *= mix(1.0, smoothstep(1.35, 0.15, r2), vignette);

	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(luma), col, saturation * (analog > 0.5 ? 0.8 : 1.0));
	col = (col - 0.5) * contrast + 0.5;
	float n = hash(UV * size + fract(TIME * 7.13) * 91.7) - 0.5;
	col += n * grain;

	if (analog > 0.5) {
		col *= 0.93 + 0.07 * sin(UV.y * size.y * 1.5708);  // scan lines
		col += n * (0.06 + trouble * 0.9);  // static
		col = mix(col, vec3(hash(UV * size + frame)), smoothstep(0.75, 1.0, trouble));
	} else if (breakup > 0.97) {
		col *= 0.15;  // feed lost
	}
	col = mix(col, vec3(1.0) - col * 0.5, flash * step(0.6, hash(vec2(frame, floor(UV.y * 20.0)))));
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
