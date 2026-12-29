// Isekai MMO - stylized anime fantasy ground (World Visual Overhaul 001).
// Vertex colours carry the biome (lush grass, meadow grass, forest floor, soil, rock,
// sand); this shader adds painterly detail, soft cel-banded sunlight and a cool shade tint.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.52;
uniform float detail_scale = 1.0;
uniform float macro_scale = 0.012;
uniform float macro_strength : hint_range(0.0, 0.5) = 0.14;
uniform vec4 lit_tint : source_color = vec4(1.03, 1.0, 0.90, 1.0);
uniform vec4 shade_tint : source_color = vec4(0.46, 0.58, 0.86, 1.0);
uniform float band_softness : hint_range(0.02, 0.6) = 0.20;
uniform float shade_floor : hint_range(0.0, 1.0) = 0.38;
uniform float brightness = 0.80;
uniform float patch_strength : hint_range(0.0, 1.0) = 0.60;
uniform vec4 rim_color : source_color = vec4(0.82, 0.93, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 0.5) = 0.07;

varying vec3 world_pos;
varying vec3 world_normal;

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

float fbm2(vec2 p) {
	return vnoise(p) * 0.58 + vnoise(p * 2.07 + vec2(17.3, 5.1)) * 0.28 + vnoise(p * 4.13 + vec2(3.7, 11.9)) * 0.14;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	// Vertex colours are authored as sRGB, so convert them to linear like albedo.
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	vec3 tex = texture(detail_texture, UV * detail_scale).rgb;
	float grain = dot(tex, vec3(0.3333));
	// Soft painterly drifts: lighter sun-dried grass and deeper green patches.
	float macro = fbm2(world_pos.xz * macro_scale);
	base *= 1.0 + (macro - 0.5) * 2.0 * macro_strength;
	// Hue drift on grassy ground: warm sun-lit yellow-green drifts and cool deep-green hollows.
	float greenness = clamp((base.g - base.r) * 7.0 + (base.g - base.b) * 3.0, 0.0, 1.0);
	float drift = fbm2(world_pos.xz * 0.021 + vec2(37.0, 11.0));
	float dabs = vnoise(world_pos.xz * 0.23 + vec2(5.0, 9.0));
	vec3 warm = base * vec3(1.28, 1.08, 0.62);
	vec3 cool = base * vec3(0.76, 0.98, 0.88);
	base = mix(base, mix(cool, warm, smoothstep(0.38, 0.66, drift)), patch_strength * greenness);
	base *= 1.0 + (dabs - 0.5) * 0.28 * greenness;
	// Fine daubs from the tiling ground detail texture at two scales (mean is mid grey = 0.5).
	float grain2 = dot(texture(detail_texture, UV * 0.37 + vec2(0.31, 0.57)).rgb, vec3(0.3333));
	float g = grain * 0.65 + grain2 * 0.35;
	base *= mix(1.0, clamp(g * 2.0, 0.38, 1.68), detail_strength);
	ALBEDO = base * brightness;
	ROUGHNESS = 0.94;
	SPECULAR = 0.06;
	METALLIC = 0.0;
	// Soft sky rim on rounded hill tops and cliff edges.
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	EMISSION = rim_color.rgb * rim * rim_strength * (0.35 + 0.65 * clamp(world_normal.y, 0.0, 1.0));
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// A crisp-ish anime band over soft wrapped light: bright warm lit side, cool shade.
	float lit = smoothstep(-band_softness, band_softness, ndl + 0.06);
	float soft = smoothstep(-0.60, 0.60, ndl);
	float k = mix(soft * shade_floor + 0.10, 1.0, lit);
	vec3 tint = mix(shade_tint.rgb, lit_tint.rgb, lit);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION / PI * tint * k;
	SPECULAR_LIGHT += vec3(0.0);
}
