shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Fantasy portal placeholder surface (World City Update 001). A slowly swirling
// violet-blue energy veil. Visual only: nothing teleports through it.

uniform vec4 color_deep : source_color = vec4(0.10, 0.20, 0.55, 1.0);
uniform vec4 color_mid : source_color = vec4(0.38, 0.22, 0.86, 1.0);
uniform vec4 color_glow : source_color = vec4(0.72, 0.92, 1.0, 1.0);
uniform float spin_speed = 1.1;
uniform float energy = 1.8;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME * spin_speed;
	// spiral arms that wind toward the middle
	float arms = sin(a * 4.0 + r * 10.0 - t * 3.0);
	float arms2 = sin(a * 7.0 - r * 14.0 + t * 4.3);
	float swirl = 0.5 + 0.5 * arms * (0.65 + 0.35 * arms2);
	float mist = vnoise(p * 3.5 + vec2(cos(t), sin(t)) * 0.6) * 0.5
		+ vnoise(p * 7.0 - vec2(t * 0.4, t * 0.3)) * 0.5;
	vec3 col = mix(color_deep.rgb, color_mid.rgb, clamp(swirl * 0.75 + mist * 0.35, 0.0, 1.0));
	float core = smoothstep(0.55, 0.0, r);
	float rim = smoothstep(0.80, 0.96, r) * smoothstep(1.0, 0.94, r);
	col = mix(col, color_glow.rgb, clamp(core * 0.65 + rim * 0.85 + pow(swirl, 6.0) * 0.35, 0.0, 1.0));
	ALBEDO = col;
	EMISSION = col * energy;
	ALPHA = smoothstep(1.0, 0.90, r);
}
