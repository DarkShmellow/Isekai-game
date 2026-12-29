// Isekai MMO - anime fantasy sky (World Visual Overhaul 001).
// A painted gradient sky: deep azure above, luminous cyan horizon with a warm sun glow,
// a crisp sun disc, soft banded cumulus clouds and a hazy horizon band.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.075, 0.30, 0.78);
uniform vec3 mid_color : source_color = vec3(0.22, 0.55, 0.93);
uniform vec3 horizon_color : source_color = vec3(0.68, 0.88, 0.99);
uniform vec3 haze_color : source_color = vec3(0.86, 0.94, 1.0);
uniform vec3 ground_color : source_color = vec3(0.55, 0.76, 0.93);
uniform vec3 sun_color : source_color = vec3(1.0, 0.93, 0.74);
uniform float sun_size : hint_range(0.005, 0.2) = 0.045;
uniform float sun_glow : hint_range(0.0, 2.0) = 0.55;
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.99, 0.96);
uniform vec3 cloud_shade : source_color = vec3(0.62, 0.76, 0.95);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.42;
uniform float cloud_speed = 0.006;
uniform float cloud_scale = 0.55;
uniform float star_amount : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec2(11.3, 7.1);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);

	// Three stop painted gradient: horizon -> mid -> zenith.
	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.32, up));
	col = mix(col, top_color, smoothstep(0.26, 0.85, up));
	col = mix(col, haze_color, (1.0 - smoothstep(0.0, 0.085, up)) * 0.55);

	// Sun: warm halo, glow lobe and a crisp anime disc.
	vec3 sd = normalize(LIGHT0_DIRECTION);
	float sdot = clamp(dot(dir, sd), 0.0, 1.0);
	float halo = pow(sdot, 5.0) * sun_glow;
	float glow = pow(sdot, 40.0) * sun_glow * 0.9;
	float disc = smoothstep(cos(sun_size + 0.004), cos(sun_size), sdot);
	col += sun_color * (halo * 0.22 + glow * 0.35);
	col = mix(col, sun_color * 1.12, disc);

	// Soft painted clouds on a virtual plane above the horizon.
	if (dir.y > 0.015) {
		vec2 cp = dir.xz / (dir.y + 0.22);
		cp = cp * cloud_scale + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
		float n = fbm(cp);
		float n2 = fbm(cp * 2.1 + vec2(3.7, 9.2));
		float density = n * 0.72 + n2 * 0.28;
		float threshold = mix(0.78, 0.32, cloud_cover);
		// Two-step soft cel bands instead of a smooth blob.
		float body = smoothstep(threshold, threshold + 0.045, density);
		float core = smoothstep(threshold + 0.10, threshold + 0.17, density);
		float fade = smoothstep(0.015, 0.16, dir.y);
		float cloud = body * fade;
		// Lit from the sun side: brighter tops, cooler shaded bases.
		float light_side = clamp(dot(normalize(vec3(dir.x, 0.35, dir.z)), sd) * 0.5 + 0.5, 0.0, 1.0);
		vec3 ccol = mix(cloud_shade, cloud_lit, clamp(0.35 + 0.65 * light_side + core * 0.45, 0.0, 1.0));
		ccol += sun_color * pow(sdot, 8.0) * 0.25;
		col = mix(col, ccol, cloud * 0.93);
		// Thin wispy streaks high up.
		float wisp = smoothstep(0.62, 0.9, fbm(vec2(cp.x * 0.5, cp.y * 2.6) + vec2(TIME * cloud_speed * 1.7, 0.0)));
		col = mix(col, cloud_lit, wisp * 0.25 * smoothstep(0.25, 0.7, dir.y) * cloud_cover);
	}

	// Below the horizon: soft painted sea haze colour.
	if (dir.y < 0.0) {
		col = mix(haze_color, ground_color, smoothstep(0.0, -0.35, dir.y));
	}

	if (star_amount > 0.0 && dir.y > 0.1) {
		vec2 sp = dir.xz / (dir.y + 0.4) * 60.0;
		float star = step(0.997, hash21(floor(sp)));
		col += vec3(star) * star_amount * smoothstep(0.1, 0.5, dir.y);
	}
	COLOR = col;
}
